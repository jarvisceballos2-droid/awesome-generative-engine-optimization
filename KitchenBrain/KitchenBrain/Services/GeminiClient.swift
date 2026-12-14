import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum GeminiError: LocalizedError {
    case missingAPIKey
    /// `message` is the server's text plus, for a 429, the quota ids it named; it is never shown (KB-22).
    case http(status: Int, message: String)
    case blocked(String?)
    case truncated
    case emptyResponse
    case invalidJSON(String)

    /// One plain sentence from `AIFailure` (KB-22); no server text reaches the screen.
    var errorDescription: String? {
        AIFailure(self).message(provider: "Gemini")
    }
}

/// The Gemini models the app can use. The "-latest" names always point at Google's current release,
/// so the app keeps working when Google renames its models.
enum GeminiModel: String, CaseIterable, Identifiable {
    case flash = "gemini-flash-latest"
    case flashLite = "gemini-flash-lite-latest"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .flash: return "Flash"
        case .flashLite: return "Flash-Lite"
        }
    }

    var note: String {
        switch self {
        case .flash: return "Google's fast model. Free tier with daily limits."
        case .flashLite: return "Lighter and quicker. Also on the free tier."
        }
    }

    private static let storageKey = "ai.geminiModel"

    static var selected: GeminiModel {
        get { GeminiModel(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .flash }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }
}

/// How long Gemini thinks before it answers. Google's default thinks a lot, which made scans and
/// dinner ideas slow; reading a photo or writing familiar recipes needs very little.
enum GeminiThinking {
    /// Almost none: reading groceries in a photo.
    case minimal
    /// A little: writing recipes and chat answers.
    case low

    /// The ways to ask for less thinking, newest first. Models that turn one down get the next.
    /// Some newer models skip the minimal level, so `lowLevel` asks for low instead.
    enum Style: Int {
        case level, lowLevel, budget, off
    }

    /// Remembered per model and per amount, so a model that refuses one amount still gets the other. Remembered for
    /// this run of the app only (PERF-01, "remembered per process"): the next launch asks for the preferred style
    /// again, so one odd 400, or a "-latest" model Google has moved on since, never keeps the app on a slower style
    /// for good. Nothing is saved; keys an older version saved in UserDefaults are no longer read.
    private func memoryKey(_ model: GeminiModel) -> String {
        "\(model.rawValue).\(self == .minimal ? "minimal" : "low")"
    }

    func rememberedStyle(for model: GeminiModel) -> Style {
        ThinkingStyleMemory.shared.style(for: memoryKey(model)) ?? .level
    }

    func remember(_ style: Style, for model: GeminiModel) {
        ThinkingStyleMemory.shared.remember(style, for: memoryKey(model))
    }

    /// The `thinkingConfig` for this amount in the given style, or nil to leave it out.
    /// Levels are sent in capitals, the API's own spelling, since lowercase isn't accepted everywhere.
    func config(_ style: Style) -> [String: Any]? {
        switch style {
        case .level:
            return ["thinkingLevel": self == .minimal ? "MINIMAL" : "LOW"]
        case .lowLevel:
            return ["thinkingLevel": "LOW"]
        case .budget:
            return ["thinkingBudget": self == .minimal ? 0 : 1024]
        case .off:
            return nil
        }
    }

    /// The style to try after `style` is turned down, skipping one that would send the same thing again.
    func next(after style: Style) -> Style? {
        guard var next = Style(rawValue: style.rawValue + 1) else { return nil }
        if next == .lowLevel && self == .low {
            next = .budget
        }
        return next
    }
}

/// The thinking styles learned in this run of the app, by model and amount. A scan and a chat can ask at the same
/// time, so every read and write takes the lock.
private final class ThinkingStyleMemory: @unchecked Sendable {
    static let shared = ThinkingStyleMemory()

    private let lock = NSLock()
    private var styles: [String: GeminiThinking.Style] = [:]

    func style(for key: String) -> GeminiThinking.Style? {
        lock.lock()
        defer { lock.unlock() }
        return styles[key]
    }

    func remember(_ style: GeminiThinking.Style, for key: String) {
        lock.lock()
        styles[key] = style
        lock.unlock()
    }
}

/// Minimal client for the Gemini API (`generateContent`) over HTTPS.
struct GeminiClient {
    private static let base = "https://generativelanguage.googleapis.com/v1beta/models/"

    let apiKey: String
    var model: GeminiModel = .flash
    var session: URLSession = .shared
    /// Extra attempts after the first, for busy servers (5xx) and dropped connections; the scan sets 0.
    /// A 429 is never retried (PERF-01).
    var retries = 2
    /// Seconds each request may take; the scan sets its own.
    var timeout: TimeInterval = 120

