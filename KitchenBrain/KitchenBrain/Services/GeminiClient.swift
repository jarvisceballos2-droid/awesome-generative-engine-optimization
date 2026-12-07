import Foundation

enum GeminiError: LocalizedError {
    case missingAPIKey
    case http(status: Int, message: String)
    case blocked(String?)
    case truncated
    case emptyResponse
    case invalidJSON(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Add a Gemini API key in Settings → AI to turn on Kitchen Brain."
        case .http(let status, let message):
            let lower = message.lowercased()
            if status == 401 || status == 403 || lower.contains("api key not valid") || lower.contains("api_key_invalid") {
                return "Your Gemini key was rejected. Check it in Settings → AI."
            }
            switch status {
            case 429:
                return "You've hit Gemini's free limit for now. Wait a minute and try again. If it keeps happening, today's free requests are used up."
            case 500...599:
                return "Gemini is busy right now. Try again shortly."
            default:
                return "Gemini request failed (\(status)): \(message)"
            }
        case .blocked:
            return "Gemini declined this request. Try rephrasing it."
        case .truncated:
            return "The answer was cut off. Try asking for something shorter."
        case .emptyResponse:
            return "Gemini returned an empty answer. Try again."
        case .invalidJSON:
            return "Kitchen Brain couldn't read Gemini's answer. Try again."
        }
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

/// Minimal client for the Gemini API (`generateContent`) over HTTPS.
struct GeminiClient {
    private static let base = "https://generativelanguage.googleapis.com/v1beta/models/"

    let apiKey: String
    var model: GeminiModel = .flash
    var session: URLSession = .shared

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
        }

        struct PromptFeedback: Decodable {
            let blockReason: String?
        }

        let candidates: [Candidate]?
        let promptFeedback: PromptFeedback?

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
        }

        let error: Detail
    }

    /// Sends one request. `contents` follows Gemini's shape (`role` + `parts`); pass `jsonSchema` to get JSON back.
    func send(
        system: String,
        contents: [[String: Any]],
        jsonSchema: [String: Any]? = nil,
        maxOutputTokens: Int = 32768
    ) async throws -> Response {
        guard !apiKey.isEmpty else { throw GeminiError.missingAPIKey }
        guard let url = URL(string: Self.base + model.rawValue + ":generateContent") else {
            throw GeminiError.emptyResponse
        }

        var generationConfig: [String: Any] = ["maxOutputTokens": maxOutputTokens]
        if let jsonSchema {
            generationConfig["responseMimeType"] = "application/json"
            generationConfig["responseJsonSchema"] = jsonSchema
        }

        let systemInstruction: [String: Any] = ["parts": [["text": system]]]
        let body: [String: Any] = [
            "systemInstruction": systemInstruction,
            "contents": contents,
            "generationConfig": generationConfig,
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, status) = try await perform(request)
        guard (200..<300).contains(status) else {
            let decoded = try? JSONDecoder().decode(ErrorEnvelope.self, from: data)
            let message = decoded?.error.message ?? String(decoding: data, as: UTF8.self)
            throw GeminiError.http(status: status, message: message)
        }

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

    /// Sends a request constrained to `schema` and decodes the JSON answer into `T`.
    func sendJSON<T: Decodable>(
        _ type: T.Type,
        system: String,
        contents: [[String: Any]],
        schema: [String: Any]
    ) async throws -> T {
        let response = try await send(system: system, contents: contents, jsonSchema: schema)
        let text = response.text
        guard !text.isEmpty else { throw GeminiError.emptyResponse }
        do {
            return try KitchenPrompts.decode(T.self, from: text)
        } catch {
            throw GeminiError.invalidJSON(String(describing: error))
        }
    }

    /// Runs the request, retrying busy servers and dropped connections up to twice.
    /// A 429 is retried once: on the free tier it often means the daily limit is used up, and waiting won't help.
    private func perform(_ request: URLRequest) async throws -> (Data, Int) {
        var attempt = 0
        while true {
            do {
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                let limit = status == 429 ? 1 : 2
                if (status == 429 || status >= 500) && attempt < limit {
                    attempt += 1
                    try await Task.sleep(for: .seconds(pow(2, Double(attempt))))
                    continue
                }
                return (data, status)
            } catch let error as URLError where attempt < 2 && error.code != .cancelled && error.code != .timedOut {
                attempt += 1
                try await Task.sleep(for: .seconds(pow(2, Double(attempt))))
            }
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
