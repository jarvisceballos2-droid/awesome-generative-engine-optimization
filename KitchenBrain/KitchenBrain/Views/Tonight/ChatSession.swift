// ChatSession.swift
// Kitchen Brain, direction "Pilot": the "Ask the kitchen" conversation (screens spec 4.3; spec (d8), (h8)). Package V2.
//
// One session for the life of the app (`ChatSession.shared`), so the conversation and an unsent question survive
// closing the sheet (KB-27). An answer streams through `chatStream` (PERF-09): its bubble changes at most every
// 100 ms and always shows `household.restoringNames(in:)` of the words so far. When the stream fails before its first
// words, one plain `chat` call answers in the same tap; when it fails after some words, they stay and the `AIFailure`
// sentence goes under them (KB-22). Stop cancels the request and says "Stopped.". "chat.firstWords" is logged.
//
// Foundation and Observation only: the sheet plays the haptics and posts the announcements. The Keychain is read off
// the main thread (`KitchenAI.make()` and `KitchenAI.isUsingDemo` both read it). Tested on Linux (eng/tests/V2b) with
// a fake AI through `ChatBackend`.

import Foundation
import Observation

/// The AI the session talks to and its provider's name ("Gemini" or "Claude") for failure sentences. It is made off
/// the main thread and carried back in this box (the service is not Sendable; it is only used on the main actor).
struct ChatClient: @unchecked Sendable {
    let service: KitchenAIService
    let providerLabel: String
}

/// Where the session gets its AI. Both run off the main thread. Tests pass their own.
struct ChatBackend: Sendable {
    /// A client for this question (`KitchenAI.make()`: the active provider, or demo answers with no key).
    var makeClient: @Sendable () -> ChatClient
    /// Whether answers will be the demo's, and the provider's name (`KitchenAI.activeProvider`).
    var keyState: @Sendable () -> ChatKeyState

    static let live = ChatBackend(
        makeClient: {
            let service = KitchenAI.make()
            let label: String
            switch service {
            case is GeminiKitchenAI: label = AIProvider.gemini.label
            case is ClaudeKitchenAI: label = AIProvider.claude.label
            default: label = AIProvider.selected.label
            }
            return ChatClient(service: service, providerLabel: label)
        },
        keyState: {
            let active = KitchenAI.activeProvider
            return ChatKeyState(isDemo: active == nil, providerLabel: (active ?? AIProvider.selected).label)
        }
    )
}

/// What the Keychain says, carried out of the detached read.
struct ChatKeyState: Equatable, Sendable {
    let isDemo: Bool
    let providerLabel: String
}

@MainActor
@Observable
final class ChatSession {
    static let shared = ChatSession()

    /// The conversation, oldest first. An answer grows in place while it streams: its text changes, its id stays.
    private(set) var messages: [ChatMessage] = []
    /// The field's text (4.3 DECISION). It survives closing the sheet, and Ask can hand text in without sending it.
    var draft = ""
    /// From Send until the answer is complete, fails or is stopped.
    private(set) var isAnswering = false
    /// The `AIFailure` sentence under the last message ("Stopped." after Stop), with "Try again"; nil when none.
    private(set) var failure: String?
    /// True when answers are the demo's (no AI key); nil until the Keychain has been read (1.9).
    private(set) var isDemo: Bool?
    /// Counts answers as they complete, so the sheet announces each one once (4.3 Accessibility).
    private(set) var answersCompleted = 0
    /// Counts failures other than Stop, so the sheet plays the error haptic once for each (design-system 2.11).
    private(set) var failuresShown = 0

    /// True while waiting for the first words ("Thinking…").
    var isThinking: Bool { isAnswering && messages.last?.role != .assistant }

    private let backend: ChatBackend
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var flush: Task<Void, Never>?
    /// Bumped by every new question, retry and Stop; a task whose number is old drops what it gets.
    @ObservationIgnored private var attempt = 0
    /// The answer so far as the AI wrote it (names masked); shown through `household.restoringNames(in:)`.
    @ObservationIgnored private var streamed = ""
    @ObservationIgnored private var answerID: UUID?
    @ObservationIgnored private var household = Household()
    @ObservationIgnored private var throttle = ChatThrottle()
    /// The provider's name for failure sentences. Read off the main thread (`AIProvider.selected` can read the
    /// Keychain), so it starts as Gemini's, the default provider.
    @ObservationIgnored private var providerLabel = AIProvider.gemini.label

