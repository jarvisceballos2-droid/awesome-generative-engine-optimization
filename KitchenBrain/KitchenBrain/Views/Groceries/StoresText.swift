// StoresText.swift
// Kitchen Brain, CEO round, package Groceries: the words for "Where do you shop?", shared by the first-run step
// (ShopsSetupView), Settings → Shopping (SettingsShoppingSection) and the trip's "Change" sheet. Foundation only.
//
// The stores and the area live in `ShoppingPrefs` (Services/ShoppingPrefs.swift). Stores the app cannot price (typed
// under "Other stores") are kept on their own key, `otherKey`, as plain text.

import Foundation

enum StoresText {
    // MARK: - Copy

    static let setupTitle = "Where do you shop?"
    static let setupSubtitle = "I\u{2019}ll compare prices at these stores when you go shopping."
    static let storesHead = "Stores"
    static let storesDetail = "Pick every store you shop at."
    static let noneNote = "With none picked, I\u{2019}ll compare Target, Whole Foods, Amazon Fresh, Aldi and Publix."
    static let otherHead = "Other stores"
    static let otherPlaceholder = "Like a local market"
    static let otherNote = "Prices are compared at the stores picked above."
    static let areaHead = "Where"
    static let areaDetail = "Prices and stock are checked for stores near here."
    static let cityLabel = "City and state"
    static let cityPlaceholder = "Aventura, FL"
    static let zipLabel = "ZIP code"
    static let zipPlaceholder = "33180"
    static let done = "Done"
    static let settingsHead = "Shopping"
    static let storesRow = "Stores"
    static let areaRow = "Area"
    static let settingsNote = "Used for the price check when you go shopping."
    static let notSet = "Not set"

    /// UserDefaults key for the stores typed under "Other stores" (plain text, comma separated as typed).
    static let otherKey = "shoppingOtherStores"

    // MARK: - Values

    /// Settings' "Stores" value: "Target, Whole Foods, Aldi and Publix, plus Joe's Market"; the defaults' names when
    /// none is picked.
    static func storesValue(_ prefs: ShoppingPrefs, other: String) -> String {
        let names = prefs.activeStores.map(\.name)
        let base = GroceryTripText.listed(names)
        let extra = cleanOther(other)
        return extra.isEmpty ? base : "\(base), plus \(extra)"
    }

    /// Settings' "Area" value: "Aventura, FL 33180", or "Not set".
    static func areaValue(_ prefs: ShoppingPrefs) -> String {
        let line = prefs.areaLine
        return line.isEmpty ? notSet : line
    }

    /// The ZIP field keeps digits only, at most five.
    static func cleanZip(_ text: String) -> String {
        String(text.filter { $0.isASCII && $0.isNumber }.prefix(5))
    }

    /// The other stores as typed, trimmed, with blank pieces dropped: " Joe's , ,Fresh Market" → "Joe's, Fresh Market".
    static func cleanOther(_ text: String) -> String {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    /// The prefs as they are saved: area trimmed, ZIP cleaned.
    static func cleaned(_ prefs: ShoppingPrefs) -> ShoppingPrefs {
        var copy = prefs
        copy.area = prefs.area.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.zip = cleanZip(prefs.zip)
        return copy
    }
}
