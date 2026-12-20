// PollResultsRules.swift
// Kitchen Brain, direction "Pilot": the rules and words of the cook's poll screen once answers are in, 06 and x2, and
// of Tonight's poll row (screens spec 5.5, 5.6, 3.3). Package V5, part b. Foundation only: eng/tests/V5b checks every
// rule on Linux against the real engine files.
//
//     PollResultsRules.shownStage(poll, seatedAt:, now:)  x5, 06 or x2, kept while the cover closes on a gone poll
//     PollResultsRules.enginePick(poll)                  the dish the engine points at, its reason and its case
//     PollResultsRules.closeAction(poll, picked: id)     what the slide does: the cook's call, close, or nothing
//     PollResultsRules.footerHead / footerMeta           "I’d cook the stew." / "It’s a tie, so it’s your call. …"
//     PollResultsRules.platesText(poll, …, closed:)      "4 plates, 1 of them saved for Dad." / "4 plates, 1 saved for Dad."
//     PollResultsRules.facts / eaters / notEatingLine    06's facts, x2's people eating and not eating
//     PollResultsRules.seatedLabel(readyAt:)             "Cooking. Ready at 6:15"
//     PollResultsRules.homeLine(poll, closed:)           Tonight's poll row: "2 of 4 have answered" / "Stew it is."
//
// Counts of people leave the cook out, as the waiting list does (5.2): the cook answers "Anything" when the poll starts.

import Foundation

/// The dish the engine points at on 06, why, and which footer words go with it (5.5).
struct PollPick: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// One dish has the most dish votes ("Most votes").
        case leads
        /// More than one dish shares the most dish votes; the engine's tie-break picked one.
        case tie
        /// Nobody picked a dish; the engine's tie-break picked one.
        case noDishVotes
        /// The cook decided (`DecidedBy.cooksCall`).
        case cooksCall
    }

    let optionID: UUID
    /// The engine's words: `recommendation().reason` while open, `decisionReason` once decided.
    let reason: String
    let kind: Kind
}

/// What sliding the pilot on 06 does to the poll (5.5 "The slide").
enum PollCloseAction: Equatable, Sendable {
    /// The cook moved the pick: `PollStore.cooksCall(_:in:)`.
    case cooksCall(UUID)
    /// The poll is still open: `PollStore.close(_:)` (the engine decides as it would).
    case close
    /// The engine already decided on the dish shown.
    case none
}

/// A fact under 06's rows: someone who answered something other than a dish.
struct PollFactEntry: Equatable, Sendable {
    let memberID: UUID
    let kind: PollAnswer.Kind
}

/// Someone eating tonight on x2; `savedPlate` for "Later, save me a plate".
struct PollEater: Equatable, Sendable {
    let memberID: UUID
    let savedPlate: Bool
}

enum PollResultsRules {
    /// The most plate marks the plates line draws; past it the line is words alone, so they stay readable.
    static let maxPlateMarks = 8

    // MARK: - Which screen (5.2, 5.5, 5.6, 5.7)

    /// `PollFlowRules.stage`, except that a poll that is gone (cancelled, cooked, or not today's) keeps the screen it
    /// had, so nothing jumps while the flow closes its cover (5.7).
    static func shownStage(_ poll: DinnerPoll, seatedAt: Date?, now: Date, calendar: Calendar = .current) -> PollFlowStage {
        let stage = PollFlowRules.stage(poll, seatedAt: seatedAt, now: now, calendar: calendar)
        guard stage == .gone else { return stage }
        if seatedAt != nil || poll.decidedBy == .cooksCall { return .closed }
        return PollFlowRules.answeredOthers(poll).isEmpty ? .waiting : .results
    }

    /// The meta line under the title: x5 "You asked at 5:28 PM.", 06 "You asked at 5:28 PM. Everyone has answered.",
    /// x2 "Closed at 5:40 PM." (the slide, else the decision).
    static func headerLine(_ poll: DinnerPoll, stage: PollFlowStage, seatedAt: Date?, now: Date) -> String {
        switch stage {
        case .closed:
            return closedLine(seatedAt ?? poll.decidedAt ?? now)
        case .results:
            return resultsLine(poll, now: now)
        case .waiting, .gone:
            return PollFlowRules.askedLine(createdAt: poll.createdAt, now: now)
        }
    }

    // MARK: - The pick (5.5)

