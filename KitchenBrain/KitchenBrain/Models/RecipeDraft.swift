import Foundation

/// Where a dish came from.
enum DishOrigin: String, Codable, Hashable, Sendable {
    case cookbook, ai, saved
}

/// A recipe as the AI or the cookbook returns it, before (or without) being saved.
struct RecipeDraft: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var summary: String
    var minutes: Int
    var servings: Int
    var difficulty: String
    /// "meat", "fish", "dairy", "vegetarian", "vegan" or "pareve".
    var style: String
    var usesExpiring: [String]
    var ingredients: [RecipeIngredient]
    var steps: [String]
    var tip: String
    /// One line per person who needs a change: "Rosa: Use paneer instead of the chicken." or "Not for Dad: has pork".
    var adaptations: [String]
    /// Rough grocery cost in dollars for the whole recipe.
    var estimatedCost: Double = 0
    /// "Korean", "Southern", "Peruvian"...
    var cuisine: String? = nil
    /// Links a less familiar dish to one the family knows, e.g. "If you like teriyaki, start here".
    var bridge: String? = nil
    // New in this pass. All optional, so AI answers, cached ideas and saved data keep decoding.
    var origin: DishOrigin? = nil
    /// The cookbook's flags (LibraryRecipe.contains) for the fit engine; nil for AI dishes.
    var contains: [String]? = nil
    /// The cookbook's swap line (LibraryRecipe.swap); nil for AI dishes.
    var swapHint: String? = nil

    enum CodingKeys: String, CodingKey {
        case title, summary, minutes, servings, difficulty, style, usesExpiring, ingredients, steps, tip, adaptations, estimatedCost, cuisine, bridge, origin, contains, swapHint
    }

    var costPerPlate: Double? {
        guard estimatedCost > 0, servings > 0 else { return nil }
        return estimatedCost / Double(servings)
    }

    /// The first step, shortened for the "Ready in 45 min · Oven to 425°F first" bar.
    var firstStepHint: String? {
        guard let first = steps.first else { return nil }
        let sentence = first.split(separator: ".").first.map(String.init) ?? first
        return sentence.count > 40 ? String(sentence.prefix(38)) + "…" : sentence
    }

    var missingIngredients: [RecipeIngredient] { ingredients.filter { !$0.inPantry } }

    var onHandCount: Int { ingredients.count - missingIngredients.count }

    var styleLabel: String { style.isEmpty ? "Dinner" : style.capitalized }

    /// The cuisine when known ("Korean"), otherwise the style ("Vegetarian").
    var kindLabel: String {
        if let cuisine, !cuisine.isEmpty {
            return cuisine
        }
        return styleLabel
    }

    /// Non-staple ingredients in the kitchen against those the dish needs ("8 of 9 in your kitchen. You need a lemon.").
    var coverage: KitchenCoverage {
        var have = 0
        var total = 0
        var missing: [String] = []
        for ingredient in ingredients where !ingredient.isStaple {
            total += 1
            if ingredient.inPantry {
                have += 1
            } else {
                missing.append(ingredient.name)
            }
        }
        return KitchenCoverage(have: have, total: total, missing: missing)
    }

    /// Kitchen items standing in for recipe ingredients ("Made with your kale instead of spinach").
    var standIns: [StandIn] {
        ingredients.compactMap { ingredient in
            guard let use = ingredient.standIn, !use.isEmpty else { return nil }
            return StandIn(ingredient: DraftText.sentenceName(ingredient.name), use: use)
        }
    }

    /// Fit-engine facts from this draft's own fields (title, style, ingredient names, `contains`, `swapHint`), with
    /// `scansTitle: contains == nil` (cookbook dishes carry their flags and are not title-scanned, spec (g2) step 4).
    /// Never touches the cookbook, so it is safe in a view body.
    var facts: DishFacts {
        DishFacts(
            title: title,
            style: style,
            ingredientNames: ingredients.map(\.name),
            cookbookFlags: contains ?? [],
            swapHint: swapHint ?? "",
            scansTitle: contains == nil
        )
    }

    /// `facts` plus `personalSwaps` read from `adaptations` lines of the form "<member name>: <swap>" (names already
    /// restored), for AI dishes. Use this one for fit lines.
    func facts(for household: Household) -> DishFacts {
        var result = facts
        // Cookbook dishes carry their own swap line; their adaptations are the app's fit lines, not swaps to read back.
        guard contains == nil, !adaptations.isEmpty else { return result }
        var swaps: [UUID: String] = [:]
        // Longest name first, so "Anna" is never read as "Ann".
        let members = household.members
            .filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .sorted { $0.name.count > $1.name.count }
        for line in adaptations {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            for member in members where swaps[member.id] == nil {
                if let swap = DraftText.swap(in: trimmed, for: member.name) {
                    swaps[member.id] = swap
                    break
                }
            }
        }
        result.personalSwaps = swaps
        return result
    }

    /// KB-08: the same dish with on-hand marks worked out from the kitchen as it is now. Never re-drafts from the
    /// cookbook (an AI dish with a cookbook title keeps its own steps). For every ingredient: `inPantry` = staple,
    /// or `PantryMatch.firstMatch` (key from `keyword`, else the name) finds a kitchen item, or a stand-in is found
    /// (`standIn` set); marks can be lost as well as gained. `usesExpiring` = names in `expiring` that match a
    /// non-staple ingredient. Keeps `id` and every other field. `household` is reserved for fit lines and unused here.
    func refreshed(kitchen: [PantryTerm], expiring: [PantryTerm], household: Household) -> RecipeDraft {
        var copy = self
        var nonStapleKeys: [IngredientKey] = []
        for index in copy.ingredients.indices {
            var ingredient = copy.ingredients[index]
            if ingredient.isStaple {
                ingredient.inPantry = true
                ingredient.standIn = nil
            } else {
                let key = IngredientKey(keyword: ingredient.keyword, name: ingredient.name)
                nonStapleKeys.append(key)
                if PantryMatch.firstMatch(for: key, in: kitchen) != nil {
                    ingredient.inPantry = true
                    ingredient.standIn = nil
                } else if let standIn = PantryMatch.standIn(for: key, in: kitchen) {
                    ingredient.inPantry = true
                    ingredient.standIn = standIn.name
                } else {
                    ingredient.inPantry = false
                    ingredient.standIn = nil
                }
            }
            copy.ingredients[index] = ingredient
        }
        copy.usesExpiring = expiring
            .filter { item in nonStapleKeys.contains { PantryMatch.matches($0, item) } }
            .map(\.name)
        return copy
    }

    /// KB-19: the same dish for `servings` plates: every amount through `AmountScaler.scale(_:by:)` (E3) with factor
    /// servings / self.servings, `servings` set, `estimatedCost` scaled by the same factor. Unchanged when equal or
    /// when either count is below 1.
    func scaled(toServings servings: Int) -> RecipeDraft {
        guard servings >= 1, self.servings >= 1, servings != self.servings else { return self }
        let factor = Double(servings) / Double(self.servings)
        var copy = self
        copy.servings = servings
        copy.estimatedCost = estimatedCost * factor
        for index in copy.ingredients.indices {
            copy.ingredients[index].amount = AmountScaler.scale(copy.ingredients[index].amount, by: factor)
        }
        return copy
    }
}

