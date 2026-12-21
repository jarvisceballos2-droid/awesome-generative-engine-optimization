import Foundation
import SwiftData

/// Something that is in the kitchen right now.
@Model
final class PantryItem {
    var name: String
    var quantity: Double
    var unit: String
    var categoryRaw: String
    var locationRaw: String
    var expiresOn: Date?
    var addedOn: Date
    var notes: String
    /// A file in `ItemPhotoStore.shared` (the item's crop from a scan); nil = no photo. Optional with a default, so
    /// SwiftData adds it to an existing store by lightweight migration (spec (c1)).
    var photoFileName: String? = nil

    // CEO round: brands, types, calories, prices and the confirm step. Every one has a default, so SwiftData adds
    // them to an existing store by lightweight migration and old rows read as confirmed, brand-less items.
    /// The brand on the package ("Tillamook", "Vital Farms"); "" when unknown.
    var brand: String = ""
    /// The exact type ("Shredded low-moisture mozzarella", "Large cage-free brown eggs"); "" when unknown.
    var variety: String = ""
    /// Calories per 100 g, from the AI or the package; nil when unknown.
    var caloriesPer100g: Double? = nil
    /// Calories per unit (one egg, one slice, one can); nil when unknown.
    var caloriesPerUnit: Double? = nil
    /// The last price seen for this item in dollars (from a price check or typed in); nil when unknown.
    var lastPrice: Double? = nil
    /// `GroceryStore.rawValue` (or a free store name) where `lastPrice` was seen; "" when unknown.
    var lastPriceStore: String = ""
    /// False for items a scan added that the cook has not checked yet ("Is this right?"). Old rows and items added by
    /// hand are true.
    var confirmed: Bool = true

    init(
        name: String,
        quantity: Double = 1,
        unit: String = "",
        category: FoodCategory = .other,
        location: StorageLocation? = nil,
        expiresOn: Date? = nil,
        notes: String = "",
        addedOn: Date = .now,
        photoFileName: String? = nil,
        brand: String = "",
        variety: String = "",
        caloriesPer100g: Double? = nil,
        caloriesPerUnit: Double? = nil,
        lastPrice: Double? = nil,
        lastPriceStore: String = "",
        confirmed: Bool = true
    ) {
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.categoryRaw = category.rawValue
        self.locationRaw = (location ?? category.defaultLocation).rawValue
        self.expiresOn = expiresOn
        self.addedOn = addedOn
        self.notes = notes
        self.photoFileName = photoFileName
        self.brand = brand
        self.variety = variety
        self.caloriesPer100g = caloriesPer100g
        self.caloriesPerUnit = caloriesPerUnit
        self.lastPrice = lastPrice
        self.lastPriceStore = lastPriceStore
        self.confirmed = confirmed
    }

    var category: FoodCategory {
        get { FoodCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var location: StorageLocation {
        get { StorageLocation(rawValue: locationRaw) ?? .pantry }
        set { locationRaw = newValue.rawValue }
    }

    /// Expiry dates are no longer read or shown anywhere (the founder asked to remove them). The stored
    /// `expiresOn` stays in the schema so old kitchens open unchanged, but nothing reads it: this is always nil,
    /// so `freshness` is `.unknown`, nothing is "use first" and the AI is never told about dates.
    var daysUntilExpiry: Int? { nil }

    var freshness: Freshness { Freshness(daysLeft: daysUntilExpiry) }

    var quantityText: String { Quantity.format(quantity, unit: unit) }

    /// The Kitchen tab this item shows under: fridge, freezer or pantry (counter items show with the pantry).
    var kitchenTab: StorageLocation { location.kitchenTab }

    /// "Tillamook · Medium cheddar", "Vital Farms", "Large brown eggs" or "" (`ItemDetails.line`).
    var brandLine: String { ItemDetails.line(brand: brand, variety: variety) }

    /// The name with what is known about it, for the AI and for matching: "Cheese (Tillamook, medium cheddar)".
    var describedName: String { ItemDetails.described(name: name, brand: brand, variety: variety) }
}

extension Array where Element == PantryItem {
    /// Plain-text inventory handed to the AI so it knows what is in the kitchen.
    var promptInventory: String {
        guard !isEmpty else { return "(The kitchen inventory is empty.)" }
        // Grouped by where it is, then by name, so the text is stable between turns (no dates in it).
        let ordered = sorted { lhs, rhs in
            let left = StorageLocation.allCases.firstIndex(of: lhs.location) ?? 0
            let right = StorageLocation.allCases.firstIndex(of: rhs.location) ?? 0
            if left != right { return left < right }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        return ordered.map { item in
            "- \(item.describedName) (\(item.quantityText)), \(item.location.label.lowercased())"
        }
        .joined(separator: "\n")
    }
}
