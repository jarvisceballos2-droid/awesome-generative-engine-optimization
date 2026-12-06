import Foundation

enum ClaudeError: LocalizedError {
    case missingAPIKey
    case http(status: Int, message: String)
    case refused(String?)
    case truncated
    case emptyResponse
    case invalidJSON(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Add your Anthropic API key in Settings to turn on Kitchen Brain."
        case .http(let status, let message):
            switch status {
            case 401:
                return "Your API key was rejected. Check it in Settings."
            case 429:
                return "Claude is getting too many requests right now. Try again in a minute."
            case 500...599:
                return "Claude is busy right now. Try again shortly."
            default:
                return "Request failed (\(status)): \(message)"
            }
        case .refused:
            return "Claude declined this request. Try rephrasing it."
        case .truncated:
            return "The answer was cut off. Try asking for something shorter."
        case .emptyResponse:
            return "Claude returned an empty answer. Try again."
        case .invalidJSON:
            return "Kitchen Brain couldn't read Claude's answer. Try again."
        }
    }
}

/// The Claude models the app can use. Haiku is the default while testing because it costs the least.
enum ClaudeModel: String, CaseIterable, Identifiable {
    case haiku = "claude-haiku-5-5"
    case sonnet = "claude-sonnet-5-5"
    case opus = "claude-opus-5-5"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .haiku: return "Haiku 5.5"
        case .sonnet: return "Sonnet 5.5"
        case .opus: return "Opus 5.5"
        }
    }

    var note: String {
        switch self {
        case .haiku: return "Cheapest and fastest. Best for testing."
        case .sonnet: return "Balanced quality and cost."
        case .opus: return "Best quality, highest cost."
        }
    }

    /// Haiku 5.5 has no server-side refusal fallback; the others accept `fallbacks: "default"`.
    var supportsFallbacks: Bool { self != .haiku }

    private static let storageKey = "ai.model"

    static var selected: ClaudeModel {
        get { ClaudeModel(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .haiku }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }
}

/// Minimal client for the Claude Messages API over HTTPS.
///
/// There is no official Anthropic SDK for Swift, so this talks to `POST /v1/messages` directly.
struct ClaudeClient {
    static let apiVersion = "2026-10-21"
    /// With Sonnet or Opus, if the model declines a request the API retries it on a fallback model in the same call.
    static let fallbackBeta = "server-side-fallback-2026-07-01"
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    let apiKey: String
    var model: ClaudeModel = .haiku
    var session: URLSession = .shared

