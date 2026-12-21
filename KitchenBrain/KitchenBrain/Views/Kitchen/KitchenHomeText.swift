// KitchenHomeText.swift
// Kitchen Brain: the words of the Kitchen home (CEO round). The welcome header over the fridge photo, the Fridge ·
// Freezer · Pantry tabs, the "Type what's missing" field, the confirm step, the types-and-brands picker and the item
// editor's new fields. Foundation only, so the rules here can be tested on Linux.

import Foundation

enum KitchenHomeText {
    // MARK: Welcome header

    static let welcome = "Your kitchen"

    /// The photo band's title: "15 things in your kitchen", "1 thing in your kitchen", or "Your kitchen" when empty.
    static func headline(count: Int) -> String {
        switch count {
        case 0: return welcome
        case 1: return "1 thing in your kitchen"
        default: return "\(count) things in your kitchen"
        }
    }

    /// Under the title when everything is checked.
    static let upToDate = "Take photos any time to keep it up to date."
    /// The fridge photo in Assets.xcassets (the same one the scan's sample uses). The lead may swap the picture.
    static let photoAsset = "scan-sample-fridge"
    static let scanKey = "Scan the fridge"
    static let scanHint = "Take photos of your fridge, freezer and pantry"
    static let emptyStatus = "Nothing here yet. Scan the fridge or type what you have."

    /// "32 things · 4 to check". A part with 0 is left out. `useSoon` and `pastDate` are no longer shown (expiry
    /// dates were removed); the parameters stay so callers compile.
    static func status(count: Int, useSoon: Int, pastDate: Int, toCheck: Int) -> String {
        guard count > 0 else { return emptyStatus }
        // The count is the title now (`headline`), so the line under it says what to do next.
        return toCheck > 0 ? "\(toCheck) to check" : upToDate
    }

    // MARK: Tabs

    static func tabTitle(_ place: StorageLocation) -> String {
        switch place {
        case .fridge: return "Fridge"
        case .freezer: return "Freezer"
        case .pantry, .counter: return "Pantry"
        }
    }

    /// "the fridge", "the freezer", "the pantry".
    static func placeName(_ place: StorageLocation) -> String {
        "the " + tabTitle(place).lowercased()
    }

    /// VoiceOver: "Fridge, 12 things".
    static func spokenTab(_ place: StorageLocation, count: Int) -> String {
        "\(tabTitle(place)), \(count == 1 ? "1 thing" : "\(count) things")"
    }

    static func emptyTab(_ place: StorageLocation) -> String {
        "Nothing in \(placeName(place)) yet. Type it above, or scan it."
    }

    static func noMatch(_ text: String) -> String {
        "No \u{201C}\(text)\u{201D} in here."
    }

    /// "Also in the pantry: Rice, Rice noodles."
    static func alsoIn(_ place: StorageLocation, names: [String]) -> String {
        "Also in \(placeName(place)): \(names.joined(separator: ", "))."
    }

    // MARK: Type what's missing

    static let fieldTitle = "Type what\u{2019}s missing"
    static let fieldPrompt = "Type what\u{2019}s missing, or search"
    static let fieldHint = "Adds it to this list. Like 2 lb chicken thighs."
    static let clearField = "Clear"
    static let missedTitle = "The scan missed something?"
    static let missedDetail = "Type it here, like \u{201C}2 lb chicken thighs\u{201D}."
    static let missedKey = "Type it in"

    /// The add row: "Add “2 lb chicken thighs”".
    static func addRow(_ text: String) -> String { "Add \u{201C}\(text)\u{201D}" }

    /// The add row while what is typed already matches kitchen items: "Add another milk".
    static func addAnother(_ name: String) -> String { "Add another \(KitchenText.sentenceName(name))" }

    /// Under the add row: "to the fridge", or for a generic item "Pick the type and brand".
    static func addRowDetail(_ place: StorageLocation, picksType: Bool) -> String {
        picksType ? "Pick the type and brand, then it goes in \(placeName(place))" : "To \(placeName(place))"
    }

    /// "Added chicken thighs to the fridge."
    static func added(_ name: String, to place: StorageLocation) -> String {
        "Added \(KitchenText.sentenceName(name)) to \(placeName(place))."
    }

    // MARK: Confirm step

    static let confirmTitle = "Is this right?"
    /// The Kitchen home's one-row confirm step: "6 to check".
    static func toCheckCount(_ count: Int) -> String { "\(count) to check" }
    static let confirmDetail = "The scan added these. A quick yes keeps your kitchen exact."
    static let confirmYes = "Yes"
    static let confirmFix = "Fix"
    static let confirmAll = "All right"
    static func confirmMore(_ count: Int) -> String { "and \(count) more" }
    static func spokenConfirm(_ name: String) -> String { "Yes, \(KitchenText.sentenceName(name)) is right" }
    static func spokenFix(_ name: String) -> String { "Fix \(KitchenText.sentenceName(name))" }
    static func confirmedToast(_ count: Int) -> String {
        count == 1 ? "Checked. Thanks." : "Checked \(count) things. Thanks."
    }

