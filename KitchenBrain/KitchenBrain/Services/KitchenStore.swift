import Foundation
import SwiftData

/// Shared write operations on the kitchen inventory. Called from views on the main `ModelContext`; every call fetches
/// at most once per model and saves once (PERF-12).
enum KitchenStore {
    /// Unchanged signature plus `mode` (defaulted). Calls the batch version with one item.
    static func stock(
        name: String,
        quantity: Double,
        unit: String,
        category: FoodCategory,
        location: StorageLocation? = nil,
        shelfLifeDays: Int?,
        mode: StockMode = .add,
        in context: ModelContext
    ) {
        let item = StockIncoming(
            name: name,
            quantity: quantity,
            unit: unit,
            category: category,
            location: location,
            shelfLifeDays: shelfLifeDays
        )
        stock([item], mode: mode, in: context)
    }

    /// One fetch for the whole batch (`StockMerge.plan`), then one `try? context.save()`. Returns how many new rows.
    @discardableResult
    static func stock(_ items: [StockIncoming], mode: StockMode, in context: ModelContext) -> Int {
        guard !items.isEmpty else { return 0 }
        // As before this change, a failed fetch counts as an empty kitchen: what was bought is added, never dropped.
        let pantry = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
        let rows = pantry.map { StockRow(name: $0.name, unit: $0.unit, quantity: $0.quantity, expiresOn: $0.expiresOn) }
        let steps = StockMerge.plan(existing: rows, incoming: items, mode: mode, now: .now)

        var inserted = 0
        var replacedPhotos: [String] = []
        for step in steps {
            switch step {
            case let .update(index, item, quantity, expiresOn):
                let row = pantry[index]
                row.quantity = quantity
                row.expiresOn = expiresOn
                // The newest crop replaces the row's old one (spec (f7) step 3).
                if let photo = items[item].photoFileName, photo != row.photoFileName {
                    if let old = row.photoFileName {
                        replacedPhotos.append(old)
                    }
                    row.photoFileName = photo
                }
                // Brand and type only fill blanks: what the cook typed or confirmed is never overwritten.
                let incoming = items[item]
                if row.brand.isEmpty, !incoming.brand.isEmpty {
                    row.brand = incoming.brand
                }
                if row.variety.isEmpty, !incoming.variety.isEmpty {
                    row.variety = incoming.variety
                }
            case let .insert(item, quantity, expiresOn):
                let incoming = items[item]
                context.insert(PantryItem(
                    name: incoming.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    quantity: quantity,
                    unit: incoming.unit.trimmingCharacters(in: .whitespacesAndNewlines),
                    category: incoming.category,
                    location: incoming.location,
                    expiresOn: expiresOn,
                    notes: incoming.notes ?? "",
                    photoFileName: incoming.photoFileName,
                    brand: incoming.brand.trimmingCharacters(in: .whitespacesAndNewlines),
                    variety: incoming.variety.trimmingCharacters(in: .whitespacesAndNewlines),
                    caloriesPer100g: incoming.caloriesPer100g,
                    caloriesPerUnit: incoming.caloriesPerUnit,
                    confirmed: incoming.confirmed
                ))
                inserted += 1
            }
        }

        let saved = (try? context.save()) != nil
        // An old crop goes only once the row that pointed at it is saved with the new one.
        if saved {
            deletePhotos(replacedPhotos)
        }
        return inserted
    }

    /// A kitchen row as it was, so Undo can put it back exactly.
    struct Removed: Hashable, Sendable {
        var name: String
        var quantity: Double
        var unit: String
        var categoryRaw: String
        var locationRaw: String
        var expiresOn: Date?
        var addedOn: Date
        var notes: String
        var photoFileName: String?
        // What the cook knows about the row beyond its name (CEO round). Defaulted, so older callers still compile.
        var brand: String = ""
        var variety: String = ""
        var caloriesPer100g: Double? = nil
        var caloriesPerUnit: Double? = nil
        var lastPrice: Double? = nil
        var lastPriceStore: String = ""
        var confirmed: Bool = true
    }

    /// "We cooked this": deletes the rows `CookedRule.usedUp` picks, saves, and returns them for Undo.
    /// Their photos stay on disk so Undo can bring them back; the launch sweep removes them later if they stay unused.
    static func cooked(_ dish: RecipeDraft, in context: ModelContext) -> [Removed] {
        guard let pantry = try? context.fetch(FetchDescriptor<PantryItem>()), !pantry.isEmpty else { return [] }
        let kitchen = pantry.map { (name: $0.name, category: $0.category) }
        let indices = CookedRule.usedUp(dish.ingredients, kitchen: kitchen)
        guard !indices.isEmpty else { return [] }

        var removed: [Removed] = []
        for index in indices where pantry.indices.contains(index) {
            let row = pantry[index]
            removed.append(snapshot(of: row))
            context.delete(row)
        }
        try? context.save()
        return removed
    }

