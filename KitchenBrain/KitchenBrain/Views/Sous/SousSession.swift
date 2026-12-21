// SousSession.swift
// Kitchen Brain: the one conversation with Sous ("Sous" round, asks 4, 5).
//
// One session for the life of the app (`SousSession.shared`): the home tab and the "Ask Sous" sheet show the same
// conversation, and the last 40 messages are kept in Application Support (sous-chat.json), so Sous is with the cook
// the whole time. A question is answered in one structured call (`SousBrain`); the actions in the answer run on the
// main actor (`SousActions`) and show as receipts under it.

import Foundation
import Observation

/// One message in the conversation.
struct SousMessage: Codable, Identifiable, Equatable, Sendable {
    enum Role: String, Codable, Sendable { case user, sous }

    var id = UUID()
    var role: Role
    var text: String
    /// Up to 3 dish titles, drawn as cards with photos.
    var dishes: [String] = []
    var receipts: [SousReceipt] = []
    /// Up to 3 follow-ups, drawn as chips under the newest answer only.
    var suggestions: [String] = []
    var date = Date()

    var isUser: Bool { role == .user }
}

@MainActor
@Observable
final class SousSession {
    static let shared = SousSession()

    /// The conversation, oldest first.
    private(set) var messages: [SousMessage] = []
    /// The field's words. They survive switching tabs and closing the sheet.
    var draft = ""
    /// From Send until the answer is in, fails or is stopped.
    private(set) var isThinking = false
    /// The sentence under the last question when it could not be answered; nil when none.
    private(set) var failure: String?
    /// A recipe Sous opened; the screen showing the conversation presents it and sets this back to nil.
    var openRecipe: SousRecipeRequest?
    /// Counts finished answers, for the haptic and the VoiceOver announcement.
    private(set) var answersCompleted = 0

    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private let file: JSONFile<[SousMessage]>?
    @ObservationIgnored private var canSave = true

    static let keptMessages = 40

    init(file: JSONFile<[SousMessage]>? = JSONFile(url: AppFolders.support.appendingPathComponent("sous-chat.json"))) {
        self.file = file
        guard let file else { return }
        switch file.load() {
        case .value(let saved):
            messages = Array(saved.suffix(Self.keptMessages))
        case .missing, .unreadable:
            messages = []
        case .notReadableYet:
            // Never save over a file that may still hold the conversation (data protection before first unlock).
            canSave = false
        }
    }

    var isEmpty: Bool { messages.isEmpty }

    /// The newest answer's follow-ups, while nothing newer is being asked.
    var currentSuggestions: [String] {
        guard !isThinking, failure == nil, let last = messages.last, !last.isUser else { return [] }
        return last.suggestions
    }

    // MARK: Asking

    /// Sends the field's words and clears the field.
    func sendDraft(in world: SousWorld, snapshot: SousSnapshot) {
        let words = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, !isThinking else { return }
        draft = ""
        send(words, in: world, snapshot: snapshot)
    }

    /// Sends `text` (a sample prompt, a follow-up chip, a question from another screen).
    func send(_ text: String, in world: SousWorld, snapshot: SousSnapshot) {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, !isThinking else { return }
        failure = nil
        messages.append(SousMessage(role: .user, text: words))
        save()
        start(world: world, snapshot: snapshot)
    }

    /// "Try again" under a failure: asks the last question again.
    func retry(in world: SousWorld, snapshot: SousSnapshot) {
        guard !isThinking, failure != nil, messages.last?.isUser == true else { return }
        failure = nil
        start(world: world, snapshot: snapshot)
    }

    /// Stop: drops the answer on its way. The question stays, with "Stopped." under it.
    func stop() {
        guard isThinking else { return }
        attempt += 1
        work?.cancel()
        work = nil
        isThinking = false
        failure = SousText.stopped
    }

    /// "New chat": a clean page. The old conversation is gone from the phone too.
    func newChat() {
        stop()
        messages = []
        failure = nil
        draft = ""
        save()
    }

    /// Undo on a receipt.
    func undo(_ receipt: SousReceipt) {
        guard SousActions.shared.undo(receipt) else { return }
        for index in messages.indices {
            if let r = messages[index].receipts.firstIndex(where: { $0.id == receipt.id }) {
                messages[index].receipts[r].undone = true
            }
        }
        save()
    }

    // MARK: The answer

    private func start(world: SousWorld, snapshot: SousSnapshot) {
        attempt += 1
        let mine = attempt
        let history = messages.map { SousTurn(isUser: $0.isUser, text: $0.text) }
        isThinking = true
        work?.cancel()
        work = Task { [weak self] in
            await self?.answer(history: history, world: world, snapshot: snapshot, attempt: mine)
        }
    }

    private func answer(history: [SousTurn], world: SousWorld, snapshot: SousSnapshot, attempt mine: Int) async {
        let begin = Date()
        let outcome: Result<(SousReply, Bool), Error> = await Task.detached(priority: .userInitiated) {
            let client = SousBrain.makeClient()
            do {
                let reply = try await SousBrain.reply(history: history, snapshot: snapshot, client: client)
                if case .demo = client { return .success((reply, true)) }
                return .success((reply, false))
            } catch {
                return .failure(SousFailure(error: error, provider: SousBrain.providerLabel(client)))
            }
        }.value
        guard mine == attempt, !Task.isCancelled else { return }
        isThinking = false
        work = nil

        switch outcome {
        case .success(let (raw, isDemo)):
            let reply = raw.cleaned(for: snapshot.household)
            let done = SousActions.shared.apply(reply.actions, in: world)
            let text = reply.reply.isEmpty ? (done.receipts.isEmpty ? "Okay." : "Done.") : reply.reply
            messages.append(SousMessage(role: .sous, text: text, dishes: reply.dishes, receipts: done.receipts,
                                        suggestions: reply.suggestions))
            openRecipe = done.open
            if !isDemo {
                AIPause.clear()
                Membership.shared.charge(.chat)
            }
            PerfLog.shared.log("sous.answer", since: begin, note: isDemo ? "demo" : "ai")
            answersCompleted += 1
            save()
        case .failure(let error):
            let failed = (error as? SousFailure)
            let reason = AIFailure(failed?.error ?? error)
            if reason != .cancelled {
                AIPause.note(reason)
            }
            failure = reason.message(provider: failed?.provider ?? AIProvider.selected.label)
        }
    }

    private func save() {
        guard canSave, let file else { return }
        let kept = Array(messages.suffix(Self.keptMessages))
        try? file.save(kept)
    }

    // MARK: Shots (DEBUG)

    #if DEBUG
    /// A conversation filled in advance for screenshots. Nothing is read from or written to disk.
    static func shot(_ messages: [SousMessage], thinking: Bool = false) -> SousSession {
        let session = SousSession(file: nil)
        session.messages = messages
        session.isThinking = thinking
        return session
    }
    #endif
}

/// A failure carried out of the detached answer with its provider's name.
private struct SousFailure: Error {
    let error: Error
    let provider: String
}
