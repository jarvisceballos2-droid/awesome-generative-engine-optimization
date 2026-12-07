import SwiftUI
import SwiftData

@main
struct KitchenBrainApp: App {
    private let container: ModelContainer

    init() {
        Household.migrateStorageKey()
        RecipeLibrary.preload()
        container = Self.makeContainer()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }

    /// Opens the saved kitchen. If it can't be opened (say, after a model change), the old files are
    /// renamed, not deleted, and the app starts fresh rather than crashing.
    private static func makeContainer() -> ModelContainer {
        let schema = Schema([PantryItem.self, GroceryItem.self, Recipe.self])
        let configuration = ModelConfiguration(schema: schema)
        if let container = try? ModelContainer(for: schema, configurations: configuration) {
            return container
        }
        let storeURL = configuration.url
        let stamp = Int(Date.now.timeIntervalSince1970)
        for suffix in ["", "-wal", "-shm"] {
            let file = URL(fileURLWithPath: storeURL.path + suffix)
            let backup = URL(fileURLWithPath: storeURL.path + suffix + ".unreadable-\(stamp)")
            try? FileManager.default.moveItem(at: file, to: backup)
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