    init(backend: ChatBackend = .live) {
        self.backend = backend
    }

    // MARK: Asking

    /// Send: sends the field's text and clears the field. Nothing happens for a blank field or while answering.
    func sendDraft(inventory: String, household: Household) {
        let question = Self.trimmed(draft)
        guard !question.isEmpty, !isAnswering else { return }
        draft = ""
        ask(question, inventory: inventory, household: household)
    }

    /// A starter chip: sends `text` and leaves the field as it is.
    func send(_ text: String, inventory: String, household: Household) {
        let question = Self.trimmed(text)
        guard !question.isEmpty, !isAnswering else { return }
        ask(question, inventory: inventory, household: household)
    }

    /// "Try again" under a failure: asks the last question again. An answer it had begun goes first, so the question
    /// is the last thing the AI reads.
    func retry(inventory: String, household: Household) {
        guard !isAnswering, failure != nil,
              let question = messages.lastIndex(where: { $0.role == .user }) else { return }
        if question + 1 < messages.count {
            messages.removeSubrange((question + 1)..<messages.count)
        }
        start(inventory: inventory, household: household)
    }

    /// Stop: cancels the request (URLSession stops with its task). The words so far stay, followed by "Stopped.".
    func stop() {
        guard isAnswering else { return }
        attempt += 1
        work?.cancel()
        work = nil
        cancelFlush()
        if !Self.trimmed(streamed).isEmpty {
            show()
        }
        failure = AIFailure.cancelled.message(provider: providerLabel)
        isAnswering = false
    }

    /// Whether answers will be the demo's, read off main for the meta line (1.9: once in the sheet's `.task`).
    func readKeyState() async {
        let read = backend.keyState
        let state = await Task.detached(priority: .userInitiated) { read() }.value
        isDemo = state.isDemo
        if !isAnswering {
            providerLabel = state.providerLabel
        }
    }

    // MARK: The answer

    private func ask(_ question: String, inventory: String, household: Household) {
        failure = nil
        messages.append(ChatMessage(role: .user, text: question))
        start(inventory: inventory, household: household)
    }

    private func start(inventory: String, household: Household) {
        attempt += 1
        let mine = attempt
        let history = ChatTurns.request(messages)
        self.household = household
        failure = nil
        isAnswering = true
        streamed = ""
        answerID = nil
        throttle = ChatThrottle()
        cancelFlush()
        work?.cancel()
        work = Task { [weak self] in
            await self?.answer(history: history, inventory: inventory, household: household, attempt: mine)
        }
    }

    private func answer(history: [ChatMessage], inventory: String, household: Household, attempt mine: Int) async {
        let begin = Date()
        let make = backend.makeClient
        let client = await Task.detached(priority: .userInitiated) { make() }.value
        guard mine == attempt else { return }
        providerLabel = client.providerLabel
        isDemo = client.service.isDemo

        do {
            let stream = client.service.chatStream(history: history, inventory: inventory, household: household)
            for try await piece in stream {
                guard mine == attempt else { return }
                if streamed.isEmpty && !piece.isEmpty {
                    PerfLog.shared.log("chat.firstWords", since: begin, note: Self.logNote(client, fallback: false))
                }
                streamed += piece
                arrived()
            }
            guard mine == attempt else { return }
            if Self.trimmed(streamed).isEmpty {
                // A stream that ended without a word is answered like one that failed before its first piece.
                await answerOnce(client, history: history, inventory: inventory, household: household,
                                 begin: begin, attempt: mine)
                return
            }
            await complete(client, attempt: mine)
        } catch {
            guard mine == attempt else { return }
            if Self.trimmed(streamed).isEmpty && AIFailure(error) != .cancelled {
                // Spec (d8): the stream failed before its first piece, so one `chat` call answers in the same tap.
                await answerOnce(client, history: history, inventory: inventory, household: household,
                                 begin: begin, attempt: mine)
            } else {
                // Some words came: they stay, and the failure sentence goes under them.
                await settle(attempt: mine)
                guard mine == attempt else { return }
                fail(error, client: client)
            }
        }
    }

