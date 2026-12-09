import Foundation

// Foundation-only rules for animations, haptics and celebrations (spec (f6)). The SwiftUI side is Services/Effects.swift.

/// The one "Animations and haptics" setting and its fixed values.
enum Effects {
    static let settingKey = "effectsOn"

    /// The setting; true when never set.
    static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: settingKey) == nil ? true : defaults.bool(forKey: settingKey)
    }

    /// Pressed buttons and cards scale to this.
    static let pressScale = 0.97
    /// Lists reveal one row after another, 40 ms apart, for the first 6 rows only.
    static func staggerDelay(index: Int) -> Double {
        Double(min(max(index, 0), 5)) * 0.04
    }
}

/// The haptics of 00-brief.md:110-114. Scrolling, tab changes, navigation and screens appearing get none.
enum Haptic: String, CaseIterable, Sendable {
    /// The primary actions "Cook this" and "Send": medium impact.
    case primary
    /// A chip, a mood or a servings choice: selection.
    case selection
    /// A vote, a reaction, a grocery tick: light impact.
    case light
    /// A finished scan, and every celebration: success.
    case success
    /// A failed scan or a failed key test: error.
    case error
}

/// Moments that earn a short celebration (motion and a success haptic), each limited (spec (f) "Effects").
enum Celebration: String, CaseIterable, Sendable {
    /// The first saved scan, once ever.
    case firstScan
    /// Every decided poll.
    case pollDecided
    /// A week fully planned: every one of the 7 days the Plan tab shows (today and the next 6) has a planned dinner.
    /// Once per Calendar.current week of year.
    case weekPlanned

    /// UserDefaults keys (spec (c4)): "celebration.firstScan" (Bool) and "celebration.weekPlanned"
    /// (String "<yearForWeekOfYear>-<weekOfYear>").
    private static let firstScanKey = "celebration.firstScan"
    private static let weekPlannedKey = "celebration.weekPlanned"

    /// False when effects are off or the limit is used.
    func shouldCelebrate(now: Date = Date(), defaults: UserDefaults = .standard) -> Bool {
        guard Effects.isOn(defaults) else { return false }
        switch self {
        case .firstScan:
            return !defaults.bool(forKey: Self.firstScanKey)
        case .pollDecided:
            return true
        case .weekPlanned:
            return defaults.string(forKey: Self.weekPlannedKey) != Self.weekStamp(for: now)
        }
    }

    func markCelebrated(now: Date = Date(), defaults: UserDefaults = .standard) {
        switch self {
        case .firstScan:
            defaults.set(true, forKey: Self.firstScanKey)
        case .pollDecided:
            break
        case .weekPlanned:
            defaults.set(Self.weekStamp(for: now), forKey: Self.weekPlannedKey)
        }
    }

    /// For `weekPlanned`: true when each of the 7 days from the start of `now`'s day (today and the next 6, as
    /// PlanView.swift:18-21 lists them) holds at least one of `plannedDates`. Dates outside those days are ignored.
    static func isWeekFullyPlanned(_ plannedDates: [Date], now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        guard days.count == 7 else { return false }
        return days.allSatisfy { day in
            plannedDates.contains { calendar.isDate($0, inSameDayAs: day) }
        }
    }

    /// "<yearForWeekOfYear>-<weekOfYear>" in Calendar.current.
    private static func weekStamp(for date: Date) -> String {
        let parts = Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(parts.yearForWeekOfYear ?? 0)-\(parts.weekOfYear ?? 0)"
    }
}