    /// Undo for `cooked`. A row that is already back (a second tap on Undo) is not added twice.
    static func restore(_ removed: [Removed], in context: ModelContext) {
        guard !removed.isEmpty else { return }
        let pantry = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
        var present = Set(pantry.map { snapshot(of: $0) })
        var restoredAny = false
        for row in removed where !present.contains(row) {
            let item = PantryItem(
                name: row.name,
                quantity: row.quantity,
                unit: row.unit,
                expiresOn: row.expiresOn,
                notes: row.notes,
                addedOn: row.addedOn,
                photoFileName: row.photoFileName,
                brand: row.brand,
                variety: row.variety,
                caloriesPer100g: row.caloriesPer100g,
                caloriesPerUnit: row.caloriesPerUnit,
                lastPrice: row.lastPrice,
                lastPriceStore: row.lastPriceStore,
                confirmed: row.confirmed
            )
            // The raw values exactly as they were, even ones a newer build might not know.
            item.categoryRaw = row.categoryRaw
            item.locationRaw = row.locationRaw
            context.insert(item)
            present.insert(row)
            restoredAny = true
        }
        if restoredAny {
            try? context.save()
        }
    }

    /// "Any leftovers?": inserts "Leftover <title>" (quantity `plates`, unit "plate"/"plates", category .other,
    /// location .fridge, expiring 3 days from today) and saves.
    static func addLeftovers(of title: String, plates: Int, in context: ModelContext) {
        guard plates > 0 else { return }
        let dish = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let calendar = Calendar.current
        let expiry = calendar.date(byAdding: .day, value: 3, to: calendar.startOfDay(for: .now))
        context.insert(PantryItem(
            name: dish.isEmpty ? "Leftovers" : "Leftover \(dish)",
            quantity: Double(plates),
            unit: plates == 1 ? "plate" : "plates",
            category: .other,
            location: .fridge,
            expiresOn: expiry
        ))
        try? context.save()
    }

    /// "Add all N to list" for a planned dinner or a poll winner (00-brief.md:77): one pantry fetch and one grocery
    /// fetch, `GroceryMerge.missing`, then one `GroceryItem(name:category:note:)` per result with the amount in `note`, one save.
    /// Returns how many were added.
    @discardableResult
    static func addMissing(_ dish: RecipeDraft, in context: ModelContext) -> Int {
        // A failed fetch is not an empty kitchen or an empty list: add nothing rather than duplicates.
        guard let pantry = try? context.fetch(FetchDescriptor<PantryItem>()),
              let groceries = try? context.fetch(FetchDescriptor<GroceryItem>()) else { return 0 }
        let kitchen = pantry.map { PantryTerm($0.name) }
        let list = groceries.filter { !$0.isChecked }.map { $0.name }
        let missing = GroceryMerge.missing(dish.ingredients, kitchen: kitchen, list: list)
        guard !missing.isEmpty else { return 0 }
        for ingredient in missing {
            context.insert(GroceryItem(
                name: ingredient.name.trimmingCharacters(in: .whitespacesAndNewlines),
                category: ingredient.foodCategory,
                note: ingredient.amount.trimmingCharacters(in: .whitespacesAndNewlines)
            ))
        }
        try? context.save()
        return missing.count
    }

    // MARK: - Private

    private static func snapshot(of item: PantryItem) -> Removed {
        Removed(
            name: item.name,
            quantity: item.quantity,
            unit: item.unit,
            categoryRaw: item.categoryRaw,
            locationRaw: item.locationRaw,
            expiresOn: item.expiresOn,
            addedOn: item.addedOn,
            notes: item.notes,
            photoFileName: item.photoFileName,
            brand: item.brand,
            variety: item.variety,
            caloriesPer100g: item.caloriesPer100g,
            caloriesPerUnit: item.caloriesPerUnit,
            lastPrice: item.lastPrice,
            lastPriceStore: item.lastPriceStore,
            confirmed: item.confirmed
        )
    }

    /// Deletes crops off the main thread.
    fileprivate static func deletePhotos(_ fileNames: [String]) {
        guard !fileNames.isEmpty else { return }
        Task.detached(priority: .utility) {
            let store = ItemPhotoStore.shared
            for fileName in fileNames {
                store.delete(fileName)
            }
        }
    }
}

