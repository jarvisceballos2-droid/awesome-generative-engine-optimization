// TonightText.swift
// Kitchen Brain, direction "Pilot": the Tonight home's own words (screens.md 3.2, 3.4, 3.5, 3.8, 3.9). Package V1.
// Foundation only, so every line is tested on Linux (eng/tests/V1). The shared dish and table words are DishText and
// TableText (Views/Pilot/PilotText.swift).

import Foundation

enum TonightText {
    // MARK: Fixed copy (3.4)

    static let leadIn = "Tonight, I\u{2019}d make"
    static let notTonight = "Not tonight"
    static let demoLine = "Demo mode: scans and chat use samples."
    static let openSettings = "Open Settings"
    static let cookThis = "Cook this"
    static let cooking = "Cooking"
    static let askTheTable = "Ask the table"
    static let otherIdeas = "Other ideas"
    static let moreIdeas = "More ideas"
    static let findingMore = "Finding more\u{2026}"
    static let writeIdeas = "Write ideas for my fridge"
    static let writingIdeas = "Writing ideas for your fridge\u{2026}"
    /// Yolk's write card: what the button does, under its label.
    static let writeIdeasDetail = "Asks the AI for new dishes from what you have."
    static let fromYourFridge = "From your fridge"
    static let nothingToBuy = "Nothing to buy"
    static let scanTheFridge = "Scan the fridge"
    static let settings = "Settings"
    static let emptyPlanTitle = "Nothing fits everyone tonight."
    static let emptyPlanMessage = "Your table\u{2019}s rules leave out every dinner I know. Check them in Settings."
    static let whoTitle = "Who can eat it"
    static let whoHint = "Shows who can eat it"
    static let nobodyTitle = "Who\u{2019}s at the table?"
    static let nobodyDetail = "Add people in Settings"
    static let nobodyHint = "Opens Settings"
    static let alreadyOnList = "Already on your list."

    // MARK: Lines that depend on the dish

    /// The busy title while the first ideas are found (spec (d7), KB-04): "Finding dinner…".
    static func busyTitle(_ meal: MealType) -> String {
        switch meal {
        case .breakfast: return "Finding breakfast\u{2026}"
        case .lunch: return "Finding lunch\u{2026}"
        case .dinner: return "Finding dinner\u{2026}"
        case .snack: return "Finding a snack\u{2026}"
        }
    }

    /// The line under the title (3.4): "Made with your kale instead of spinach." from the first stand-in, else the
    /// dish's summary. The words "your …" appear only when a stand-in makes them true.
    static func line(under draft: RecipeDraft) -> String {
        if let standIn = draft.standIns.first {
            let use = trimmed(standIn.use).lowercased()
            let ingredient = trimmed(standIn.ingredient)
            if !use.isEmpty && !ingredient.isEmpty {
                return "Made with your \(use) instead of \(ingredient)."
            }
        }
        return trimmed(draft.summary)
    }

    /// The hero's time tag: "35 min", "1 h 10 min"; a dish without a time says what kind of dish it is.
    static func timeTag(_ draft: RecipeDraft) -> String {
        draft.minutes > 0 ? PollMessages.duration(minutes: draft.minutes) : draft.kindLabel
    }

    /// A rail card's tag (3.7): "Your salmon" for the first expiring item it uses (KB-26), else its time.
    static func railTag(_ draft: RecipeDraft) -> String {
        if let item = draft.usesExpiring.map(trimmed).first(where: { !$0.isEmpty }) {
            return "Your \(item.lowercased())"
        }
        return timeTag(draft)
    }

    /// What VoiceOver reads for the title (3.9): "Spinach & chickpea stew, 35 minutes".
    static func titleLabel(_ draft: RecipeDraft) -> String {
        let short = DishText.split(draft.title).short
        guard draft.minutes > 0 else { return short }
        return "\(short), \(draft.minutes) \(draft.minutes == 1 ? "minute" : "minutes")"
    }

    // MARK: Facts (3.2)

    /// The coverage label: "8 of 9 in your kitchen", "All 6 in your kitchen", "Only pantry staples", or
    /// "Your kitchen is empty" when the kitchen has nothing in it.
    static func coverageLine(_ coverage: KitchenCoverage, kitchenIsEmpty: Bool) -> String {
        if kitchenIsEmpty { return "Your kitchen is empty" }
        if coverage.total == 0 { return "Only pantry staples" }
        if coverage.missing.isEmpty { return "All \(coverage.total) in your kitchen" }
        return "\(coverage.have) of \(coverage.total) in your kitchen"
    }

