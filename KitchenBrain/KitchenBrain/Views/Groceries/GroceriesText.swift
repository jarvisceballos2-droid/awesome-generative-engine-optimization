// GroceriesText.swift
// Kitchen Brain, direction "Pilot": the Groceries tab's words and rules (screens spec section 10). Package V3b.
// Foundation only, so each rule is written once and unit-tested on Linux (eng/tests/V3b): the budget line and meter,
// the aisle names, running low and its reasons, what a put-away item becomes in the kitchen (KB-21), the share text,
// the budget field, and the toasts.

import Foundation

enum GroceriesText {
    // MARK: - Copy (10)

    static let title = "Groceries"
    static let settings = "Settings"
    static let shareList = "Share list"
    static let change = "Change"
    static let changeBudgetLabel = "Change the weekly budget"
    static let addPrompt = "Add an item, like 2 lb chicken thighs"
    static let addFieldLabel = "Add an item"
    static let add = "Add"
    static let runningLow = "Running low"
    static let inTheCart = "In the cart"
    static let remove = "Remove"
    /// A row's menu and swipe: opens "Which cheese?" for that row.
    static let pickTypeAndBrand = "Pick type and brand"
    static let undo = "Undo"
    static let emptyTitle = "Nothing to buy yet."
    static let emptyMessage = "Type above, add from the kitchen, or add what a recipe is missing."
    static let budgetHead = "Weekly budget"
    static let budgetMeta = "I\u{2019}ll check your list against it."
    static let budgetField = "Dollars"
    static let save = "Save"
    static let pastDate = "Past its date"
    static let useToday = "Use today, then buy more"

    // MARK: - Money and the budget line

    /// Whole dollars, as the old screen showed them: "$42".
    static func dollars(_ value: Double) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    /// Over budget once the whole-dollar total passes the whole-dollar budget, so the line never reads
    /// "About $90, over your $90 week".
    static func isOver(total: Double, budget: Double) -> Bool {
        total.rounded() > budget.rounded()
    }

    /// "About $42 of your $90 week" / "About $120, over your $90 week".
    static func budgetLine(total: Double, budget: Double) -> String {
        isOver(total: total, budget: budget)
            ? "About \(dollars(total)), over your \(dollars(budget)) week"
            : "About \(dollars(total)) of your \(dollars(budget)) week"
    }

    /// The line as the Groceries tab shows it, saying where the dollars come from. `checked`: today's price check
    /// priced every item at one store ("Checked today: about $46 of your $90 week"). Otherwise the total is the
    /// app's fixed price per kind of food, and the line says so ("Rough guess: about $42 of your $90 week"), so it is
    /// never read as a real price.
    static func budgetLine(total: Double, budget: Double, checked: Bool) -> String {
        let line = budgetLine(total: total, budget: budget)
        let lowered = line.prefix(1).lowercased() + line.dropFirst()
        return (checked ? "Checked today: " : "Rough guess: ") + lowered
    }

    /// The meter's fill: min(total / budget, 1); empty with nothing to buy, full when there is no budget to measure by.
    static func meterValue(total: Double, budget: Double) -> Double {
        guard total > 0 else { return 0 }
        guard budget > 0 else { return 1 }
        return min(total / budget, 1)
    }

    // MARK: - Aisles

    /// An aisle's name in sentence case: "Pantry Staples" → "Pantry staples", "Dairy & Eggs" → "Dairy & eggs".
    static func aisle(_ category: FoodCategory) -> String {
        let label = category.label
        guard let first = label.first else { return label }
        return String(first) + label.dropFirst().lowercased()
    }

    // MARK: - Running low (10, "the old rule")

    /// One kitchen row as the rule reads it.
    struct KitchenLine: Equatable {
        var name: String
        var unit: String
        var quantity: Double
        /// `PantryItem.daysUntilExpiry`: negative once past its date, nil with no date.
        var daysLeft: Int?
    }

    /// Kitchen rows not on the list (names compared trimmed, case ignored) that are past their date or due today, or
    /// that have a unit and less than 1 left: the first 3, as indices into `kitchen`, in its order.
    static func runningLow(_ kitchen: [KitchenLine], listNames: [String]) -> [Int] {
        let onList = Set(listNames.map(key))
        var found: [Int] = []
        for (index, line) in kitchen.enumerated() {
            guard found.count < 3 else { break }
            guard !onList.contains(key(line.name)) else { continue }
            let due = line.daysLeft.map { $0 <= 0 } ?? false
            let low = !line.unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && line.quantity < 1
            if due || low { found.append(index) }
        }
        return found
    }

