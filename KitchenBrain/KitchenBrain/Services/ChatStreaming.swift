import Foundation

// Chat answers as they arrive (PERF-09, spec (h8)). Everything else about streaming is Foundation-only and tested on
// Linux: the requests are built by `GeminiClient.stream` and `ClaudeClient.stream`, the events are read by `SSE`, and
// the conversation (names masked, thinking or effort "low") by `GeminiKitchenAI.streamChat` and
// `ClaudeKitchenAI.streamChat`. This file only sends the request with `URLSession.bytes(for:)` and hands back the
// response's lines as they come in.

extension GeminiKitchenAI {
    /// The answer in pieces as they arrive. Each element is the next piece (not the whole text so far).
    func chatStream(history: [ChatMessage], inventory: String, household: Household) -> AsyncThrowingStream<String, Error> {
        streamChat(history: history, inventory: inventory, household: household, open: ChatLines.reader(for: client.session))
    }
}

extension ClaudeKitchenAI {
    /// The answer in pieces as they arrive. Each element is the next piece (not the whole text so far).
    func chatStream(history: [ChatMessage], inventory: String, household: Household) -> AsyncThrowingStream<String, Error> {
        streamChat(history: history, inventory: inventory, household: household, open: ChatLines.reader(for: client.session))
    }
}

/// Sends a request on `session` and hands back the HTTP status and the body's lines as they arrive. Cancelling the
/// task that reads the lines cancels the request.
private enum ChatLines {
    static func reader(for session: URLSession) -> @Sendable (URLRequest) async throws -> (Int, AsyncLineSequence<URLSession.AsyncBytes>) {
        return { request in
            let (bytes, response) = try await session.bytes(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return (status, bytes.lines)
        }
    }
}