    struct Response: Decodable {
        struct Part: Decodable {
            let text: String?
            /// True for the model's thinking notes, which aren't part of the answer.
            let thought: Bool?
        }

        struct Content: Decodable {
            let parts: [Part]?
        }

        struct Candidate: Decodable {
            let content: Content?
            let finishReason: String?
            /// Present when Google Search grounding was used: the pages the answer rests on.
            let groundingMetadata: GroundingMetadata?
        }

        struct GroundingMetadata: Decodable {
            struct Chunk: Decodable {
                struct Web: Decodable {
                    let uri: String?
                    let title: String?
                }

                let web: Web?
            }

            let groundingChunks: [Chunk]?
        }

        struct PromptFeedback: Decodable {
            let blockReason: String?
        }

        let candidates: [Candidate]?
        let promptFeedback: PromptFeedback?

        /// The search pages behind a grounded answer (Google's links), in order.
        var groundingSources: [PriceSource] {
            (candidates?.first?.groundingMetadata?.groundingChunks ?? []).compactMap { chunk in
                guard let uri = chunk.web?.uri, !uri.isEmpty else { return nil }
                return PriceSource(title: chunk.web?.title ?? "", url: uri)
            }
        }

        /// The answer text from the first candidate, without thinking notes.
        var text: String {
            let parts = candidates?.first?.content?.parts ?? []
            return parts.filter { $0.thought != true }.compactMap(\.text).joined()
        }
    }

    private struct ErrorEnvelope: Decodable {
        struct Detail: Decodable {
            let code: Int?
            let message: String?
            let status: String?
            /// `error.details[].violations[].quotaId`, e.g. "GenerateRequestsPerDayPerProjectPerModel-FreeTier":
            /// tells a used-up daily quota from a per-minute limit when the message doesn't say (KB-09).
            let quotaIDs: [String]

            private enum CodingKeys: String, CodingKey {
                case code, message, status, details
            }

            private struct Item: Decodable {
                let violations: [Violation]?
            }

            private struct Violation: Decodable {
                let quotaId: String?
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                code = try? container.decodeIfPresent(Int.self, forKey: .code)
                message = try? container.decodeIfPresent(String.self, forKey: .message)
                status = try? container.decodeIfPresent(String.self, forKey: .status)
                // Details come in several shapes; anything unexpected there is ignored, never fatal.
                let items = (try? container.decodeIfPresent([Item].self, forKey: .details)) ?? []
                quotaIDs = items.flatMap { $0.violations ?? [] }.compactMap { $0.quotaId }
            }
        }

        let error: Detail

        /// The text kept in `GeminiError.http`: the server's message plus the quota ids, for `AIFailure` only.
        var keptMessage: String? {
            guard let message = error.message else { return nil }
            return error.quotaIDs.isEmpty ? message : message + " (quotaId: " + error.quotaIDs.joined(separator: ", ") + ")"
        }
    }

    /// Sends one request. `contents` follows Gemini's shape (`role` + `parts`); pass `jsonSchema` to get JSON back.
    /// `thinking` caps how long the model thinks before answering; nil leaves Google's default, which is slow.
    func send(
        system: String,
        contents: [[String: Any]],
        jsonSchema: [String: Any]? = nil,
        thinking: GeminiThinking? = nil,
        maxOutputTokens: Int = 32768,
        tools: [[String: Any]]? = nil
    ) async throws -> Response {
        guard !apiKey.isEmpty else { throw GeminiError.missingAPIKey }

        // Newer models take a thinking level, older ones a token budget. If the model turns one down,
        // try the next form and remember it, so later requests in this run don't pay for the failed attempt.
        var style = thinking?.rememberedStyle(for: model) ?? .off
        while true {
            var body = requestBody(system: system, contents: contents, jsonSchema: jsonSchema, thinking: thinking, style: style, maxOutputTokens: maxOutputTokens)
            if let tools {
                body["tools"] = tools
            }
            let request = try makeRequest(method: ":generateContent", body: body)

            let (data, status) = try await perform(request)
            if !(200..<300).contains(status) {
                let message = Self.errorMessage(from: data)
                if let next = Self.styleAfterRejection(status: status, message: message, thinking: thinking, style: style) {
                    style = next
                    thinking?.remember(next, for: model)
                    continue
                }
                throw GeminiError.http(status: status, message: message)
            }
            return try Self.check(data)
        }
    }

    // MARK: Streaming (PERF-09)

