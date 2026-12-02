import SwiftUI
import SwiftData

enum AppTab: String, Hashable {
    case kitchen, groceries, cook, recipes, settings
}

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @State private var selection: AppTab = LaunchOptions.startTab ?? .cook

    var body: some View {
        TabView(selection: $selection) {
            PantryView()
                .tabItem { Label("Kitchen", systemImage: "refrigerator") }
                .tag(AppTab.kitchen)

            GroceryListView()
                .tabItem { Label("List", systemImage: "checklist") }
                .tag(AppTab.groceries)

            BrainView()
                .tabItem { Label("Cook", systemImage: "fork.knife") }
                .tag(AppTab.cook)

            RecipesView()
                .tabItem { Label("Recipes", systemImage: "book.closed") }
                .tag(AppTab.recipes)

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
            .tag(AppTab.settings)
        }
        .tint(Theme.basil)
        .task {
            LaunchOptions.loadSampleKitchenIfRequested(into: context)
        }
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
