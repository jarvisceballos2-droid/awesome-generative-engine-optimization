// KitchenCatalog.swift
// Kitchen Brain: the local types-and-brands list behind "Which cheese?" (CEO round), and the pure rules of the
// Kitchen home's lists. Foundation only.
//
// - KitchenCatalog: which typed names are generic ("cheese", "eggs") and so open the picker, and a seed list of types
//   and brands for each, shown at once and offline. The AI's `itemOptions(for:shopping:)` answer, when there is one,
//   is merged over it (`merged`). Cheese, eggs, milk, yogurt and bread reuse DemoShoppingData's lists, so the two never
//   disagree; chicken, rice, butter, pasta and tortillas are here.
// - KitchenPick: one specific item, ready to stock (name, amount, place, brand, type, calories).
// - KitchenListRules: the search filter and the "to use soon" count.

import Foundation

// MARK: - The seed catalog

enum KitchenCatalog {
    /// Typed words that mean "some kind of …": the folded word → its catalog key.
    private static let genericWords: [String: String] = [
        "cheese": "cheese", "cheeses": "cheese",
        "egg": "egg", "eggs": "egg",
        "milk": "milk",
        "yogurt": "yogurt", "yoghurt": "yogurt", "yogurts": "yogurt",
        "bread": "bread",
        "chicken": "chicken",
        "rice": "rice",
        "butter": "butter",
        "pasta": "pasta",
        "tortilla": "tortilla", "tortillas": "tortilla",
    ]

