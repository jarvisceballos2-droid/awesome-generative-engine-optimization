// RecipesFinder.swift
// Kitchen Brain: the Recipes tab's cookbook work, away from the main actor. Foundation only (no SwiftUI), so the
// ranking can be tested on Linux.
//
// - `search`: the cookbook search (`CookbookIndex.browse`: title or cuisine words, dishes the table can eat).
// - `forYou`: the "For you" placeholder's ranking. It is deliberately simple and explainable, so the future feed can
//   replace it without the screen changing: every dish gets a score from what the household loved, cooks often, has
//   in the kitchen (and must use first) and the cuisines it likes, and one plain reason that becomes its tag.
// - `promptAddendum`: what the AI is told is missing (used up, on the shopping list) and what is cooked often, added
//   under the kitchen inventory in the chat and planner prompts.

import Foundation

/// One dish row or card in the Recipes tab, worked out off the main thread.
struct RecipesDish: Identifiable, Sendable {
    let draft: RecipeDraft
    let meta: String
    let art: DishArt
    var reason: RecipesText.Reason = .none
    var score: Double = 0

    var id: UUID { draft.id }
    var tag: String { RecipesText.tag(reason) }
}

enum RecipesFinder {
    /// Everything the cookbook work reads, copied on the main actor.
    struct Input: Sendable {
        /// Every kitchen item's name (quantity above 0), past-date items included (KB-11).
        var kitchen: [String]
        /// Items to use first (0–3 days), soonest first.
        var expiring: [String]
        var household: Household
        var loved: [String] = []
        var often: [String] = []
        var recent: [String] = []
        var notAgain: [String] = []
        /// Titles already on screen (tonight's pick and the other ideas), left out of "For you".
        var avoid: [String] = []
        var now: Date = Date()
    }

    static let searchLimit = 30
    static let forYouCount = 8

    // MARK: Search

