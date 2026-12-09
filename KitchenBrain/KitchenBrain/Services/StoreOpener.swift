import Foundation
import SwiftData

/// How the saved kitchen (the SwiftData store) opened at launch (KB-28, spec (c2)).
enum StoreOpenOutcome: Equatable, Sendable {
    case opened
    /// The store files exist but cannot be read yet (device locked, file protection): nothing was moved; this session
    /// runs in memory. Notice: "Your kitchen couldn't be opened yet. Close Kitchen Brain and open it again after
    /// unlocking your iPhone. Nothing was lost."
    case notReadableYet
    /// The store could not be opened twice in a row: its files were moved (never deleted) into `backupFolder` and a new,
    /// empty store was opened. Notice: "Kitchen Brain couldn't open your saved kitchen, so it started a new one. The old
    /// data was kept in a backup folder."
    case setAside(backupFolder: URL)
    /// Neither the saved store nor a new one could be opened; this session runs in memory. Notice: "Kitchen Brain couldn't
    /// open its storage. Changes made now won't be kept. Nothing was deleted."
    case memoryOnly
}

/// Opens the saved kitchen. A store that cannot be opened is moved aside into a dated backup folder, never deleted.
enum StoreOpener {
    static var schema: Schema { Schema([PantryItem.self, GroceryItem.self, Recipe.self]) }

    /// KB-28, rules in (c). Never deletes a file. Never returns without a container.
    static func open() -> (container: ModelContainer, outcome: StoreOpenOutcome) {
        let schema = Self.schema
        // 1. The default URL, as today (Application Support/default.store), so existing data is found.
        let configuration = ModelConfiguration(schema: schema)

        // 2. The saved store.
        if let container = try? ModelContainer(for: schema, configurations: configuration) {
            return (container, .opened)
        }

        // 3. The file is there but cannot be read now (file protection before the first unlock, I/O):
        //    touch nothing and run in memory for this session.
        let storeURL = configuration.url
        if FileManager.default.fileExists(atPath: storeURL.path), !canRead(storeURL) {
            return (inMemoryContainer(schema), .notReadableYet)
        }

        // 4. One more try with the same configuration.
        if let container = try? ModelContainer(for: schema, configurations: configuration) {
            return (container, .opened)
        }

        // 5. Move the store files into Application Support/KitchenBrain/Unreadable-<yyyyMMdd-HHmmss>/.
        let backupFolder: URL
        switch moveStoreFilesAside(storeURL) {
        case .moved(let folder):
            backupFolder = folder
        case .nothingThere:
            // No saved kitchen on disk, so there is nothing to keep: one last try at a new store.
            if let container = try? ModelContainer(for: schema, configurations: configuration) {
                return (container, .opened)
            }
            return (inMemoryContainer(schema), .memoryOnly)
        case .failed:
            // The files are back where they were; this session runs in memory.
            return (inMemoryContainer(schema), .memoryOnly)
        }

        // 6. A new, empty store at the default URL.
        if let container = try? ModelContainer(for: schema, configurations: configuration) {
            return (container, .setAside(backupFolder: backupFolder))
        }
        // No new store either. The saved files go back where they were, as when a move fails in step 5, so the next
        // launch tries the saved kitchen again instead of quietly opening a new, empty one.
        moveStoreFilesBack(storeURL, from: backupFolder)
        return (inMemoryContainer(schema), .memoryOnly)
    }

    /// The sentence `StoreNotice.record` gets for an outcome; nil for `.opened`.
    static func notice(for outcome: StoreOpenOutcome) -> String? {
        switch outcome {
        case .opened:
            return nil
        case .notReadableYet:
            return "Your kitchen couldn't be opened yet. Close Kitchen Brain and open it again after unlocking your iPhone. Nothing was lost."
        case .setAside:
            return "Kitchen Brain couldn't open your saved kitchen, so it started a new one. The old data was kept in a backup folder."
        case .memoryOnly:
            return "Kitchen Brain couldn't open its storage. Changes made now won't be kept. Nothing was deleted."
        }
    }

    // MARK: - Private

