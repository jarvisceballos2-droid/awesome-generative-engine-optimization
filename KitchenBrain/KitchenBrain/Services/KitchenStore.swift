import Foundation
import SwiftData

/// Shared write operations on the kitchen inventory.
enum KitchenStore {
    /// Adds to a matching pantry item (same name and unit) or creates a new one.
    static func stock(
        name: String,
        quantity: Double,
        unit: String,
        category: FoodCategory,
        location: StorageLocation? = nil,
        shelfLifeDays: Int?,
        in context: ModelContext
    ) {
        let expiry = shelfLifeDays.flatMap { days in
            days > 0 ? Calendar.current.date(byAdding: .day, value: days, to: .now) : nil
        }
        let lowerName = name.lowercased()
        let lowerUnit = unit.lowercased()
        let pantry = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []

        if let existing = pantry.first(where: { $0.name.lowercased() == lowerName && $0.unit.lowercased() == lowerUnit }) {
            existing.quantity += quantity
            if let expiry {
                existing.expiresOn = expiry
            }
        } else {
            let item = PantryItem(
                name: name,
                quantity: quantity,
                unit: unit,
                category: category,
                location: location,
                expiresOn: expiry
            )
            context.insert(item)
        }
    }
}

/// A starter kitchen so the app can be tried without typing everything in.
enum SampleData {
    static func load(into context: ModelContext) {
        let pantry: [(String, Double, String, FoodCategory, Int?)] = [
            ("Chicken thighs", 1.5, "lb", .meat, 1),
            ("Potatoes", 4, "lb", .produce, 25),
            ("Baby spinach", 1, "bag", .produce, 2),
            ("Greek yogurt", 1, "tub", .dairy, 5),
            ("Eggs", 8, "", .dairy, 14),
            ("Cheddar cheese", 8, "oz", .dairy, 20),
            ("Bell peppers", 3, "", .produce, 4),
            ("Yellow onions", 2, "", .produce, 21),
            ("Garlic", 1, "head", .produce, 30),
            ("Lemons", 2, "", .produce, 0),
            ("Milk", 0.5, "gallon", .dairy, -1),
            ("Corn tortillas", 1, "pack", .bakery, 6),
            ("Jasmine rice", 2, "lb", .pantry, nil),
            ("Black beans", 2, "cans", .pantry, nil),
            ("Pasta", 1, "box", .pantry, nil),
            ("Frozen peas", 1, "bag", .frozen, 120),
        ]

        for (name, quantity, unit, category, days) in pantry {
            let expiry = days.flatMap { Calendar.current.date(byAdding: .day, value: $0, to: .now) }
            context.insert(PantryItem(name: name, quantity: quantity, unit: unit, category: category, expiresOn: expiry))
        }

        for name in ["Olive oil", "Bananas", "Coffee"] {
            context.insert(GroceryItem(name: name))
        }

        Household.save(Household.sample)
    }
}
