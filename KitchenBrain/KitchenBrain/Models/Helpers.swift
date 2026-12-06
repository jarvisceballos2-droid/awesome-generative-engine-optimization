import Foundation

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

/// Scales the number at the start of an amount: "2 lb" × 1.5 → "3 lb", "½ cup" × 2 → "1 cup".
enum AmountScaler {
    private static let fractionGlyphs: [Character: Double] = ["½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3]

    static func scale(_ amount: String, by factor: Double) -> String {
        guard abs(factor - 1) > 0.001, !amount.isEmpty else { return amount }
        let characters = Array(amount)
        var index = 0
        var digits = ""
        while index < characters.count, characters[index].isASCII, characters[index].isNumber || characters[index] == "." {
            digits.append(characters[index])
            index += 1
        }
        var value = Double(digits) ?? 0
        var found = !digits.isEmpty

        if index < characters.count, let fraction = fractionGlyphs[characters[index]] {
            value += fraction
            found = true
            index += 1
        } else if found, index < characters.count, characters[index] == "/" {
            var denominator = ""
            var cursor = index + 1
            while cursor < characters.count, characters[cursor].isASCII, characters[cursor].isNumber {
                denominator.append(characters[cursor])
                cursor += 1
            }
            if let bottom = Double(denominator), bottom > 0 {
                value /= bottom
                index = cursor
            }
        }

        guard found, value > 0, value * factor < 1_000_000 else { return amount }
        let rest = String(characters[index...])
        return format(value * factor) + rest
    }

    private static func format(_ value: Double) -> String {
        let whole = Int(value)
        let remainder = value - Double(whole)
        let glyphs: [(Double, String)] = [(0, ""), (0.25, "¼"), (1.0 / 3, "⅓"), (0.5, "½"), (2.0 / 3, "⅔"), (0.75, "¾"), (1, "")]
        let nearest = glyphs.min { abs($0.0 - remainder) < abs($1.0 - remainder) } ?? (0, "")
        if nearest.0 == 1 {
            return "\(whole + 1)"
        }
        if whole == 0 {
            return nearest.1.isEmpty ? value.formatted(.number.precision(.fractionLength(0...1))) : nearest.1
        }
        return "\(whole)\(nearest.1)"
    }
}

/// Typical store prices by aisle, for the weekly budget estimate. Real prices need a store API.
enum PriceEstimator {
    static func estimate(_ item: GroceryItem) -> Double {
        let base: Double
        switch item.category {
        case .produce: base = 2.5
        case .bakery: base = 3.5
        case .dairy: base = 4
        case .meat: base = 9
        case .seafood: base = 11
        case .frozen: base = 4.5
        case .pantry: base = 3
        case .spices: base = 4
        case .snacks: base = 4
        case .beverages: base = 4.5
        case .household: base = 6
        case .other: base = 4
        }
        let count = item.unit.isEmpty ? min(max(item.quantity, 1), 6) : 1
        let perUnit = item.unit.isEmpty && item.category == .produce ? base * 0.5 : base
        return perUnit * count
    }
}

extension Bundle {
    var appVersion: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
