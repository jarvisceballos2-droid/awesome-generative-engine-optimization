// AskText.swift
// Kitchen Brain, direction "Pilot": the words of Ask 05b and its answers x6 (screens.md 4.1, 4.2). Package V1.
// Foundation only, so every rule is tested on Linux (eng/tests/V1). Labels carry no full stop; sentences do.

import Foundation

/// Ask's words: the fixed copy, the cards' titles, tags and counts, the count line and the question test.
enum AskText {
    // MARK: Fixed copy (4.1, 4.2)

    static let fieldLabel = "Search recipes"
    static let fieldPrompt = "Try \u{201C}chicken, 30 min\u{201D}"
    static let cancel = "Cancel"
    static let scanTheFridge = "Scan the fridge"
    static let clearSearch = "Clear search"
    static let everyoneCanEat = "Everyone can eat it"
    static let somethingNew = "Something new"
    static let fromKitchen = "What can I make with what I have?"
    static let fromKitchenDetail = "Dinners from your kitchen"
    static let chatTitle = "Ask Sous"
    static let chatDetail = "Swaps, storage, what goes with what"
    static let chatHint = "Opens Sous"
    static let askAI = "Ask the AI for more"
    static let askingAI = "Asking the AI\u{2026}"
    static let askAIDetail = "Up to 3 new dishes for this."
    static let looking = "Looking in the cookbook\u{2026}"
    static let nothingFits = "Nothing in the cookbook fits this right now."
    static let addSomeone = "Add someone in Settings to ask the table."
    static let openSettings = "Open Settings"
    static let rowHint = "Opens the recipe"
    static let newTag = "New"

    // MARK: Cards (4.1)

    /// "Use the kale": the card's title. The engine's "Use the kale before it turns" is the card's hint
    /// (4.1 MISMATCH: the urgency is on the tag).
    static func useUpTitle(_ name: String) -> String {
        "Use the " + trimmed(name).lowercased()
    }

    /// The crop's tag: "Best today" (0 days left), "Best by tomorrow" (1), "Best within <n> days" (2 or 3);
    /// nil otherwise.
    static func bestTag(daysLeft: Int?) -> String? {
        guard let days = daysLeft else { return nil }
        switch days {
        case 0: return "Best today"
        case 1: return "Best by tomorrow"
        case 2...3: return "Best within \(days) days"
        default: return nil
        }
    }

    /// "1 dinner", "6 dinners".
    static func dinners(_ count: Int) -> String {
        count == 1 ? "1 dinner" : "\(grouped(count)) dinners"
    }

    /// "35 minutes or less": the "Ready by" card's detail.
    static func minutesOrLess(_ minutes: Int) -> String {
        minutes == 1 ? "1 minute or less" : "\(minutes) minutes or less"
    }

    /// "Something new"'s detail: "Kaddo bourani, sweet pumpkin with garlic yogurt". The short title, then the bracket
    /// text as the cookbook writes it, so a common word stays lower-case and a people's name keeps its capital
    /// ("Ropa vieja, Cuban shredded beef"). The short title alone when the dish has no gloss.
    static func newDetail(_ title: String) -> String {
        let parts = DishText.split(title)
        guard let gloss = parts.gloss else { return parts.short }
        let written = title.range(of: gloss, options: [.caseInsensitive]).map { String(title[$0]) } ?? gloss
        return parts.short + ", " + written
    }

    /// What a chosen shortcut writes into the field (4.2 DECISION): its card's title.
    static func fieldText(for shortcut: AskShortcut) -> String {
        switch shortcut {
        case .useUp(let name):
            return useUpTitle(name)
        case .fromKitchen, .readyBy, .everyoneCanEat, .somethingNew, .askTheTable:
            return shortcut.title
        }
    }

    // MARK: Answers (4.2)

    /// The count line for typed words: "4 of 1,509 recipes", or "Best 6 of 1,509 recipes" when the search came back
    /// full (it stops at 6, so the true number of matches past 6 is not known).
    static func typedLine(found: Int, total: Int) -> String {
        found >= 6 ? "Best \(found) of \(grouped(total)) recipes" : "\(found) of \(grouped(total)) recipes"
    }

    /// The count line for a shortcut with a count: "14 dinners", or "Best 6 of 14 dinners" when more fit than show.
    static func shortcutLine(count: Int, shown: Int) -> String {
        count > shown ? "Best \(shown) of \(grouped(count)) dinners" : dinners(count)
    }

    /// "Nothing in the cookbook matches “pumpkin”."
    static func nothingMatches(_ text: String) -> String {
        "Nothing in the cookbook matches \u{201C}" + trimmed(text) + "\u{201D}."
    }

    /// "Ask Sous: “how long does rice keep?”"
    static func askKitchen(_ text: String) -> String {
        "Ask Sous: \u{201C}" + trimmed(text) + "\u{201D}"
    }

    /// Question-like text (4.2 DECISION): it has a "?", or its first word is how, what, when, why, where, which, can,
    /// could, should, is, are, does, do or will, in any case ("What's" counts: the word stops at the apostrophe).
    static func isQuestionLike(_ text: String) -> Bool {
        let words = trimmed(text)
        guard !words.isEmpty else { return false }
        if words.contains("?") { return true }
        let first = String(words.prefix { $0.isLetter }).lowercased()
        return questionWords.contains(first)
    }

    static let questionWords: Set<String> = [
        "how", "what", "when", "why", "where", "which", "can", "could", "should", "is", "are", "does", "do", "will",
    ]

    /// "1,509": a whole number with a comma every three digits (the app's copy is English).
    static func grouped(_ number: Int) -> String {
        let digits = String(number.magnitude)
        var result = ""
        for (offset, digit) in digits.enumerated() {
            if offset > 0 && (digits.count - offset) % 3 == 0 {
                result.append(",")
            }
            result.append(digit)
        }
        return number < 0 ? "-" + result : result
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