/// A starter kitchen so the app can be tried without typing everything in (KB-18).
enum SampleData {
    /// Every sample row carries this in `notes`; `remove(from:)` deletes only those rows.
    private static let marker = "Sample"
    /// Where `load(into:replaceHousehold: true)` keeps the cook's own household until `remove(from:)`.
    private static let savedHouseholdKey = "sampleData.savedHousehold"

    /// The round-2 design's kitchen (design/round2-brief.md §8): name, quantity, unit, category, days left.
    /// Nothing is past its date (KB-11).
    private static let kitchen: [(name: String, quantity: Double, unit: String, category: FoodCategory, daysLeft: Int?)] = [
        ("Kale", 1, "bunch", .produce, 0),
        ("Strawberries", 1, "lb", .produce, 2),
        ("Salmon fillets", 2, "", .seafood, 2),
        ("Eggs", 12, "", .dairy, 14),
        ("Milk", 0.5, "gallon", .dairy, 7),
        ("Bell peppers", 3, "", .produce, 5),
        ("Cucumbers", 2, "", .produce, 5),
        ("Romaine", 1, "head", .produce, 5),
        ("Orange juice", 1, "carton", .beverages, 10),
        ("Pickles", 1, "jar", .pantry, 60),
        ("Raspberry jam", 1, "jar", .pantry, 90),
        ("Rice", 2, "lb", .pantry, nil),
        ("Black beans", 2, "cans", .pantry, nil),
        ("Chickpeas", 2, "cans", .pantry, nil),
        ("Canned tomatoes", 2, "cans", .pantry, nil),
    ]

    private static let groceries = ["Olive oil", "Bananas", "Coffee"]

    /// KB-18: adds only pantry and grocery names not already there (case-insensitive), each new pantry row with
    /// `notes = "Sample"`. When `replaceHousehold` is true, the current household's raw value is first copied to
    /// UserDefaults "sampleData.savedHousehold" (only if that key is empty), then `Household.sample` is saved.
    static func load(into context: ModelContext, replaceHousehold: Bool = false) {
        // A failed fetch could hide names that are there, so nothing is added (and nothing replaced) then.
        guard let pantry = try? context.fetch(FetchDescriptor<PantryItem>()),
              let list = try? context.fetch(FetchDescriptor<GroceryItem>()) else { return }
        var pantryNames = Set(pantry.map { normalized($0.name) })
        var listNames = Set(list.map { normalized($0.name) })

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        for row in kitchen {
            let key = normalized(row.name)
            guard !pantryNames.contains(key) else { continue }
            let expiry = row.daysLeft.flatMap { calendar.date(byAdding: .day, value: $0, to: today) }
            context.insert(PantryItem(
                name: row.name,
                quantity: row.quantity,
                unit: row.unit,
                category: row.category,
                expiresOn: expiry,
                notes: marker
            ))
            pantryNames.insert(key)
        }

        for name in groceries {
            let key = normalized(name)
            guard !listNames.contains(key) else { continue }
            context.insert(GroceryItem(name: name))
            listNames.insert(key)
        }

        if replaceHousehold {
            let defaults = UserDefaults.standard
            if (defaults.string(forKey: savedHouseholdKey) ?? "").isEmpty {
                defaults.set(Household.current(defaults).rawValue, forKey: savedHouseholdKey)
            }
            Household.save(Household.sample, defaults)
        }
        try? context.save()
    }

    /// "Remove sample data": deletes only pantry rows whose `notes` is "Sample" (and their photos), puts back the
    /// household saved by `load` when there is one (then clears that key), saves, and returns how many rows went.
    @discardableResult
    static func remove(from context: ModelContext) -> Int {
        let pantry = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
        let sampleRows = pantry.filter { $0.notes == marker }
        let photos = sampleRows.compactMap { $0.photoFileName }
        for row in sampleRows {
            context.delete(row)
        }

        let defaults = UserDefaults.standard
        if let kept = defaults.string(forKey: savedHouseholdKey), !kept.isEmpty,
           let household = Household(rawValue: kept) {
            Household.save(household, defaults)
            // Cleared only once the household is back, so the cook's copy is never lost.
            defaults.removeObject(forKey: savedHouseholdKey)
        }

        let saved = (try? context.save()) != nil
        if saved {
            KitchenStore.deletePhotos(photos)
        }
        return sampleRows.count
    }

    private static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
