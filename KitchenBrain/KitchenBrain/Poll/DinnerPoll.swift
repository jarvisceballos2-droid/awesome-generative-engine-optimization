import Foundation

// The dinner poll engine (spec (b3) and (f5)): "What do you guys want to eat tonight?" with 2 to 4 dishes everyone at
// the table can eat, answered on this iPhone. Pure value types; `PollStore` keeps them. Foundation only.

struct PollAnswer: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case dish, anything, later, alreadyAte, notEating
    }

    var kind: Kind
    /// Set only for `.dish`.
    var optionID: UUID?

    init(kind: Kind, optionID: UUID? = nil) {
        self.kind = kind
        self.optionID = optionID
    }

    static func dish(_ optionID: UUID) -> PollAnswer { PollAnswer(kind: .dish, optionID: optionID) }
    static let anything = PollAnswer(kind: .anything)
    static let later = PollAnswer(kind: .later)
    static let alreadyAte = PollAnswer(kind: .alreadyAte)
    static let notEating = PollAnswer(kind: .notEating)

    /// A dish, "Anything is fine" and "Later, save me a plate" count as plates.
    var countsAsPlate: Bool { kind == .dish || kind == .anything || kind == .later }

    /// "I want this", "Anything is fine", "Later, save me a plate", "I already ate", "I'm not eating".
    var label: String {
        switch kind {
        case .dish: return "I want this"
        case .anything: return "Anything is fine"
        case .later: return "Later, save me a plate"
        case .alreadyAte: return "I already ate"
        case .notEating: return "I'm not eating"
        }
    }
}

struct PollVote: Codable, Hashable, Identifiable, Sendable {
    enum Source: String, Codable, Sendable {
        case passedPhone, cookEntered
    }

    var id: UUID
    var memberID: UUID
    var answer: PollAnswer
    var source: Source
    var updatedAt: Date
    /// One emoji the voter sent with the answer ("😋"); nil when none. Optional, so Polls.json written before this
    /// field decodes unchanged (synthesized Codable uses decodeIfPresent for optionals).
    var reaction: String? = nil

    init(id: UUID = UUID(), memberID: UUID, answer: PollAnswer, source: Source, updatedAt: Date = Date()) {
        self.id = id
        self.memberID = memberID
        self.answer = answer
        self.source = source
        self.updatedAt = updatedAt
    }
}

/// One dish in a poll: a full snapshot, so the poll still reads right after the kitchen or the table changes.
struct PollOption: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var dish: RecipeDraft
    /// Every member's fit, worked out when the poll was made.
    var fit: TableFit
    /// Days left on the soonest-expiring kitchen item the dish uses (0 = today); nil when it uses none.
    var soonestExpiringDays: Int?
    /// That item's name ("kale"), for the tie-break reason.
    var expiringItem: String?
    /// Non-staple ingredients missing from the kitchen.
    var missingCount: Int
    /// Whole days since this dish was last cooked (`MealLog.daysSinceCooked`); nil = never.
    var daysSinceCooked: Int?

    init(id: UUID = UUID(), dish: RecipeDraft, fit: TableFit, soonestExpiringDays: Int? = nil, expiringItem: String? = nil, missingCount: Int = 0, daysSinceCooked: Int? = nil) {
        self.id = id
        self.dish = dish
        self.fit = fit
        self.soonestExpiringDays = soonestExpiringDays
        self.expiringItem = expiringItem
        self.missingCount = missingCount
        self.daysSinceCooked = daysSinceCooked
    }
}

struct PollTally: Hashable, Sendable {
    /// Option id → latest votes for it.
    var dishVotes: [UUID: Int] = [:]
    var anything = 0
    var later = 0
    var alreadyAte = 0
    var notEating = 0
    /// Voters with no answer yet.
    var waiting = 0

    /// Plates to cook now: dish votes plus "Anything is fine".
    var platesNow: Int { dishVotes.values.reduce(0, +) + anything }
    /// All plates, including "Later, save me a plate".
    var plates: Int { platesNow + later }
}

struct DinnerPoll: Codable, Hashable, Identifiable, Sendable {
    enum Status: String, Codable, Sendable {
        case open, decided, cooked, cancelled
    }

    enum DecidedBy: String, Codable, Sendable {
        case votes, tieBreak, cooksCall
    }

    static let defaultQuestion = "What do you guys want to eat tonight?"
    static let defaultMinutesOpen = 30

