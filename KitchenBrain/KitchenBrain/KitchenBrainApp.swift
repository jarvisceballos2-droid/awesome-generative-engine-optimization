import SwiftUI
import SwiftData

@main
struct KitchenBrainApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [PantryItem.self, GroceryItem.self, Recipe.self])
    }
}
