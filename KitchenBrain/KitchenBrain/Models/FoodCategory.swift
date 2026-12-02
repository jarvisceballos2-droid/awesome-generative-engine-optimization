import Foundation

/// Grocery-store style categories. The case order is the aisle order used to sort lists.
enum FoodCategory: String, Codable, CaseIterable, Identifiable {
    case produce, bakery, dairy, meat, seafood, frozen, pantry, spices, snacks, beverages, household, other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .produce: return "Produce"
        case .bakery: return "Bakery"
        case .dairy: return "Dairy & Eggs"
        case .meat: return "Meat"
        case .seafood: return "Seafood"
        case .frozen: return "Frozen"
        case .pantry: return "Pantry Staples"
        case .spices: return "Spices & Condiments"
        case .snacks: return "Snacks"
        case .beverages: return "Drinks"
        case .household: return "Household"
        case .other: return "Other"
        }
    }

    var aisleOrder: Int {
        Self.allCases.firstIndex(of: self) ?? Self.allCases.count
    }

    var defaultLocation: StorageLocation {
        switch self {
        case .produce, .dairy, .meat, .seafood:
            return .fridge
        case .frozen:
            return .freezer
        case .bakery:
            return .counter
        default:
            return .pantry
        }
    }

    /// Rough number of days an item keeps after purchase, or nil when it is shelf-stable.
    var typicalShelfLifeDays: Int? {
        switch self {
        case .produce: return 7
        case .bakery: return 5
        case .dairy: return 10
        case .meat: return 3
        case .seafood: return 2
        case .frozen: return 90
        default: return nil
        }
    }
}

enum StorageLocation: String, Codable, CaseIterable, Identifiable {
    case fridge, freezer, pantry, counter

    var id: String { rawValue }

    var label: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .fridge: return "refrigerator"
        case .freezer: return "snowflake"
        case .pantry: return "cabinet"
        case .counter: return "basket"
        }
    }
}

enum MealType: String, CaseIterable, Identifiable {
    case breakfast, lunch, dinner, snack

    var id: String { rawValue }

    var label: String { rawValue.capitalized }

    var headline: String {
        switch self {
        case .breakfast: return "What's for breakfast?"
        case .lunch: return "What's for lunch?"
        case .dinner: return "What's for dinner?"
        case .snack: return "Something to snack on?"
        }
    }

    /// The meal that fits the current time of day.
    static var forNow: MealType {
        switch Calendar.current.component(.hour, from: .now) {
        case 4..<11: return .breakfast
        case 11..<16: return .lunch
        default: return .dinner
        }
    }
}

/// Offline keyword guesser so typed items land in a sensible aisle without calling the AI.
enum CategoryGuesser {
    private static let exactMatches: [String: FoodCategory] = [
        "peanut butter": .pantry,
        "coconut milk": .pantry,
        "ice cream": .frozen,
        "black pepper": .spices,
        "eggplant": .produce,
        "butternut squash": .produce,
    ]

    /// Checked in order: earlier rules win when a name matches several.
    private static let rules: [(FoodCategory, [String])] = [
        (.frozen, ["frozen"]),
        (.dairy, ["milk", "cheese", "yogurt", "yoghurt", "butter", "cream", "egg", "kefir"]),
        (.seafood, ["salmon", "tuna", "shrimp", "fish", "cod", "tilapia", "crab", "scallop", "prawn"]),
        (.meat, ["chicken", "beef", "pork", "bacon", "sausage", "turkey", "ham", "steak", "lamb", "chorizo"]),
        (.spices, ["salt", "cumin", "paprika", "oregano", "cinnamon", "spice", "seasoning", "ketchup", "mustard", "mayo", "hot sauce", "soy sauce"]),
        (.produce, ["apple", "banana", "lettuce", "spinach", "tomato", "onion", "garlic", "potato", "carrot", "pepper",
                    "avocado", "lemon", "lime", "berr", "cilantro", "parsley", "basil", "broccoli", "cucumber", "mushroom",
                    "orange", "grape", "kale", "celery", "zucchini", "melon", "ginger", "scallion", "cabbage", "corn on"]),
        (.bakery, ["bread", "bagel", "tortilla", "bun", "muffin", "croissant", "pita", "baguette"]),
        (.beverages, ["juice", "soda", "coffee", "tea", "water", "wine", "beer", "kombucha"]),
        (.snacks, ["chips", "cracker", "cookie", "popcorn", "nuts", "granola", "pretzel", "chocolate"]),
        (.household, ["paper towel", "toilet", "soap", "detergent", "foil", "trash bag", "sponge", "napkin", "wrap"]),
        (.pantry, ["rice", "pasta", "flour", "sugar", "oil", "beans", "sauce", "cereal", "oats", "vinegar", "broth",
                   "honey", "lentil", "quinoa", "noodle", "stock", "canned"]),
    ]

    static func guess(_ name: String) -> FoodCategory {
        let lowered = name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lowered.isEmpty else { return .other }
        for (phrase, category) in exactMatches where lowered.contains(phrase) {
            return category
        }
        for (category, keywords) in rules where keywords.contains(where: { lowered.contains($0) }) {
            return category
        }
        return .other
    }
}