    var id: UUID
    var question: String
    var cookID: UUID
    /// Members asked, in household order; usually everyone, the cook included.
    var voterIDs: [UUID]
    var createdAt: Date
    var closesAt: Date
    var status: Status
    /// 2 to 4 options.
    var options: [PollOption]
    /// Every answer recorded; the newest per member counts.
    var votes: [PollVote]
    var winnerOptionID: UUID?
    var decidedBy: DecidedBy?
    /// Shown with the result: "Most votes", a `PollTieBreak` reason, or "Cook's call".
    var decisionReason: String
    var decidedAt: Date?

    init(id: UUID = UUID(), question: String = DinnerPoll.defaultQuestion, cookID: UUID, voterIDs: [UUID], options: [PollOption], createdAt: Date = Date(), closesAt: Date? = nil) {
        self.id = id
        self.question = question
        self.cookID = cookID
        self.voterIDs = voterIDs
        self.createdAt = createdAt
        self.closesAt = closesAt ?? createdAt.addingTimeInterval(TimeInterval(DinnerPoll.defaultMinutesOpen * 60))
        self.status = .open
        self.options = options
        self.votes = []
        self.winnerOptionID = nil
        self.decidedBy = nil
        self.decisionReason = ""
        self.decidedAt = nil
    }

    /// Newest vote per voter (by `updatedAt`, then by position in `votes`). Non-voters are ignored.
    var latestVotes: [UUID: PollVote] {
        var latest: [UUID: PollVote] = [:]
        for voter in voters {
            if let index = latestVoteIndex(for: voter) { latest[voter] = votes[index] }
        }
        return latest
    }

    /// Voters with no answer yet, in `voterIDs` order.
    var waitingIDs: [UUID] {
        let latest = latestVotes
        return voters.filter { latest[$0] == nil }
    }

    var everyoneAnswered: Bool { waitingIDs.isEmpty }
    var winner: PollOption? { options.first { $0.id == winnerOptionID } }

    func tally() -> PollTally {
        var tally = PollTally()
        let latest = latestVotes
        for voter in voters {
            guard let answer = latest[voter]?.answer else {
                tally.waiting += 1
                continue
            }
            switch answer.kind {
            case .dish:
                if let optionID = answer.optionID, options.contains(where: { $0.id == optionID }) {
                    tally.dishVotes[optionID, default: 0] += 1
                } else {
                    // `record` never stores such a vote; one read from an edited file still wants a plate.
                    tally.anything += 1
                }
            case .anything:
                tally.anything += 1
            case .later:
                tally.later += 1
            case .alreadyAte:
                tally.alreadyAte += 1
            case .notEating:
                tally.notEating += 1
            }
        }
        return tally
    }

    /// The reactions on the newest votes, in `voterIDs` order (for the decided-poll burst).
    var reactions: [String] {
        let latest = latestVotes
        return voters.compactMap { latest[$0]?.reaction }
    }

    /// What the app recommends right now, with its reason, while the poll is open: the option with the most dish votes
    /// ("Most votes so far"); a tie, including no dish votes, goes to `PollTieBreak.pick` with `seed: id` and its
    /// reason. Nil when the poll is not open. Round-2 design: on a tie the app names the dish and why.
    func recommendation() -> (option: PollOption, reason: String)? {
        guard status == .open, !options.isEmpty else { return nil }
        let lead = leaders()
        if lead.votes > 0, lead.options.count == 1 {
            return (lead.options[0], DinnerPoll.mostVotesSoFar)
        }
        return PollTieBreak.pick(lead.options, voterIDs: voterIDs, seed: id)
    }

    /// The winner sized for the answers: `winner?.dish.scaled(toServings: max(tally().plates, 1))` (E2's `scaled`).
    var winnerDish: RecipeDraft? {
        guard let winner else { return nil }
        return winner.dish.scaled(toServings: max(tally().plates, 1))
    }

    /// True when the poll is open and everyone has answered or `date >= closesAt`.
    func shouldClose(at date: Date) -> Bool {
        status == .open && (everyoneAnswered || date >= closesAt)
    }

    /// Records an answer while the poll is open. Ignored when the poll is not open, the member is not a voter, or a
    /// dish answer names an unknown option.
    mutating func record(_ answer: PollAnswer, from memberID: UUID, source: PollVote.Source, at date: Date = Date()) {
        guard status == .open, voterIDs.contains(memberID) else { return }
        var answer = answer
        if answer.kind == .dish {
            guard let optionID = answer.optionID, options.contains(where: { $0.id == optionID }) else { return }
        } else {
            // Only a dish answer names an option.
            answer.optionID = nil
        }
        votes.append(PollVote(memberID: memberID, answer: answer, source: source, updatedAt: date))
    }

