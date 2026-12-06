import SwiftUI
import SwiftData

@main
struct KitchenBrainApp: App {
    private let container: ModelContainer

    init() {
        Brand.registerFonts()
        Appearance.apply()
        container = Self.makeContainer()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }

    /// Opens the saved kitchen. If an older demo build's data can't be opened after a model change,
    /// starts fresh rather than crashing.
    private static func makeContainer() -> ModelContainer {
        let schema = Schema([PantryItem.self, GroceryItem.self, Recipe.self])
        let configuration = ModelConfiguration(schema: schema)
        if let container = try? ModelContainer(for: schema, configurations: configuration) {
            return container
        }
        let storeURL = configuration.url
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: storeURL.path + suffix))
        }
        if let container = try? ModelContainer(for: schema, configurations: configuration) {
            return container
        }
        let inMemory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: schema, configurations: inMemory)
        } catch {
            fatalError("Could not create the data store: \(error)")
        }
    }
}