    // MARK: Calories and the last price on a row

    /// "140 cal each", else "403 cal per 100 g", else "".
    static func calories(perUnit: Double?, per100g: Double?) -> String {
        if let perUnit, perUnit.isFinite, perUnit > 0 { return "\(Int(perUnit.rounded())) cal each" }
        if let per100g, per100g.isFinite, per100g > 0 { return "\(Int(per100g.rounded())) cal per 100 g" }
        return ""
    }

    /// "$3.49 at Publix", "$3.49", or "" when no price is known. A saved store id ("wholeFoods") reads as its name.
    static func lastPrice(_ price: Double?, store: String) -> String {
        guard let price, price.isFinite, price > 0 else { return "" }
        let money = price.formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")))
        let trimmed = store.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return money }
        return "\(money) at \(GroceryStore(loose: trimmed)?.name ?? trimmed)"
    }

    /// A kitchen row's second line: "Tillamook · Medium cheddar · 110 cal each · $4.29 at Publix", leaving out what
    /// is not known.
    static func rowDetail(brandLine: String, calories: String, price: String) -> String {
        [brandLine, calories, price].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
    }

    // MARK: Types and brands

    /// "Which cheese?"
    static func pickerTitle(_ name: String) -> String { "Which \(KitchenText.sentenceName(name))?" }
    static let pickerDetail = "Pick the type and the brand, so prices and calories are right."
    static let typeLabel = "Type"
    static let brandLabel = "Brand"
    static let amountLabel = "Amount"
    static let otherBrand = "Other"
    static let otherBrandPrompt = "Brand, like Tillamook"
    static let checking = "Looking for more types and brands near you\u{2026}"
    static let noOptions = "No list for this one. Type the brand and the type if you know them."
    static func addTo(_ place: StorageLocation) -> String { "Add to \(placeName(place))" }
    static let useThis = "Use this"
    static let addToList = "Add to the list"
    static func justPlain(_ name: String) -> String { "Just \(KitchenText.sentenceName(name))" }

    /// A brand's line: "Target, Publix · Budget · Target's brand".
    static func brandDetail(stores: [String], tier: String, note: String) -> String {
        var parts: [String] = []
        if !stores.isEmpty { parts.append(stores.joined(separator: ", ")) }
        let tierWord: String
        switch tier.lowercased() {
        case "budget": tierWord = "Budget"
        case "premium": tierWord = "Premium"
        case "mid": tierWord = "Mid-price"
        default: tierWord = ""
        }
        if !tierWord.isEmpty { parts.append(tierWord) }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
        return parts.joined(separator: " \u{00B7} ")
    }

    /// A type's line: "Melts well; pizza, lasagna. · 8 oz bag · 300 cal per 100 g".
    static func varietyDetail(detail: String, unit: String, calories100g: Double?, caloriesUnit: Double?) -> String {
        var parts: [String] = []
        let d = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !d.isEmpty { parts.append(d) }
        let u = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        if !u.isEmpty { parts.append(u) }
        if let c = caloriesUnit { parts.append("\(Int(c.rounded())) cal each") }
        else if let c = calories100g { parts.append("\(Int(c.rounded())) cal per 100 g") }
        return parts.joined(separator: " \u{00B7} ")
    }

    // MARK: Item editor (new fields)

    static let brandTypeLabel = "Brand and type"
    static let brandPrompt = "Brand, like Vital Farms"
    static let varietyPrompt = "Type, like large brown eggs"
    static let showTypes = "Show types and brands"
    static let caloriesLabel = "Calories"
    static let perItemPrompt = "Per item"
    static let per100Prompt = "Per 100 g"
    static let perItemTitle = "Calories per item"
    static let per100Title = "Calories per 100 grams"
    static let priceLabel = "Last price"
    static let pricePrompt = "$0.00"
    static let priceTitle = "Last price in dollars"
    static let storeLabel = "Bought at"
    static let toCheckTag = "Check"

    // MARK: Numbers typed in

    /// "3.49", "$3.49", "3,49", " 140 " → a number; blank, 0 or not a number → nil.
    static func number(_ text: String) -> Double? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(cleaned), value.isFinite, value > 0 else { return nil }
        return value
    }

    /// A number for a field: 3.5 → "3.5", 140 → "140", nil → "".
    static func field(_ value: Double?) -> String {
        guard let value, value.isFinite, value > 0 else { return "" }
        return value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}
