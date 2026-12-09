import Foundation

/// One Codable value in one JSON file. A file that cannot be decoded is set aside, never deleted (KB-28).
struct JSONFile<Value: Codable> {
    enum Loaded {
        /// No file at `url` (CocoaError.fileReadNoSuchFile / ENOENT only). The owner starts empty and saves normally.
        case missing
        case value(Value)
        /// The bytes were read but could not be decoded; the file was renamed to `setAsideAt`
        /// ("<file name>.unreadable-<unix seconds>").
        case unreadable(setAsideAt: URL)
        /// The file exists (or may exist) but could not be read right now: data protection before first unlock,
        /// a permissions or I/O error, a folder at the path. Nothing is renamed. The owner must not save over it
        /// (spec (c) "Not readable yet").
        case notReadableYet
    }

    let url: URL

    init(url: URL) {
        self.url = url
    }

    func load() -> Loaded {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            // Only a file that is not there may be started over; any other read error leaves everything alone.
            return Self.isNoSuchFile(error) ? .missing : .notReadableYet
        }
        if let value = try? JSONDecoder().decode(Value.self, from: data) {
            return .value(value)
        }
        // Read but not decodable: keep the bytes under another name, so the owner can start fresh without losing them.
        // Only a regular file is ever renamed; if the rename fails, nothing moved and the owner must not save over it.
        guard Self.isRegularFile(url), let setAside = moveAside() else {
            return .notReadableYet
        }
        return .unreadable(setAsideAt: setAside)
    }

    /// Encodes and writes atomically; creates the folder first.
    func save(_ value: Value) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(value)
        try data.write(to: url, options: .atomic)
    }

    /// Renames the file to "<file name>.unreadable-<unix seconds>" next to it. If that name is already taken (two
    /// unreadable files in the same second), "-2", "-3", … is added, so an earlier copy is never replaced.
    /// Returns nil when the file could not be moved; then it is still where it was.
    private func moveAside(now: Date = Date()) -> URL? {
        let fileManager = FileManager.default
        let folder = url.deletingLastPathComponent()
        let baseName = "\(url.lastPathComponent).unreadable-\(Int(now.timeIntervalSince1970))"
        for attempt in 1...20 {
            let target = folder.appendingPathComponent(attempt == 1 ? baseName : "\(baseName)-\(attempt)")
            if fileManager.fileExists(atPath: target.path) {
                continue
            }
            do {
                // moveItem fails rather than replace an existing file, so nothing is ever overwritten here.
                try fileManager.moveItem(at: url, to: target)
                return target
            } catch {
                return nil
            }
        }
        return nil
    }

    private static func isNoSuchFile(_ error: Error) -> Bool {
        if let cocoa = error as? CocoaError {
            return cocoa.code == .fileReadNoSuchFile || cocoa.code == .fileNoSuchFile
        }
        let nsError = error as NSError
        return nsError.domain == NSPOSIXErrorDomain && nsError.code == Int(POSIXErrorCode.ENOENT.rawValue)
    }

    private static func isRegularFile(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }
}

enum AppFolders {
    /// Application Support/KitchenBrain (created on first use, excluded from nothing: it is backed up).
    static var support: URL { supportFolder }
    /// Caches/KitchenBrain (created on first use) for anything that can be rebuilt.
    static var caches: URL { cachesFolder }

    // Worked out (and the folder created) once per process; every writer also creates its own folder before writing.
    private static let supportFolder: URL = makeFolder(in: .applicationSupportDirectory)
    private static let cachesFolder: URL = makeFolder(in: .cachesDirectory)

    private static func makeFolder(in directory: FileManager.SearchPathDirectory) -> URL {
        let fileManager = FileManager.default
        let base = fileManager.urls(for: directory, in: .userDomainMask).first ?? fileManager.temporaryDirectory
        let folder = base.appendingPathComponent("KitchenBrain", isDirectory: true)
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
