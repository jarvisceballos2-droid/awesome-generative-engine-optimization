// PollRules.swift
// Kitchen Brain, direction "Pilot": the dinner poll's view-layer rules (screens spec part 3, section 5). Package V5,
// part a. Foundation only: eng/tests/V5a checks every rule on Linux against the real engine files.
//
//     PollStarter       5.1: dishes become options; who is asked; start the poll and record the cook's answer
//     PollFlowRules     5.2 to 5.7: which poll screen shows (x5 waiting, 06 results, x2 closed, or none)
//     PollVoteRules     5.3: 06b, who goes next, what a tap does, the pinned line, the key and the card notes
//
// The words for the screens around 06b live here too, so they are written once and tested.

import Foundation

/// One kitchen row as the poll reads it: a SwiftData `PantryItem` copied on the main actor.
struct PollKitchenRow: Hashable, Sendable {
    var name: String
    var daysUntilExpiry: Int?
}

// MARK: - 5.1 Starting a poll

enum PollStarter {
    /// Each dish as a poll option (5.1 step 1), in the order given:
    /// - `fit`: `FitEngine.table(household, dish: dish.facts(for: household))`;
    /// - `soonestExpiringDays` / `expiringItem`: the kitchen row named in `usesExpiring` with the fewest days left;
    /// - `missingCount`: missing ingredients that are not staples;
    /// - `daysSinceCooked`: from `daysSinceCooked`, keyed by title (`MealHistory.shared.daysSinceCooked` on the main actor).
    static func candidates(_ dishes: [RecipeDraft], household: Household, kitchen: [PollKitchenRow],
                           daysSinceCooked: [String: Int]) -> [PollOption] {
        dishes.map { dish in
            let fit = FitEngine.table(household, dish: dish.facts(for: household))
            let soonest = soonestExpiring(dish.usesExpiring, in: kitchen)
            return PollOption(dish: dish, fit: fit, soonestExpiringDays: soonest?.days, expiringItem: soonest?.name,
                              missingCount: dish.missingIngredients.filter { !$0.isStaple }.count,
                              daysSinceCooked: daysSinceCooked[dish.title])
        }
    }

    /// The kitchen row with the fewest days left among those `names` names (trimmed, any case); the first such row
    /// wins a tie. Nil when none has a date.
    static func soonestExpiring(_ names: [String], in kitchen: [PollKitchenRow]) -> (name: String, days: Int)? {
        let wanted = Set(names.map(key).filter { !$0.isEmpty })
        guard !wanted.isEmpty else { return nil }
        var best: (name: String, days: Int)?
        for row in kitchen where wanted.contains(key(row.name)) {
            guard let days = row.daysUntilExpiry else { continue }
            if best == nil || days < (best?.days ?? Int.max) {
                best = (row.name.trimmingCharacters(in: .whitespacesAndNewlines), days)
            }
        }
        return best
    }

    /// The people the cook can ask, in household order: everyone but the cook. CEO round: the cook is the household's
    /// admin (e.g. Mom), which is the first member unless another was made admin. The cook is always in the poll and
    /// answers "Anything" (5, "Who votes").
    static func askable(_ household: Household) -> [HouseholdMember] {
        let cook = household.adminID
        return household.members.filter { $0.id != cook }
    }

    /// Asked by default: `PollPlanner.defaultVoters` (babies are not asked), the cook left out.
    static func defaultAsked(_ household: Household) -> Set<UUID> {
        let cook = household.adminID
        return Set(PollPlanner.defaultVoters(household).filter { $0 != cook })
    }

    /// The poll's `voterIDs`: the cook, then everyone asked, in household order. Empty for an empty household.
    static func voterIDs(_ household: Household, asked: Set<UUID>) -> [UUID] {
        guard let cook = household.adminID else { return [] }
        return [cook] + askable(household).map(\.id).filter { asked.contains($0) }
    }

