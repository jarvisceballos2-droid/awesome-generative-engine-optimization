import Foundation

// The pure core of `KitchenStore.stock` (PERF-12, KB-13). Foundation-only.

enum StockMode: String, Sendable {
    /// New purchases (receipt, haul, typed, bought): add quantities; keep the earlier date.
    case add
    /// What a fridge or pantry photo shows now: set the quantity; keep the date already saved (a new date only fills a missing one).
    case replace
}

/// One kitchen row as the merge sees it.
struct StockRow: Hashable, Sendable {
    var name: String
    var unit: String
    var quantity: Double
    var expiresOn: Date?
}

/// One incoming item. `shelfLifeDays` ≤ 0 or nil means no date.
struct StockIncoming: Hashable, Sendable {
    var name: String
    var quantity: Double
    var unit: String
    var category: FoodCategory
    var location: StorageLocation? = nil
    var shelfLifeDays: Int? = nil
    var photoFileName: String? = nil
    /// Written only when the item becomes a new row ("Sample" for sample data); never changes an existing row.
    var notes: String? = nil
    // CEO round. Brand and type fill a matching row only where it has none; the rest go on new rows only.
    var brand: String = ""
    var variety: String = ""
    /// False for scanned items the cook has not checked ("Is this right?"). A matching row keeps its own state.
    var confirmed: Bool = true
    var caloriesPer100g: Double? = nil
    var caloriesPerUnit: Double? = nil
}

enum StockMerge {
    enum Step: Hashable, Sendable {
        /// Change existing row `index` (into `existing`) to these values; `incoming[item]` supplies the photo.
        case update(index: Int, item: Int, quantity: Double, expiresOn: Date?)
        /// Insert a new row from `incoming[item]` with this quantity and date.
        case insert(item: Int, quantity: Double, expiresOn: Date?)
    }

    /// Names and units match trimmed and case-insensitive. First, incoming items that match each other are merged
    /// into one: quantities summed (in both modes), the earliest date (nil counts as later), and `item` = the last of
    /// them with a `photoFileName`, else the last of them. Each merged item then meets the first matching row:
    /// `.add`: quantity += merged; date = the earlier of the two. `.replace`: quantity = merged; date kept, or the
    /// merged one when the row had none. No matching row: `.insert`. One step per merged item, in order of first
    /// appearance. Dates are start-of-day of `now` plus `shelfLifeDays`.
    static func plan(existing: [StockRow], incoming: [StockIncoming], mode: StockMode, now: Date, calendar: Calendar = .current) -> [Step] {
        guard !incoming.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now)

        // 1. Merge incoming items that match each other, keeping the order of first appearance.
        var groups: [MergedItem] = []
        var groupIndexByKey: [MatchKey: Int] = [:]
        for (position, item) in incoming.enumerated() {
            let key = MatchKey(name: item.name, unit: item.unit)
            let date = expiry(shelfLifeDays: item.shelfLifeDays, from: today, calendar: calendar)
            let hasPhoto = item.photoFileName != nil
            if let index = groupIndexByKey[key] {
                groups[index].add(quantity: item.quantity, date: date, item: position, hasPhoto: hasPhoto)
            } else {
                groupIndexByKey[key] = groups.count
                groups.append(MergedItem(key: key, quantity: item.quantity, date: date, item: position, hasPhoto: hasPhoto))
            }
        }

        // 2. The first existing row for each name and unit.
        var firstRowByKey: [MatchKey: Int] = [:]
        for (index, row) in existing.enumerated() {
            let key = MatchKey(name: row.name, unit: row.unit)
            if firstRowByKey[key] == nil {
                firstRowByKey[key] = index
            }
        }

        // 3. One step per merged item.
        return groups.map { group -> Step in
            guard let index = firstRowByKey[group.key] else {
                return .insert(item: group.item, quantity: group.quantity, expiresOn: group.date)
            }
            let row = existing[index]
            switch mode {
            case .add:
                return .update(index: index, item: group.item, quantity: row.quantity + group.quantity,
                               expiresOn: earlier(row.expiresOn, group.date))
            case .replace:
                return .update(index: index, item: group.item, quantity: group.quantity,
                               expiresOn: row.expiresOn ?? group.date)
            }
        }
    }

    /// Start of `today` plus the shelf life; nil when the shelf life is missing or not positive.
    private static func expiry(shelfLifeDays: Int?, from today: Date, calendar: Calendar) -> Date? {
        guard let days = shelfLifeDays, days > 0 else { return nil }
        return calendar.date(byAdding: .day, value: days, to: today)
    }

    /// The earlier of two dates; nil counts as later than any date.
    private static func earlier(_ first: Date?, _ second: Date?) -> Date? {
        switch (first, second) {
        case let (first?, second?): return min(first, second)
        case let (first?, nil): return first
        case let (nil, second?): return second
        case (nil, nil): return nil
        }
    }
}

/// A name and unit compared trimmed and case-insensitive.
private struct MatchKey: Hashable {
    let name: String
    let unit: String

    init(name: String, unit: String) {
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.unit = unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// Incoming items with the same name and unit, merged into one.
private struct MergedItem {
    let key: MatchKey
    var quantity: Double
    var date: Date?
    /// The incoming index that supplies the photo (and, for a new row, the name, unit, category, location and notes).
    var item: Int
    /// Whether `item` has a photo.
    var hasPhoto: Bool

    init(key: MatchKey, quantity: Double, date: Date?, item: Int, hasPhoto: Bool) {
        self.key = key
        self.quantity = quantity
        self.date = date
        self.item = item
        self.hasPhoto = hasPhoto
    }

    mutating func add(quantity extra: Double, date other: Date?, item position: Int, hasPhoto photo: Bool) {
        quantity += extra
        if let other, date.map({ other < $0 }) ?? true {
            date = other
        }
        // The last item with a photo wins; without any photo, the last item.
        if photo || !hasPhoto {
            item = position
            hasPhoto = photo || hasPhoto
        }
    }
}