    /// The add button: "Add lemon to list" for one missing ingredient, "Add 3 to list" for more; nil when nothing
    /// is missing (the fact then says "Nothing to buy").
    static func addLabel(_ coverage: KitchenCoverage) -> String? {
        switch coverage.missing.count {
        case 0:
            return nil
        case 1:
            let name = sentenceName(coverage.missing[0])
            return name.isEmpty ? addLabel(count: 1) : "Add \(name) to list"
        default:
            return addLabel(count: coverage.missing.count)
        }
    }

    /// "Add 3 to list": also the one-line fallback when a single long name does not fit its column.
    static func addLabel(count: Int) -> String { "Add \(count) to list" }

    /// The toast after the add button (3.2). `names` are the ingredients that were missing from the kitchen and the
    /// list when the button was pressed, in recipe order; `count` is how many were added.
    static func addedToast(count: Int, names: [String]) -> String {
        if count <= 0 { return alreadyOnList }
        if count == 1, let first = names.first {
            let name = sentenceName(first)
            if !name.isEmpty { return "Added \(name) to your list." }
        }
        return "Added \(count) to your list."
    }

    /// The left fact's second line (3.2): the table's rules when everyone can eat it, else the first fit line.
    static func whoSecondLine(_ fit: TableFit, household: Household) -> String? {
        if fit.everyoneCanEat { return TableText.rulesLine(household) }
        return TableText.fitLines(fit, household: household).first
    }

    /// What VoiceOver reads for the left fact (3.9): "Everyone can eat it. No meat or mushrooms."
    static func whoFactLabel(summary: String, second: String?) -> String {
        var parts: [String] = []
        let first = trimmed(summary)
        if !first.isEmpty { parts.append(sentence(first)) }
        if let second, !trimmed(second).isEmpty { parts.append(sentence(trimmed(second))) }
        return parts.joined(separator: " ")
    }

    /// One person's line in the "Who can eat it" sheet (3.5): "Can eat it", their swap, or
    /// "Not for them: has chicken.".
    static func whoLine(_ fit: MemberFit) -> String {
        switch fit.verdict {
        case .fits:
            return "Can eat it"
        case .fitsWithSwap:
            let swap = trimmed(fit.swap)
            return swap.isEmpty ? "Can eat it, with a swap" : swap
        case .doesNotFit:
            let reason = withoutFullStop(trimmed(fit.reason))
            return reason.isEmpty ? "Not for them" : "Not for them: \(reason)."
        }
    }

    /// The person's name as the table shows it: their name, or the household's prompt label when it is blank.
    static func displayName(_ memberID: UUID, in household: Household) -> String {
        guard let index = household.members.firstIndex(where: { $0.id == memberID }) else { return "Someone" }
        let name = trimmed(household.members[index].name)
        if !name.isEmpty { return name }
        let labels = household.promptLabels
        return labels.indices.contains(index) ? labels[index] : "Someone"
    }

    /// Spoken text as a sentence: "Use today" → "Use today."; text ending in . ! ? or … is left alone.
    static func sentence(_ text: String) -> String {
        let t = trimmed(text)
        guard let last = t.last else { return t }
        return ".!?\u{2026}".contains(last) ? t : t + "."
    }

    // MARK: Private

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One trailing full stop removed ("has chicken." → "has chicken"); an ellipsis is kept.
    private static func withoutFullStop(_ text: String) -> String {
        guard text.hasSuffix("."), !text.hasSuffix("..") else { return text }
        return String(text.dropLast())
    }

    /// The recipe's sentence rule for a name ("Lemon, juiced" → "lemon"; "BBQ sauce" stays): cut at the first comma
    /// or opening parenthesis, trimmed, first letter lower-cased unless the second is upper-case.
    private static func sentenceName(_ name: String) -> String {
        let cut = trimmed(String(name.prefix { $0 != "," && $0 != "(" }))
        guard let first = cut.first else { return cut }
        let rest = cut.dropFirst()
        if let second = rest.first, second.isUppercase { return cut }
        return first.lowercased() + rest
    }
}
