// PlanSuggestions.swift
// Kitchen Brain, CEO round, package Plan: dinners suggested by members who are not the admin. Only the admin changes
// the plan; anyone else picks a dish for a day and it lands here, under "Suggestions" on the Plan tab, until the
// admin plans it ("Plan it") or lets it go ("Not this time"). The admin can also put suggestions to a vote.
//
// Kept on this phone as JSON in UserDefaults ("planSuggestionsV1"), like the household. When iCloud sharing arrives
// (CloudKitHouseholdSync.swift), suggestions move into the shared zone with the polls.

import Foundation
import Observation

/// One suggested dinner.
struct PlanSuggestion: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    /// The dish as it would be planned.
    var draft: RecipeDraft
    /// True when it came from the saved recipes: planning it moves that recipe instead of adding a copy.
    var fromSaved: Bool = false
    var byID: UUID
    var byName: String
    /// The day it was suggested for; nil = any day.
    var day: Date?
    var createdAt = Date()
}

@MainActor
@Observable
final class PlanSuggestionStore {
    static let shared = PlanSuggestionStore()
    static let storageKey = "planSuggestionsV1"
    /// Older suggestions than this are dropped on load.
    private static let keepDays = 14
    private static let limit = 30

    private(set) var items: [PlanSuggestion] = []

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let now = Date()
        let cutoff = Calendar.current.date(byAdding: .day, value: -Self.keepDays, to: now) ?? now
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode([PlanSuggestion].self, from: data) {
            items = saved.filter { $0.createdAt >= cutoff }
        }
    }

    /// Newest first. The same dish from the same person for the same day replaces the older one.
    func add(_ suggestion: PlanSuggestion) {
        let calendar = Calendar.current
        items.removeAll { old in
            old.byID == suggestion.byID
                && old.draft.title.caseInsensitiveCompare(suggestion.draft.title) == .orderedSame
                && Self.sameDay(old.day, suggestion.day, calendar: calendar)
        }
        items.insert(suggestion, at: 0)
        if items.count > Self.limit { items = Array(items.prefix(Self.limit)) }
        save()
    }

    func remove(_ id: UUID) {
        let before = items.count
        items.removeAll { $0.id == id }
        if items.count != before { save() }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    private static func sameDay(_ a: Date?, _ b: Date?, calendar: Calendar) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (x?, y?): return calendar.isDate(x, inSameDayAs: y)
        default: return false
        }
    }
}
