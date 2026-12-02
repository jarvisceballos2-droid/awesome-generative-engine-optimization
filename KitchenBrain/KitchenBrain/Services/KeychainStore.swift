import Foundation
import Security

/// Tiny wrapper around the iOS Keychain for storing strings.
enum KeychainStore {
    private static let service = "KitchenBrain"

    static func read(_ account: String) -> String? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ value: String, account: String) -> Bool {
        delete(account)
        var query = baseQuery(account)
        query[kSecValueData as String] = Data(value.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ account: String) {
        SecItemDelete(baseQuery(account) as CFDictionary)
    }

    private static func baseQuery(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}

/// Where the Anthropic API key comes from: a key pasted in Settings (stored in the Keychain)
/// wins over a demo key bundled with the app.
enum APIKeyStore {
    enum Source {
        case personal, demo, missing
    }

    private static let account = "anthropic-api-key"

    /// A key the user pasted in Settings.
    static var personalKey: String? {
        nonEmpty(KeychainStore.read(account))
    }

    /// A key bundled with the build for demos. Put it in `KitchenBrain/DemoKey.txt`, which is git-ignored.
    /// Anyone with the app file can extract it, so use a key with a spending limit and never ship it publicly.
    static var demoKey: String? {
        guard let url = Bundle.main.url(forResource: "DemoKey", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return nonEmpty(text)
    }

    static var key: String? { personalKey ?? demoKey }

    static var hasKey: Bool { key != nil }

    static var source: Source {
        if personalKey != nil { return .personal }
        if demoKey != nil { return .demo }
        return .missing
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        KeychainStore.save(key, account: account)
    }

    static func clear() {
        KeychainStore.delete(account)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
