import Foundation
import SwiftData

/// Something to buy on the next shopping trip.
@Model
final class GroceryItem {
    var name: String
    var quantity: Double
    var unit: String
    var categoryRaw: String
    var isChecked: Bool
    var note: String
    var addedOn: Date
    /// CEO round, defaulted for lightweight migration. The brand wanted ("Kerrygold"); "" = any brand.
    var brand: String = ""
    /// The exact type wanted ("Large cage-free brown eggs"); "" = any type.
    var variety: String = ""

    init(
        name: String,
        quantity: Double = 1,
        unit: String = "",
        category: FoodCategory? = nil,
        note: String = "",
        addedOn: Date = .now,
        brand: String = "",
        variety: String = ""
    ) {
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.categoryRaw = (category ?? CategoryGuesser.guess(name)).rawValue
        self.isChecked = false
        self.note = note
        self.addedOn = addedOn
        self.brand = brand
        self.variety = variety
    }

    var category: FoodCategory {
        get { FoodCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var detailText: String {
        var parts: [String] = []
        if quantity != 1 || !unit.isEmpty {
            parts.append(Quantity.format(quantity, unit: unit))
        }
        if !note.isEmpty {
            parts.append(note)
        }
        return parts.joined(separator: " · ")
    }

    /// "Kerrygold · Salted butter", or "" when any brand and type will do.
    var brandLine: String { ItemDetails.line(brand: brand, variety: variety) }

    /// The kitchen item that already covers this line ("eggs" vs "Large brown eggs"), or nil. Uses
    /// `KitchenHave.match`, so the Groceries and Plan tabs agree on what "already have" means.
    func alreadyHave(in kitchen: [PantryItem]) -> PantryItem? {
        guard let index = KitchenHave.matchIndex(for: name, variety: variety, in: kitchen.map { KitchenHave.Candidate(name: $0.name, variety: $0.variety, quantity: $0.quantity) }) else {
            return nil
        }
        return kitchen[index]
    }
}
