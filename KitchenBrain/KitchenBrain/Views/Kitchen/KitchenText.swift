// KitchenText.swift
// Kitchen Brain, direction "Pilot": the Kitchen tab's words and rules (screens spec 6.1 to 6.3). Package V2.
// Foundation only, so each rule is written once and unit-tested on Linux (eng/tests/V2b): which item goes where on
// 07, the use-first head and meta, the count tag, the spoken labels, the toasts and the item editor's dates.

import Foundation

// MARK: - Copy

enum KitchenText {
    // 07
    static let title = "Kitchen"
    static let scan = "Scan"
    static let settings = "Settings"
    static let pastDate = "Past its date"
    static let alsoInFridge = "Also in the fridge"
    /// DECISION (V2): the fridge rail's header when nothing is above it (no use-first or past-date items), where
    /// "Also" would point at nothing.
    static let inFridge = "In the fridge"
    static let inFreezer = "In the freezer"
    static let inCupboard = "In the cupboard"
    static let stillGood = "Still good"
    static let toss = "Toss"
    static let addToGroceries = "Add to groceries"
    static let edit = "Edit"
    static let remove = "Remove"
    static let undo = "Undo"
    static let useFirst = "Use first"
    static let useFirstHint = "Shows dinners that use it"
    static let editHint = "Edits the item"
    static let alreadyOnList = "Already on your list."

    // x4, the empty kitchen (6.2)
    static let emptyTitle = "Nothing here yet."
    static let emptyMessage =
        "Open the fridge and take a few photos. I\u{2019}ll name what\u{2019}s there and what you can make with it."
    static let scanTheFridge = "Scan the fridge"
    static let typeItIn = "Type it in"
    static let sampleNote = "Or add the sample kitchen in Settings to look around."
    static let openSettings = "Open Settings"

    // 10, the item editor (6.3)
    static let addTitle = "Add to the kitchen"
    static let nameLabel = "What is it?"
    static let namePlaceholder = "Name"
    static let amountLabel = "Amount"
    static let unitLabel = "Unit"
    static let unitPlaceholder = "Unit, like lb or can"
    static let categoryLabel = "Category"
    static let storedInLabel = "Stored in"
    static let goodUntilLabel = "Good until"
    static let notesLabel = "Notes"
    static let notesPlaceholder = "Optional"
    static let noDate = "No date"
    static let estimated = "Estimated from the kind of food. Change it if you know better."
    static let removeFromKitchen = "Remove from kitchen"
    static let addKey = "Add to kitchen"
    static let saveKey = "Save"
    static let close = "Close"
    static let discardTitle = "Discard changes?"
    static let discard = "Discard"
    static let keepEditing = "Keep editing"
    static let cancel = "Cancel"
    static let less = "Less"
    static let more = "More"

    /// "Remove kale?" (6.3 remove confirmation).
    static func removeTitle(_ name: String) -> String { "Remove \(sentenceName(name))?" }

    // Toasts (6.1, 6.3)
    static func addedToList(_ name: String) -> String { "Added \(sentenceName(name)) to your list." }
    static func removed(_ name: String) -> String { "Removed \(sentenceName(name))." }
    static func movedOn(_ name: String) -> String {
        "Moved \(sentenceName(name)) to \(KitchenDates.stillGoodDays) more days."
    }
    static func tossed(_ name: String) -> String { "Tossed \(sentenceName(name))." }
    static func addedToKitchen(_ name: String) -> String { "Added \(sentenceName(name)) to your kitchen." }

    // MARK: Use first (6.1)

    /// From the first, soonest use-first item: 0 days "Use the kale today.", 1 "Use the kale by tomorrow.",
    /// 2 to 3 "Use the kale soon."
    static func useFirstHead(name: String, days: Int) -> String {
        let word = sentenceName(name)
        if days <= 0 { return "Use the \(word) today." }
        if days == 1 { return "Use the \(word) by tomorrow." }
        return "Use the \(word) soon."
    }

