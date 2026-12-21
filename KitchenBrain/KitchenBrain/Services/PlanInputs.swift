import Foundation

/// Everything Tonight plans from, captured at once so the work can run off the main thread.
struct PlanInputs: Sendable {
    var inventory: String
    /// Every kitchen item, past-date items included (KB-11: they still count as on hand).
    var pantryNames: [String]
    /// Kitchen items with 0–3 days left, soonest first. Never expired items (KB-11).
    var expiringNames: [String]
    var household: Household
    var mealType: MealType
    var preferences: String
    var prioritizeExpiring: Bool
    var count: Int
    // New, all defaulted so TonightView.swift:402-413 compiles unchanged:
    /// `MealLog.recentTitles(…, days: 14, …)`.
    var recentTitles: [String] = []
    /// `MealLog.notAgainTitles(…)`.
    var notAgainTitles: [String] = []
    var now: Date = Date()
    /// `MealLog.lovedTitles(…, days: 60, …)`.
    var lovedTitles: [String] = []

    /// Unchanged signature. "Sous" round: the household's "on repeat" staples join `lovedTitles` (their cookbook
    /// titles), except on the spice-it-up night: then a `.mix` mood becomes `.explore`, the staples are left out and
    /// `isSpiceNight` is set for the AI prompt. The day is `now`.
    /// Adds: `maxMinutes` = `household.rules.weeknightMinutes` when `now` is Monday–Thursday
    /// (Calendar.current) and `mealType == .dinner`; `likedCuisines` = `household.rules.cuisines`; `recentTitles`;
    /// `notAgainTitles`; `lovedTitles`.
    func request(mood: CookingMood, avoiding titles: [String]) -> RecipeRequest {
        let spiceNight = mealType == .dinner && household.rules.isSpiceNight(now)
        let mood: CookingMood = spiceNight && mood == .mix ? .explore : mood
        var request = RecipeRequest(
            mealType: mealType,
            preferences: preferences,
            prioritizeExpiring: prioritizeExpiring,
            count: count,
            pantryNames: pantryNames,
            expiringNames: expiringNames,
            avoidTitles: titles,
            mood: mood
        )
        // Calendar weekday: 1 = Sunday, 2 = Monday … 5 = Thursday, 7 = Saturday.
        let weekday = Calendar.current.component(.weekday, from: now)
        if mealType == .dinner, (2...5).contains(weekday) {
            request.maxMinutes = household.rules.weeknightMinutes
        }
        request.likedCuisines = household.rules.cuisines
        request.recentTitles = recentTitles
        request.notAgainTitles = notAgainTitles
        request.lovedTitles = lovedTitles
        request.isSpiceNight = spiceNight
        if !spiceNight {
            let known = Set(lovedTitles.map { $0.lowercased() })
            let staples = RotationStaples.cookbookTitles(for: household.rules.rotation)
                .filter { !known.contains($0.lowercased()) }
            request.lovedTitles += staples
            request.rotationTitles = staples
        }
        return request
    }

    /// Changes whenever the cookbook answer could change: kitchen names, expiring names, household JSON, meal,
    /// preferences, the use-first switch, history titles and the calendar day.
    var signature: String {
        let day = Calendar.current.dateComponents([.year, .month, .day], from: now)
        let parts: [String] = [
            pantryNames.joined(separator: "\u{1E}"),
            expiringNames.joined(separator: "\u{1E}"),
            household.rawValue,
            mealType.rawValue,
            preferences,
            prioritizeExpiring ? "1" : "0",
            recentTitles.joined(separator: "\u{1E}"),
            notAgainTitles.joined(separator: "\u{1E}"),
            lovedTitles.joined(separator: "\u{1E}"),
            "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)",
        ]
        return parts.joined(separator: "\u{1F}")
    }
}
