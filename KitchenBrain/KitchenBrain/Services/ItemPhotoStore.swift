import Foundation

/// Fridge-item crops as JPEG files, referenced by `PantryItem.photoFileName`.
struct ItemPhotoStore: Sendable {
    /// `AppFolders.support`/ItemPhotos.
    static var shared: ItemPhotoStore { ItemPhotoStore(directory: AppFolders.support.appendingPathComponent("ItemPhotos", isDirectory: true)) }

    let directory: URL

    init(directory: URL) {
        self.directory = directory
    }

    func url(for fileName: String) -> URL { directory.appendingPathComponent(fileName) }

    /// Writes a crop atomically and returns its new file name ("<UUID>.jpg"). Creates the folder.
    func save(_ jpeg: Data) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileName = "\(UUID().uuidString).jpg"
        try jpeg.write(to: url(for: fileName), options: .atomic)
        return fileName
    }

    /// Removes one photo; a missing file is not an error.
    func delete(_ fileName: String) {
        // Only a plain file name inside the folder: "" would name the folder itself, and "../x" a file outside it.
        guard Self.isPlainFileName(fileName) else { return }
        try? FileManager.default.removeItem(at: url(for: fileName))
    }

    /// Removes every ".jpg" in the folder whose name is not in `fileNames` and whose modification date is older
    /// than `olderThan` (so a crop saved moments ago for a row not yet committed survives); returns how many.
    @discardableResult
    func removeOrphans(keeping fileNames: Set<String>, olderThan: Date) -> Int {
        let fileManager = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        guard let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            return 0
        }
        var removed = 0
        for file in files where file.pathExtension == "jpg" && !fileNames.contains(file.lastPathComponent) {
            guard let values = try? file.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true,
                  let modified = values.contentModificationDate,
                  modified < olderThan else {
                continue
            }
            do {
                try fileManager.removeItem(at: file)
                removed += 1
            } catch {
                continue
            }
        }
        return removed
    }

    private static func isPlainFileName(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.contains("/")
    }
}
