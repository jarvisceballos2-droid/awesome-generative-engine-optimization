import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Settings "Test" and "Save" (KB-10): a cheap request that proves a key works without spending generation quota.
enum KeyCheck {
    enum Outcome: Equatable, Sendable {
        case valid
        /// The provider refused the key. The text is a plain sentence.
        case rejected(String)
        /// The provider could not be reached or was busy; the key is unconfirmed. The text is a plain sentence.
        case unreachable(String)
    }

    /// Gemini: GET https://generativelanguage.googleapis.com/v1beta/models?pageSize=1 with header "x-goog-api-key".
    /// Claude: GET https://api.anthropic.com/v1/models?limit=1 with "x-api-key" and "anthropic-version" set to
    /// `ClaudeClient.apiVersion` (the same value the client sends). Timeout 15 s. Sent only when the cook taps.
    /// The key is trimmed the way `APIKeyStore` trims a saved key, so the check tests the key that will be used.
    static func request(for key: String, provider: AIProvider) -> URLRequest {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        var request: URLRequest
        switch provider {
        case .gemini:
            request = URLRequest(url: geminiModels)
            request.setValue(trimmed, forHTTPHeaderField: "x-goog-api-key")
        case .claude:
            request = URLRequest(url: claudeModels)
            request.setValue(trimmed, forHTTPHeaderField: "x-api-key")
            request.setValue(ClaudeClient.apiVersion, forHTTPHeaderField: "anthropic-version")
        }
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        return request
    }

    /// 200..<300 → valid; 429 → valid (the key works, it is only rate-limited); 400, 401, 403 → rejected;
    /// no status → unreachable with the `AIFailure(error)` message; anything else → unreachable.
    static func outcome(status: Int?, error: Error?, provider: AIProvider) -> Outcome {
        let name = provider.label
        guard let status else {
            // No answer at all: offline, timed out, cancelled… (URLError.unknown only if nothing was reported).
            return .unreachable(AIFailure(error ?? URLError(.unknown)).message(provider: name))
        }
        switch status {
        case 200..<300, 429:
            return .valid
        case 400, 401, 403:
            return .rejected(AIFailure.keyRejected.message(provider: name))
        case 500...599:
            return .unreachable(AIFailure.busy.message(provider: name))
        default:
            return .unreachable("Kitchen Brain couldn't reach \(name) (code \(status)).")
        }
    }

    static func run(_ key: String, for provider: AIProvider, session: URLSession = .shared) async -> Outcome {
        guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .rejected(AIFailure.noKey.message(provider: provider.label))
        }
        if KitchenServer.isCode(key) {
            switch await KitchenServer.check(key, session: session) {
            case .valid: return .valid
            case .refused: return .rejected(AIFailure.keyRejected.message(provider: provider.label))
            case .unreachable: return .unreachable(AIFailure.busy.message(provider: provider.label))
            }
        }
        do {
            let (_, response) = try await session.data(for: request(for: key, provider: provider))
            return outcome(status: (response as? HTTPURLResponse)?.statusCode, error: nil, provider: provider)
        } catch {
            return outcome(status: nil, error: error, provider: provider)
        }
    }

    private static let geminiModels = URL(string: "https://generativelanguage.googleapis.com/v1beta/models?pageSize=1")!
    private static let claudeModels = URL(string: "https://api.anthropic.com/v1/models?limit=1")!
}
