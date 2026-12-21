import SwiftUI

/// How close an item is to its expiration date. Kept so callers compile; expiry is no longer read
/// (`PantryItem.daysUntilExpiry` is always nil), so every item is `.unknown` in the app.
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

    /// Nothing is flagged by date any more.
    var needsAttention: Bool { false }

    /// Short badge text. Expiry dates are not shown any more, so there is never a badge.
    var badgeText: String? { nil }

    var color: Color {
        switch self {
        case .expired: return Theme.expired
        case .today, .soon: return Theme.accentText
        case .fresh, .unknown: return Theme.inkSecondary
        }
    }

    /// Phrase used in the inventory sent to the AI. Dates are no longer sent, so there is none.
    var promptDescription: String? { nil }
}

extension Freshness {
    /// Nothing is "use first" any more: expiry dates were removed from the app.
    var isUseFirst: Bool { false }
}
