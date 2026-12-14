import Foundation
import Observation

/// Where polls go out and answers come back. Only the local transport exists; a web ballot can slot in later.
@MainActor
protocol PollTransport: AnyObject {
    func publish(_ poll: DinnerPoll) async throws
    func submit(_ vote: PollVote, to pollID: UUID) async throws
    func updates(for pollID: UUID) -> AsyncStream<DinnerPoll>
}

/// Everything stays on this iPhone: publish and submit do nothing; `updates` finishes at once.
@MainActor
final class LocalPollTransport: PollTransport {
    init() {}
    func publish(_ poll: DinnerPoll) async throws {}
    func submit(_ vote: PollVote, to pollID: UUID) async throws {}
    func updates(for pollID: UUID) -> AsyncStream<DinnerPoll> { AsyncStream { $0.finish() } }
}

/// The dinner polls, kept in Application Support/KitchenBrain/Polls.json (spec (c4)). Every change is saved at once
/// and handed to the transport (a new poll is published, an answer is submitted, any other change republishes the
/// poll); the deadline reminder is `PollReminder` (E4).
@MainActor
@Observable
final class PollStore {
    static let shared = PollStore()

    /// Newest first; at most 30 (oldest dropped). Saved to Application Support/KitchenBrain/Polls.json after every change.
    private(set) var polls: [DinnerPoll] = []

    /// The newest poll that is open or decided and was created today; nil otherwise.
    var current: DinnerPoll? {
        let calendar = Calendar.current
        return polls.first { ($0.status == .open || $0.status == .decided) && calendar.isDateInToday($0.createdAt) }
    }

    private let file: JSONFile<[DinnerPoll]>
    /// The transport passed to `init` (tests), else nil: then `transportSource` decides at each send.
    private let fixedTransport: PollTransport?

    /// Where polls and votes go when no transport was passed in, read at each send. KitchenBrainApp points it at
    /// `HouseholdSyncCenter.shared.pollTransport` at launch, so swapping the household store (iCloud later) swaps the
    /// poll transport with it. Nil (tests, previews): this phone only.
    static var transportSource: (@MainActor () -> PollTransport)? = nil
    private static let localTransport = LocalPollTransport()

    private var transport: PollTransport {
        fixedTransport ?? Self.transportSource?() ?? Self.localTransport
    }
    /// False after `.notReadableYet` until a later load succeeds (spec (c4) "Not readable yet"): nothing is written
    /// while it is false, so a file that is only locked is never overwritten.
    @ObservationIgnored private var canSave = true
    @ObservationIgnored private var toldNotReadable = false

    private static let limit = 30
    private static let unreadableNotice = "Your dinner polls couldn't be read, so they start fresh. The old file was kept."
    private static let notReadableNotice = "Your dinner polls couldn't be opened yet. Nothing was changed."

    /// Loads the file at once. An undecodable file is set aside by `JSONFile` and a `StoreNotice` is recorded:
    /// "Your dinner polls couldn't be read, so they start fresh. The old file was kept."
    /// `.notReadableYet`: spec (c4) "Not readable yet", notice "Your dinner polls couldn't be opened yet. Nothing was changed."
    init(file: JSONFile<[DinnerPoll]>? = nil, transport: PollTransport? = nil) {
        self.file = file ?? JSONFile(url: AppFolders.support.appendingPathComponent("Polls.json"))
        self.fixedTransport = transport
        switch self.file.load() {
        case .missing:
            polls = []
        case .value(let saved):
            polls = Self.ordered(saved)
        case .unreadable:
            StoreNotice.record(Self.unreadableNotice)
            polls = []
        case .notReadableYet:
            canSave = false
            noteNotReadable()
        }
    }

