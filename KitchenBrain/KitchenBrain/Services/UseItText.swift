import Foundation

/// The one optional daily reminder (00-brief.md:77), off by default; scheduled by `UseItReminder` (Apple-only).
/// Foundation-only.
enum UseItText {
    /// UserDefaults key for the Settings toggle; absent = off.
    static let settingKey = "useItReminderOn"
    /// Local time of day the reminder fires.
    static let hour = 16

    /// The Settings toggle; false when never set.
    static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: settingKey)
    }

    /// Nil when no item has `daysLeft` 0 or 1. Otherwise "Use these before they turn: <names>." with those items,
    /// soonest first, written by the (g5) sentence-name rule and joined "a", "a and b", "a, b and c"; more than three
    /// → "a, b, c and N more" (five items: "Use these before they turn: kale, milk, eggs and 2 more."). `now` is
    /// reserved for wording by day and unused today.
    static func message(expiring: [ExpiringItem], now: Date) -> String? {
        // Soonest first; items with the same days left keep their order.
        let due = expiring.enumerated()
            .filter { $0.element.daysLeft == 0 || $0.element.daysLeft == 1 }
            .sorted { ($0.element.daysLeft, $0.offset) < ($1.element.daysLeft, $1.offset) }
        var names: [String] = []
        var seen = Set<String>()
        for entry in due {
            let name = sentenceName(entry.element.name)
            // Two rows of the same food (say, two cartons of milk) are named once.
            guard !name.isEmpty, seen.insert(name.lowercased()).inserted else { continue }
            names.append(name)
        }
        guard !names.isEmpty else { return nil }
        return "Use these before they turn: \(joined(names))."
    }

    /// "a", "a and b", "a, b and c"; more than three: "a, b, c and N more".
    private static func joined(_ names: [String]) -> String {
        switch names.count {
        case 1:
            return names[0]
        case 2:
            return "\(names[0]) and \(names[1])"
        case 3:
            return "\(names[0]), \(names[1]) and \(names[2])"
        default:
            return "\(names[0]), \(names[1]), \(names[2]) and \(names.count - 3) more"
        }
    }

    /// The (g5) sentence-name rule: cut at the first comma or opening parenthesis, trimmed, the first letter lowercased
    /// unless the second letter is uppercase ("Beef stock" → "beef stock", "Gruyère cheese, grated" → "gruyère cheese",
    /// "BBQ sauce" stays).
    private static func sentenceName(_ name: String) -> String {
        var text = Substring(name)
        if let cut = text.firstIndex(where: { $0 == "," || $0 == "(" }) {
            text = text[..<cut]
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "" }
        let rest = trimmed.dropFirst()
        if let second = rest.first, second.isUppercase {
            return trimmed
        }
        return first.lowercased() + rest
    }
}
