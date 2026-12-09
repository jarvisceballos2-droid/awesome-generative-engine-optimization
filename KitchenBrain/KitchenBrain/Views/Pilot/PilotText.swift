import Foundation

// Shared view-layer words (screens spec 1.6). They turn engine values into Pilot copy, so each rule is written once
// and is unit-tested on Linux (eng/tests/V1). Foundation only: no SwiftUI, no cookbook, no AI.

/// Words for one dish: its short title and gloss, the word a sentence uses for it, and its meta line.
enum DishText {
    /// "Kaddo bourani (sweet pumpkin with garlic yogurt)" → ("Kaddo bourani", "Sweet pumpkin with garlic yogurt").
    /// short = PollMessages.shortTitle(title); gloss = the bracketed text, first letter capitalised, nil when none.
    static func split(_ title: String) -> (short: String, gloss: String?) {
        let short = PollMessages.shortTitle(title)
        return (short, PilotTextRules.gloss(in: title, short: short))
    }

    /// The word a sentence uses for the dish: "the stew", "the curry", or the short title itself
    /// with its first letter lower-cased ("bandeja paisa"). The noun list is `PilotTextRules.nicknameNouns`.
    static func nickname(_ title: String) -> String {
        let short = PollMessages.shortTitle(title)
        if let noun = PilotTextRules.nicknameNoun(of: short) {
            return "the " + noun
        }
        return PilotTextRules.lowercasedFirst(short)
    }

    /// "Stew it is." / "Bandeja paisa it is."
    static func itIs(_ title: String) -> String {
        var word = nickname(title)
        if word.hasPrefix("the ") {
            word = String(word.dropFirst(4))
        }
        return PilotTextRules.capitalisedFirst(word) + " it is."
    }

    /// The pilot label for closing a poll: "Close poll, cook the stew", or "Close poll and cook"
    /// when the first would be longer than 28 characters (design-system 3.2).
    static func closeLabel(_ title: String) -> String {
        let long = "Close poll, cook " + nickname(title)
        return long.count > 28 ? "Close poll and cook" : long
    }

    /// One meta line for a dish in a rail, a result row or a search row (3.7). The first rule that applies wins:
    /// 0 gloss (rail only) · 1 loved · 2 uses a named or expiring item (rows only) · 3–5 what is missing ·
    /// 6 who cannot eat it · 7 "Everyone can eat it" when someone has a rule · 8 "Ready by 6:15".
    static func meta(_ draft: RecipeDraft, fit: TableFit, household: Household, loved: Set<String>,
                     mustUse: [String], now: Date, style: MetaStyle) -> String {
        // 0. The gloss says what an unfamiliar dish is. Rows show the full title, so they skip it.
        if style == .rail, let gloss = split(draft.title).gloss {
            return gloss
        }
        // 1. Loved last time.
        if PilotTextRules.isLoved(draft.title, in: loved) {
            return "You loved it last time"
        }
        // 2. Rows only: on the rail the card's tag already says it.
        if style == .row, let item = PilotTextRules.usedItem(draft, mustUse: mustUse) {
            return "Uses your " + item.lowercased()
        }
        // 3–5. What the kitchen is missing (staples left out), in recipe order.
        let missing = draft.coverage.missing
        if missing.count == 1 {
            return "Needs " + PilotTextRules.sentenceName(missing[0])
        }
        if missing.count >= 2 && missing.count <= 3 {
            return "Needs " + PilotTextRules.joined(missing.map(PilotTextRules.sentenceName))
        }
        if missing.count > 3 {
            return "Needs \(missing.count) things"
        }
        // 6–7. Who can eat it. A table of babies alone has no fit lines, so neither rule applies.
        if !fit.members.isEmpty {
            if !fit.everyoneCanEat {
                return fit.summary(in: household)
            }
            if PilotTextRules.someoneHasARule(household) {
                return "Everyone can eat it"
            }
        }
        // 8. When it would be ready if started now. A dish without a time says what kind of dish it is.
        guard draft.minutes > 0 else { return draft.kindLabel }
        return "Ready by " + PilotTextRules.clockTime(now.addingTimeInterval(TimeInterval(draft.minutes) * 60))
    }

    enum MetaStyle { case rail, row }
}

