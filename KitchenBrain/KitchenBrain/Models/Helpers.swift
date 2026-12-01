import Foundation

enum PrefKeys {
    static let householdSize = "householdSize"
    static let diet = "diet"
    static let allergies = "allergies"
    static let dislikes = "dislikes"
}

enum Quantity {
    static func format(_ value: Double, unit: String) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...2)))
        return unit.isEmpty ? number : "\(number) \(unit)"
    }
}

/// Turns "2 lb chicken thighs" into quantity 2, unit "lb", name "chicken thighs".
enum ItemTextParser {
    private static let units: Set<String> = [
        "lb", "lbs", "oz", "g", "kg", "ml", "l", "cup", "cups", "can", "cans", "pack", "packs", "bag", "bags",
        "box", "boxes", "bunch", "bunches", "dozen", "jar", "jars", "bottle", "bottles", "gallon", "gal", "loaf",
        "loaves", "head", "heads", "pint", "quart", "tub", "tubs", "carton", "cartons", "pc", "pcs",
    ]

    static func parse(_ text: String) -> (name: String, quantity: Double, unit: String) {
        var words = text.split(separator: " ").map(String.init)
        var quantity = 1.0
        var unit = ""
        if let first = words.first, let number = Double(first.replacingOccurrences(of: ",", with: ".")) {
            quantity = number
            words.removeFirst()
            if let next = words.first, units.contains(next.lowercased()) {
                unit = next.lowercased()
                words.removeFirst()
            }
        }
        let name = words.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return (name.isEmpty ? text.trimmingCharacters(in: .whitespacesAndNewlines) : name, quantity, unit)
    }
}

/// Items bucketed by category, in aisle order.
struct CategoryGroup<Item>: Identifiable {
    let category: FoodCategory
    let items: [Item]

    var id: FoodCategory { category }
}

extension Array {
    func groupedByCategory(_ category: (Element) -> FoodCategory) -> [CategoryGroup<Element>] {
        Dictionary(grouping: self, by: category)
            .map { CategoryGroup(category: $0.key, items: $0.value) }
            .sorted { $0.category.aisleOrder < $1.category.aisleOrder }
    }
}

/// The household settings Claude takes into account.
struct HouseholdProfile {
    var size: Int
    var diet: String
    var allergies: String
    var dislikes: String

    static func current(_ defaults: UserDefaults = .standard) -> HouseholdProfile {
        HouseholdProfile(
            size: defaults.object(forKey: PrefKeys.householdSize) as? Int ?? 2,
            diet: defaults.string(forKey: PrefKeys.diet) ?? "",
            allergies: defaults.string(forKey: PrefKeys.allergies) ?? "",
            dislikes: defaults.string(forKey: PrefKeys.dislikes) ?? ""
        )
    }

    var promptText: String {
        var lines = ["Cooking for \(size) \(size == 1 ? "person" : "people")."]
        if !diet.isEmpty {
            lines.append("Diet: \(diet).")
        }
        if !allergies.isEmpty {
            lines.append("Allergies (never include these): \(allergies).")
        }
        if !dislikes.isEmpty {
            lines.append("Dislikes (avoid): \(dislikes).")
        }
        return lines.joined(separator: "\n")
    }
}

extension Bundle {
    var appVersion: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
