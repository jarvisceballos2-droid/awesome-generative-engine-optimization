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

    init(
        name: String,
        quantity: Double = 1,
        unit: String = "",
        category: FoodCategory = .other,
        location: StorageLocation? = nil,
        expiresOn: Date? = nil,
        notes: String = "",
        addedOn: Date = .now,
        photoFileName: String? = nil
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
    }

    var category: FoodCategory {
        get { FoodCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var location: StorageLocation {
        get { StorageLocation(rawValue: locationRaw) ?? .pantry }
        set { locationRaw = newValue.rawValue }
    }

    /// Whole days from today until the expiration date; negative once expired.
    var daysUntilExpiry: Int? {
        guard let expiresOn else { return nil }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let end = calendar.startOfDay(for: expiresOn)
        return calendar.dateComponents([.day], from: today, to: end).day
    }

    var freshness: Freshness { Freshness(daysLeft: daysUntilExpiry) }

    var quantityText: String { Quantity.format(quantity, unit: unit) }
}

extension Array where Element == PantryItem {
    /// Plain-text inventory handed to the AI so it knows what is in the kitchen.
    var promptInventory: String {
        guard !isEmpty else { return "(The kitchen inventory is empty.)" }
        let ordered = sorted { lhs, rhs in
            (lhs.daysUntilExpiry ?? Int.max) < (rhs.daysUntilExpiry ?? Int.max)
        }
        return ordered.map { item in
            var line = "- \(item.name) (\(item.quantityText)), \(item.location.label.lowercased())"
            if let expiry = item.freshness.promptDescription {
                line += ", \(expiry)"
            }
            return line
        }
        .joined(separator: "\n")
    }
}
