// PlanText.swift
// Kitchen Brain, direction "Pilot": the Plan tab's words and rules (screens spec section 9). Package V3b.
// Foundation only, so each rule is written once and unit-tested on Linux (eng/tests/V3b): the count line, the day
// lines, the stored-field labels (KB-15), which planned dish each day of the week shows, and the day sheet's search
// of saved recipes. The day names come from RecipeScreenText (V3a), so Plan and the recipe's day sheet agree.

import Foundation

enum PlanText {
    // MARK: - Copy (9.1, 9.2)

    static let title = "Plan"
    static let settings = "Settings"
    static let emptyDay = "Plan a dinner"
    static let saved = "Saved"
    static let fromCookbook = "From the cookbook"
    static let searchPrompt = "Search the cookbook"
    static let clearSearch = "Clear search"
    /// While `RecipeLibrary.ready()` has not returned (9.2 "Loading").
    static let looking = "Looking in the cookbook\u{2026}"
    /// DECISION: the day sheet's search found no cookbook dish (the spec has no line for it).
    static let noMatches = "Nothing in the cookbook matches that."
    static let open = "Open"
    static let swap = "Swap"
    static let unplan = "Unplan"

    /// "3 of 7 planned".
    static func countLine(planned: Int) -> String {
        "\(min(max(planned, 0), 7)) of 7 planned"
    }

    // MARK: - Days

    /// A day row's detail: "Today", "Tomorrow", else the weekday with its date, "Thursday, Dec 11" (9.1).
    static func dayLine(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        switch RecipeScreenText.dayOffset(day, from: now, calendar: calendar) {
        case 0, 1:
            return RecipeScreenText.dayTitle(day, now: now, calendar: calendar, locale: locale)
        default:
            return RecipeScreenText.dayDetail(day, calendar: calendar, locale: locale)
        }
    }

    /// The day sheet's head: "Dinner for today", "Dinner for tomorrow", "Dinner for Thursday" (9.2).
    static func sheetHead(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        "Dinner for " + inSentence(day, now: now, calendar: calendar, locale: locale)
    }

    /// An empty day as VoiceOver reads it: "Plan a dinner for today", "Plan a dinner for Thursday, Dec 11".
    static func emptyDayLabel(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        switch RecipeScreenText.dayOffset(day, from: now, calendar: calendar) {
        case 0: return "Plan a dinner for today"
        case 1: return "Plan a dinner for tomorrow"
        default: return "Plan a dinner for " + RecipeScreenText.dayDetail(day, calendar: calendar, locale: locale)
        }
    }

    // MARK: Spice-it-up night (Sous round)

    /// The household's spice-it-up night (`HouseRules.spiceDay`), on its day line: "Friday · Spice-it-up night".
    static let spiceNight = "Spice-it-up night"
    /// An empty spice-it-up night says this instead of "Plan a dinner".
    static let emptySpiceDay = "Try something new"

    static func spiceDayLine(_ dayLine: String) -> String { "\(dayLine) \u{00B7} \(spiceNight)" }

    /// An empty spice-it-up night as VoiceOver reads it: "Try something new for Friday, Dec 12. Spice-it-up night."
    static func emptySpiceDayLabel(_ day: Date, now: Date, calendar: Calendar = .current,
                                   locale: Locale = .current) -> String {
        "\(emptySpiceDay) for \(inSentence(day, now: now, calendar: calendar, locale: locale)). \(spiceNight)."
    }

    /// A saved recipe in the day sheet that already has another day: "Planned for Friday". A meta line, no full stop.
    static func plannedOn(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        "Planned for " + inSentence(day, now: now, calendar: calendar, locale: locale)
    }

    /// "today", "tomorrow", else the weekday ("Thursday").
    private static func inSentence(_ day: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        switch RecipeScreenText.dayOffset(day, from: now, calendar: calendar) {
        case 0: return "today"
        case 1: return "tomorrow"
        default: return RecipeScreenText.dayTitle(day, now: now, calendar: calendar, locale: locale)
        }
    }

    // MARK: - Stored-field labels (KB-15)

    /// What kind of dish a saved recipe is, from its stored fields only (never `recipe.draft`, which decodes the
    /// ingredient JSON): the cuisine, else the style capitalised, else "Dinner".
    static func kindLabel(cuisine: String, style: String) -> String {
        let cuisine = cuisine.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cuisine.isEmpty { return cuisine }
        let style = style.trimmingCharacters(in: .whitespacesAndNewlines)
        return style.isEmpty ? "Dinner" : style.capitalized
    }

    /// A saved card's tag: its time ("25 min"); nil for a dish without one.
    static func timeTag(minutes: Int) -> String? {
        minutes > 0 ? PollMessages.duration(minutes: minutes) : nil
    }

    // MARK: - The week

    /// Which of `days` a plan date falls on; nil outside them.
    static func dayIndex(of date: Date, in days: [Date], calendar: Calendar = .current) -> Int? {
        days.firstIndex { calendar.isDate($0, inSameDayAs: date) }
    }

    /// For each of `days`, the index into `planned` of the dish that day shows: the one saved last when a day holds
    /// two (plans made before one dinner a day). Plans outside the days are left out.
    static func slots(days: [Date], planned: [(day: Date, created: Date)], calendar: Calendar = .current) -> [Int?] {
        var slots = [Int?](repeating: nil, count: days.count)
        for (index, plan) in planned.enumerated() {
            guard let day = dayIndex(of: plan.day, in: days, calendar: calendar) else { continue }
            if let current = slots[day], planned[current].created > plan.created { continue }
            slots[day] = index
        }
        return slots
    }

    // MARK: - The day sheet's saved search

    /// True when every word of `query` is in `title`, case and accents ignored. An empty query matches every title.
    static func matches(title: String, query: String) -> Bool {
        let words = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return words.allSatisfy { title.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