/// A kitchen item used instead of a recipe ingredient.
struct StandIn: Hashable, Sendable {
    /// The recipe ingredient ("spinach").
    var ingredient: String
    /// The kitchen item ("Kale").
    var use: String
}

/// How much of a dish the kitchen covers, staples left out.
struct KitchenCoverage: Hashable, Sendable {
    var have: Int
    var total: Int
    /// Missing non-staple ingredient names, in recipe order.
    var missing: [String]

    /// 0 missing: "Everything is in your kitchen." 1 to 3 missing: "<have> of <total> in your kitchen. You need <names>."
    /// with the names as the (g5) sentence rule writes them (no article added), joined "a", "a and b", "a, b and c":
    /// "8 of 9 in your kitchen. You need lemon." · "6 of 9 in your kitchen. You need lemons, feta and parsley."
    /// More than 3: "<have> of <total> in your kitchen. You need 5 things."
    var sentence: String {
        if missing.isEmpty {
            return "Everything is in your kitchen."
        }
        let start = "\(have) of \(total) in your kitchen."
        if missing.count > 3 {
            return "\(start) You need \(missing.count) things."
        }
        let names = missing.map(DraftText.sentenceName)
        return "\(start) You need \(DraftText.joined(names))."
    }
}

struct RecipeIngredient: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var amount: String
    var inPantry: Bool
    var category: String
    /// The cookbook's staple mark (salt, oil, water…); nil for AI dishes and older saved recipes.
    var staple: Bool? = nil
    /// The cookbook keyword used for matching; nil for AI dishes and older saved recipes.
    var keyword: String? = nil
    /// The kitchen item standing in for this ingredient ("Kale"); counts as in the kitchen.
    var standIn: String? = nil

    enum CodingKeys: String, CodingKey {
        case name, amount, inPantry, category, staple, keyword, standIn
    }

    /// `staple`, or for AI dishes a guess from a short list (salt, pepper, black pepper, oil, olive oil, vegetable oil,
    /// cooking oil, water, ice).
    var isStaple: Bool {
        if let staple { return staple }
        return DraftText.stapleGuesses.contains(FoodText.words(name).joined(separator: " "))
    }

    var foodCategory: FoodCategory { FoodCategory(rawValue: category) ?? CategoryGuesser.guess(name) }
}

/// Wording helpers for drafts. Not part of the (b) interface.
private enum DraftText {
    /// `FoodText.words` of the AI-dish staples (each word is already its own stem).
    static let stapleGuesses: Set<String> = [
        "salt", "pepper", "black pepper", "oil", "olive oil", "vegetable oil", "cooking oil", "water", "ice",
    ]

    /// Spec (g5) names in sentences: the ingredient name cut at its first comma or opening parenthesis and trimmed,
    /// with its first letter lowercased unless its second letter is uppercase ("Beef stock" → "beef stock",
    /// "Cognac or brandy (optional)" → "cognac or brandy", "BBQ sauce" stays).
    static func sentenceName(_ name: String) -> String {
        let cut = name.prefix { $0 != "," && $0 != "(" }
        let trimmed = cut.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return trimmed }
        let rest = trimmed.dropFirst()
        if let second = rest.first, second.isUppercase {
            return trimmed
        }
        return first.lowercased() + rest
    }

    /// "a", "a and b", "a, b and c".
    static func joined(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
        }
    }

    /// The swap in an adaptation line written for `name`: "Rosa: use beans" or "Rosa (pescatarian): use beans" →
    /// "use beans". Nil when the line is for someone else, has nothing after the colon, or says "Not for …".
    static func swap(in line: String, for name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, line.count > name.count,
              line.prefix(name.count).compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        else { return nil }
        var rest = line.dropFirst(name.count).drop { $0 == " " }
        if rest.first == "(" {
            guard let close = rest.firstIndex(of: ")") else { return nil }
            rest = rest[rest.index(after: close)...].drop { $0 == " " }
        }
        guard rest.first == ":" else { return nil }
        let swap = rest.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
        return swap.isEmpty ? nil : swap
    }
}
