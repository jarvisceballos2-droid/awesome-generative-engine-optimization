// RecipesText.swift
// Kitchen Brain: the Recipes tab's own words. Foundation only, so every line can be tested on Linux.
// The Recipes tab holds what the old Tonight home did (tonight's pick, Ask, chat) plus the cookbook search and the
// "For you" section, which already ranks dishes from how the table eats and is the seat of the future feed.

import Foundation

enum RecipesText {
    static let tabTitle = "Recipes"

    // MARK: The cookbook search

    static let cookbookTitle = "The cookbook"
    static let cookbookDetail = "1,509 dishes from about 150 cuisines. Search by name or cuisine."
    static let searchPrompt = "Search 1,509 recipes"
    static let searchLabel = "Search the cookbook"
    static let clearSearch = "Clear search"
    static let looking = "Looking in the cookbook\u{2026}"
    /// Cuisine starters under the empty field. Cuban, Colombian and Peruvian first: the founder's first city is
    /// Aventura, Florida. Each one has dishes in RecipeLibrary.json.
    static let cuisineStarters = ["Cuban", "Colombian", "Mexican", "Peruvian", "Italian", "Japanese", "Indian"]

    static func noResults(_ text: String) -> String {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return "No dish called \u{201C}\(words)\u{201D} yet. Try a cuisine, like Cuban."
    }

    /// "12 dishes", "1 dish", "30+ dishes" when the list was cut at the limit.
    static func resultCount(_ count: Int, limit: Int) -> String {
        if count >= limit { return "\(limit)+ dishes" }
        return count == 1 ? "1 dish" : "\(count) dishes"
    }

    // MARK: For you

    static let forYouTitle = "For you"
    static let forYouDetail = "From what you cook, what you love and what\u{2019}s in your kitchen."
    static let forYouSoon = "Soon: a full feed of dishes picked from how your table eats."
    static let forYouEmpty = "Cook a few dinners and rate them. This fills up with dishes picked for your table."
    static let forYouLoading = "Picking dishes for you\u{2026}"

    /// Why a dish is in "For you", shown as its tag. The first reason that applies wins (`RecipesFinder.reason`).
    enum Reason: Equatable, Sendable {
        case loved
        case often
        case usesExpiring(String)
        case mostlyHere
        case likedCuisine(String)
        case cuisine(String)
        case none
    }

    static func tag(_ reason: Reason) -> String {
        switch reason {
        case .loved: return "You loved it"
        case .often: return "A house favorite"
        case .usesExpiring(let item): return "Uses your \(item.lowercased())"
        case .mostlyHere: return "Mostly in your kitchen"
        case .likedCuisine(let cuisine): return "You like \(cuisine)"
        case .cuisine(let cuisine): return cuisine
        case .none: return ""
        }
    }

    // MARK: What the AI is told is missing (chat and planner prompts)

    static let promptUsedUp = "Used up or run out (not in the kitchen now):"
    static let promptToBuy = "On the shopping list (missing, not bought yet):"
    static let promptOften = "Dishes this household cooks often:"
}
