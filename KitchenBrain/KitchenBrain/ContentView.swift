import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case kitchen, groceries, brain, recipes, settings
}

struct ContentView: View {
    @State private var selection: AppTab = .brain

    var body: some View {
        TabView(selection: $selection) {
            PantryView()
                .tabItem { Label("Kitchen", systemImage: "refrigerator") }
                .tag(AppTab.kitchen)

            GroceryListView()
                .tabItem { Label("Groceries", systemImage: "cart") }
                .tag(AppTab.groceries)

            BrainView()
                .tabItem { Label("Brain", systemImage: "brain") }
                .tag(AppTab.brain)

            RecipesView()
                .tabItem { Label("Recipes", systemImage: "book") }
                .tag(AppTab.recipes)

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
            .tag(AppTab.settings)
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [PantryItem.self, GroceryItem.self, Recipe.self], inMemory: true)
}