    /// The one-call fallback.
    private func answerOnce(_ client: ChatClient, history: [ChatMessage], inventory: String, household: Household,
                            begin: Date, attempt mine: Int) async {
        do {
            let text = try await client.service.chat(history: history, inventory: inventory, household: household)
            guard mine == attempt else { return }
            PerfLog.shared.log("chat.firstWords", since: begin, note: Self.logNote(client, fallback: true))
            streamed = text
            await complete(client, attempt: mine)
        } catch {
            guard mine == attempt else { return }
            fail(error, client: client)
        }
    }

    private func complete(_ client: ChatClient, attempt mine: Int) async {
        await settle(attempt: mine)
        guard mine == attempt else { return }
        isAnswering = false
        work = nil
        if !client.service.isDemo {
            AIPause.clear()
            // As before the redesign: a real answer counts (a no-op while `Membership.demoAllAccess`, KB-20).
            Membership.shared.charge(.chat)
        }
        answersCompleted += 1
    }

    private func fail(_ error: Error, client: ChatClient) {
        let reason = AIFailure(error)
        if reason != .cancelled {
            AIPause.note(reason)
            failuresShown += 1
        }
        failure = reason.message(provider: client.providerLabel)
        isAnswering = false
        work = nil
    }

    // MARK: At most every 100 ms

    /// New words: shown now, or by one waiting update that shows the newest words when the 100 ms are up.
    private func arrived() {
        switch throttle.arrive(at: Self.clock()) {
        case .show:
            show()
        case .hold:
            break
        case .wait(let seconds):
            let mine = attempt
            flush = Task { [weak self] in
                try? await Task.sleep(nanoseconds: ChatThrottle.nanoseconds(seconds))
                guard !Task.isCancelled, let self, mine == self.attempt else { return }
                self.flush = nil
                self.throttle.flushed(at: Self.clock())
                self.show()
            }
        }
    }

    /// The last words, once the 100 ms since the previous update are up.
    private func settle(attempt mine: Int) async {
        cancelFlush()
        let wait = throttle.remaining(at: Self.clock())
        if wait > 0 {
            try? await Task.sleep(nanoseconds: ChatThrottle.nanoseconds(wait))
        }
        guard mine == attempt else { return }
        throttle.flushed(at: Self.clock())
        show()
    }

    private func cancelFlush() {
        flush?.cancel()
        flush = nil
        throttle.cancelWait()
    }

    /// Puts the words so far in the answer's bubble, names restored; the first words add the bubble.
    private func show() {
        let text = household.restoringNames(in: streamed)
        if let id = answerID, let index = messages.firstIndex(where: { $0.id == id }) {
            if messages[index].text != text {
                messages[index].text = text
            }
        } else if !Self.trimmed(text).isEmpty {
            let answer = ChatMessage(role: .assistant, text: text)
            answerID = answer.id
            messages.append(answer)
        }
    }

    // MARK: Helpers

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Seconds on a clock that never jumps.
    private static func clock() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    private static func logNote(_ client: ChatClient, fallback: Bool) -> String {
        let who = client.service.isDemo ? "demo" : client.providerLabel
        return fallback ? "\(who), one call" : "\(who), streamed"
    }
}

// MARK: - The rules (pure)

/// At most one update every 100 ms (PERF-09). A piece that arrives sooner waits for one update when the 100 ms are
/// up, which then shows the newest words; pieces that arrive meanwhile are held for it.
struct ChatThrottle: Equatable, Sendable {
    static let interval: TimeInterval = 0.1

    enum Step: Equatable, Sendable {
        /// Show the words now.
        case show
        /// Schedule one update after this many seconds.
        case wait(TimeInterval)
        /// An update is already waiting; it will show these words too.
        case hold
    }

    private(set) var lastShown: TimeInterval?
    private(set) var waiting = false

    /// New words at `now` (seconds on a steady clock). `.show` counts as an update at `now`.
    mutating func arrive(at now: TimeInterval) -> Step {
        if waiting { return .hold }
        if let last = lastShown, now - last < Self.interval {
            waiting = true
            return .wait(last + Self.interval - now)
        }
        lastShown = now
        return .show
    }

    /// The waiting update (or the last one) was shown at `now`.
    mutating func flushed(at now: TimeInterval) {
        waiting = false
        lastShown = now
    }