    /// The options the engine picks for these voters: at most 3 (`PollPlanner.options`).
    static func options(_ candidates: [PollOption], voterIDs: [UUID]) -> [PollOption] {
        PollPlanner.options(from: candidates, voterIDs: voterIDs, count: 3)
    }

    /// True when the dishes make a poll: two or more options (5.1 step 4). How many the planner gives does not depend
    /// on who is asked, only on how many different dishes there are.
    static func hasEnough(_ candidates: [PollOption], household: Household) -> Bool {
        options(candidates, voterIDs: PollPlanner.defaultVoters(household)).count >= 2
    }

    /// True when the poll can start: two or more options and at least one person besides the cook asked.
    static func canStart(options: [PollOption], voterIDs: [UUID]) -> Bool {
        options.count >= 2 && Set(voterIDs).count >= 2
    }

    /// "Three dinners, open for 30 min." The line under the question before the poll starts.
    static func composeLine(optionCount: Int, minutesOpen: Int = DinnerPoll.defaultMinutesOpen) -> String {
        let count = optionCount == 2 ? "Two" : (optionCount == 3 ? "Three" : String(optionCount))
        return "\(count) dinners, open for \(PollMessages.duration(minutes: minutesOpen))."
    }

    /// Starts the poll in `store` (nil: `PollStore.shared`) with the engine's question and deadline (`PollStore.start`
    /// also schedules its `PollReminder`), then records the cook's answer, "Anything", as `.cookEntered` (5, "Who
    /// votes": the cook is a plate and is never waiting).
    @MainActor
    @discardableResult
    static func start(options: [PollOption], voterIDs: [UUID], cookID: UUID, in store: PollStore? = nil,
                      now: Date = .now) -> DinnerPoll {
        let store = store ?? PollStore.shared
        let poll = store.start(question: DinnerPoll.defaultQuestion, cookID: cookID, voterIDs: voterIDs,
                               options: options, now: now)
        store.record(.anything, from: cookID, source: .cookEntered, in: poll.id, at: now)
        return store.polls.first { $0.id == poll.id } ?? poll
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

// MARK: - 5.2 to 5.7 Which poll screen

/// x5 (waiting), 06 (results, part b), x2 (closed, part b), or none: the cover goes away.
enum PollFlowStage: Equatable, Sendable {
    case waiting, results, closed, gone
}

enum PollFlowRules {
    /// "pilot.pollSeatedAt.<id>": set when the cook slides the pilot on 06 (5.5). Its value is the Date of the slide.
    static func seatedKey(_ pollID: UUID) -> String {
        "pilot.pollSeatedAt." + pollID.uuidString
    }

    /// 5.2, 5.5, 5.6, 5.7: gone when there is no poll, it was cancelled or cooked, or it is not from `now`'s day;
    /// closed once the cook slid the pilot or made the cook's call; waiting while it is open and nobody but the cook
    /// has answered; otherwise results (open or decided by the engine).
    static func stage(_ poll: DinnerPoll?, seatedAt: Date?, now: Date, calendar: Calendar = .current) -> PollFlowStage {
        guard let poll else { return .gone }
        switch poll.status {
        case .cancelled, .cooked:
            return .gone
        case .open, .decided:
            break
        }
        guard calendar.isDate(poll.createdAt, inSameDayAs: now) else { return .gone }
        if seatedAt != nil || poll.decidedBy == .cooksCall { return .closed }
        if poll.status == .open && answeredOthers(poll).isEmpty { return .waiting }
        return .results
    }

    /// The voters who have answered, the cook left out, in `voterIDs` order.
    static func answeredOthers(_ poll: DinnerPoll) -> [UUID] {
        let latest = poll.latestVotes
        var seen = Set<UUID>()
        return poll.voterIDs.filter { $0 != poll.cookID && latest[$0] != nil && seen.insert($0).inserted }
    }

    /// The toast on Tonight after "Cancel poll" (5.2 Bindings). The presenter shows it once the cover is gone
    /// (`PollFlowView(dishes:onCook:onCancel:)`).
    static let cancelledToast = "Poll cancelled."

    /// The question as the poll screens set it (title 28/32): its last two to four words held together with no-break
    /// spaces, at most `maxHeldCharacters` long, picking the run that best evens the two lines out, so the question
    /// breaks where the stills break theirs ("What do you guys / want to eat?", and the engine's "What do you guys /
    /// want to eat tonight?") instead of leaving "eat tonight?" alone on the second line. Two words at least stay free
    /// in front. Unchanged when `wrapsFreely` (the accessibility text sizes, where the held words may no longer fit on
    /// one line).
    static func titleText(_ question: String, wrapsFreely: Bool = false) -> String {
        let words: [String] = question.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard !wrapsFreely, words.count >= 4 else { return question }
        var held = 0
        var gap = Int.max
        for count in 2...min(4, words.count - 2) {
            let tail = words.suffix(count).joined(separator: " ").count
            guard tail <= maxHeldCharacters else { break }
            let head = words.dropLast(count).joined(separator: " ").count
            if abs(head - tail) < gap {      // a tie keeps the shorter run
                held = count
                gap = abs(head - tail)
            }
        }
        guard held >= 2 else { return question }
        return words.dropLast(held).joined(separator: " ") + " " + words.suffix(held).joined(separator: "\u{00A0}")
    }

    /// The longest run of held words: "want to eat tonight?" is 20 characters, 252 pt in title 28 and 306 pt at
    /// xxxLarge (353 pt fit).
    static let maxHeldCharacters = 22

    /// The question as the poll screens show it (x5, 06, x2 and 06b), before `titleText`. The engine's question
    /// (`DinnerPoll.defaultQuestion`, spaces aside) shows as the stills set it, `stillQuestion`: the stills win on
    /// screen (screenshot round 1). The poll keeps the engine's words, and `PollMessages.invite` still texts them with
    /// "tonight?". Any other question shows as it is.
    static func screenQuestion(_ question: String) -> String {
        let words: [Substring] = question.split(whereSeparator: \.isWhitespace)
        let engine: [Substring] = DinnerPoll.defaultQuestion.split(whereSeparator: \.isWhitespace)
        return words == engine ? stillQuestion : question
    }

    /// "What do you guys want to eat?", as 06, 06b, x2 and x5 set the question.
    static let stillQuestion = "What do you guys want to eat?"

    /// "You asked just now." under a minute after `createdAt`, then "You asked at 5:28 PM." (5.2).
    static func askedLine(createdAt: Date, now: Date) -> String {
        if now.timeIntervalSince(createdAt) < 60 { return "You asked just now." }
        return "You asked at \(createdAt.formatted(.dateTime.hour().minute()))."
    }

    /// The other voters whose newest answer is this dish, the cook and `excluding` left out, in the order they voted.
    static func dishVoters(_ poll: DinnerPoll, optionID: UUID, excluding: Set<UUID> = []) -> [UUID] {
        let latest = poll.latestVotes
        var seen = Set<UUID>()
        let ids = poll.voterIDs.filter { id in
            guard id != poll.cookID, !excluding.contains(id), seen.insert(id).inserted else { return false }
            guard let answer = latest[id]?.answer else { return false }
            return answer.kind == .dish && answer.optionID == optionID
        }
        let order = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($0.element, $0.offset) })
        return ids.sorted { lhs, rhs in
            let left = latest[lhs]?.updatedAt ?? .distantPast
            let right = latest[rhs]?.updatedAt ?? .distantPast
            return left != right ? left < right : (order[lhs] ?? 0) < (order[rhs] ?? 0)
        }
    }
}

