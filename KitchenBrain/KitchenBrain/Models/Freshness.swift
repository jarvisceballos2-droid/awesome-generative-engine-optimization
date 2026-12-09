import SwiftUI

/// How close an item is to its expiration date.
enum Freshness: Equatable {
    case expired(daysAgo: Int)
    case today
    case soon(daysLeft: Int)
    case fresh(daysLeft: Int)
    case unknown

    init(daysLeft: Int?) {
        guard let days = daysLeft else {
            self = .unknown
            return
        }
        if days < 0 {
            self = .expired(daysAgo: -days)
        } else if days == 0 {
            self = .today
        } else if days <= 3 {
            self = .soon(daysLeft: days)
        } else {
            self = .fresh(daysLeft: days)
        }
    }

    var needsAttention: Bool {
        switch self {
        case .expired, .today, .soon:
            return true
        case .fresh, .unknown:
            return false
        }
    }

    /// Short badge text, or nil when there is nothing worth showing.
    var badgeText: String? {
        switch self {
        case .expired:
            return "Expired"
        case .today:
            return "Today"
        case .soon(let days):
            return days == 1 ? "1 day" : "\(days) days"
        case .fresh(let days):
            return days > 30 ? nil : "\(days)d"
        case .unknown:
            return nil
        }
    }

    var color: Color {
        switch self {
        case .expired: return Theme.expired
        case .today, .soon: return Theme.accentText
        case .fresh, .unknown: return Theme.inkSecondary
        }
    }

    /// Phrase used in the inventory sent to the AI. Past-date food stays in the inventory (the date is often a
    /// guess and the cook decides), but the AI is told not to plan around it (KB-11).
    var promptDescription: String? {
        switch self {
        case .expired:
            return "past its date: check it before using; do not plan around it"
        case .today:
            return "expires today"
        case .soon(let days), .fresh(let days):
            return days == 1 ? "expires tomorrow" : "expires in \(days) days"
        case .unknown:
            return nil
        }
    }
}

extension Freshness {
    /// KB-11: true for `.today` and `.soon` only. Expired food is never "use first".
    var isUseFirst: Bool {
        switch self {
        case .today, .soon:
            return true
        case .expired, .fresh, .unknown:
            return false
        }
    }
}