    /// Closes an open poll: the option with the most dish votes wins ("Most votes"); a tie, including no dish votes at
    /// all, goes to `PollTieBreak.pick(_:voterIDs:seed:)` with `seed: id`. Sets status, winner, decidedBy, reason, decidedAt.
    /// A poll without options has nothing to pick, so closing it cancels it.
    mutating func decide(at date: Date = Date()) {
        guard status == .open else { return }
        guard !options.isEmpty else {
            status = .cancelled
            return
        }
        let lead = leaders()
        if lead.votes > 0, lead.options.count == 1 {
            winnerOptionID = lead.options[0].id
            decidedBy = .votes
            decisionReason = DinnerPoll.mostVotes
        } else {
            let pick = PollTieBreak.pick(lead.options, voterIDs: voterIDs, seed: id)
            winnerOptionID = pick.option.id
            decidedBy = .tieBreak
            decisionReason = pick.reason
        }
        status = .decided
        decidedAt = date
    }

    /// The cook's call: picks `optionID` while open or decided ("Cook's call"); ignored for an unknown option.
    mutating func cooksCall(_ optionID: UUID, at date: Date = Date()) {
        guard status == .open || status == .decided, options.contains(where: { $0.id == optionID }) else { return }
        winnerOptionID = optionID
        decidedBy = .cooksCall
        decisionReason = DinnerPoll.cooksCallReason
        status = .decided
        decidedAt = date
    }

    /// Sets (or with nil clears) the reaction on `memberID`'s newest vote while the poll is open or decided. Ignored when
    /// the member has not voted, or when `reaction` is not exactly one Character after trimming.
    mutating func react(_ reaction: String?, from memberID: UUID) {
        guard status == .open || status == .decided, let index = latestVoteIndex(for: memberID) else { return }
        guard let reaction else {
            votes[index].reaction = nil
            return
        }
        let trimmed = reaction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 1 else { return }
        votes[index].reaction = trimmed
    }

    /// Swaps one option for another while the poll is open and nobody has voted yet; returns false otherwise.
    /// Also false when `optionID` is not in the poll, or the new option's id belongs to another option in it.
    mutating func replaceOption(_ optionID: UUID, with option: PollOption) -> Bool {
        guard status == .open, votes.isEmpty, let index = options.firstIndex(where: { $0.id == optionID }) else { return false }
        guard option.id == optionID || !options.contains(where: { $0.id == option.id }) else { return false }
        options[index] = option
        return true
    }

    mutating func cancel() {
        if status == .open || status == .decided { status = .cancelled }
    }

    mutating func markCooked() {
        if status == .decided { status = .cooked }
    }

    // MARK: - Private

    private static let mostVotes = "Most votes"
    private static let mostVotesSoFar = "Most votes so far"
    private static let cooksCallReason = "Cook's call"

    /// `voterIDs` without repeats, in order.
    private var voters: [UUID] {
        var seen = Set<UUID>()
        return voterIDs.filter { seen.insert($0).inserted }
    }

    /// Index in `votes` of the member's newest vote (latest `updatedAt`, then the later position); nil for a non-voter.
    private func latestVoteIndex(for memberID: UUID) -> Int? {
        guard voterIDs.contains(memberID) else { return nil }
        var found: Int?
        for index in votes.indices where votes[index].memberID == memberID {
            if let current = found, votes[current].updatedAt > votes[index].updatedAt { continue }
            found = index
        }
        return found
    }

    /// The options with the most dish votes, in poll order (every option when nobody chose a dish), and that number.
    private func leaders() -> (options: [PollOption], votes: Int) {
        let counts = tally().dishVotes
        let most = options.map { counts[$0.id] ?? 0 }.max() ?? 0
        return (options.filter { (counts[$0.id] ?? 0) == most }, most)
    }
}