// MARK: - 5.3 Vote 06b

enum PollVoteRules {
    /// What a tap on a card or a quick answer does (5.3, DECISION "Recording").
    enum Tap: Equatable {
        /// Record it now with `PollStore.record(_:from:source: .passedPhone, in:)`.
        case record(PollAnswer)
        /// Hold it on screen: this voter is the last one waiting, and recording decides the poll at once. It is
        /// recorded on "Pass back to <cook>" or on close.
        case hold(PollAnswer)
        /// Nothing: the answer is already the chosen one (no take-back, MISMATCH 5.3), or the poll is not open.
        case ignore
    }

    /// The pinned line under the cards (5.3, design-system 2.5): it changes without motion.
    enum Footer: Equatable {
        case nothingChosen
        case voteIn(waitingOn: [UUID])
        case quickAnswer(PollAnswer.Kind)
        case everyone
    }

    /// The voters still waiting, the cook left out, in `voterIDs` order.
    static func waiting(_ poll: DinnerPoll) -> [UUID] {
        poll.waitingIDs.filter { $0 != poll.cookID }
    }

    /// Who the key on x5 passes the phone to: the first voter still waiting (5.2).
    static func firstVoter(_ poll: DinnerPoll) -> UUID? {
        waiting(poll).first
    }

    /// The voters still waiting other than `voter` (and the cook).
    static func othersWaiting(_ poll: DinnerPoll, voter: UUID) -> [UUID] {
        waiting(poll).filter { $0 != voter }
    }

