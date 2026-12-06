import SwiftUI
import SwiftData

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

/// Four tabs under a floating white tab bar. All tabs stay alive so each keeps its place.
/// Detail screens open full screen, so the tab bar never covers them.
struct ContentView: View {
    @Environment(\.modelContext) private var context
    @State private var selection: AppTab = LaunchOptions.startTab ?? .tonight

    var body: some View {
        ZStack {
            tab(.tonight) { TonightView(selection: $selection) }
            tab(.kitchen) { KitchenView() }
            tab(.plan) { PlanView() }
            tab(.groceries) { GroceriesView() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FloatingTabBar(selection: $selection)
        }
        .background(Theme.bg.ignoresSafeArea())
        .tint(Theme.accent)
        .preferredColorScheme(.light)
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