    /// Streams one answer, piece by piece: the request `send` would make, sent to `:streamGenerateContent?alt=sse`.
    /// `open` sends a request and hands back the HTTP status and the response body's lines as they arrive; the app's
    /// `open` reads `URLSession.bytes(for:)` (Services/ChatStreaming.swift, the only Apple-only part), tests pass
    /// canned lines. A model that turns the thinking level down gets the next style, remembered as in `send`. Nothing
    /// else is resent: a chat whose stream fails before its first piece falls back to one `chat` call (spec (h8)).
    /// Each element is the next piece of the answer, never the whole text so far. Cancelling the consumer cancels the
    /// request.
    func stream<Lines: AsyncSequence>(
        system: String,
        contents: [[String: Any]],
        thinking: GeminiThinking? = nil,
        open: @escaping @Sendable (URLRequest) async throws -> (Int, Lines)
    ) -> AsyncThrowingStream<String, Error> where Lines.Element == String {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await streamPieces(system: system, contents: contents, thinking: thinking, open: open) { piece in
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
        contents: [[String: Any]],
        thinking: GeminiThinking?,
        open: @Sendable (URLRequest) async throws -> (Int, Lines),
        yield: (String) -> Void
    ) async throws where Lines.Element == String {
        guard !apiKey.isEmpty else { throw GeminiError.missingAPIKey }
        var style = thinking?.rememberedStyle(for: model) ?? .off
        while true {
            let body = requestBody(system: system, contents: contents, jsonSchema: nil, thinking: thinking, style: style, maxOutputTokens: 32768)
            let request = try makeRequest(method: ":streamGenerateContent?alt=sse", body: body)
            let (status, lines) = try await open(request)
            if !(200..<300).contains(status) {
                // An error answer is ordinary JSON, not events; its lines put back together are that JSON.
                let message = Self.errorMessage(from: try await Self.collect(lines))
                if let next = Self.styleAfterRejection(status: status, message: message, thinking: thinking, style: style) {
                    style = next
                    thinking?.remember(next, for: model)
                    continue
                }
                throw GeminiError.http(status: status, message: message)
            }

            var sawText = false
            for try await line in lines {
                guard let payload = SSE.payload(ofLine: line) else { continue }
                if let text = SSE.geminiText(fromPayload: payload) {
                    sawText = true
                    yield(text)
                }
                // Text that came with a stop reason is kept; then the stop is reported like `send` reports it.
                if let problem = Self.streamProblem(inPayload: payload) {
                    throw problem
                }
            }
            try Task.checkCancellation()
            guard sawText else { throw GeminiError.emptyResponse }
            return
        }
    }

    /// A blocked prompt, a stop that is not a normal end, or an error sent inside the stream; nil for ordinary text.
    private static func streamProblem(inPayload payload: String) -> GeminiError? {
        guard let chunk = try? JSONDecoder().decode(StreamChunk.self, from: Data(payload.utf8)) else { return nil }
        if let problem = chunk.error {
            return .http(status: problem.code ?? 500, message: problem.message ?? "")
        }
        if let reason = chunk.promptFeedback?.blockReason, !reason.isEmpty {
            return .blocked(reason)
        }
        switch chunk.candidates?.first?.finishReason ?? "" {
        case "MAX_TOKENS":
            return .truncated
        case "SAFETY", "RECITATION", "BLOCKLIST", "PROHIBITED_CONTENT", "SPII", "IMAGE_SAFETY":
            return .blocked(chunk.candidates?.first?.finishReason)
        default:
            return nil
        }
    }

    /// What a stream payload can say besides text.
    private struct StreamChunk: Decodable {
        struct Candidate: Decodable {
            let finishReason: String?
        }

        struct Feedback: Decodable {
            let blockReason: String?
        }

        struct Problem: Decodable {
            let code: Int?
            let message: String?
        }

        let candidates: [Candidate]?
        let promptFeedback: Feedback?
        let error: Problem?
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
        contents: [[String: Any]],
        jsonSchema: [String: Any]?,
        thinking: GeminiThinking?,
        style: GeminiThinking.Style,
        maxOutputTokens: Int
    ) -> [String: Any] {
        var config: [String: Any] = ["maxOutputTokens": maxOutputTokens]
        if let jsonSchema {
            config["responseMimeType"] = "application/json"
            config["responseJsonSchema"] = jsonSchema
        }
        if let thinking, let thinkingConfig = thinking.config(style) {
            config["thinkingConfig"] = thinkingConfig
        }
        let systemInstruction: [String: Any] = ["parts": [["text": system]]]
        return [
            "systemInstruction": systemInstruction,
            "contents": contents,
            "generationConfig": config,
        ]
    }

    /// A POST to this model's `method` (":generateContent" or ":streamGenerateContent?alt=sse"), key in the header.
    private func makeRequest(method: String, body: [String: Any]) throws -> URLRequest {
        guard let url = URL(string: Self.base + model.rawValue + method) else {
            throw GeminiError.emptyResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// The text kept from an error answer: the server's message plus any quota ids, or the raw body.
    private static func errorMessage(from data: Data) -> String {
        let decoded = try? JSONDecoder().decode(ErrorEnvelope.self, from: data)
        return decoded?.keptMessage ?? String(decoding: data, as: UTF8.self)
    }

    /// The thinking style to try next when a model turns the current one down (a 400 that mentions thinking).
    private static func styleAfterRejection(status: Int, message: String, thinking: GeminiThinking?, style: GeminiThinking.Style) -> GeminiThinking.Style? {
        guard status == 400, let thinking, message.lowercased().contains("thinking") else { return nil }
        return thinking.next(after: style)
    }

    /// Reads a successful answer, turning blocked or cut-off answers into errors.
    private static func check(_ data: Data) throws -> Response {
        let response = try JSONDecoder().decode(Response.self, from: data)
        if let reason = response.promptFeedback?.blockReason, !reason.isEmpty {
            throw GeminiError.blocked(reason)
        }
        switch response.candidates?.first?.finishReason ?? "STOP" {
        case "MAX_TOKENS":
            throw GeminiError.truncated
        case "SAFETY", "RECITATION", "BLOCKLIST", "PROHIBITED_CONTENT", "SPII", "IMAGE_SAFETY":
            throw GeminiError.blocked(response.candidates?.first?.finishReason)
        default:
            return response
        }
    }

    /// Google Search grounding (CEO round: store prices). Sent as `tools`; no JSON schema with it, so the caller asks
    /// for JSON in the prompt and reads it with `KitchenPrompts.decodeLoose`.
    static var googleSearchTool: [String: Any] { ["google_search": [String: Any]()] }

    /// One grounded answer: the text and the pages Google Search returned for it.
    func sendWithGoogleSearch(system: String, prompt: String, thinking: GeminiThinking? = .low) async throws -> (text: String, sources: [PriceSource]) {
        let response = try await send(
            system: system,
            contents: [GeminiContent.message(role: "user", text: prompt)],
            thinking: thinking,
            tools: [Self.googleSearchTool]
        )
        let text = response.text
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw GeminiError.emptyResponse }
        return (text, response.groundingSources)
    }

    /// Sends a request constrained to `schema` and decodes the JSON answer into `T`.
    func sendJSON<T: Decodable>(
        _ type: T.Type,
        system: String,
        contents: [[String: Any]],
        schema: [String: Any],
        thinking: GeminiThinking? = nil
    ) async throws -> T {
        let response = try await send(system: system, contents: contents, jsonSchema: schema, thinking: thinking)
        let text = response.text
        guard !text.isEmpty else { throw GeminiError.emptyResponse }
        do {
            return try KitchenPrompts.decode(T.self, from: text)
        } catch {
            throw GeminiError.invalidJSON(String(describing: error))
        }
    }

    /// Runs the request, retrying busy servers (5xx) and dropped connections up to `retries` times, after 1 s and
    /// then 2 s. A 429 is never retried: on the free tier it often means today's quota is used up, so the caller
    /// pauses AI instead (`AIPause`). Timeouts, cancels and a phone that is offline are not retried either.
    private func perform(_ request: URLRequest) async throws -> (Data, Int) {
        var attempt = 0
        while true {
            do {
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if status >= 500 && attempt < retries {
                    attempt += 1
                    try await Task.sleep(for: .seconds(GeminiClient.retryWait(attempt)))
                    continue
                }
                return (data, status)
            } catch let error as URLError where attempt < retries && GeminiClient.isWorthRetrying(error) {
                attempt += 1
                try await Task.sleep(for: .seconds(GeminiClient.retryWait(attempt)))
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

/// Small helpers for building Gemini content.
enum GeminiContent {
    static func text(_ text: String) -> [String: Any] {
        ["text": text]
    }

    static func jpeg(_ data: Data) -> [String: Any] {
        let inline: [String: Any] = [
            "mimeType": "image/jpeg",
            "data": data.base64EncodedString(),
        ]
        return ["inlineData": inline]
    }

    static func message(role: String, text: String) -> [String: Any] {
        ["role": role, "parts": [["text": text]]]
    }

    static func message(role: String, parts: [[String: Any]]) -> [String: Any] {
        ["role": role, "parts": parts]
    }
}