    /// The first voter still waiting after `voter` in `voterIDs` order, wrapping round; nil when nobody else waits.
    static func nextVoter(after voter: UUID, in poll: DinnerPoll) -> UUID? {
        let others = Set(othersWaiting(poll, voter: voter))
        guard !others.isEmpty else { return nil }
        var seen = Set<UUID>()
        let order = poll.voterIDs.filter { seen.insert($0).inserted }
        guard let start = order.firstIndex(of: voter) else { return order.first { others.contains($0) } }
        let rotated = order[(start + 1)...] + order[..<start]
        return rotated.first { others.contains($0) }
    }

    /// True when the poll is open and `voter` is the only one still waiting (the cook left out).
    static func holdsAnswer(_ poll: DinnerPoll, voter: UUID) -> Bool {
        poll.status == .open && waiting(poll) == [voter]
    }

    /// The answer on screen: the held one, else the voter's newest recorded answer.
    static func shownAnswer(held: PollAnswer?, poll: DinnerPoll, voter: UUID) -> PollAnswer? {
        held ?? poll.latestVotes[voter]?.answer
    }

    static func tap(_ answer: PollAnswer, shown: PollAnswer?, poll: DinnerPoll, voter: UUID) -> Tap {
        guard poll.status == .open, poll.voterIDs.contains(voter), answer != shown else { return .ignore }
        if answer.kind == .dish {
            guard let optionID = answer.optionID, poll.options.contains(where: { $0.id == optionID }) else { return .ignore }
        }
        return holdsAnswer(poll, voter: voter) ? .hold(answer) : .record(answer)
    }

    static func footer(shown: PollAnswer?, poll: DinnerPoll, voter: UUID) -> Footer {
        guard let shown else { return poll.status == .open ? .nothingChosen : .everyone }
        let others = othersWaiting(poll, voter: voter)
        guard poll.status == .open, !others.isEmpty else { return .everyone }
        return shown.kind == .dish ? .voteIn(waitingOn: others) : .quickAnswer(shown.kind)
    }

    /// The footer's words. `pinnedLine` is `PollAnswer.Kind.pilotPinnedLine(asker:)` (PilotChips.swift).
    /// With `voterName`, nothing chosen yet reads "Your turn, Mateo. Elena sees your answer.": the still has no turn
    /// line under the title, so the name is here, on the line the person reads when the phone reaches them (open
    /// question 15, "place the name another way"). Without it, "Elena sees your answer right away.".
    static func footerText(_ footer: Footer, cookName: String, household: Household, voterName: String? = nil,
                           pinnedLine: (PollAnswer.Kind, String) -> String) -> String {
        switch footer {
        case .nothingChosen:
            let voter: String = voterName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !voter.isEmpty { return "\(turnLine(voter)) \(cookName) sees your answer." }
            return "\(cookName) sees your answer right away."
        case let .voteIn(waitingOn):
            return "Your vote is in. Waiting on \(TableText.names(waitingOn, in: household))."
        case let .quickAnswer(kind):
            return pinnedLine(kind, cookName)
        case .everyone:
            return "That\u{2019}s everyone. Pass the phone back to see the dinner."
        }
    }