    /// Open: `poll.recommendation()`. Decided: `poll.winner` with `poll.decisionReason`. Nil for a poll with no
    /// options, or one that is cancelled or cooked. The tie test is here because the engine's reasons are private:
    /// open, more than one option shares the top `dishVotes`; decided, `decidedBy == .tieBreak`.
    static func enginePick(_ poll: DinnerPoll) -> PollPick? {
        let counts = poll.tally().dishVotes
        let top = poll.options.map { counts[$0.id] ?? 0 }.max() ?? 0
        let leaders = poll.options.filter { (counts[$0.id] ?? 0) == top }.count
        switch poll.status {
        case .open:
            guard let recommendation = poll.recommendation() else { return nil }
            let kind: PollPick.Kind = top == 0 ? .noDishVotes : (leaders > 1 ? .tie : .leads)
            return PollPick(optionID: recommendation.option.id, reason: recommendation.reason, kind: kind)
        case .decided:
            guard let winner = poll.winner else { return nil }
            let kind: PollPick.Kind
            switch poll.decidedBy {
            case .tieBreak?:
                kind = top == 0 ? .noDishVotes : .tie
            case .cooksCall?:
                kind = .cooksCall
            case .votes?, nil:
                kind = .leads
            }
            return PollPick(optionID: winner.id, reason: poll.decisionReason, kind: kind)
        case .cooked, .cancelled:
            return nil
        }
    }

    /// The dish 06 lights: the cook's own pick (`picked`, a tap on a row) when it is one of the options, else the
    /// engine's.
    static func shownPick(_ poll: DinnerPoll, picked: UUID?) -> UUID? {
        if let picked, poll.options.contains(where: { $0.id == picked }) { return picked }
        return enginePick(poll)?.optionID
    }

    /// True when the cook's pick is not the engine's ("You picked …").
    static func isMoved(_ poll: DinnerPoll, picked: UUID?) -> Bool {
        guard let shown = shownPick(poll, picked: picked) else { return false }
        return shown != enginePick(poll)?.optionID
    }

    /// 5.5 "The slide": the cook's call when the pick was moved; else close an open poll; else nothing.
    static func closeAction(_ poll: DinnerPoll, picked: UUID?) -> PollCloseAction {
        guard poll.status == .open || poll.status == .decided else { return .none }
        if isMoved(poll, picked: picked), let shown = shownPick(poll, picked: picked) {
            return .cooksCall(shown)
        }
        return poll.status == .open ? .close : .none
    }

    // MARK: - 06 words

    /// "I’d cook the stew." / "You picked bandeja paisa." (`DishText.nickname`).
    static func footerHead(_ option: PollOption, moved: Bool) -> String {
        let nickname = DishText.nickname(option.dish.title)
        return moved ? "You picked \(nickname)." : "I\u{2019}d cook \(nickname)."
    }

    /// 5.5's footer meta. One dish leads: "Most votes. Everyone can eat it." A tie: "It’s a tie, so it’s your call.
    /// Everyone can eat it as is." No dish votes: "Nobody picked a dish, so it’s your call. <reason>." The cook moved
    /// the pick: the fit alone ("Not for Rosa.").
    static func footerMeta(_ pick: PollPick?, option: PollOption, moved: Bool, household: Household) -> String {
        let fit = sentence(option.fit.summary(in: household))
        guard !moved, let pick else { return fit }
        switch pick.kind {
        case .leads:
            return joinedSentences(["Most votes.", fit])
        case .tie:
            return joinedSentences(["It\u{2019}s a tie, so it\u{2019}s your call.", sentence(typographic(pick.reason))])
        case .noDishVotes:
            return joinedSentences(["Nobody picked a dish, so it\u{2019}s your call.", sentence(typographic(pick.reason))])
        case .cooksCall:
            return fit
        }
    }

    /// The voters asked, the cook left out, each once, in `voterIDs` order.
    static func askedOthers(_ poll: DinnerPoll) -> [UUID] {
        var seen = Set<UUID>()
        return poll.voterIDs.filter { $0 != poll.cookID && seen.insert($0).inserted }
    }

    /// The second sentence of 06's asked line: "Everyone has answered." or "2 of 4 have answered." (the cook left out).
    static func answeredLine(_ poll: DinnerPoll) -> String {
        let asked = askedOthers(poll).count
        let answered = PollFlowRules.answeredOthers(poll).count
        return answered >= asked ? "Everyone has answered." : "\(answered) of \(asked) have answered."
    }

    /// 06's line under the title: "You asked at 5:28 PM. Everyone has answered."
    static func resultsLine(_ poll: DinnerPoll, now: Date) -> String {
        PollFlowRules.askedLine(createdAt: poll.createdAt, now: now) + " " + answeredLine(poll)
    }

