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

    init(
        name: String,
        quantity: Double = 1,
        unit: String = "",
        category: FoodCategory? = nil,
        note: String = "",
        addedOn: Date = .now
    ) {
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.categoryRaw = (category ?? CategoryGuesser.guess(name)).rawValue
        self.isChecked = false
        self.note = note
        self.addedOn = addedOn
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
}