    /// "It goes in tonight's stew." when tonight's pick uses the item; otherwise "Tap it for dinners that use it."
    /// `pickUses` is what the pick uses from the kitchen, compared trimmed and case-insensitive: its `usesExpiring`
    /// and, DECISION (V2), the items standing in for its ingredients (`RecipeIngredient.standIn`), so the sample kale
    /// that stands in for the stew's spinach "goes in tonight's stew" as 07 says. `pickNickname` is `DishText.nickname`
    /// of its title, "the" dropped.
    static func useFirstMeta(name: String, pickUses: [String], pickNickname: String?) -> String {
        let key = folded(name)
        if let nickname = pickNickname, !key.isEmpty, pickUses.contains(where: { folded($0) == key }) {
            var word = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            if word.lowercased() == "the" {
                word = ""
            } else if word.lowercased().hasPrefix("the ") {
                word = String(word.dropFirst(4)).trimmingCharacters(in: .whitespaces)
            }
            if !word.isEmpty {
                return "It goes in tonight\u{2019}s \(word)."
            }
        }
        return "Tap it for dinners that use it."
    }

    // MARK: Count tag (6.1 DECISION)

    /// Units a cook counts in packs: a tag shows "2 cans" from 2 up.
    static let packagedUnits: Set<String> = [
        "can", "cans", "jar", "jars", "box", "boxes", "pack", "packs", "bag", "bags",
        "bottle", "bottles", "carton", "cartons", "tin", "tins",
    ]

    /// The small tag on an item: with no unit and more than 1, the number ("12"); with a packaged unit and 2 or more,
    /// `quantityText` ("2 cans"); weights, volumes and anything else, none. `quantityText` is `PantryItem.quantityText`.
    static func countTag(quantity: Double, unit: String, quantityText: String) -> String? {
        guard quantity.isFinite else { return nil }
        let unitKey = folded(unit)
        if unitKey.isEmpty {
            return quantity > 1 ? quantityText : nil
        }
        if packagedUnits.contains(unitKey) && quantity >= 2 {
            return quantityText
        }
        return nil
    }

    // MARK: Spoken labels (6.1 Accessibility)

    /// "Kale. Use today. Use first." for a use-first item; "Eggs, 12. 14 days left." or "Rice." for the others.
    /// `status` is the freshness words (`Freshness.pilotStatus`), nil when the item has no date.
    static func spoken(name: String, count: String?, status: String?, useFirst: Bool) -> String {
        var head = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !useFirst, let count, !count.isEmpty {
            head += ", " + count
        }
        let parts = [head, status, useFirst ? Self.useFirst : nil]
        return parts
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .map(sentence)
            .joined(separator: " ")
    }

    /// A past-date row's "Still good" or "Toss", spoken with its item so each reads on its own (the Buttons rotor):
    /// "Still good, milk". A label, so no full stop.
    static func spokenAction(_ action: String, name: String) -> String {
        let word = sentenceName(name)
        return word.isEmpty ? action : "\(action), \(word)"
    }

    // MARK: Helpers

    /// Trimmed and lower-cased, for comparing names.
    static func folded(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// A name inside a sentence: trimmed, its first letter lower-cased unless its second letter is upper-case
    /// ("Salmon fillets" → "salmon fillets", "BBQ sauce" stays), as `DishText` treats dish words.
    static func sentenceName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return trimmed }
        let rest = trimmed.dropFirst()
        if let second = rest.first, second.isUppercase {
            return trimmed
        }
        return first.lowercased() + rest
    }

    /// A spoken part with its full stop: "Use today" → "Use today."; one that ends in . ! ? or … is left alone.
    static func sentence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = trimmed.last else { return trimmed }
        return ".!?\u{2026}".contains(last) ? trimmed : trimmed + "."
    }
}

// MARK: - Which item goes where (6.1)

/// Where an item lives on 07: the fridge rail, the freezer rail or the cupboard grid (pantry and counter).
enum KitchenShelf: Equatable, Sendable {
    case fridge, freezer, cupboard

    /// The fridge and the freezer are their own rails; the pantry and the counter are the cupboard (6.1).
    init(_ location: StorageLocation) {
        switch location {
        case .fridge: self = .fridge
        case .freezer: self = .freezer
        case .pantry, .counter: self = .cupboard
        }
    }
}

/// One kitchen item as the layout sees it.
struct KitchenSortItem: Equatable, Sendable {
    var name: String
    /// Whole days until its date, negative once past it; nil when it has no date (`PantryItem.daysUntilExpiry`).
    var days: Int?
    var shelf: KitchenShelf
}

