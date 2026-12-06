import Foundation
import SwiftData

/// A recipe the user chose to keep, optionally planned for a day of the week.
@Model
final class Recipe {
    var title: String
    var summary: String
    var minutes: Int
    var servings: Int
    var difficulty: String
    /// JSON-encoded `[RecipeIngredient]`, kept as data so the schema stays simple.
    var ingredientsData: Data
    var steps: [String]
    var tip: String
    var isFavorite: Bool
    var createdOn: Date
    // Added after the first build; defaults let existing data migrate automatically.
    var style: String = ""
    var adaptations: [String]? = nil
    var plannedFor: Date? = nil
    var estimatedCost: Double = 0

    init(draft: RecipeDraft) {
        self.title = draft.title
        self.summary = draft.summary
        self.minutes = draft.minutes
        self.servings = draft.servings
        self.difficulty = draft.difficulty
        self.ingredientsData = (try? JSONEncoder().encode(draft.ingredients)) ?? Data()
        self.steps = draft.steps
        self.tip = draft.tip
        self.isFavorite = false
        self.createdOn = .now
        self.style = draft.style
        self.adaptations = draft.adaptations
        self.estimatedCost = draft.estimatedCost
    }

    var ingredients: [RecipeIngredient] {
        (try? JSONDecoder().decode([RecipeIngredient].self, from: ingredientsData)) ?? []
    }

    var draft: RecipeDraft {
        RecipeDraft(
            title: title,
            summary: summary,
            minutes: minutes,
            servings: servings,
            difficulty: difficulty,
            style: style,
            usesExpiring: [],
            ingredients: ingredients,
            steps: steps,
            tip: tip,
            adaptations: adaptations ?? [],
            estimatedCost: estimatedCost
        )
    }
}

/// A recipe as the AI returns it, before (or without) being saved.
struct RecipeDraft: Codable, Hashable, Identifiable {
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
    /// One line per person who needs a change, e.g. "Maya (vegan): roast chickpeas with the same spices".
    var adaptations: [String]
    /// Rough grocery cost in dollars for the whole recipe.
    var estimatedCost: Double = 0

    enum CodingKeys: String, CodingKey {
        case title, summary, minutes, servings, difficulty, style, usesExpiring, ingredients, steps, tip, adaptations, estimatedCost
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

    var missingIngredients: [RecipeIngredient] {
        ingredients.filter { !$0.inPantry }
    }

    var onHandCount: Int {
        ingredients.count - missingIngredients.count
    }

    var styleLabel: String {
        style.isEmpty ? "Dinner" : style.capitalized
    }
}

struct RecipeIngredient: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var amount: String
    var inPantry: Bool
    var category: String

    enum CodingKeys: String, CodingKey {
        case name, amount, inPantry, category
    }

    var foodCategory: FoodCategory {
        FoodCategory(rawValue: category) ?? CategoryGuesser.guess(name)
    }
}