    /// Up to `searchLimit` dishes the table can eat whose title or cuisine words match `text`, drafted for the kitchen.
    static func search(_ text: String, index: CookbookIndex, input: Input) -> [RecipesDish] {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return [] }
        let found = index.browse(matching: words, household: input.household, limit: searchLimit)
        let kitchen = input.kitchen.map { PantryTerm($0) }
        let expiring = input.expiring.map { PantryTerm($0) }
        let screen = TableScreen(input.household)
        let loved = Set(input.loved)
        return found.map { recipe in
            let draft = recipe.draft(kitchen: kitchen, expiring: expiring, household: input.household)
            let fit = screen.fit(draft.facts(for: input.household))
            let meta = DishText.meta(draft, fit: fit, household: input.household, loved: loved,
                                     mustUse: input.expiring, now: input.now, style: .row)
            return RecipesDish(draft: draft, meta: meta, art: DishArt.of(recipe))
        }
    }

    // MARK: For you

    /// The best `forYouCount` dishes for this household right now, best first, each with its reason.
    ///
    /// Candidates: the cookbook's own ranking for the kitchen and the table (`CookbookIndex.suggest`, which already
    /// weighs loved and recent dishes and liked cuisines), plus the loved and often-cooked dishes themselves when the
    /// cookbook has them. "Not again" dishes and dishes cooked in the last two weeks never show; dishes already on
    /// screen are left out.
    static func forYou(index: CookbookIndex, input: Input) -> [RecipesDish] {
        let household = input.household
        var request = RecipeRequest(mealType: .dinner, preferences: "", prioritizeExpiring: true)
        request.count = 40
        request.pantryNames = input.kitchen
        request.expiringNames = input.expiring
        request.avoidTitles = input.avoid
        request.recentTitles = input.recent
        request.notAgainTitles = input.notAgain
        request.lovedTitles = input.loved
        request.likedCuisines = household.rules.cuisines

        var candidates = index.suggest(request, household: household, count: request.count)
        var seen = Set(candidates.map { key($0.title) })
        for title in input.loved + input.often {
            guard let recipe = index.recipe(titled: title), seen.insert(key(recipe.title)).inserted else { continue }
            candidates.append(recipe)
        }
        // A few more from the cuisines the table likes, so a loved Cuban dinner brings other Cuban dishes.
        let liked = likedCuisines(index: index, input: input)
        for cuisine in liked.sorted().prefix(3) {
            for recipe in index.browse(matching: cuisine, household: household, limit: 6)
            where seen.insert(key(recipe.title)).inserted {
                candidates.append(recipe)
            }
        }

        let blocked = Set((input.notAgain + input.recent + input.avoid).map(key))
        let loved = Set(input.loved.map(key))
        let often = Set(input.often.map(key))
        let kitchen = input.kitchen.map { PantryTerm($0) }
        let expiring = input.expiring.map { PantryTerm($0) }
        let screen = TableScreen(household)
        let lovedSet = Set(input.loved)

        var dishes: [RecipesDish] = []
        for recipe in candidates where !blocked.contains(key(recipe.title)) {
            let draft = recipe.draft(kitchen: kitchen, expiring: expiring, household: household)
            let fit = screen.fit(draft.facts(for: household))
            let signals = Signals(
                loved: loved.contains(key(recipe.title)),
                often: often.contains(key(recipe.title)),
                expiring: draft.usesExpiring.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
                haveShare: haveShare(draft),
                cuisine: recipe.cuisine,
                likedCuisine: liked.contains(key(recipe.cuisine))
            )
            let meta = DishText.meta(draft, fit: fit, household: household, loved: lovedSet,
                                     mustUse: input.expiring, now: input.now, style: .rail)
            dishes.append(RecipesDish(draft: draft, meta: meta, art: DishArt.of(recipe),
                                      reason: reason(signals), score: score(signals)))
        }
        // Stable: equal scores keep the cookbook's own order.
        let ordered = dishes.enumerated().sorted { a, b in
            a.element.score != b.element.score ? a.element.score > b.element.score : a.offset < b.offset
        }
        return ordered.prefix(forYouCount).map(\.element)
    }

    /// What one dish has going for it.
    struct Signals: Equatable, Sendable {
        var loved = false
        var often = false
        /// The first use-first kitchen item the dish uses.
        var expiring: String? = nil
        /// Share of the dish's non-staple ingredients already in the kitchen, 0...1.
        var haveShare: Double = 0
        var cuisine = ""
        var likedCuisine = false
    }

    /// Loved 3, often 2, a use-first item 1.5, the kitchen up to 3 (all of it there), a liked cuisine 1.
    static func score(_ s: Signals) -> Double {
        var total = 3 * min(max(s.haveShare, 0), 1)
        if s.loved { total += 3 }
        if s.often { total += 2 }
        if s.expiring != nil { total += 1.5 }
        if s.likedCuisine { total += 1 }
        return total
    }

    /// The tag: the first reason that applies.
    static func reason(_ s: Signals) -> RecipesText.Reason {
        if s.loved { return .loved }
        if s.often { return .often }
        if let item = s.expiring { return .usesExpiring(item) }
        if s.haveShare >= 0.75 { return .mostlyHere }
        let cuisine = s.cuisine.trimmingCharacters(in: .whitespaces)
        if s.likedCuisine && !cuisine.isEmpty { return .likedCuisine(cuisine) }
        return cuisine.isEmpty ? .none : .cuisine(cuisine)
    }

    /// Share of non-staple ingredients on hand (a stand-in counts). A dish of staples only counts as all there.
    static func haveShare(_ draft: RecipeDraft) -> Double {
        let wanted = draft.ingredients.filter { $0.staple != true }
        guard !wanted.isEmpty else { return 1 }
        return Double(wanted.filter(\.inPantry).count) / Double(wanted.count)
    }

    /// The questionnaire's cuisines, plus the cuisines of the dishes the household loved or cooks often.
    private static func likedCuisines(index: CookbookIndex, input: Input) -> Set<String> {
        var liked = Set(input.household.rules.cuisines.map(key))
        for title in input.loved + input.often {
            if let cuisine = index.recipe(titled: title)?.cuisine { liked.insert(key(cuisine)) }
        }
        return liked
    }

    private static func key(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    // MARK: What the AI is told (chat and planner)

    /// Lines added under the kitchen inventory: what ran out, what is on the shopping list, and (planner only, the
    /// chat already has it from `KitchenMemoryBox`) what the household cooks often. "" when there is nothing to say.
    static func promptAddendum(usedUp: [String], toBuy: [String], often: [String] = []) -> String {
        var blocks: [String] = []
        let usedUp = distinct(usedUp).prefix(20)
        if !usedUp.isEmpty {
            blocks.append(RecipesText.promptUsedUp + "\n" + usedUp.map { "- " + $0 }.joined(separator: "\n"))
        }
        let toBuy = distinct(toBuy).prefix(30)
        if !toBuy.isEmpty {
            blocks.append(RecipesText.promptToBuy + "\n" + toBuy.map { "- " + $0 }.joined(separator: "\n"))
        }
        let often = distinct(often).prefix(8)
        if !often.isEmpty {
            blocks.append(RecipesText.promptOften + " " + often.joined(separator: "; "))
        }
        return blocks.joined(separator: "\n\n")
    }

    /// The inventory with the addendum under it, or the inventory alone.
    static func inventory(_ inventory: String, addendum: String) -> String {
        addendum.isEmpty ? inventory : inventory + "\n\n" + addendum
    }

    private static func distinct(_ names: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { continue }
            out.append(trimmed)
        }
        return out
    }
}
