import SwiftUI
import SwiftData

@main
struct KitchenBrainApp: App {
    init() {
        Appearance.apply()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [PantryItem.self, GroceryItem.self, Recipe.self])
    }
}
