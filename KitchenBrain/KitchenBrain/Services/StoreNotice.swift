import Foundation

/// Plain sentences about saved data that could not be read, kept until the cook has seen them (KB-28).
enum StoreNotice {
    static let defaultsKey = "storeNotices"

    /// Appends a sentence (an identical pending sentence is not added twice).
    static func record(_ message: String, defaults: UserDefaults = .standard) {
        guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var messages = defaults.stringArray(forKey: defaultsKey) ?? []
        guard !messages.contains(message) else { return }
        messages.append(message)
        defaults.set(messages, forKey: defaultsKey)
    }

    static func pending(_ defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: defaultsKey) ?? []
    }

    static func clear(_ defaults: UserDefaults = .standard) {
        lock.lock()
        defer { lock.unlock() }
        defaults.removeObject(forKey: defaultsKey)
    }

    /// Makes `record`'s read-append-write one step when two stores record at once.
    private static let lock = NSLock()
}