/// Words for the table: its rules, each person's fit, the labels footnote and lists of names.
enum TableText {
    /// "No meat or mushrooms": the table's own rules in two nouns at most (3.5). nil when nobody has a rule.
    /// Nouns in this order, duplicates dropped: eating styles ("meat", "red meat", "animal foods"), then
    /// "Doesn't eat" labels lower-cased (pork and beef left out once "meat" or "red meat" is in), then
    /// "Never include" nouns. Babies' eating and "Doesn't eat" are left out: the fit lines never check them,
    /// so the line could not be true for them. Their "Never include" stays, because the hard filter applies it.
    static func rulesLine(_ household: Household) -> String? {
        var nouns: [String] = []
        func add(_ noun: String) {
            if !nouns.contains(noun) {
                nouns.append(noun)
            }
        }
        let eaters = household.members.filter { $0.stage != .baby }
        for member in eaters {
            switch member.eating {
            case .pescatarian, .vegetarian:
                add("meat")
            case .vegan:
                add("meat")
                add("animal foods")
            case .noRedMeat:
                add("red meat")
            case .everything, .meatLover:
                break
            }
        }
        // "No meat" already covers red meat.
        if nouns.contains("meat") {
            nouns.removeAll { $0 == "red meat" }
        }
        let coversMeat = nouns.contains("meat") || nouns.contains("red meat")
        for member in eaters {
            for avoid in Avoid.allCases where member.avoids.contains(avoid) {
                if coversMeat && (avoid == .pork || avoid == .beef) {
                    continue
                }
                add(avoid.label.lowercased())
            }
        }
        for member in household.members {
            for allergen in Allergen.allCases where member.neverInclude.contains(allergen) {
                add(allergen.noun)
            }
        }
        switch nouns.count {
        case 0: return nil
        case 1: return "No \(nouns[0])"
        case 2: return "No \(nouns[0]) or \(nouns[1])"
        default: return "No \(nouns[0]), \(nouns[1]) and more"
        }
    }

    /// "Lucy: Leave out the eggs" / "Not for Dad: has pork", trailing full stop removed (labels).
    /// One line per member who needs a swap or cannot eat it, in `fit.members` order (household order).
    /// A swap with no words gives no line; a "Not for" with no reason is just "Not for Dad".
    static func fitLines(_ fit: TableFit, household: Household) -> [String] {
        var lines: [String] = []
        for member in fit.members {
            let name = PilotTextRules.displayName(member.memberID, in: household)
            switch member.verdict {
            case .fits:
                continue
            case .fitsWithSwap:
                let swap = PilotTextRules.withoutFullStop(member.swap)
                if !swap.isEmpty {
                    lines.append("\(name): \(swap)")
                }
            case .doesNotFit:
                let reason = PilotTextRules.withoutFullStop(member.reason)
                lines.append(reason.isEmpty ? "Not for \(name)" : "Not for \(name): \(reason)")
            }
        }
        return lines
    }

    /// "We filter by ingredient. For allergies, always check labels." plus
    /// " Babies aren't included in these checks." when a member is `.baby` (spec (f2)).
    static func footnote(_ household: Household) -> String {
        let base = "We filter by ingredient. For allergies, always check labels."
        guard household.members.contains(where: { $0.stage == .baby }) else { return base }
        return base + " Babies aren\u{2019}t included in these checks."
    }

    /// "Lucy and Dad", "Rosa, Mateo and Lucy": `DraftText.joined` of names, in the order of `ids`.
    /// An id the household no longer has is left out; a repeated id counts once; a blank name reads as its
    /// role label ("Adult 2").
    static func names(_ ids: [UUID], in household: Household) -> String {
        var seen = Set<UUID>()
        var list: [String] = []
        for id in ids where !seen.contains(id) {
            seen.insert(id)
            guard household.members.contains(where: { $0.id == id }) else { continue }
            list.append(PilotTextRules.displayName(id, in: household))
        }
        return PilotTextRules.joined(list)
    }
}

/// The rules behind `DishText` and `TableText`. `DraftText` in RecipeDraft.swift is private, so its two wording
/// rules (`sentenceName`, `joined`) are repeated here word for word.
private enum PilotTextRules {
    /// Screens spec 1.6: a title ending in one of these words is "the <word>".
    static let nicknameNouns: Set<String> = [
        "stew", "soup", "curry", "chili", "salad", "bowl", "bowls", "tacos", "burritos", "quesadillas", "enchiladas",
        "pasta", "noodles", "risotto", "rice", "pie", "bake", "casserole", "frittata", "omelet", "omelette", "skewers",
        "kebabs", "wraps", "dumplings", "burgers", "sandwiches", "pizza", "stir-fry", "hash", "gratin", "tagine",
        "dal", "pilaf", "paella",
    ]

