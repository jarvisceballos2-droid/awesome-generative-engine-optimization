import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum ClaudeError: LocalizedError {
    case missingAPIKey
    /// `message` is the server's text; it is never shown (KB-22).
    case http(status: Int, message: String)
    case refused(String?)
    case truncated
    case emptyResponse
    case invalidJSON(String)

    /// One plain sentence from `AIFailure` (KB-22); no server text reaches the screen.
    var errorDescription: String? {
        AIFailure(self).message(provider: "Claude")
    }
}

/// The Claude models the app can use. Each job has its own default, picked for accuracy where it matters and for
/// speed and cost where it is called often (the reasoning is in the shipping notes):
/// - photo scans: `scanModel`, the strongest reader of small labels across several photos;
/// - chat with Sous: `chatModel`, fast and smart for the most frequent call;
/// - recipe ideas, item types and price checks: `selected`.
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

    /// The plain tier name shown on the Settings chips.
    var tier: String {
        switch self {
        case .opus: return "Best"
        case .sonnet: return "Balanced"
        case .haiku: return "Saver"
        }
    }

    var note: String {
        switch self {
        case .haiku: return "Cheapest. Good enough for quick answers."
        case .sonnet: return "Fast and smart for chat."
        case .opus: return "Best for photos. Reads small labels."
        }
    }

    /// Haiku 5.5 has no server-side refusal fallback; the others accept `fallbacks: "default"`.
    var supportsFallbacks: Bool { self != .haiku }

    /// Tiers from best to cheapest, the order the Settings chips use.
    static let tiers: [ClaudeModel] = [.opus, .sonnet, .haiku]

    private static let storageKey = "ai.model"
    private static let chatKey = "ai.chatModel"
    private static let scanKey = "ai.scanModel"

    /// Recipe ideas, item types and price checks.
    static var selected: ClaudeModel {
        get { stored(storageKey) ?? .sonnet }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }

    /// Every Sous turn: the most frequent call, so it has to feel instant.
    static var chatModel: ClaudeModel {
        get { stored(chatKey) ?? .sonnet }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: chatKey) }
    }

    /// Reading several kitchen photos at once: accuracy drives the kitchen, Sous and the list, and scans are rare.
    static var scanModel: ClaudeModel {
        get { stored(scanKey) ?? .opus }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: scanKey) }
    }

    private static func stored(_ key: String) -> ClaudeModel? {
        ClaudeModel(rawValue: UserDefaults.standard.string(forKey: key) ?? "")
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
    var model: ClaudeModel = .sonnet
    var session: URLSession = .shared
    /// What the request is for ("chat", "ideas"): only the app's own server reads it, to pick the model.
    var job = "ideas"
    /// Extra attempts after the first, for busy servers (5xx, 529) and dropped connections; the scan sets 0.
    /// A 429 is never retried (PERF-01).
    var retries = 2
    /// Seconds each request may take; the scan sets its own.
    var timeout: TimeInterval = 300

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

        let body = requestBody(system: system, messages: messages, effort: effort, outputSchema: outputSchema, maxTokens: maxTokens, stream: false)
        let request = try makeRequest(body: body)

        let (data, status) = try await perform(request)
        guard (200..<300).contains(status) else {
            throw ClaudeError.http(status: status, message: Self.errorMessage(from: data))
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

    // MARK: Web search (CEO round: store prices)

    /// The server web search tool. The `_20260318` version (dynamic filtering) is the one for these 5.5 models; the
    /// older `web_search_20250305` is only for models before 4.6.
    static func webSearchTool(maxUses: Int) -> [String: Any] {
        ["type": "web_search_20260318", "name": "web_search", "max_uses": maxUses]
    }

    /// One answer that may search the web (server-side; no client tool loop). No output schema: search answers carry
    /// citations, so the caller asks for JSON in the prompt and reads it with `KitchenPrompts.decodeLoose`.
    /// A `pause_turn` (the server's search loop paused) is resumed up to 3 times by sending the paused answer back
    /// unchanged, with its container. Returns the answer text and the pages the search returned.
    func sendWithWebSearch(
        system: String,
        prompt: String,
        maxUses: Int = 8,
        effort: String = "medium",
        maxTokens: Int = 16000
    ) async throws -> (text: String, sources: [PriceSource]) {
        guard !apiKey.isEmpty else { throw ClaudeError.missingAPIKey }
        var messages: [[String: Any]] = [ClaudeContent.message(role: "user", text: prompt)]
        var container: String? = nil
        var texts: [String] = []
        var sources: [PriceSource] = []
        for _ in 0..<4 {
            var body = requestBody(system: system, messages: messages, effort: effort, outputSchema: nil, maxTokens: maxTokens, stream: false)
            body["tools"] = [Self.webSearchTool(maxUses: maxUses)]
            if let container {
                body["container"] = container
            }
            let (data, status) = try await perform(try makeRequest(body: body))
            guard (200..<300).contains(status) else {
                throw ClaudeError.http(status: status, message: Self.errorMessage(from: data))
            }
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let content = object["content"] as? [[String: Any]] else {
                throw ClaudeError.emptyResponse
            }
            if let id = (object["container"] as? [String: Any])?["id"] as? String {
                container = id
            }
            for block in content {
                switch block["type"] as? String ?? "" {
                case "text":
                    if let text = block["text"] as? String { texts.append(text) }
                case "web_search_tool_result":
                    // A success is a list of results; an error is a single object (no prices from it).
                    for result in block["content"] as? [[String: Any]] ?? [] {
                        if let url = result["url"] as? String {
                            sources.append(PriceSource(title: result["title"] as? String ?? "", url: url))
                        }
                    }
                default:
                    break
                }
            }
            switch object["stop_reason"] as? String ?? "" {
            case "pause_turn":
                messages.append(["role": "assistant", "content": content])
                continue
            case "refusal":
                let details = object["stop_details"] as? [String: Any]
                throw ClaudeError.refused(details?["explanation"] as? String)
            case "max_tokens":
                throw ClaudeError.truncated
            default:
                let text = texts.joined()
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ClaudeError.emptyResponse }
                return (text, sources)
            }
        }
        // Still paused after 3 resumes: whatever text there is, or nothing.
        let text = texts.joined()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ClaudeError.emptyResponse }
        return (text, sources)
    }

    // MARK: Streaming (PERF-09)

    /// Streams one answer, piece by piece: the request `send` would make, with `"stream": true` and the default output
    /// cap. `open` sends a request and hands back the HTTP status and the response body's lines as they arrive; the
    /// app's `open` reads `URLSession.bytes(for:)` (Services/ChatStreaming.swift, the only Apple-only part), tests pass
    /// canned lines. Nothing is resent: a chat whose stream fails before its first piece falls back to one `chat` call
    /// (spec (h8)). Each element is the next piece of the answer, never the whole text so far. Cancelling the consumer
    /// cancels the request.
    func stream<Lines: AsyncSequence>(
        system: String,
        messages: [[String: Any]],
        effort: String = "low",
        open: @escaping @Sendable (URLRequest) async throws -> (Int, Lines)
    ) -> AsyncThrowingStream<String, Error> where Lines.Element == String {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await streamPieces(system: system, messages: messages, effort: effort, open: open) { piece in
                        continuation.yield(piece)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func streamPieces<Lines: AsyncSequence>(
        system: String,
        messages: [[String: Any]],
        effort: String,
        open: @Sendable (URLRequest) async throws -> (Int, Lines),
        yield: (String) -> Void
    ) async throws where Lines.Element == String {
        guard !apiKey.isEmpty else { throw ClaudeError.missingAPIKey }
        let body = requestBody(system: system, messages: messages, effort: effort, outputSchema: nil, maxTokens: 16000, stream: true)
        let request = try makeRequest(body: body)
        let (status, lines) = try await open(request)
        guard (200..<300).contains(status) else {
            // An error answer is ordinary JSON, not events; its lines put back together are that JSON.
            let data = try await Self.collect(lines)
            throw ClaudeError.http(status: status, message: Self.errorMessage(from: data))
        }

        var sawText = false
        for try await line in lines {
            guard let payload = SSE.payload(ofLine: line) else { continue }
            if let text = SSE.claudeText(fromPayload: payload) {
                sawText = true
                yield(text)
                continue
            }
            // Pings, starts and stops of blocks say nothing the cook needs; an error or a bad stop ends the answer.
            guard let event = try? JSONDecoder().decode(StreamEvent.self, from: Data(payload.utf8)) else { continue }
            switch event.type ?? "" {
            case "error":
                // Text already sent stays with the caller; the error reads like the same error answered to `send`.
                throw ClaudeError.http(status: Self.status(forErrorType: event.error?.type), message: SSE.claudeError(fromPayload: payload) ?? "")
            case "message_delta":
                switch event.delta?.stopReason ?? "" {
                case "refusal":
                    throw ClaudeError.refused(nil)
                case "max_tokens":
                    throw ClaudeError.truncated
                default:
                    break
                }
            default:
                break
            }
        }
        try Task.checkCancellation()
        guard sawText else { throw ClaudeError.emptyResponse }
    }

    /// What a stream event can say besides text: a stop reason (`message_delta`) or an error's type (`error`).
    private struct StreamEvent: Decodable {
        struct Delta: Decodable {
            let stopReason: String?

            private enum CodingKeys: String, CodingKey {
                case stopReason = "stop_reason"
            }
        }

        struct Problem: Decodable {
            let type: String?
        }

        let type: String?
        let delta: Delta?
        let error: Problem?
    }

    /// The HTTP status Anthropic uses for the error type named in an `error` event, so `AIFailure` reads a streamed
    /// error like the same error answered to `send` ("overloaded_error" → 529, busy).
    private static func status(forErrorType type: String?) -> Int {
        switch type ?? "" {
        case "invalid_request_error": return 400
        case "authentication_error": return 401
        case "billing_error": return 402
        case "permission_error": return 403
        case "not_found_error": return 404
        case "request_too_large": return 413
        case "rate_limit_error": return 429
        case "timeout_error": return 504
        case "overloaded_error": return 529
        default: return 500
        }
    }

    /// The lines of an error answer joined back together, at most 64 KB of them.
    private static func collect<Lines: AsyncSequence>(_ lines: Lines) async throws -> Data where Lines.Element == String {
        var text = ""
        for try await line in lines {
            text += line + "\n"
            if text.utf8.count > 65_536 { break }
        }
        return Data(text.utf8)
    }

    // MARK: Building requests

    /// The JSON body shared by `send` and `stream`.
    private func requestBody(
        system: String,
        messages: [[String: Any]],
        effort: String,
        outputSchema: [String: Any]?,
        maxTokens: Int,
        stream: Bool
    ) -> [String: Any] {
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
        // Prompt caching with automatic placement: the stable prefix (instructions first, volatile context after)
        // is read from cache on later turns at a fraction of the input price.
        body["cache_control"] = ["type": "ephemeral"]
        if stream {
            body["stream"] = true
        }
        return body
    }

    /// A POST to the Messages endpoint with the key, the API version and, where the model takes it, the fallback beta.
    private func makeRequest(body: [String: Any]) throws -> URLRequest {
        // A tester code goes only to the app's own server, never to an AI company.
        let isCode = KitchenServer.isCode(apiKey)
        guard let url = isCode ? KitchenServer.url("v1/messages") : Self.endpoint else { throw ClaudeError.missingAPIKey }
        var request = URLRequest(url: url)
        if isCode { request.setValue(job, forHTTPHeaderField: "x-kb-job") }
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        if model.supportsFallbacks {
            request.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// The server's message from an error answer, or the raw body; it is only searched by `AIFailure`, never shown.
    private static func errorMessage(from data: Data) -> String {
        let decoded = try? JSONDecoder().decode(ErrorEnvelope.self, from: data)
        return decoded?.error.message ?? String(decoding: data, as: UTF8.self)
    }

    /// Runs the request, retrying busy servers (5xx, 529) and dropped connections up to `retries` times, after 1 s
    /// and then 2 s. A 429 is never retried: the caller pauses AI instead (`AIPause`). Timeouts, cancels and a phone
    /// that is offline are not retried either.
    private func perform(_ request: URLRequest) async throws -> (Data, Int) {
        var attempt = 0
        while true {
            do {
                let (data, response) = try await session.data(for: request)
                let http = response as? HTTPURLResponse
                let status = http?.statusCode ?? 0
                let serverSaysNo = http?.value(forHTTPHeaderField: "x-should-retry") == "false"
                if status >= 500 && !serverSaysNo && attempt < retries {
                    attempt += 1
                    try await Task.sleep(for: .seconds(ClaudeClient.retryWait(attempt)))
                    continue
                }
                return (data, status)
            } catch let error as URLError where attempt < retries && ClaudeClient.isWorthRetrying(error) {
                // A timeout already waited on a request that may have been billed, so it is not resent.
                attempt += 1
                try await Task.sleep(for: .seconds(ClaudeClient.retryWait(attempt)))
            }
        }
    }

    /// 1 s before the first retry, 2 s before the second, then doubling.
    private static func retryWait(_ attempt: Int) -> Double {
        pow(2, Double(max(attempt, 1) - 1))
    }

    /// A dropped connection can work a moment later; a timeout already waited, a cancel was asked for, and a phone
    /// with no connection won't have one a second later.
    private static func isWorthRetrying(_ error: URLError) -> Bool {
        switch error.code {
        case .cancelled, .timedOut, .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
            return false
        default:
            return true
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
