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
    var cuisine: String = ""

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
        self.cuisine = draft.cuisine ?? ""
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
            estimatedCost: estimatedCost,
            cuisine: cuisine.isEmpty ? nil : cuisine,
            origin: .saved
        )
    }
}

// `RecipeDraft` and `RecipeIngredient` moved to Models/RecipeDraft.swift.

extension Recipe {
    /// KB-17: clears `plannedFor` on every recipe planned for a day before today. Returns how many changed. Does not save.
    /// Fetches with `#Predicate<Recipe> { $0.plannedFor != nil }` and compares `plannedFor < Calendar.current.startOfDay(for: now)`
    /// in memory (a predicate comparing an optional Date is a known iOS 17.x crash).
    @discardableResult
    static func clearPastPlans(in context: ModelContext, now: Date = .now) -> Int {
        let planned = FetchDescriptor<Recipe>(predicate: #Predicate<Recipe> { $0.plannedFor != nil })
        guard let recipes = try? context.fetch(planned) else { return 0 }
        let today = Calendar.current.startOfDay(for: now)
        var cleared = 0
        for recipe in recipes {
            if let day = recipe.plannedFor, day < today {
                recipe.plannedFor = nil
                cleared += 1
            }
        }
        return cleared
    }
}