    /// "Pass to Lucy" while someone else waits (the next one, 5.3), else "Pass back to Elena".
    static func keyTitle(poll: DinnerPoll, voter: UUID, household: Household, cookName: String) -> String {
        if poll.status == .open, let next = nextVoter(after: voter, in: poll) {
            return "Pass to \(name(next, in: household))"
        }
        return "Pass back to \(cookName)"
    }

    /// "Your turn, Mateo." (5.3, DECISION "turn line").
    static func turnLine(_ name: String) -> String {
        "Your turn, \(name)."
    }

    /// A member's name for a line: their name, the role label for a blank one, "Someone" when they are gone.
    static func name(_ id: UUID, in household: Household) -> String {
        let names = TableText.names([id], in: household)
        return names.isEmpty ? "Someone" : names
    }

    /// The card's note for this voter (5.3), the first rule that applies:
    /// 1. their fit is `.fitsWithSwap`: the swap, as a sentence;
    /// 2. `.doesNotFit`: "Not for you: <reason>.";
    /// 3. it fits, the dish has no meat and they eat meat: "No meat in this one.";
    /// 4. otherwise up to three ingredients as one sentence (`noteNames`: meat and fish first, short names), the most
    ///    of three, two or one that `fits`, else one. 06b passes "sits on one line", as the still sets every note
    ///    ("Steak, chorizo and pork belly."); two-line notes pushed the quick answers under the footer.
    /// A member without a fit line (a baby) gets rule 4.
    static func note(fit: MemberFit?, eating: EatingStyle?, meatless: Bool, ingredients: [RecipeIngredient],
                     fits: (String) -> Bool = { _ in true }) -> String {
        if let fit {
            switch fit.verdict {
            case .fitsWithSwap:
                let swap = fit.swap.trimmingCharacters(in: .whitespacesAndNewlines)
                if !swap.isEmpty { return sentence(capitalisedFirst(swap)) }
            case .doesNotFit:
                let reason = withoutFullStop(fit.reason)
                return reason.isEmpty ? "Not for you." : "Not for you: \(lowercasedFirst(reason))."
            case .fits:
                if meatless, let eating, eatsMeat(eating) { return "No meat in this one." }
            }
        }
        let names: [String] = noteNames(ingredients)
        guard !names.isEmpty else { return "" }
        var listed: Int = min(3, names.count)
        var text: String = capitalisedFirst(joined(Array(names.prefix(listed)))) + "."
        while listed > 1 && !fits(text) {
            listed -= 1
            text = capitalisedFirst(joined(Array(names.prefix(listed)))) + "."
        }
        return text
    }

