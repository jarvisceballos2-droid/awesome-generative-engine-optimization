import SwiftUI
import SwiftData
import Combine
import UIKit

enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case tonight, kitchen, plan, groceries

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tonight: return "Tonight"
        case .kitchen: return "Kitchen"
        case .plan: return "Plan"
        case .groceries: return "Groceries"
        }
    }

    var symbol: String {
        switch self {
        case .tonight: return "fork.knife"
        case .kitchen: return "refrigerator"
        case .plan: return "calendar"
        case .groceries: return "list.bullet"
        }
    }
}

/// Four tabs under a floating white tab bar. A tab is built the first time it is shown and then stays alive, so each
/// keeps its place (PERF-07). Detail screens open full screen, so the tab bar never covers them.
struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: AppTab
    /// The tabs shown so far; only these are built.
    @State private var visited: Set<AppTab>
    /// The tab bar steps aside while the keyboard is up, so it never rides above it (KB-25).
    @State private var keyboardShown = false
    /// Sentences about saved data that could not be read, shown once in "Your saved data" (KB-28).
    @State private var notices: [String] = []
    @State private var showingNotices = false

    /// How the saved kitchen opened at launch. Orphan photos are swept only after a normal open: an empty or
    /// set-aside store must never cause photo deletion (spec (c4)).
    private let storeOutcome: StoreOpenOutcome

    init(storeOutcome: StoreOpenOutcome = .opened) {
        self.storeOutcome = storeOutcome
        let start = LaunchOptions.startTab ?? .tonight
        _selection = State(initialValue: start)
        // The first tab is there in the first frame; the others wait for their first visit.
        _visited = State(initialValue: [start])
    }

    var body: some View {
        ZStack {
            if visited.contains(.tonight) {
                tab(.tonight) { TonightView(selection: $selection) }
            }
            if visited.contains(.kitchen) {
                tab(.kitchen) { KitchenView() }
            }
            if visited.contains(.plan) {
                tab(.plan) { PlanView() }
            }
            if visited.contains(.groceries) {
                tab(.groceries) { GroceriesView() }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !keyboardShown {
                FloatingTabBar(selection: $selection)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .tint(Theme.accent)
        .preferredColorScheme(.light)
        .onChange(of: selection, initial: true) { _, newTab in
            if !visited.contains(newTab) {
                visited.insert(newTab)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            if !keyboardShown {
                keyboardShown = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            if keyboardShown {
                keyboardShown = false
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                sceneBecameActive()
            }
        }
        .alert("Your saved data", isPresented: $showingNotices) {
            Button("OK") { acknowledgeNotices() }
        } message: {
            Text(notices.joined(separator: "\n\n"))
        }
        .task {
            await launch()
        }
    }

    private func tab<Content: View>(_ tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        let isActive = selection == tab
        return content()
            .opacity(isActive ? 1 : 0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
    }

    // MARK: - Launch and becoming active

    /// Runs once, after the first frame.
    @MainActor
    private func launch() async {
        // Touch both JSON stores first, so a file they could not read has recorded its notice before notices are read.
        _ = MealHistory.shared
        _ = PollStore.shared
        readNotices()

        LaunchOptions.loadSampleKitchenIfRequested(into: context)
        if Recipe.clearPastPlans(in: context) > 0 {
            try? context.save()
        }
        PollStore.shared.closeExpired()

        let fetchedAt = Date()
        let pantry = fetchPantry()
        if storeOutcome == .opened, let pantry {
            sweepOrphanPhotos(pantry: pantry, fetchedAt: fetchedAt)
        }
        rescheduleUseItReminder(pantry: pantry)
    }

    @MainActor
    private func sceneBecameActive() {
        MealHistory.shared.reloadIfNeeded()
        PollStore.shared.reloadIfNeeded()
        PollStore.shared.closeExpired()
        readNotices()
        rescheduleUseItReminder(pantry: fetchPantry())
    }

    /// The whole kitchen on the main context, or nil when the fetch fails (a failed fetch never counts as an empty kitchen).
    @MainActor
    private func fetchPantry() -> [PantryItem]? {
        try? context.fetch(FetchDescriptor<PantryItem>())
    }

    /// Deletes crops no kitchen row uses, off the main thread. A crop written in the last minute survives, so a scan
    /// that is still being saved never loses its photos (spec (c4)). Nothing is swept while a set-aside kitchen is kept:
    /// on the launches after a set-aside the store opens normally, but the kept kitchen's rows still name their crops.
    @MainActor
    private func sweepOrphanPhotos(pantry: [PantryItem], fetchedAt: Date) {
        let keeping = Set(pantry.compactMap { $0.photoFileName })
        let cutoff = fetchedAt.addingTimeInterval(-60)
        Task.detached(priority: .utility) {
            guard !SetAsideKitchen.isKept(in: AppFolders.support) else { return }
            ItemPhotoStore.shared.removeOrphans(keeping: keeping, olderThan: cutoff)
        }
    }

    /// The daily use-it-up reminder follows the kitchen: items 0–3 days from their date, soonest first. Skipped when the
    /// kitchen on screen is not the saved one (a locked or unopenable store runs in memory this session).
    @MainActor
    private func rescheduleUseItReminder(pantry: [PantryItem]?) {
        guard let pantry, storeOutcome != .notReadableYet, storeOutcome != .memoryOnly else { return }
        let expiring = pantry
            .compactMap { item -> ExpiringItem? in
                guard let days = item.daysUntilExpiry, (0...3).contains(days) else { return nil }
                return ExpiringItem(name: item.name, daysLeft: days)
            }
            .sorted { ($0.daysLeft, $0.name) < ($1.daysLeft, $1.name) }
        Task {
            await UseItReminder.reschedule(expiring: expiring)
        }
    }

    // MARK: - "Your saved data"

    @MainActor
    private func readNotices() {
        let pending = StoreNotice.pending()
        guard !pending.isEmpty else { return }
        notices = pending
        showingNotices = true
    }

    /// Clears what the cook has just read. A sentence recorded while the alert was up stays for the next time.
    @MainActor
    private func acknowledgeNotices() {
        let shown = notices
        let arrivedSince = StoreNotice.pending().filter { !shown.contains($0) }
        StoreNotice.clear()
        for message in arrivedSince {
            StoreNotice.record(message)
        }
    }
}

/// Whether a kitchen that `StoreOpener` set aside (spec (c2) step 5) is still kept in Application Support/KitchenBrain.
/// Its rows may name crops in ItemPhotos, and a set-aside store must never cause photo deletion (spec (c4)), so the
/// orphan sweep waits while one is kept. A folder that cannot be read counts as kept: nothing is deleted on a guess.
private enum SetAsideKitchen {
    /// True when an "Unreadable-…" folder in `support` holds a file (the moved default.store, -wal or -shm), or when
    /// `support` or such a folder cannot be listed.
    static func isKept(in support: URL) -> Bool {
        let fileManager = FileManager.default
        guard let names = try? fileManager.contentsOfDirectory(atPath: support.path) else { return true }
        for name in names where name.hasPrefix("Unreadable-") {
            let folder = support.appendingPathComponent(name, isDirectory: true)
            guard let inside = try? fileManager.contentsOfDirectory(atPath: folder.path) else { return true }
            for entry in inside {
                var isFolder: ObjCBool = false
                let exists = fileManager.fileExists(atPath: folder.appendingPathComponent(entry).path, isDirectory: &isFolder)
                if exists && !isFolder.boolValue {
                    return true
                }
            }
        }
        return false
    }
}

/// White floating bar; the selected tab is orange on a soft orange tile.
struct FloatingTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = tab == selection
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 19, weight: .medium))
                        Text(tab.title)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(isSelected ? Theme.accentText : Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(isSelected ? Theme.accentSoft : Color.clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(6)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.black.opacity(0.08), radius: 16, y: 4)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 2)
    }
}

/// Launch arguments for demos and screenshots, e.g. `-sampleKitchen YES -startTab groceries`.
/// iOS reads `-key value` launch arguments into UserDefaults, so they are looked up there.
enum LaunchOptions {
    static var startTab: AppTab? {
        UserDefaults.standard.string(forKey: "startTab").flatMap { AppTab(rawValue: $0) }
    }

    /// Fills an empty kitchen with the sample kitchen and family. The cook's household is kept first and comes back
    /// with "Remove sample data" (KB-18).
    static func loadSampleKitchenIfRequested(into context: ModelContext) {
        guard UserDefaults.standard.bool(forKey: "sampleKitchen") else { return }
        let existing = (try? context.fetchCount(FetchDescriptor<PantryItem>())) ?? 0
        guard existing == 0 else { return }
        SampleData.load(into: context, replaceHousehold: true)
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [PantryItem.self, GroceryItem.self, Recipe.self], inMemory: true)
}
