import Foundation

/// What a plan, an ask or an AI request is for. Moved here from KitchenAI.swift.
struct RecipeRequest: Sendable {
    var mealType: MealType
    var preferences: String
    var prioritizeExpiring: Bool
    var count = 3
    /// Names of everything in the kitchen, expired items included (KB-11: a date is often a guess, so food past it
    /// still counts as on hand and the cook decides with "Still good" or "Toss").
    var pantryNames: [String] = []
    /// Close to its date (0–3 days left), soonest first. Never expired items.
    var expiringNames: [String] = []
    /// Titles already shown, so "more ideas" never repeats one.
    var avoidTitles: [String] = []
    /// Family favorites, something new, gourmet, or a mix.
    var mood: CookingMood = .mix
    // New:
    /// Time cap in minutes (weeknight cap or "Ready by"); nil = none. Relaxed before the meal type is.
    var maxMinutes: Int? = nil
    /// Cooked in the last 14 days: ranked lower.
    var recentTitles: [String] = []
    /// Rated "Not again": never suggested, only found by name.
    var notAgainTitles: [String] = []
    /// `HouseRules.cuisines`: ranking only.
    var likedCuisines: [String] = []
    /// Only dishes every member can eat unchanged.
    var everyoneUnchanged = false
    /// Kitchen item names the dish must use ("Use the kale").
    var mustUse: [String] = []
    /// Rated "Loved it" in the last 60 days: +2 in the score.
    var lovedTitles: [String] = []
    /// The household's spice-it-up night ("Sous" round): suggest something new to them that is still weeknight-easy.
    var isSpiceNight = false
    /// The cookbook titles behind the household's "on repeat" staples that were added to `lovedTitles` (so the
    /// cookbook boosts them); kept apart so prompts don't call them "rated Loved".
    var rotationTitles: [String] = []
}