    /// The whole last word of `short`, lower-cased, when it is a nickname noun.
    static func nicknameNoun(of short: String) -> String? {
        guard let last = short.split(whereSeparator: { $0.isWhitespace }).last else { return nil }
        var edges = CharacterSet.punctuationCharacters
        edges.remove(charactersIn: "-")
        let word = String(last).trimmingCharacters(in: edges).lowercased()
        return nicknameNouns.contains(word) ? word : nil
    }

    /// The text of the first bracketed group of `title`, trimmed, first letter capitalised; nil when there is none,
    /// when it is empty, or when the short title kept it (a title that is all brackets).
    static func gloss(in title: String, short: String) -> String? {
        guard let open = title.firstIndex(where: { $0 == "(" || $0 == "[" }) else { return nil }
        let closing: Character = title[open] == "(" ? ")" : "]"
        let start = title.index(after: open)
        guard let end = title[start...].firstIndex(of: closing) else { return nil }
        let inner = title[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !inner.isEmpty, !short.contains(title[open]) else { return nil }
        return capitalisedFirst(inner)
    }

    /// The first letter lower-cased, unless the second letter is upper-case ("BBQ chicken" stays).
    static func lowercasedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        let rest = text.dropFirst()
        if let second = rest.first, second.isUppercase {
            return text
        }
        return first.lowercased() + rest
    }

    static func capitalisedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    /// `DraftText.sentenceName`: the name cut at its first comma or opening parenthesis and trimmed, with its first
    /// letter lower-cased unless its second letter is upper-case ("Beef stock" → "beef stock").
    static func sentenceName(_ name: String) -> String {
        let cut = name.prefix { $0 != "," && $0 != "(" }
        let trimmed = cut.trimmingCharacters(in: .whitespacesAndNewlines)
        return lowercasedFirst(trimmed)
    }

    /// `DraftText.joined`: "a", "a and b", "a, b and c".
    static func joined(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
        }
    }

    /// Titles are compared the way `MealLog` keys them: trimmed and lower-cased.
    static func isLoved(_ title: String, in loved: Set<String>) -> Bool {
        guard !loved.isEmpty else { return false }
        if loved.contains(title) { return true }
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return loved.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key }
    }

    /// The first `mustUse` item the dish uses (an ingredient is that item, or the item stands in for one), else the
    /// first of `usesExpiring`; nil when neither.
    static func usedItem(_ draft: RecipeDraft, mustUse: [String]) -> String? {
        for item in mustUse {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let term = PantryTerm(trimmed)
            let used = draft.ingredients.contains { ingredient in
                if let standIn = ingredient.standIn,
                   standIn.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == trimmed.lowercased() {
                    return true
                }
                guard !ingredient.isStaple else { return false }
                return PantryMatch.matches(IngredientKey(keyword: ingredient.keyword, name: ingredient.name), term)
            }
            if used {
                return trimmed
            }
        }
        return draft.usesExpiring.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// True when a member who gets a fit line (not a baby) has any rule, or the whole table keeps one.
    static func someoneHasARule(_ household: Household) -> Bool {
        let rules = household.rules
        if rules.kosher || rules.halal || !rules.dislikes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return household.members.contains { member in
            guard member.stage != .baby else { return false }
            return member.eating != .everything
                || !member.neverInclude.isEmpty
                || !member.avoids.isEmpty
                || !member.allergies.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !member.dislikes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || member.keepsKosher
                || member.keepsHalal
        }
    }

    /// A member's name for a line; a blank name reads as the role label ("Adult 2"); someone the household no
    /// longer has is "Someone".
    static func displayName(_ id: UUID, in household: Household) -> String {
        guard let index = household.members.firstIndex(where: { $0.id == id }) else { return "Someone" }
        let name = household.members[index].name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            return name
        }
        let labels = household.promptLabels
        return index < labels.count ? labels[index] : "Someone"
    }

    /// Trimmed, with one trailing full stop removed (labels carry none).
    static func withoutFullStop(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasSuffix(".") && !result.hasSuffix("..") {
            result.removeLast()
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "6:15": the 12-hour clock without am or pm, as the "Ready by" shortcut writes it.
    static func clockTime(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = (parts.hour ?? 0) % 12
        let minute = parts.minute ?? 0
        return String(hour == 0 ? 12 : hour) + ":" + (minute < 10 ? "0" : "") + String(minute)
    }
}
