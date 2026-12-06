import SwiftUI
import SwiftData

enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case tonight, fridge, week, list

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tonight: return "Tonight"
        case .fridge: return "Fridge"
        case .week: return "Week"
        case .list: return "List"
        }
    }
}

/// The four tabs from the draft, under a floating pill tab bar.
/// All tabs stay alive so each keeps its place when you switch.
struct ContentView: View {
    @Environment(\.modelContext) private var context
    @State private var selection: AppTab = LaunchOptions.startTab ?? .tonight

    var body: some View {
        ZStack {
            tab(.tonight) { TonightView(selection: $selection) }
            tab(.fridge) { FridgeView() }
            tab(.week) { WeekView() }
            tab(.list) { GroceryListView() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PillTabBar(selection: $selection)
        }
        .background(Theme.bg.ignoresSafeArea())
        .tint(Theme.coral)
        .preferredColorScheme(.dark)
        .task {
            LaunchOptions.loadSampleKitchenIfRequested(into: context)
        }
    }

    private func tab<Content: View>(_ tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        let isActive = selection == tab
        return content()
            .opacity(isActive ? 1 : 0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
    }
}

/// The rounded tab bar from the draft: cream pill on the selected tab.
struct PillTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = tab == selection
                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        selection = tab
                    }
                } label: {
                    Text(tab.title)
                        .font(Brand.font(14, .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .foregroundStyle(isSelected ? Theme.bg : Theme.tabInactive)
                        .background(isSelected ? Theme.text : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(6)
        .background(Theme.surface, in: Capsule())
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(
            LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        )
    }
}

/// Launch arguments for demos and screenshots, e.g. `-sampleKitchen YES -startTab fridge`.
/// iOS reads `-key value` launch arguments into UserDefaults, so they are looked up there.
enum LaunchOptions {
    static var startTab: AppTab? {
        UserDefaults.standard.string(forKey: "startTab").flatMap { AppTab(rawValue: $0) }
    }

    static func loadSampleKitchenIfRequested(into context: ModelContext) {
        guard UserDefaults.standard.bool(forKey: "sampleKitchen") else { return }
        let existing = (try? context.fetchCount(FetchDescriptor<PantryItem>())) ?? 0
        guard existing == 0 else { return }
        SampleData.load(into: context)
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [PantryItem.self, GroceryItem.self, Recipe.self], inMemory: true)
}