    struct Response: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }

        struct StopDetails: Decodable {
            let category: String?
            let explanation: String?
        }

        let model: String?
        let content: [Block]
        let stopReason: String?
        let stopDetails: StopDetails?

        /// The answer text. Thinking blocks and fallback markers are skipped.
        var text: String {
            content.filter { $0.type == "text" }.compactMap(\.text).joined()
        }
    }

    private struct ErrorEnvelope: Decodable {
        struct Detail: Decodable {
            let type: String
            let message: String
        }

        let error: Detail
    }

    /// Sends one request. `messages` follows the Messages API shape; pass `outputSchema` to get JSON back.
    func send(
        system: String,
        messages: [[String: Any]],
        effort: String = "medium",
        outputSchema: [String: Any]? = nil,
        maxTokens: Int = 16000
    ) async throws -> Response {
        guard !apiKey.isEmpty else { throw ClaudeError.missingAPIKey }

        var outputConfig: [String: Any] = ["effort": effort]
        if let outputSchema {
            let format: [String: Any] = ["type": "json_schema", "schema": outputSchema]
            outputConfig["format"] = format
        }

        // These models think adaptively by default, so there is no `thinking` field; `effort` sets the depth.
        var body: [String: Any] = [
            "model": model.rawValue,
            "max_tokens": maxTokens,
            "system": system,
            "messages": messages,
            "output_config": outputConfig,
        ]
        if model.supportsFallbacks {
            body["fallbacks"] = "default"
        }

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        if model.supportsFallbacks {
            request.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, status) = try await perform(request)
        guard (200..<300).contains(status) else {
            let decoded = try? JSONDecoder().decode(ErrorEnvelope.self, from: data)
            let message = decoded?.error.message ?? String(decoding: data, as: UTF8.self)
            throw ClaudeError.http(status: status, message: message)
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(Response.self, from: data)

        switch response.stopReason ?? "" {
        case "refusal":
            throw ClaudeError.refused(response.stopDetails?.explanation)
        case "max_tokens":
            throw ClaudeError.truncated
        default:
            return response
        }
    }

    /// Sends a request constrained to `schema` and decodes the JSON answer into `T`.
    func sendJSON<T: Decodable>(
        _ type: T.Type,
        system: String,
        messages: [[String: Any]],
        schema: [String: Any],
        effort: String = "medium"
    ) async throws -> T {
        let response = try await send(system: system, messages: messages, effort: effort, outputSchema: schema)
        let text = response.text
        guard !text.isEmpty, let data = text.data(using: .utf8) else { throw ClaudeError.emptyResponse }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw ClaudeError.invalidJSON(String(describing: error))
        }
    }

    /// Runs the request, retrying rate limits, server errors and dropped connections up to twice.
    private func perform(_ request: URLRequest) async throws -> (Data, Int) {
        var attempt = 0
        while true {
            do {
                let (data, response) = try await session.data(for: request)
                let http = response as? HTTPURLResponse
                let status = http?.statusCode ?? 0
                let retryable = status == 429 || status >= 500
                let serverSaysNo = http?.value(forHTTPHeaderField: "x-should-retry") == "false"
                if retryable && !serverSaysNo && attempt < 2 {
                    attempt += 1
                    let retryAfter = http?.value(forHTTPHeaderField: "retry-after").flatMap { Double($0) }
                    let delay = retryAfter ?? pow(2, Double(attempt))
                    try await Task.sleep(for: .seconds(min(delay, 20)))
                    continue
                }
                return (data, status)
            } catch let error as URLError where attempt < 2 && error.code != .cancelled && error.code != .timedOut {
                // A timeout already waited 5 minutes on a request that may have been billed, so don't resend it.
                attempt += 1
                try await Task.sleep(for: .seconds(pow(2, Double(attempt))))
            }
        }
    }
}

/// Small helpers for building Messages API content.
enum ClaudeContent {
    static func text(_ text: String) -> [String: Any] {
        ["type": "text", "text": text]
    }

    static func jpeg(_ data: Data) -> [String: Any] {
        let source: [String: Any] = [
            "type": "base64",
            "media_type": "image/jpeg",
            "data": data.base64EncodedString(),
        ]
        return ["type": "image", "source": source]
    }

    static func message(role: String, text: String) -> [String: Any] {
        ["role": role, "content": text]
    }

    static func message(role: String, blocks: [[String: Any]]) -> [String: Any] {
        ["role": role, "content": blocks]
    }
}

/// Builders for the JSON schemas used with structured outputs.
/// Every object lists all of its properties as required and sets `additionalProperties: false`.
enum JSONSchema {
    static func string(_ description: String? = nil) -> [String: Any] {
        base("string", description)
    }

    static func integer(_ description: String? = nil) -> [String: Any] {
        base("integer", description)
    }

    static func number(_ description: String? = nil) -> [String: Any] {
        base("number", description)
    }

    static func boolean(_ description: String? = nil) -> [String: Any] {
        base("boolean", description)
    }

    static func enumeration(_ values: [String], _ description: String? = nil) -> [String: Any] {
        var schema = base("string", description)
        schema["enum"] = values
        return schema
    }

    static func array(_ items: [String: Any], _ description: String? = nil) -> [String: Any] {
        var schema = base("array", description)
        schema["items"] = items
        return schema
    }

    static func object(_ properties: [String: [String: Any]]) -> [String: Any] {
        let schema: [String: Any] = [
            "type": "object",
            "properties": properties,
            "required": properties.keys.sorted(),
            "additionalProperties": false,
        ]
        return schema
    }

    private static func base(_ type: String, _ description: String?) -> [String: Any] {
        var schema: [String: Any] = ["type": type]
        if let description {
            schema["description"] = description
        }
        return schema
    }
}