    /// Retries the load after `.notReadableYet` and merges (spec (c4)); does nothing otherwise. ContentView calls it
    /// whenever the scene becomes active; every mutating call also calls it first.
    func reloadIfNeeded() {
        guard !canSave else { return }
        switch file.load() {
        case .value(let saved):
            // Every saved entry, then each in-memory entry whose id is not saved; for an id in both, the in-memory
            // entry wins, because only this session could have changed it.
            let mine = Dictionary(polls.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let savedIDs = Set(saved.map(\.id))
            let merged = saved.map { mine[$0.id] ?? $0 } + polls.filter { !savedIDs.contains($0.id) }
            polls = Self.ordered(merged)
            canSave = true
            save()
        case .missing:
            canSave = true
            save()
        case .unreadable:
            StoreNotice.record(Self.unreadableNotice)
            canSave = true
            save()
        case .notReadableYet:
            break
        }
    }

    /// Creates, saves and publishes a poll and schedules its `PollReminder` (E4).
    @discardableResult
    func start(question: String = DinnerPoll.defaultQuestion, cookID: UUID, voterIDs: [UUID], options: [PollOption], now: Date = .now) -> DinnerPoll {
        reloadIfNeeded()
        let poll = DinnerPoll(question: question, cookID: cookID, voterIDs: voterIDs, options: options, createdAt: now)
        polls = Self.ordered([poll] + polls)
        save()
        publish(poll)
        let pollID = poll.id
        Task {
            guard self.isOpen(pollID) else { return }
            _ = await PollReminder.schedule(for: poll)
            // Decided or cancelled while the reminder was being set up: take it back.
            if !self.isOpen(pollID) { PollReminder.cancel(pollID: pollID) }
        }
        return poll
    }

    /// Records an answer; decides the poll at once when everyone has answered.
    func record(_ answer: PollAnswer, from memberID: UUID, source: PollVote.Source, in pollID: UUID, at date: Date = .now) {
        reloadIfNeeded()
        guard let index = index(of: pollID) else { return }
        var poll = polls[index]
        let votesBefore = poll.votes.count
        poll.record(answer, from: memberID, source: source, at: date)
        guard poll.votes.count > votesBefore, let vote = poll.votes.last else { return }
        if poll.everyoneAnswered { poll.decide(at: date) }
        polls[index] = poll
        save()
        Task { try? await self.transport.submit(vote, to: pollID) }
        if poll.status != .open {
            publish(poll)
            PollReminder.cancel(pollID: pollID)
        }
    }

    /// Decides an open poll now ("Decide for us").
    func close(_ pollID: UUID, at date: Date = .now) {
        change(pollID) { $0.decide(at: date) }
    }

    func cooksCall(_ optionID: UUID, in pollID: UUID, at date: Date = .now) {
        change(pollID) { $0.cooksCall(optionID, at: date) }
    }

    /// `DinnerPoll.react`, then save.
    func react(_ reaction: String?, from memberID: UUID, in pollID: UUID) {
        change(pollID) { $0.react(reaction, from: memberID) }
    }

    /// `DinnerPoll.replaceOption`, then save; false when the poll has votes or is not open.
    @discardableResult
    func replaceOption(_ optionID: UUID, with option: PollOption, in pollID: UUID) -> Bool {
        var replaced = false
        change(pollID) { replaced = $0.replaceOption(optionID, with: option) }
        return replaced
    }

    func cancel(_ pollID: UUID) {
        change(pollID) { $0.cancel() }
    }

    func markCooked(_ pollID: UUID) {
        change(pollID) { $0.markCooked() }
    }

    /// Decides every open poll that `shouldClose(at: now)`. Call on launch and whenever the app becomes active.
    func closeExpired(now: Date = .now) {
        reloadIfNeeded()
        var closed: [DinnerPoll] = []
        for index in polls.indices where polls[index].shouldClose(at: now) {
            polls[index].decide(at: now)
            closed.append(polls[index])
        }
        guard !closed.isEmpty else { return }
        save()
        for poll in closed {
            publish(poll)
            PollReminder.cancel(pollID: poll.id)
        }
    }

    // MARK: - Private

    /// Applies `update` to one poll; when it changed anything: save, republish, and drop the reminder once the poll
    /// is no longer open.
    private func change(_ pollID: UUID, _ update: (inout DinnerPoll) -> Void) {
        reloadIfNeeded()
        guard let index = index(of: pollID) else { return }
        var poll = polls[index]
        let wasOpen = poll.status == .open
        update(&poll)
        guard poll != polls[index] else { return }
        polls[index] = poll
        save()
        publish(poll)
        if wasOpen, poll.status != .open { PollReminder.cancel(pollID: pollID) }
    }

    private func index(of pollID: UUID) -> Int? {
        polls.firstIndex { $0.id == pollID }
    }

    private func isOpen(_ pollID: UUID) -> Bool {
        polls.first { $0.id == pollID }?.status == .open
    }

    private func publish(_ poll: DinnerPoll) {
        Task { try? await self.transport.publish(poll) }
    }

    /// Newest first (a stable order for equal dates), one entry per id, at most `limit`.
    private static func ordered(_ list: [DinnerPoll]) -> [DinnerPoll] {
        var seen = Set<UUID>()
        let unique = list.filter { seen.insert($0.id).inserted }
        let sorted = unique.enumerated().sorted { lhs, rhs in
            lhs.element.createdAt != rhs.element.createdAt
                ? lhs.element.createdAt > rhs.element.createdAt
                : lhs.offset < rhs.offset
        }
        return Array(sorted.prefix(limit).map(\.element))
    }

    private func save() {
        guard canSave else { return }
        try? file.save(polls)
    }

    private func noteNotReadable() {
        guard !toldNotReadable else { return }
        toldNotReadable = true
        StoreNotice.record(Self.notReadableNotice)
    }
}