enum PollTieBreak {
    /// Picks among tied options (spec (f) "Poll", tie-break order) and says why. Deterministic for a given seed.
    /// The first rule that separates the options decides; each rule keeps only the options that do best on it:
    /// most voters can eat it unchanged, food expiring soonest, fewest missing things, cooked longest ago (never
    /// first), then a spin. `tied` must not be empty; a single option is returned with "It's the only dish in the poll".
    static func pick(_ tied: [PollOption], voterIDs: [UUID], seed: UUID) -> (option: PollOption, reason: String) {
        guard let first = tied.first else { preconditionFailure("PollTieBreak.pick needs at least one option") }
        guard tied.count > 1 else { return (first, "It's the only dish in the poll") }
        var seen = Set<UUID>()
        let voters = voterIDs.filter { seen.insert($0).inserted }

        // 1. Most voters can eat it as is.
        let unchanged: (PollOption) -> Int = { option in
            voters.filter { option.fit.fit(for: $0)?.verdict == .fits }.count
        }
        var remaining = keepBest(tied) { Double(unchanged($0)) }
        if remaining.count == 1 {
            let everyone = unchanged(remaining[0]) == voters.count
            return (remaining[0], everyone ? "Everyone can eat it as is" : "More of you can eat it as is")
        }

        // 2. Uses the food expiring soonest (none counts as never).
        remaining = keepBest(remaining) { -Double($0.soonestExpiringDays ?? Int.max) }
        if remaining.count == 1 {
            return (remaining[0], expiringReason(remaining[0].expiringItem))
        }

        // 3. Fewest missing things.
        remaining = keepBest(remaining) { -Double($0.missingCount) }
        if remaining.count == 1 {
            return (remaining[0], "You need the fewest things")
        }

        // 4. Cooked longest ago; never cooked first.
        remaining = keepBest(remaining) { Double($0.daysSinceCooked ?? Int.max) }
        if remaining.count == 1 {
            return (remaining[0], "You haven't had it in a while")
        }

        // 5. A spin: the sum of the seed's 16 bytes picks one, in poll order.
        let byteSum = withUnsafeBytes(of: seed.uuid) { bytes in bytes.reduce(0) { $0 + Int($1) } }
        return (remaining[byteSum % remaining.count], "A spin decided it")
    }

    /// The options with the highest score, in their order (Double, so no score can overflow when negated).
    private static func keepBest(_ options: [PollOption], score: (PollOption) -> Double) -> [PollOption] {
        let scores = options.map(score)
        guard let best = scores.max() else { return options }
        return zip(options, scores).filter { $0.1 == best }.map(\.0)
    }

    /// "It uses the kale before it turns": the item named the way the app's sentences name food (cut at a comma or
    /// an opening parenthesis, first letter lower case unless the second is upper case, as in "BBQ sauce").
    private static func expiringReason(_ item: String?) -> String {
        var name = item ?? ""
        if let stop = name.firstIndex(where: { $0 == "," || $0 == "(" }) {
            name = String(name[..<stop])
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let firstLetter = name.first else { return "It uses food that's about to turn" }
        let rest = name.dropFirst()
        if let second = rest.first, second.isUppercase {
            return "It uses the \(name) before it turns"
        }
        return "It uses the \(firstLetter.lowercased())\(rest) before it turns"
    }
}

enum PollPlanner {
    /// Up to `count` options from candidates (best first) so every voter can eat at least one unchanged when possible.
    /// Candidates with `missingCount <= 1` are considered before the others (each group keeps its order).
    /// The result keeps that order. A candidate repeating an earlier one's id or title is skipped.
    static func options(from candidates: [PollOption], voterIDs: [UUID], count: Int = 3) -> [PollOption] {
        guard count > 0 else { return [] }
        var seenIDs = Set<UUID>()
        var seenTitles = Set<String>()
        let distinct = candidates.filter { candidate in
            let title = candidate.dish.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !seenIDs.contains(candidate.id), title.isEmpty || !seenTitles.contains(title) else { return false }
            seenIDs.insert(candidate.id)
            if !title.isEmpty { seenTitles.insert(title) }
            return true
        }
        let ranked = distinct.filter { $0.missingCount <= 1 } + distinct.filter { $0.missingCount > 1 }
        guard !ranked.isEmpty else { return [] }

        var seenVoters = Set<UUID>()
        let voters = voterIDs.filter { seenVoters.insert($0).inserted }
        func eatsUnchanged(_ option: PollOption) -> Set<UUID> {
            Set(voters.filter { option.fit.fit(for: $0)?.verdict == .fits })
        }

        // The best candidate, then the one that lets the most voters not yet covered eat a dish as is (ties by
        // rank), until everyone is covered or nothing helps; then fill by rank.
        var chosen: [Int] = [0]
        var covered = eatsUnchanged(ranked[0])
        while chosen.count < count, covered.count < voters.count {
            var bestIndex: Int?
            var bestGain = 0
            for index in ranked.indices where !chosen.contains(index) {
                let gain = eatsUnchanged(ranked[index]).subtracting(covered).count
                if gain > bestGain {
                    bestGain = gain
                    bestIndex = index
                }
            }
            guard let bestIndex else { break }
            chosen.append(bestIndex)
            covered.formUnion(eatsUnchanged(ranked[bestIndex]))
        }
        for index in ranked.indices where chosen.count < count && !chosen.contains(index) {
            chosen.append(index)
        }
        return chosen.sorted().map { ranked[$0] }
    }