/// The groups of 07, as indices into the items given, each in the order it shows:
/// - use first: 0 to 3 days left, soonest first, then by name;
/// - past its date: below 0, the oldest date first, then by name;
/// - the fridge and freezer rails and the cupboard: every other item on that shelf, soonest date first, then by name,
///   items with no date last by name.
/// A use-first item shows only there, never twice (6.1 DECISION). At most one item is lit: the first use-first item,
/// when it has 0 days left.
struct KitchenLayout: Equatable, Sendable {
    var useFirst: [Int] = []
    var pastDate: [Int] = []
    var fridge: [Int] = []
    var freezer: [Int] = []
    var cupboard: [Int] = []
    var lit: Int? = nil

    static let useFirstDays = 0...3

    static func make(_ items: [KitchenSortItem]) -> KitchenLayout {
        var layout = KitchenLayout()
        for (index, item) in items.enumerated() {
            if let days = item.days, useFirstDays.contains(days) {
                layout.useFirst.append(index)
            } else if let days = item.days, days < 0 {
                layout.pastDate.append(index)
            } else {
                switch item.shelf {
                case .fridge: layout.fridge.append(index)
                case .freezer: layout.freezer.append(index)
                case .cupboard: layout.cupboard.append(index)
                }
            }
        }
        let order: (Int, Int) -> Bool = { soonestFirst(items, $0, $1) }
        layout.useFirst.sort(by: order)
        layout.pastDate.sort(by: order)
        layout.fridge.sort(by: order)
        layout.freezer.sort(by: order)
        layout.cupboard.sort(by: order)
        if let first = layout.useFirst.first, items[first].days == 0 {
            layout.lit = first
        }
        return layout
    }

    var isEmpty: Bool {
        useFirst.isEmpty && pastDate.isEmpty && fridge.isEmpty && freezer.isEmpty && cupboard.isEmpty
    }

    /// Dated before undated, the sooner date first; then by name (trimmed, case-insensitive); then as given.
    private static func soonestFirst(_ items: [KitchenSortItem], _ a: Int, _ b: Int) -> Bool {
        let first = items[a]
        let second = items[b]
        switch (first.days, second.days) {
        case let (x?, y?) where x != y:
            return x < y
        case (.some, nil):
            return true
        case (nil, .some):
            return false
        default:
            let x = KitchenText.folded(first.name)
            let y = KitchenText.folded(second.name)
            return x != y ? x < y : a < b
        }
    }
}

// MARK: - Dates (6.1 "Still good", 6.3 "Good until")

enum KitchenDates {
    /// "Still good" moves the date to this many days from today.
    static let stillGoodDays = 3

    /// The start of the day `days` from today.
    static func day(_ days: Int, from now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: days, to: today) ?? today
    }

    /// "Still good": 3 days from today, at the start of that day.
    static func stillGood(now: Date, calendar: Calendar = .current) -> Date {
        day(stillGoodDays, from: now, calendar: calendar)
    }

    /// The editor's first guess: today plus the kind of food's typical shelf life; nil (no date) when it has none.
    static func estimate(shelfLifeDays: Int?, now: Date, calendar: Calendar = .current) -> Date? {
        guard let days = shelfLifeDays, days > 0 else { return nil }
        return day(days, from: now, calendar: calendar)
    }

    /// Whole days from today to `date`, both at the start of their day: `StockIncoming.shelfLifeDays`. nil for no date.
    static func shelfLifeDays(until date: Date?, now: Date, calendar: Calendar = .current) -> Int? {
        guard let date else { return nil }
        let start = calendar.startOfDay(for: now)
        let end = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: start, to: end).day
    }
}

// MARK: - The item editor's fields (6.3)

/// The item editor's fields, held as `@State` copies: nothing reaches the `PantryItem` before Save (KB-13).
/// A new item follows what is typed: its kind of food from `CategoryGuesser` until a category chip is picked, its place
/// from that kind until a place chip is picked, and its date from that kind's shelf life (shown as estimated) until the
/// date is changed. An item being edited keeps its own values; only the cook changes them.
struct KitchenItemDraft: Equatable {
    var name: String
    var quantity: Double
    var unit: String
    private(set) var category: FoodCategory
    private(set) var location: StorageLocation
    /// The day the picker shows. It is kept while "No date" is on, so turning that off brings it back.
    private(set) var date: Date
    /// False: "No date".
    private(set) var hasDate: Bool
    var notes: String

    /// A new item follows what is typed; an edited item does not.
    private(set) var follows: Bool
    private(set) var categoryPicked = false
    private(set) var placePicked = false
    private(set) var datePicked = false