    /// The catalog key when `name` is a generic item with nothing more said: "Eggs" → "egg"; "Vital Farms eggs" and
    /// "chicken thighs" → nil (they are specific already).
    static func genericKey(for name: String) -> String? {
        let folded = name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "some ", with: "")
        return genericWords[folded]
    }

    static func isGeneric(_ name: String) -> Bool { genericKey(for: name) != nil }

    /// The seed list for a name (generic or not); empty lists when there is none.
    static func options(for name: String) -> ItemOptions {
        let plain = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = genericKey(for: plain) ?? plain.lowercased()
        switch key {
        case "cheese", "egg", "milk", "yogurt", "bread":
            var found = DemoShoppingData.itemOptions(for: key)
            found.isSample = false
            return found
        default:
            if let local = extra.first(where: { key == $0.key || key.hasSuffix(" " + $0.key) })?.options {
                return local
            }
            return ItemOptions(item: capitalized(plain), varieties: [], brands: [])
        }
    }

    /// The AI's answer over the seed: its types and brands first (they know the cook's stores), then the seed's that it
    /// did not name. A sample answer adds nothing new.
    static func merged(seed: ItemOptions, ai: ItemOptions) -> ItemOptions {
        guard !ai.isSample else { return seed }
        func key(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        var varieties = ai.varieties.filter { !key($0.name).isEmpty }
        let haveVarieties = Set(varieties.map { key($0.name) })
        varieties += seed.varieties.filter { !haveVarieties.contains(key($0.name)) }
        var brands = ai.brands.filter { !key($0.name).isEmpty }
        let haveBrands = Set(brands.map { key($0.name) })
        brands += seed.brands.filter { !haveBrands.contains(key($0.name)) }
        return ItemOptions(item: seed.item, varieties: varieties, brands: brands)
    }

    static func capitalized(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    private static func variety(_ name: String, _ detail: String, _ unit: String, _ per100: Double, _ perUnit: Double,
                                _ category: FoodCategory, _ location: StorageLocation) -> ItemVarietyOption {
        ItemVarietyOption(name: name, detail: detail, unit: unit, caloriesPer100g: per100, caloriesPerUnit: perUnit,
                          category: category.rawValue, location: location.rawValue)
    }

    private static func brand(_ name: String, _ stores: [GroceryStore], _ tier: String, _ note: String = "") -> ItemBrandOption {
        ItemBrandOption(name: name, stores: stores.map(\.rawValue), priceTier: tier, note: note)
    }

    /// Common items DemoShoppingData has no list for. Brands are the ones sold around Aventura, FL.
    private static let extra: [(key: String, options: ItemOptions)] = [
        ("chicken", ItemOptions(item: "Chicken", varieties: [
            variety("Boneless skinless chicken breasts", "Lean; grill, bake, stir-fry.", "lb", 120, 0, .meat, .fridge),
            variety("Boneless skinless chicken thighs", "Juicy; hard to overcook.", "lb", 144, 0, .meat, .fridge),
            variety("Bone-in chicken thighs", "Roasting and braising.", "lb", 209, 0, .meat, .fridge),
            variety("Chicken drumsticks", "Cheap; kids love them.", "lb", 172, 0, .meat, .fridge),
            variety("Whole chicken", "Roast it whole.", "whole", 215, 0, .meat, .fridge),
            variety("Rotisserie chicken", "Cooked; dinner tonight.", "whole", 190, 0, .meat, .fridge),
            variety("Ground chicken", "Burgers, meatballs.", "lb", 143, 0, .meat, .fridge),
        ], brands: [
            brand("Perdue", [.target, .publix, .walmart, .amazonFresh], "mid"),
            brand("Tyson", [.target, .publix, .walmart], "mid"),
            brand("Bell & Evans", [.wholeFoods], "premium", "Air-chilled"),
            brand("Publix", [.publix], "mid", "Publix's brand"),
            brand("365 by Whole Foods Market", [.wholeFoods, .amazonFresh], "mid"),
            brand("Kirkwood", [.aldi], "budget", "Aldi's brand"),
            brand("Good & Gather", [.target], "budget", "Target's brand"),
        ])),
        ("rice", ItemOptions(item: "Rice", varieties: [
            variety("Long-grain white rice", "Everyday side.", "bag", 365, 0, .pantry, .pantry),
            variety("Jasmine rice", "Fragrant; Thai and Asian dishes.", "bag", 365, 0, .pantry, .pantry),
            variety("Basmati rice", "Long, fluffy grains; Indian dishes.", "bag", 360, 0, .pantry, .pantry),
            variety("Brown rice", "Nutty and chewy.", "bag", 370, 0, .pantry, .pantry),
            variety("Medium-grain rice", "Arroz con pollo, paella.", "bag", 360, 0, .pantry, .pantry),
            variety("Instant rice", "Ready in 5 minutes.", "box", 370, 0, .pantry, .pantry),
        ], brands: [
            brand("Mahatma", [.publix, .walmart, .target], "budget"),
            brand("Goya", [.publix, .walmart, .target], "budget"),
            brand("Canilla", [.publix, .walmart], "budget", "Latin favorite"),
            brand("Uncle Ben's / Ben's Original", [.target, .publix, .walmart], "mid"),
            brand("Lundberg", [.wholeFoods, .publix], "premium", "Organic"),
            brand("Earthly Grains", [.aldi], "budget", "Aldi's brand"),
        ])),
        ("butter", ItemOptions(item: "Butter", varieties: [
            variety("Salted butter sticks", "Everyday spreading and cooking.", "lb", 717, 100, .dairy, .fridge),
            variety("Unsalted butter sticks", "Baking.", "lb", 717, 100, .dairy, .fridge),
            variety("Spreadable butter with oil", "Soft from the fridge.", "tub", 640, 90, .dairy, .fridge),
            variety("Grass-fed butter", "Richer, yellower.", "8 oz block", 717, 100, .dairy, .fridge),
        ], brands: [
            brand("Land O Lakes", [.target, .publix, .walmart], "mid"),
            brand("Kerrygold", [.target, .publix, .wholeFoods, .aldi], "premium", "Irish, grass-fed"),
            brand("Publix", [.publix], "budget"),
            brand("Countryside Creamery", [.aldi], "budget", "Aldi's brand"),
            brand("Plugrá", [.publix, .wholeFoods], "premium"),
        ])),
        ("pasta", ItemOptions(item: "Pasta", varieties: [
            variety("Spaghetti", "The classic.", "box", 371, 0, .pantry, .pantry),
            variety("Penne", "Baked pasta, chunky sauces.", "box", 371, 0, .pantry, .pantry),
            variety("Rigatoni", "Hearty sauces.", "box", 371, 0, .pantry, .pantry),
            variety("Whole wheat spaghetti", "More fiber.", "box", 348, 0, .pantry, .pantry),
            variety("Chickpea pasta", "Gluten-free, high protein.", "box", 336, 0, .pantry, .pantry),
            variety("Fresh tortellini", "Cooks in 3 minutes.", "pack", 280, 0, .pantry, .fridge),
        ], brands: [
            brand("Barilla", [.target, .publix, .walmart, .amazonFresh], "mid"),
            brand("De Cecco", [.publix, .wholeFoods], "premium"),
            brand("Banza", [.target, .publix, .wholeFoods], "premium", "Chickpea"),
            brand("Rao's", [.target, .publix, .wholeFoods], "premium"),
            brand("Reggano", [.aldi], "budget", "Aldi's brand"),
            brand("Publix", [.publix], "budget"),
        ])),
        ("tortilla", ItemOptions(item: "Tortillas", varieties: [
            variety("Flour tortillas, burrito size", "Burritos and wraps.", "pack", 300, 210, .bakery, .fridge),
            variety("Flour tortillas, taco size", "Soft tacos, quesadillas.", "pack", 300, 90, .bakery, .fridge),
            variety("Corn tortillas", "Tacos, enchiladas.", "pack", 218, 50, .bakery, .fridge),
            variety("Low-carb tortillas", "High fiber.", "pack", 200, 60, .bakery, .fridge),
        ], brands: [
            brand("Mission", [.target, .publix, .walmart], "mid"),
            brand("Guerrero", [.publix, .walmart], "budget"),
            brand("Siete", [.wholeFoods, .target, .publix], "premium", "Grain-free"),
            brand("Pueblo Lindo", [.aldi], "budget", "Aldi's brand"),
        ])),
    ]
}

// MARK: - One specific item

/// What the picker or a typed line adds: one item as specific as the cook made it.
struct KitchenPick: Equatable {
    var name: String
    var quantity: Double = 1
    var unit: String = ""
    var category: FoodCategory
    var location: StorageLocation
    var brand: String = ""
    var variety: String = ""
    var caloriesPer100g: Double? = nil
    var caloriesPerUnit: Double? = nil

    /// A typed line ("2 lb chicken thighs") in a place: the amount and unit read off the front, the kind guessed.
    static func typed(_ text: String, in place: StorageLocation) -> KitchenPick? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parsed = ItemTextParser.parse(trimmed)
        let name = KitchenCatalog.capitalized(parsed.name.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !name.isEmpty else { return nil }
        let quantity = parsed.quantity.isFinite && parsed.quantity > 0 ? min(parsed.quantity, 999) : 1
        return KitchenPick(name: name, quantity: quantity, unit: parsed.unit,
                           category: CategoryGuesser.guess(name), location: place)
    }

    /// Whole days it keeps where it is: the freezer keeps anything for the frozen aisle's time; otherwise the kind's.
    var shelfLifeDays: Int? {
        location == .freezer ? FoodCategory.frozen.typicalShelfLifeDays : category.typicalShelfLifeDays
    }

    /// The picked type's package as a unit only when it is a plain word ("dozen", "lb", "loaf"): "8 oz bag" with an
    /// amount of 1 would read "1 8 oz bag".
    static func plainUnit(_ unit: String) -> String {
        let trimmed = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isNumber), !trimmed.contains(" ") else { return "" }
        return trimmed
    }
}

// MARK: - List rules

enum KitchenListRules {
    /// True when the item matches a search: every typed word is in its name, brand or type (case-insensitive).
    /// An amount at the front ("2 lb chicken") is read off first, so typing to add also searches.
    static func matches(name: String, brand: String, variety: String, query: String) -> Bool {
        let parsed = ItemTextParser.parse(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let words = parsed.name.lowercased().split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        guard !words.isEmpty else { return true }
        let haystack = [name, brand, variety].joined(separator: " ").lowercased()
        return words.allSatisfy { word in
            if haystack.contains(word) { return true }
            // "eggs" finds "Egg"; "tomatoes" finds "Tomato".
            if word.hasSuffix("es"), haystack.contains(String(word.dropLast(2))) { return true }
            if word.hasSuffix("s"), haystack.contains(String(word.dropLast())) { return true }
            return false
        }
    }

    /// Use within 3 days (today included), not yet past its date.
    static func isUseSoon(days: Int?) -> Bool {
        guard let days else { return false }
        return KitchenLayout.useFirstDays.contains(days)
    }

    static func isPastDate(days: Int?) -> Bool {
        guard let days else { return false }
        return days < 0
    }
}
