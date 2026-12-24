import Foundation

/// Which company's AI answers: Gemini (has a free tier, good for testing) or Claude.
enum AIProvider: String, CaseIterable, Identifiable {
    case gemini, claude

    var id: String { rawValue }

    var label: String {
        switch self {
        case .gemini: return "Gemini"
        case .claude: return "Claude"
        }
    }

    /// Where a key comes from, shown under the key field.
    var keySite: String {
        switch self {
        case .gemini: return "aistudio.google.com"
        case .claude: return "console.anthropic.com"
        }
    }

    /// The only host the key is sent to.
    var apiHost: String {
        switch self {
        case .gemini: return "generativelanguage.googleapis.com"
        case .claude: return "api.anthropic.com"
        }
    }

    private static let storageKey = "ai.provider"

    /// The provider picked in Settings. Until one is picked: Claude whenever it has any key (pasted or bundled demo),
    /// because the scan boxes, refusal fallbacks and prompt caching are tuned for it; otherwise Gemini.
    static var selected: AIProvider {
        get {
            if let stored = UserDefaults.standard.string(forKey: storageKey), let provider = AIProvider(rawValue: stored) {
                return provider
            }
            if APIKeyStore.key(for: .claude) != nil {
                return .claude
            }
            return .gemini
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }
}

/// Where each provider's API key comes from: a key pasted in Settings (stored in the Keychain)
/// wins over a demo key bundled with the app.
enum APIKeyStore {
    enum Source {
        case personal, demo, missing
    }

    private static func account(_ provider: AIProvider) -> String {
        switch provider {
        case .gemini: return "gemini-api-key"
        case .claude: return "anthropic-api-key"
        }
    }

    /// Demo keys bundled with the build, git-ignored: `DemoKey.txt` (Claude) and `GeminiDemoKey.txt`.
    /// Anyone with the app file can extract them, so use keys with limits and never ship them publicly.
    private static func demoFile(_ provider: AIProvider) -> String {
        switch provider {
        case .gemini: return "GeminiDemoKey"
        case .claude: return "DemoKey"
        }
    }

    /// A key the user pasted in Settings.
    static func personalKey(for provider: AIProvider) -> String? {
        nonEmpty(KeychainStore.read(account(provider)))
    }

    /// The tester code, which the app's own server takes in Claude's format; nil until its owner agreed.
    private static func testerCode(for provider: AIProvider) -> String? {
        provider == .claude ? KitchenServer.activeCode() : nil
    }

    static func demoKey(for provider: AIProvider) -> String? {
        guard let url = Bundle.main.url(forResource: demoFile(provider), withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return nonEmpty(text)
    }

    static func key(for provider: AIProvider) -> String? {
        personalKey(for: provider) ?? testerCode(for: provider) ?? demoKey(for: provider)
    }

    static func source(for provider: AIProvider) -> Source {
        if personalKey(for: provider) != nil { return .personal }
        if testerCode(for: provider) != nil || demoKey(for: provider) != nil { return .demo }
        return .missing
    }

    @discardableResult
    static func save(_ key: String, for provider: AIProvider) -> Bool {
        guard !KitchenServer.isCode(key) else { return false }       // a tester code has its own screen and place
        return KeychainStore.save(key, account: account(provider))
    }

    static func clear(_ provider: AIProvider) {
        KeychainStore.delete(account(provider))
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