    /// Who is asked by default: every member whose `stage.votesByDefault` (babies are not asked), household order.
    static func defaultVoters(_ household: Household) -> [UUID] {
        household.members.filter { $0.stage.votesByDefault }.map(\.id)
    }
}

enum PollMessages {
    static let sendFootnote = "Answers are recorded on this iPhone. Your family replies by text and you tap them in."

    /// The text to send (spec (f5), exact template). Says "with what's in the kitchen" only when every option has
    /// `missingCount == 0`.
    static func invite(_ poll: DinnerPoll, timeZone: TimeZone = .current) -> String {
        var sentences: [String] = []
        let question = poll.question.trimmingCharacters(in: .whitespacesAndNewlines)
        if !question.isEmpty { sentences.append(question) }
        if !poll.options.isEmpty {
            let place = poll.options.contains { $0.missingCount > 0 } ? "tonight:" : "with what's in the kitchen:"
            var list: [String] = []
            for (index, option) in poll.options.enumerated() {
                let title = shortTitle(option.dish.title)
                // A dish without a time shows no "(0 min)".
                list.append(option.dish.minutes > 0
                    ? "\(index + 1). \(title) (\(duration(minutes: option.dish.minutes)))"
                    : "\(index + 1). \(title)")
            }
            sentences.append("I can make any of these \(place) \(list.joined(separator: " ")).")
        }
        sentences.append("Reply with a number, or \"anything\". L = later, save me a plate. A = already ate. N = not eating.")
        sentences.append("I'm deciding at \(clock(poll.closesAt, timeZone: timeZone)).")
        return sentences.joined(separator: " ")
    }

    /// "Tonight: Bandeja paisa at 7:00. Three plates now, one saved for Dani."
    static func result(_ poll: DinnerPoll, names: [UUID: String], readyAt: Date, timeZone: TimeZone = .current) -> String {
        let option = poll.winner ?? poll.recommendation()?.option
        let title = option.map { shortTitle($0.dish.title) } ?? "dinner"
        let tally = poll.tally()
        var plates = tally.platesNow == 0
            ? "No plates now"
            : "\(numberWord(tally.platesNow, capitalized: true)) \(tally.platesNow == 1 ? "plate" : "plates") now"
        if tally.later > 0 {
            let latest = poll.latestVotes
            var seen = Set<UUID>()
            let laterNames = poll.voterIDs
                .filter { seen.insert($0).inserted && latest[$0]?.answer.kind == .later }
                .compactMap { names[$0]?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            plates += ", \(numberWord(tally.later, capitalized: false)) saved"
            if !laterNames.isEmpty { plates += " for \(nameList(laterNames))" }
        }
        return "Tonight: \(title) at \(clock(readyAt, timeZone: timeZone)). \(plates)."
    }

    /// A title without its bracketed gloss: "Bandeja paisa (Colombian platter)" → "Bandeja paisa".
    static func shortTitle(_ title: String) -> String {
        let characters = Array(title)
        var kept: [Character] = []
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "(" || character == "[" {
                let closing: Character = character == "(" ? ")" : "]"
                if let end = characters[(index + 1)...].firstIndex(of: closing) {
                    index = end + 1
                    continue
                }
            }
            kept.append(character)
            index += 1
        }
        var short = String(kept).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        for mark in [",", ".", ";", ":", "!", "?"] {
            short = short.replacingOccurrences(of: " " + mark, with: mark)
        }
        short = short.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–—"))
        return short.isEmpty ? title.trimmingCharacters(in: .whitespacesAndNewlines) : short
    }

    /// "25 min", "1 h", "1 h 15 min", "2 h 30 min".
    static func duration(minutes: Int) -> String {
        let total = max(minutes, 0)
        guard total >= 60 else { return "\(total) min" }
        let hours = total / 60
        let rest = total % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    // MARK: - Private

    private static let numberWords = [
        "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
    ]

    /// One to Twelve as words, digits above.
    private static func numberWord(_ number: Int, capitalized: Bool) -> String {
        guard number >= 1, number <= numberWords.count else { return String(number) }
        let word = numberWords[number - 1]
        return capitalized ? word.prefix(1).uppercased() + word.dropFirst() : word
    }

    /// "Dani", "Dani and Leo", "Dani, Leo and Sam".
    private static func nameList(_ names: [String]) -> String {
        guard let last = names.last else { return "" }
        guard names.count > 1 else { return last }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }

    /// h:mm on a 12-hour clock without am/pm, in `timeZone`.
    private static func clock(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = (parts.hour ?? 0) % 12
        let minute = parts.minute ?? 0
        return "\(hour == 0 ? 12 : hour):\(minute < 10 ? "0" : "")\(minute)"
    }
}
