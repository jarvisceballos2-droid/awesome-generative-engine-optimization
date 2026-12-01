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

/// Where the user's Anthropic API key lives.
enum APIKeyStore {
    private static let account = "anthropic-api-key"

    static var key: String? { KeychainStore.read(account) }

    static var hasKey: Bool { !(key ?? "").isEmpty }

    @discardableResult
    static func save(_ key: String) -> Bool {
        KeychainStore.save(key, account: account)
    }

    static func clear() {
        KeychainStore.delete(account)
    }
}
