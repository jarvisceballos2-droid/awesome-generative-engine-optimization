import SwiftUI
import SwiftData
import Combine
import UIKit

/// The four tabs, in tab-bar order (`allCases`): Kitchen (opens first) · Recipes · Plan · Groceries.
/// Recipes holds what the Tonight home used to: tonight's pick, Ask, the cookbook and, later, a "For you" feed.
enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case kitchen, recipes, plan, groceries

    var id: String { rawValue }

    var title: String {
        switch self {
        case .kitchen: return "Kitchen"
        case .recipes: return "Recipes"
        case .plan: return "Plan"
        case .groceries: return "Groceries"
        }
    }

    var symbol: String {
        switch self {
        case .kitchen: return "refrigerator"
        case .recipes: return "frying.pan"
        case .plan: return "calendar"
        case .groceries: return "basket"
        }
    }

    /// Reads a saved or launch-argument tab name. "tonight", the old home tab, opens Recipes.
    init?(launchName: String) {
        if launchName == "tonight" {
            self = .recipes
        } else if let tab = AppTab(rawValue: launchName) {
            self = tab
        } else {
            return nil
        }
    }
}

/// Four tabs under a floating white tab bar. A tab is built the first time it is shown and then stays alive, so each
/// keeps its place (PERF-07). Detail screens open full screen, so the tab bar never covers them.
/// The router (screens spec 1.4, 14.3) holds the tab, hides the bar while Ask is up, and asks this view for Settings
/// and Scan; every screen reads it from the environment.
struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var router: PilotRouter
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
        // After a design switch (KBDesign.set) the app is rebuilt on the same tab, with Settings still open.
        let restore = KBDesign.peekRestore()
        let start = restore?.tab ?? LaunchOptions.startTab ?? .kitchen
        let router = PilotRouter()
        router.tab = start
        if restore?.showsSettings == true { router.showsSettings = true }
        _router = State(initialValue: router)
        // The first tab is there in the first frame; the others wait for their first visit.
        _visited = State(initialValue: [start])
    }

    var body: some View {
        ZStack {
            if visited.contains(.kitchen) {
                tab(.kitchen) { KitchenView() }
            }
            if visited.contains(.recipes) {
                tab(.recipes) { RecipesTabView(selection: $router.tab) }
            }
            if visited.contains(.plan) {
                tab(.plan) { PlanView() }
            }
            if visited.contains(.groceries) {
                tab(.groceries) { GroceriesView() }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Out while the keyboard is up (KB-25) and while Ask or search is up (screens spec 4.1).
            if !keyboardShown && !router.hidesTabBar {
                FloatingTabBar(selection: $router.tab)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .tint(Theme.accent)
        .preferredColorScheme(.light)
        .onChange(of: router.tab, initial: true) { _, newTab in
            if !visited.contains(newTab) {
                visited.insert(newTab)
            }
        }
        .onAppear {
            PilotRouter.live = router
            KBDesign.clearRestore()
            takeTappedPoll()
        }
        .onReceive(NotificationCenter.default.publisher(for: TimerNotifications.openPoll)) { _ in
            takeTappedPoll()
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
        // Settings brings its own NavigationStack, detent and sheet look (screens spec 1.3, 11).
        .sheet(isPresented: $router.showsSettings) {
            SettingsView()
        }
        .fullScreenCover(isPresented: $router.showsScan) {
            ScanGroceriesView()
        }
        .task {
            await launch()
        }
        .environment(router)
    }

    private func tab<Content: View>(_ tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        let isActive = router.tab == tab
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

    /// A tapped poll reminder (TimerNotifications) opens its poll (screens spec 5.7): the id moves into the router and
    /// Plan, where the household's polls live, opens it. Recipes only takes the request while its own tab is showing.
    @MainActor
    private func takeTappedPoll() {
        guard let pollID = TimerNotifications.pendingPollID else { return }
        TimerNotifications.pendingPollID = nil
        router.openPollID = pollID
        router.tab = .plan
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
        PilotTabBar(selection: $selection)
    }
}

/// Launch arguments for demos and screenshots, e.g. `-sampleKitchen YES -startTab groceries`.
/// iOS reads `-key value` launch arguments into UserDefaults, so they are looked up there.
/// The first-run gate reads two of them before this view exists (FirstRunLaunch, screens spec 1.1): `sampleKitchen`
/// counts as a finished setup, so screenshot runs start on the tabs, and the DEBUG `firstRun` argument clears the setup
/// flag and "pilot.introSeen" once per run. Clearing them again here, after the flow, would bring it back next launch.
enum LaunchOptions {
    static var startTab: AppTab? {
        UserDefaults.standard.string(forKey: "startTab").flatMap { AppTab(launchName: $0) }
    }

    /// Fills an empty kitchen with the sample kitchen and family. The cook's household is kept first and comes back
    /// with "Remove sample data" (KB-18).
    static func loadSampleKitchenIfRequested(into context: ModelContext) {
        guard UserDefaults.standard.bool(forKey: "sampleKitchen") else { return }
        Household.markSetupCompleted()
        let existing = (try? context.fetchCount(FetchDescriptor<PantryItem>())) ?? 0
        guard existing == 0 else { return }
        SampleData.load(into: context, replaceHousehold: true)
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [PantryItem.self, GroceryItem.self, Recipe.self], inMemory: true)
}