    /// Why a row is running low: "Past its date", "Use today, then buy more", else "Only 0.5 gallon left".
    static func lowReason(daysLeft: Int?, quantityText: String) -> String {
        if let days = daysLeft, days < 0 { return pastDate }
        if daysLeft == 0 { return useToday }
        return "Only \(quantityText) left"
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    // MARK: - Putting away (PERF-12, KB-21)

    /// What a bought item becomes in the kitchen. When the guess (spec (g8)) knows the name, its aisle and that aisle's
    /// typical shelf life (none for pantry, snacks, drinks, spices and household). When it does not, the list's own
    /// aisle and no date: a wrong short date is worse than none.
    static func stocking(name: String, listed: FoodCategory) -> (category: FoodCategory, shelfLifeDays: Int?) {
        let guess = CategoryGuesser.guess(name)
        guard guess != .other else { return (listed, nil) }
        return (guess, guess.typicalShelfLifeDays)
    }

    // MARK: - Send and share

    /// The list as text, as today: "Groceries", then a blank line, the aisle and its items as bullets, per aisle.
    static func shareText(_ aisles: [(name: String, items: [(name: String, detail: String)])]) -> String {
        var lines = [title]
        for aisle in aisles {
            lines.append("")
            lines.append(aisle.name)
            for item in aisle.items {
                lines.append(item.detail.isEmpty ? "\u{2022} \(item.name)" : "\u{2022} \(item.name) (\(item.detail))")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// The old footer key, kept for the tests: "Send 3 items" / "Send 1 item". The footer now says
    /// `ShoppingText.goingShopping` and "Share list" sits under it.
    static func sendTitle(_ count: Int) -> String {
        count == 1 ? "Send 1 item" : "Send \(count) items"
    }

    /// The cart's quiet button: "Put 3 away".
    static func putAwayTitle(_ count: Int) -> String {
        "Put \(count) away"
    }

    // MARK: - Toasts

    /// "Put 3 things away." / "Put 1 thing away."
    static func putAwayToast(_ count: Int) -> String {
        count == 1 ? "Put 1 thing away." : "Put \(count) things away."
    }

    /// "Added olive oil to your list."
    static func addedToast(_ name: String) -> String {
        let word = RecipeScreenText.sentenceName(name)
        return word.isEmpty ? "Added to your list." : "Added \(word) to your list."
    }

    /// "Removed olive oil."
    static func removedToast(_ name: String) -> String {
        let word = RecipeScreenText.sentenceName(name)
        return word.isEmpty ? "Removed it." : "Removed \(word)."
    }

    // MARK: - Already in the kitchen (CEO round)

    static let youHaveThis = "You have this"
    static let skip = "Skip"
    static let addAnyway = "Add anyway"

    /// The small tag on a list row whose item is already in the kitchen: "In your fridge", "In your freezer",
    /// "In your pantry" (the counter shows under the pantry).
    static func inKitchenTag(_ location: StorageLocation) -> String {
        switch location.kitchenTab {
        case .fridge: return "In your fridge"
        case .freezer: return "In your freezer"
        default: return "In your pantry"
        }
    }

    /// What the kitchen has, as the "You have this" card says it: its type when known ("Large brown eggs"), else its
    /// name, the brand in brackets, then how much is left: "Large brown eggs (Vital Farms), 6 left".
    static func haveLine(name: String, brand: String, variety: String, quantityText: String) -> String {
        let type = variety.trimmingCharacters(in: .whitespacesAndNewlines)
        var line = type.isEmpty ? name.trimmingCharacters(in: .whitespacesAndNewlines) : type
        let maker = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        if !maker.isEmpty { line += " (\(maker))" }
        let amount = quantityText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !amount.isEmpty { line += ", \(amount) left" }
        return line
    }

    /// VoiceOver for the card: "You have this: Large brown eggs, 6 left. In your fridge."
    static func haveLabel(line: String, tag: String) -> String {
        "\(youHaveThis): \(line). \(tag)."
    }

    /// "Kept eggs off your list."
    static func skippedToast(_ name: String) -> String {
        let word = RecipeScreenText.sentenceName(name)
        return word.isEmpty ? "Kept it off your list." : "Kept \(word) off your list."
    }

    /// A list row's second line: the brand and type, then the amount and note: "Vital Farms · Large brown eggs · 2".
    static func rowDetail(brandLine: String, detail: String) -> String {
        [brandLine, detail].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
    }

    // MARK: - VoiceOver

    /// A list row: "Olive oil, 2 cans"; with a kitchen tag, "Eggs, 2. In your fridge".
    static func rowLabel(name: String, detail: String, tag: String? = nil) -> String {
        let base = detail.isEmpty ? name : "\(name), \(detail)"
        guard let tag, !tag.isEmpty else { return base }
        return "\(base). \(tag)"
    }

    /// A running-low row's button: "Add kale to your list".
    static func addLowLabel(_ name: String) -> String {
        "Add \(RecipeScreenText.sentenceName(name)) to your list"
    }

    // MARK: - The budget sheet

    /// The field's value: 1 to 100,000 dollars, as today; nil for anything else. A comma reads as the decimal mark
    /// only when there is no point and one or two digits follow it ("92,5"); otherwise commas group thousands.
    static func budgetValue(_ text: String) -> Double? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.contains("."), let comma = t.lastIndex(of: ","), t.filter({ $0 == "," }).count == 1 {
            let after = t[t.index(after: comma)...]
            if (1...2).contains(after.count), after.allSatisfy({ $0.isASCII && $0.isNumber }) {
                t.replaceSubrange(comma...comma, with: ".")
            }
        }
        let kept = t.filter { ($0.isASCII && $0.isNumber) || $0 == "." }
        guard !kept.isEmpty, let value = Double(kept), value >= 1, value <= 100_000 else { return nil }
        return value
    }

    /// The field's starting text: "90", "92.5".
    static func budgetText(_ value: Double) -> String {
        guard value.isFinite, value >= 0 else { return "" }
        if value.rounded() == value, value < 1_000_000 { return String(Int(value)) }
        return String(value)
    }
}