    /// 06's facts: every answer that is not a dish, in voter order, the cook left out. A dish answer naming an option
    /// the poll does not have counts as "Anything", as the engine's tally counts it.
    static func facts(_ poll: DinnerPoll) -> [PollFactEntry] {
        let latest = poll.latestVotes
        return askedOthers(poll).compactMap { id in
            guard let answer = latest[id]?.answer else { return nil }
            guard answer.kind == .dish else { return PollFactEntry(memberID: id, kind: answer.kind) }
            if let optionID = answer.optionID, poll.options.contains(where: { $0.id == optionID }) { return nil }
            return PollFactEntry(memberID: id, kind: .anything)
        }
    }

    // MARK: - Plates (5.5, 5.6)

    /// The voters whose newest answer is "Later, save me a plate", each once, in `voterIDs` order.
    static func laterVoters(_ poll: DinnerPoll) -> [UUID] {
        let latest = poll.latestVotes
        var seen = Set<UUID>()
        return poll.voterIDs.filter { seen.insert($0).inserted && latest[$0]?.answer.kind == .later }
    }

    /// Open (06): "4 plates, 1 of them saved for Dad." ("4 plates so far, …" while someone is waiting and the poll is
    /// still open: once the engine has decided it, at its deadline, no answer can come in). Closed (x2):
    /// "4 plates, 1 saved for Dad." `tally.plates`, "1 plate" for one; the names are `TableText.names`.
    /// `short` keeps "so far" but says "1 saved for Dad." while open too (Yolk's one-line plates line, 37-poll-closed).
    static func platesText(_ poll: DinnerPoll, household: Household, closed: Bool, short: Bool = false) -> String {
        let plates = poll.tally().plates
        var head = plates == 0 ? "No plates" : (plates == 1 ? "1 plate" : "\(plates) plates")
        if !closed && poll.status == .open && !PollVoteRules.waiting(poll).isEmpty { head += " so far" }
        let later = laterVoters(poll)
        guard !later.isEmpty else { return head + "." }
        let saved = closed || short ? "\(later.count) saved" : "\(later.count) of them saved"
        let names = TableText.names(later, in: household)
        return names.isEmpty ? "\(head), \(saved)." : "\(head), \(saved) for \(names)."
    }

    /// The marks the plates line draws: one per plate, none past `maxPlateMarks` (the words alone).
    static func plateMarks(_ plates: Int) -> Int {
        plates > maxPlateMarks ? 0 : max(0, plates)
    }

    // MARK: - x2 (5.6)

    /// The people eating tonight (a dish, "Anything", "Later"): the cook first, then the others in voter order, the
    /// saved plates last.
    static func eaters(_ poll: DinnerPoll) -> [PollEater] {
        let latest = poll.latestVotes
        var seen = Set<UUID>()
        let voters = poll.voterIDs.filter { seen.insert($0).inserted }
        let ordered = voters.filter { $0 == poll.cookID } + voters.filter { $0 != poll.cookID }
        var now: [PollEater] = []
        var later: [PollEater] = []
        for id in ordered {
            guard let kind = latest[id]?.answer.kind else { continue }
            switch kind {
            case .dish, .anything:
                now.append(PollEater(memberID: id, savedPlate: false))
            case .later:
                later.append(PollEater(memberID: id, savedPlate: true))
            case .alreadyAte, .notEating:
                continue
            }
        }
        return now + later
    }

    /// Who is not eating, one sentence each, one per line: "Lucy already ate 😋", "Rosa isn’t hungry 😴". Nil when
    /// nobody. `emoji` is `PollAnswer.Kind.pilotEmoji` (PilotChips.swift).
    static func notEatingLine(_ poll: DinnerPoll, household: Household, emoji: (PollAnswer.Kind) -> String) -> String? {
        let latest = poll.latestVotes
        var seen = Set<UUID>()
        let sentences: [String] = poll.voterIDs.compactMap { id in
            guard seen.insert(id).inserted, let kind = latest[id]?.answer.kind else { return nil }
            let name = PollVoteRules.name(id, in: household)
            switch kind {
            case .alreadyAte:
                return "\(name) already ate \(emoji(.alreadyAte))"
            case .notEating:
                return "\(name) isn\u{2019}t hungry \(emoji(.notEating))"
            case .dish, .anything, .later:
                return nil
            }
        }
        return sentences.isEmpty ? nil : sentences.joined(separator: "\n")
    }

    /// "Closed at 5:40 PM." (5.6), written as 5.2's asked line writes its time.
    static func closedLine(_ date: Date) -> String {
        "Closed at \(date.formatted(.dateTime.hour().minute()))."
    }

