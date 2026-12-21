// RotationText.swift
// Kitchen Brain, "Sous" round: every word on "What's on repeat at your house?" (RotationSetupView), the first run's
// step 4 and the Settings page. Foundation only. Apostrophes are typographic, as in SetupText.

import Foundation

enum RotationText {
    static let title = "What\u{2019}s on repeat at your house?"
    static let subtitle = "Pick the easy ones you make all the time."
    static let spiceHead = "Spice it up?"
    static let spiceDetail = "Pick a night and I\u{2019}ll suggest something new."
    static let noThanks = "No thanks"
    static let continueKey = "Continue"
    static let doneKey = "Done"
    static let settingsBack = "Settings"
    /// Settings' middle title on the page.
    static let settingsTitle = "On repeat"
    /// VoiceOver: the grid is a group.
    static let gridLabel = "Everyday dinners"
    static let pickedHint = "Double tap to take it off the list."
    static let unpickedHint = "Double tap to add it."

    /// Under the grid: "4 picked. I'll suggest these often." / nothing when none is picked.
    static func pickedLine(_ count: Int) -> String? {
        switch count {
        case 0: return nil
        case 1: return "1 picked. I\u{2019}ll suggest it often."
        default: return "\(count) picked. I\u{2019}ll suggest these often."
        }
    }

    /// The day chips, Monday first: (Calendar weekday, short label). Weekday 1 is Sunday.
    static let dayChoices: [(weekday: Int, label: String)] = [
        (2, "Mon"), (3, "Tue"), (4, "Wed"), (5, "Thu"), (6, "Fri"), (7, "Sat"), (1, "Sun"),
    ]

    /// The spice line once a night is picked: "Friday is spice-it-up night."
    static func spiceLine(_ dayName: String) -> String { "\(dayName) is spice-it-up night." }

    /// Settings' row detail: "Tacos, Pizza night + 2 · Fridays" / "Nothing picked yet".
    static func summary(staples: [String], spiceDay: String?) -> String {
        var parts: [String] = []
        if !staples.isEmpty {
            let shown = staples.prefix(2).joined(separator: ", ")
            parts.append(staples.count > 2 ? "\(shown) + \(staples.count - 2)" : shown)
        }
        if let spiceDay { parts.append("Spice night \(spiceDay)") }
        return parts.isEmpty ? "Nothing picked yet" : parts.joined(separator: " \u{00B7} ")
    }
}
