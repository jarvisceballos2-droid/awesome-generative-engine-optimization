import Foundation

/// Server-sent events, as both AI providers stream them (PERF-09).
enum SSE {
    /// The payload of a "data:" line without the prefix and one optional leading space; nil for any other line,
    /// for an empty payload and for "[DONE]".
    static func payload(ofLine line: String) -> String? {
        // A line may still carry its CR or LF when the reader split on "\n" only (Gemini ends lines with "\r\n").
        let text = line.trimmingCharacters(in: lineEnds)
        guard text.hasPrefix("data:") else { return nil }
        var rest = text.dropFirst(5)
        if rest.hasPrefix(" ") {
            rest = rest.dropFirst()
        }
        guard !rest.isEmpty, rest.trimmingCharacters(in: .whitespaces) != "[DONE]" else { return nil }
        return String(rest)
    }

    /// The text in one Gemini `streamGenerateContent?alt=sse` payload: candidates[0].content.parts[].text joined,
    /// skipping parts with "thought": true; nil when there is none.
    static func geminiText(fromPayload payload: String) -> String? {
        guard let chunk = try? JSONDecoder().decode(GeminiChunk.self, from: Data(payload.utf8)) else { return nil }
        let parts = chunk.candidates?.first?.content?.parts ?? []
        let text = parts.filter { $0.thought != true }.compactMap(\.text).joined()
        return text.isEmpty ? nil : text
    }

    /// The text in one Claude payload: `delta.text` of {"type":"content_block_delta","delta":{"type":"text_delta"}}; nil otherwise.
    static func claudeText(fromPayload payload: String) -> String? {
        guard let event = try? JSONDecoder().decode(ClaudeEvent.self, from: Data(payload.utf8)),
              event.type == "content_block_delta",
              event.delta?.type == "text_delta" else { return nil }
        return event.delta?.text
    }

    /// The message of a Claude {"type":"error","error":{"message":…}} payload; nil otherwise.
    static func claudeError(fromPayload payload: String) -> String? {
        guard let event = try? JSONDecoder().decode(ClaudeEvent.self, from: Data(payload.utf8)),
              event.type == "error" else { return nil }
        return event.error?.message
    }

    // MARK: Shapes (only the fields read here; everything else in a payload is ignored)

    private static let lineEnds = CharacterSet(charactersIn: "\r\n")

    private struct GeminiChunk: Decodable {
        struct Part: Decodable {
            let text: String?
            let thought: Bool?
        }

        struct Content: Decodable {
            let parts: [Part]?
        }

        struct Candidate: Decodable {
            let content: Content?
        }

        let candidates: [Candidate]?
    }

    private struct ClaudeEvent: Decodable {
        struct Delta: Decodable {
            let type: String?
            let text: String?
        }

        struct Problem: Decodable {
            let message: String?
        }

        let type: String?
        let delta: Delta?
        let error: Problem?
    }
}
