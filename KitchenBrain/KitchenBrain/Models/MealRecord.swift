import Foundation

/// How a cooked dinner went ("Loved it", "Fine", "Not again").
enum MealRating: String, Codable, Sendable {
    case loved, fine, notAgain
}

/// One "We cooked this", kept in MealHistory.json (spec (c4)).
struct MealRecord: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var title: String
    var cookedOn: Date
    var rating: MealRating?
    var pollID: UUID?

    init(id: UUID = UUID(), title: String, cookedOn: Date = Date(), rating: MealRating? = nil, pollID: UUID? = nil) {
        self.id = id
        self.title = title
        self.cookedOn = cookedOn
        self.rating = rating
        self.pollID = pollID
    }
}

/// What the cooking history says, as plain functions of the records (Foundation-only, tested on Linux).
/// Titles are compared trimmed and case-insensitively; each answer keeps the spelling of the newest record.
enum MealLog {
    /// Distinct titles cooked within `days` days before `now`, newest first.
    static func recentTitles(_ records: [MealRecord], days: Int, now: Date) -> [String] {
        let start = cutoff(days: days, before: now)
        var seen = Set<String>()
        var titles: [String] = []
        for index in newestFirst(records) where records[index].cookedOn >= start {
            let record = records[index]
            if seen.insert(key(record.title)).inserted {
                titles.append(record.title)
            }
        }
        return titles
    }

    /// Titles whose newest rating is `.notAgain` (a later `.loved` or `.fine` for the same title lifts it).
    static func notAgainTitles(_ records: [MealRecord]) -> [String] {
        newestRated(records).filter { $0.rating == .notAgain }.map(\.title)
    }

    /// Whole calendar days since `title` was last cooked (case-insensitive); nil if never.
    static func daysSinceCooked(_ title: String, in records: [MealRecord], now: Date) -> Int? {
        let wanted = key(title)
        var last: Date? = nil
        for record in records where key(record.title) == wanted {
            if last.map({ record.cookedOn > $0 }) ?? true {
                last = record.cookedOn
            }
        }
        guard let last else { return nil }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)).day ?? 0
        return max(days, 0)
    }

    /// Distinct titles whose newest rating is `.loved` and was cooked within `days` days before `now`, newest first.
    static func lovedTitles(_ records: [MealRecord], days: Int, now: Date) -> [String] {
        let start = cutoff(days: days, before: now)
        return newestRated(records).filter { $0.rating == .loved && $0.cookedOn >= start }.map(\.title)
    }

    // MARK: - Private

    private static func key(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// `days` calendar days before `now` (never later than `now`).
    private static func cutoff(days: Int, before now: Date) -> Date {
        let days = max(days, 0)
        return Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now.addingTimeInterval(-Double(days) * 86_400)
    }

    /// Indices of `records`, newest cooking date first; for equal dates the record added later counts as newer.
    private static func newestFirst(_ records: [MealRecord]) -> [Int] {
        records.indices.sorted { lhs, rhs in
            records[lhs].cookedOn != records[rhs].cookedOn ? records[lhs].cookedOn > records[rhs].cookedOn : lhs > rhs
        }
    }

    /// For each title, its newest rated record (the rating that counts now), newest first.
    private static func newestRated(_ records: [MealRecord]) -> [MealRecord] {
        var seen = Set<String>()
        var result: [MealRecord] = []
        for index in newestFirst(records) where records[index].rating != nil {
            let record = records[index]
            if seen.insert(key(record.title)).inserted {
                result.append(record)
            }
        }
        return result
    }
}