    /// The waiting update will not run (Stop, a new question, the end of the answer).
    mutating func cancelWait() {
        waiting = false
    }

    /// How long until an update may show again; 0 when it may now.
    func remaining(at now: TimeInterval) -> TimeInterval {
        guard let last = lastShown else { return 0 }
        return max(0, last + Self.interval - now)
    }

    static func nanoseconds(_ seconds: TimeInterval) -> UInt64 {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return UInt64(min(seconds, 1) * 1_000_000_000)
    }
}

/// What the AI reads.
enum ChatTurns {
    /// The conversation without the questions that never got an answer (one that failed or was stopped, and that the
    /// cook moved on from) and without empty answers, so questions and answers alternate and the newest question is
    /// last.
    static func request(_ messages: [ChatMessage]) -> [ChatMessage] {
        let said = messages.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var turns: [ChatMessage] = []
        for (index, message) in said.enumerated() {
            if message.role == .user, index + 1 < said.count, said[index + 1].role == .user { continue }
            turns.append(message)
        }
        return turns
    }
}

// MARK: - The sheet's words (screens spec 4.3)

enum ChatText {
    static let title = "Ask the kitchen"
    static let close = "Close"
    static let emptyTitle = "Ask anything about tonight."
    static let starters = [
        "What can I make in 20 minutes?",
        "Plan three dinners from what I have",
        "How long does cooked rice keep?",
        "What can I use instead of buttermilk?",
    ]
    static let placeholder = "Ask about recipes, storage, swaps\u{2026}"
    /// The placeholder where the full one would be cut off (a field narrower than about 270 pt: every iPhone but the
    /// largest at the default size). The field's VoiceOver label stays `placeholder`.
    static let shortPlaceholder = "Ask about recipes, storage\u{2026}"
    static let send = "Send"
    static let stop = "Stop"
    static let thinking = "Thinking\u{2026}"
    static let tryAgain = "Try again"
    /// KB-27: demo answers claim nothing about this kitchen, and neither does the line above them.
    static let demoMeta = "Sample answers until you add an AI key."

    /// The line under the title: what the answers know (with a key), or that they are samples (no key); nil until
    /// the Keychain has been read, so the sheet never claims what it does not know.
    static func meta(isDemo: Bool?, headcount: String) -> String? {
        guard let isDemo else { return nil }
        if isDemo { return demoMeta }
        return "I know what\u{2019}s in your kitchen and who\u{2019}s eating (\(headcount))."
    }

    /// Each message is one element for VoiceOver: "You: …" or "Kitchen Brain: …" (4.3 Accessibility). `text` is
    /// what the screen shows (an answer's Markdown already rendered).
    static func spoken(_ role: ChatMessage.Role, text: String) -> String {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch role {
        case .user: return "You: " + words
        case .assistant: return "Kitchen Brain: " + words
        }
    }
}

// MARK: - Screenshot shot (DEBUG)

#if DEBUG
extension ChatBackend {
    /// Sample answers, as if a key were set; it never reads the Keychain or the network (screenshot shots).
    static let shot = ChatBackend(
        makeClient: { ChatClient(service: DemoKitchenAI(), providerLabel: AIProvider.gemini.label) },
        keyState: { ChatKeyState(isDemo: false, providerLabel: AIProvider.gemini.label) }
    )
}

extension ChatSession {
    /// 10b-chat: a short finished conversation. Nothing is sent, so no network, Keychain or AI.
    static func shot() -> ChatSession {
        let session = ChatSession(backend: .shot)
        session.isDemo = false
        session.messages = [
            ChatMessage(role: .user, text: "What can I make in 20 minutes?"),
            ChatMessage(role: .assistant, text: """
                Salmon with lemony kale. Roast the salmon fillets at 425\u{00B0}F for 12 minutes, and meanwhile wilt \
                the kale with garlic and a squeeze of lemon. Serve it with rice, and use the kale tonight, \
                since it\u{2019}s the first thing to go.
                """),
            ChatMessage(role: .user, text: "How long does cooked rice keep?"),
            ChatMessage(role: .assistant, text: """
                About **4 days** in the fridge, in a closed container. Cool it within an hour of cooking, and \
                reheat it until it\u{2019}s steaming hot all the way through.
                """),
        ]
        return session
    }
}
#endif