    private enum MoveAside {
        case moved(URL)
        case nothingThere
        case failed
    }

    /// True when the file opens and its first byte reads (a locked or failing file throws).
    private static func canRead(_ url: URL) -> Bool {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            _ = try handle.read(upToCount: 1)
            return true
        } catch {
            return false
        }
    }

    /// default.store, default.store-wal and default.store-shm at the store's URL.
    private static func storeFiles(_ storeURL: URL) -> [URL] {
        ["", "-wal", "-shm"].map { URL(fileURLWithPath: storeURL.path + $0) }
    }

    /// Moves default.store, default.store-wal and default.store-shm (each one that exists) into a new backup folder
    /// with `FileManager.moveItem`. If any move fails, the files already moved are moved back, so the store stays
    /// whole where it was.
    private static func moveStoreFilesAside(_ storeURL: URL) -> MoveAside {
        let fileManager = FileManager.default
        let files = storeFiles(storeURL).filter { fileManager.fileExists(atPath: $0.path) }
        guard !files.isEmpty else { return .nothingThere }
        guard let folder = makeBackupFolder() else { return .failed }

        var moved: [(from: URL, to: URL)] = []
        for file in files {
            let target = folder.appendingPathComponent(file.lastPathComponent)
            do {
                try fileManager.moveItem(at: file, to: target)
                moved.append((from: file, to: target))
            } catch {
                for move in moved.reversed() {
                    try? fileManager.moveItem(at: move.to, to: move.from)
                }
                return .failed
            }
        }
        return .moved(folder)
    }

    /// Undoes `moveStoreFilesAside` after the new store failed to open. Whatever that failed open left at the store's
    /// URL is first moved into the backup folder's "FailedNewStore" folder, so the saved files never sit next to the
    /// -wal or -shm of another store. The saved files then go back all or nothing, as in `moveStoreFilesAside`: if one
    /// cannot be moved, those already back return to the backup folder, so the store never opens without its -wal.
    /// Whenever something cannot be moved, the saved files stay whole in the backup folder.
    private static func moveStoreFilesBack(_ storeURL: URL, from backupFolder: URL) {
        let fileManager = FileManager.default
        let originals = storeFiles(storeURL)
        let leftovers = originals.filter { fileManager.fileExists(atPath: $0.path) }
        if !leftovers.isEmpty {
            let failedStoreFolder = backupFolder.appendingPathComponent("FailedNewStore", isDirectory: true)
            do {
                try fileManager.createDirectory(at: failedStoreFolder, withIntermediateDirectories: true)
                for file in leftovers {
                    try fileManager.moveItem(at: file, to: failedStoreFolder.appendingPathComponent(file.lastPathComponent))
                }
            } catch {
                return
            }
        }
        var movedBack: [(saved: URL, original: URL)] = []
        for original in originals {
            let saved = backupFolder.appendingPathComponent(original.lastPathComponent)
            guard fileManager.fileExists(atPath: saved.path) else { continue }
            do {
                try fileManager.moveItem(at: saved, to: original)
                movedBack.append((saved: saved, original: original))
            } catch {
                for move in movedBack.reversed() {
                    try? fileManager.moveItem(at: move.original, to: move.saved)
                }
                return
            }
        }
    }

    /// Creates Application Support/KitchenBrain/Unreadable-<yyyyMMdd-HHmmss>/ ("-2", "-3", … if that name is taken).
    private static func makeBackupFolder(now: Date = Date()) -> URL? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let baseName = "Unreadable-\(formatter.string(from: now))"

        let fileManager = FileManager.default
        for attempt in 1...20 {
            let name = attempt == 1 ? baseName : "\(baseName)-\(attempt)"
            let folder = AppFolders.support.appendingPathComponent(name, isDirectory: true)
            if fileManager.fileExists(atPath: folder.path) {
                continue
            }
            do {
                try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
                return folder
            } catch {
                return nil
            }
        }
        return nil
    }

    /// The last resort, as before: if even an in-memory store cannot be made, the app cannot run.
    private static func inMemoryContainer(_ schema: Schema) -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not create the data store: \(error)")
        }
    }
}