    /// The names a note lists, in order: the non-staple ingredients, meat and fish first (each group in recipe
    /// order), each by `shortName`, with no empty names and no repeats (any case).
    static func noteNames(_ ingredients: [RecipeIngredient]) -> [String] {
        let named: [RecipeIngredient] = ingredients.filter { !$0.isStaple }
        let ordered: [RecipeIngredient] = named.filter { isProtein($0) } + named.filter { !isProtein($0) }
        var seen = Set<String>()
        return ordered.map { shortName($0) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// Meat or fish, by the ingredient's food category.
    static func isProtein(_ ingredient: RecipeIngredient) -> Bool {
        let food: FoodCategory = ingredient.foodCategory
        return food == .meat || food == .seafood
    }

    /// An ingredient's name in a short note: the name without its parentheses, from the word where its cookbook
    /// keyword starts, cut at the next comma and lower-cased as `sentenceName` ("Skin-on pork belly", keyword "pork
    /// belly": "pork belly"; "Bone-in, skin-on chicken thighs", "chicken": "chicken thighs"; "Flank steak", "steak":
    /// "steak"). `sentenceName` when there is no keyword or no word starts with the keyword's first word.
    static func shortName(_ ingredient: RecipeIngredient) -> String {
        let keyword: String = ingredient.keyword?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        guard let lead = keyword.split(whereSeparator: \.isWhitespace).first.map(String.init) else {
            return sentenceName(ingredient.name)
        }
        let words: [Substring] = withoutParentheses(ingredient.name).split(whereSeparator: \.isWhitespace)
        guard let start = words.firstIndex(where: { $0.lowercased().hasPrefix(lead) }) else {
            return sentenceName(ingredient.name)
        }
        let rest: String = words[start...].joined(separator: " ")
        let cut: String = String(rest.prefix { $0 != "," }).trimmingCharacters(in: .whitespacesAndNewlines)
        return cut.isEmpty ? sentenceName(ingredient.name) : lowercasedFirst(cut)
    }

    /// The text with each "(…)" taken out; an opening parenthesis with no closing one drops the rest.
    static func withoutParentheses(_ text: String) -> String {
        var kept = ""
        var depth = 0
        for character in text {
            if character == "(" {
                depth += 1
            } else if character == ")" {
                depth = max(0, depth - 1)
            } else if depth == 0 {
                kept.append(character)
            }
        }
        return kept
    }

    /// The room for a 06b note on one line, in points, at `pageWidth`: the chosen card's text column (20 margins,
    /// 128 from the card's leading edge, 16 from its trailing edge, design-system 3.9 and `VoteCardGeometry`) less
    /// the note row's gap of 8, and with other voters on the card, a second gap of 8 and their pills, 6 apart. The
    /// chosen column is the narrower, so a note that fits there stays the same when the card is chosen.
    static func noteRoom(pageWidth: Double, pillWidths: [Double]) -> Double {
        let column: Double = pageWidth - 2 * 20 - 128 - 16
        guard !pillWidths.isEmpty else { return column - 8 }
        return column - 16 - pillWidths.reduce(0, +) - 6 * Double(pillWidths.count - 1)
    }

    /// True when the dish has no meat: its style is not "meat" and no ingredient carries a meat tag (stock counts).
    static func isMeatless(_ facts: DishFacts) -> Bool {
        facts.style.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != "meat"
            && !facts.tags.keys.contains { $0.isMeat }
    }

    /// Everything, meat with every dinner and no red meat eat meat; pescatarian, vegetarian and vegan do not.
    static func eatsMeat(_ eating: EatingStyle) -> Bool {
        switch eating {
        case .everything, .meatLover, .noRedMeat:
            return true
        case .pescatarian, .vegetarian, .vegan:
            return false
        }
    }

    // MARK: Words (the rules of `DraftText`, which is private to RecipeDraft.swift)

    /// "Beef stock, low sodium" → "beef stock": cut at the first comma or opening parenthesis, trimmed, the first
    /// letter lower-cased unless the second is upper-case.
    static func sentenceName(_ name: String) -> String {
        let cut = name.prefix { $0 != "," && $0 != "(" }
        return lowercasedFirst(cut.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// "a", "a and b", "a, b and c".
    static func joined(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
        }
    }

    static func lowercasedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        let rest = text.dropFirst()
        if let second = rest.first, second.isUppercase { return text }
        return first.lowercased() + rest
    }

    static func capitalisedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    /// Trimmed, with a full stop added when it ends without one (or a ? or !).
    static func sentence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = trimmed.last else { return trimmed }
        return ".!?".contains(last) ? trimmed : trimmed + "."
    }

    /// Trimmed, with trailing full stops removed.
    static func withoutFullStop(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while result.hasSuffix(".") { result.removeLast() }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
