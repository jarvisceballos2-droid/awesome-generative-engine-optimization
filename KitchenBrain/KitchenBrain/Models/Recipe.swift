import Foundation
import SwiftData

/// A recipe the user chose to keep.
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
            usesExpiring: [],
            ingredients: ingredients,
            steps: steps,
            tip: tip
        )
    }
}

/// A recipe as Claude returns it, before (or without) being saved.
struct RecipeDraft: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var summary: String
    var minutes: Int
    var servings: Int
    var difficulty: String
    var usesExpiring: [String]
    var ingredients: [RecipeIngredient]
    var steps: [String]
    var tip: String

    enum CodingKeys: String, CodingKey {
        case title, summary, minutes, servings, difficulty, usesExpiring, ingredients, steps, tip
    }

    var missingIngredients: [RecipeIngredient] {
        ingredients.filter { !$0.inPantry }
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