    /// The item being edited, as it is now.
    init(name: String, quantity: Double, unit: String, category: FoodCategory, location: StorageLocation,
         expiresOn: Date?, notes: String, now: Date, calendar: Calendar = .current) {
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.category = category
        self.location = location
        self.date = expiresOn ?? KitchenDates.day(0, from: now, calendar: calendar)
        self.hasDate = expiresOn != nil
        self.notes = notes
        self.follows = false
    }

    /// A new item: no name yet, 1, the "other" kind of food in its place, and that kind's date (none).
    static func new(now: Date, calendar: Calendar = .current) -> KitchenItemDraft {
        var draft = KitchenItemDraft(name: "", quantity: 1, unit: "", category: .other,
                                     location: FoodCategory.other.defaultLocation, expiresOn: nil, notes: "",
                                     now: now, calendar: calendar)
        draft.follows = true
        draft.follow(now: now, calendar: calendar)
        return draft
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The key is off while the name is blank (6.3).
    var canSave: Bool { !trimmedName.isEmpty }
    /// The date as saved: nil with "No date".
    var expiresOn: Date? { hasDate ? date : nil }
    /// The date shown is the kind of food's estimate: the "Estimated from the kind of food" line shows under it.
    var isEstimated: Bool { follows && !datePicked && hasDate }

    // MARK: Changes

    /// The name as typed; a new item's kind, place and date follow it (above).
    mutating func setName(_ text: String, now: Date, calendar: Calendar = .current) {
        name = text
        if follows && !categoryPicked {
            category = CategoryGuesser.guess(text)
        }
        follow(now: now, calendar: calendar)
    }

    /// A category chip. A new item's place and date follow the kind picked unless the cook set them.
    mutating func pickCategory(_ picked: FoodCategory, now: Date, calendar: Calendar = .current) {
        category = picked
        categoryPicked = true
        follow(now: now, calendar: calendar)
    }

    /// A place chip.
    mutating func pickPlace(_ picked: StorageLocation) {
        location = picked
        placePicked = true
    }

    /// The picker's day, at the start of that day.
    mutating func pickDate(_ day: Date, calendar: Calendar = .current) {
        date = calendar.startOfDay(for: day)
        hasDate = true
        datePicked = true
    }

    /// The "No date" chip.
    mutating func setNoDate(_ on: Bool) {
        hasDate = !on
        datePicked = true
    }

    /// True when a field differs from `start` (dates by their day), so closing asks first (6.3).
    func hasChanges(from start: KitchenItemDraft, calendar: Calendar = .current) -> Bool {
        if name != start.name || quantity != start.quantity || unit != start.unit || notes != start.notes { return true }
        if category != start.category || location != start.location { return true }
        switch (expiresOn, start.expiresOn) {
        case (nil, nil): return false
        case let (a?, b?): return !calendar.isDate(a, inSameDayAs: b)
        default: return true
        }
    }

    // MARK: Saving

    /// "Add to kitchen": one item for `KitchenStore.stock(_:mode: .add, in:)`, with whole days to the chosen date
    /// (nil with "No date"). Notes are written only when the item becomes a new row, as `.add` does.
    func incoming(now: Date, calendar: Calendar = .current) -> StockIncoming {
        let days = KitchenDates.shelfLifeDays(until: expiresOn, now: now, calendar: calendar)
        let note = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        return StockIncoming(name: trimmedName, quantity: quantity,
                             unit: unit.trimmingCharacters(in: .whitespacesAndNewlines),
                             category: category, location: location, shelfLifeDays: days, photoFileName: nil,
                             notes: note.isEmpty ? nil : note)
    }

    /// `StockIncoming` drops a date of today or earlier (0 or fewer days means none), so such a date is put on the row
    /// after `stock`: the earlier of the row's date and this one, as `.add` merges dates.
    func dateAfterStock(now: Date, calendar: Calendar = .current) -> Date? {
        guard let chosen = expiresOn,
              let days = KitchenDates.shelfLifeDays(until: chosen, now: now, calendar: calendar), days <= 0 else { return nil }
        return chosen
    }

    /// While the item follows what is typed: the place from the kind unless picked, the date from the kind's shelf
    /// life unless the date was changed.
    private mutating func follow(now: Date, calendar: Calendar) {
        guard follows else { return }
        if !placePicked {
            location = category.defaultLocation
        }
        if !datePicked {
            if let estimate = KitchenDates.estimate(shelfLifeDays: category.typicalShelfLifeDays, now: now,
                                                    calendar: calendar) {
                date = estimate
                hasDate = true
            } else {
                hasDate = false
            }
        }
    }
}