    /// When dinner is ready: the slide plus the dish's minutes; nil when the dish has no time.
    static func readyAt(seatedAt: Date, minutes: Int) -> Date? {
        minutes > 0 ? seatedAt.addingTimeInterval(TimeInterval(minutes * 60)) : nil
    }

    /// The seated pilot: "Cooking. Ready at 6:15" (x2, design-system 2.8), "Cooking" without a time.
    static func seatedLabel(readyAt: Date?, calendar: Calendar = .current) -> String {
        guard let readyAt else { return "Cooking" }
        return "Cooking. Ready at \(clock(readyAt, calendar: calendar))"
    }

    /// "6:15": the 12-hour clock without am or pm, as the app's "Ready by" lines write it.
    static func clock(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = (parts.hour ?? 0) % 12
        let minute = parts.minute ?? 0
        return String(hour == 0 ? 12 : hour) + ":" + (minute < 10 ? "0" : "") + String(minute)
    }

    /// The minutes of the dish the pilot cooks: `shown` (06's pick), else the winner (x2). 0 when it has no time.
    static func cookMinutes(_ poll: DinnerPoll, shown: UUID?) -> Int {
        let id = shown ?? poll.winnerOptionID
        return poll.options.first { $0.id == id }?.dish.minutes ?? 0
    }

    /// The seated pilot for this poll: ready at the slide (or `now`, before it) plus the dish's minutes.
    static func seatedLabel(_ poll: DinnerPoll, shown: UUID?, seatedAt: Date?, now: Date,
                            calendar: Calendar = .current) -> String {
        let ready = readyAt(seatedAt: seatedAt ?? now, minutes: cookMinutes(poll, shown: shown))
        return seatedLabel(readyAt: ready, calendar: calendar)
    }

    /// x2's pills, spoken: "Eating tonight: Elena, Rosa, Mateo and Dad. A plate saved for Dad."
    static func eatersLine(_ eaters: [PollEater], household: Household) -> String {
        let eating = TableText.names(eaters.map(\.memberID), in: household)
        let head = eating.isEmpty ? "Nobody is eating tonight." : "Eating tonight: \(eating)."
        let saved = eaters.filter(\.savedPlate).map(\.memberID)
        let savedNames = TableText.names(saved, in: household)
        guard !savedNames.isEmpty else { return head }
        return head + (saved.count == 1 ? " A plate saved for \(savedNames)." : " Plates saved for \(savedNames).")
    }

    /// x2's "Send the dinner by text" (5.6): `PollMessages.result` with the household's names, ready at the slide plus
    /// the winner's minutes ("Tonight: Spinach & chickpea stew at 6:15. Three plates now, one saved for Dad.").
    static func dinnerText(_ poll: DinnerPoll, household: Household, seatedAt: Date?, now: Date,
                           timeZone: TimeZone = .current) -> String {
        let names = Dictionary(household.members.map { ($0.id, PollVoteRules.name($0.id, in: household)) },
                               uniquingKeysWith: { first, _ in first })
        let start = seatedAt ?? now
        let ready = readyAt(seatedAt: start, minutes: cookMinutes(poll, shown: nil)) ?? start
        return PollMessages.result(poll, names: names, readyAt: ready, timeZone: timeZone)
    }

    /// The emoji that rise when the poll closes with Effects on: the table's reactions (`poll.reactions`, at most 3),
    /// or the winning dish's own emoji when nobody reacted.
    static func burst(_ poll: DinnerPoll, fallback: String) -> [String] {
        let reactions = Array(poll.reactions.prefix(3))
        return reactions.isEmpty ? [fallback] : reactions
    }

    // MARK: - Tonight's poll row (3.3)

    /// "2 of 4 have answered" or "Everyone has answered" (the cook left out) until the cook closes the poll, then
    /// "Stew it is." (`DishText.itIs`).
    static func homeLine(_ poll: DinnerPoll, closed: Bool) -> String {
        if closed, let winner = poll.winner { return DishText.itIs(winner.dish.title) }
        let asked = askedOthers(poll).count
        let answered = PollFlowRules.answeredOthers(poll).count
        return answered >= asked ? "Everyone has answered" : "\(answered) of \(asked) have answered"
    }

    // MARK: - Words

    /// Engine words as the screen sets them: straight apostrophes become ’ ("It's" → "It’s").
    static func typographic(_ text: String) -> String {
        text.replacingOccurrences(of: "'", with: "\u{2019}")
    }

    /// Trimmed, with a full stop when it ends without one (or a ? or !); empty stays empty.
    static func sentence(_ text: String) -> String {
        PollVoteRules.sentence(text)
    }

    /// The non-empty sentences, one space apart.
    static func joinedSentences(_ parts: [String]) -> String {
        parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
