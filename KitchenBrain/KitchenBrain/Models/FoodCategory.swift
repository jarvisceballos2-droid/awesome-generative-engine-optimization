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

    /// The Kitchen tab's sections, in order: Fridge · Freezer · Pantry. Counter items show under Pantry.
    static let kitchenTabs: [StorageLocation] = [.fridge, .freezer, .pantry]

    /// The Kitchen tab this location shows under (`kitchenTabs`): itself, or `.pantry` for the counter.
    var kitchenTab: StorageLocation { self == .counter ? .pantry : self }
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
    /// Spec (g8) step 1: whole-word phrases that decide before the other word rules ("ice cream" first, so
    /// "Peanut butter ice cream" is frozen).
    private static let exactMatches: [(phrase: [String], category: FoodCategory)] = {
        let phrases: [(String, FoodCategory)] = [
            ("ice cream", .frozen),
            ("peanut butter", .pantry),
            ("coconut milk", .pantry),
            ("black pepper", .spices),
            ("eggplant", .produce),
            ("butternut squash", .produce),
            ("green bean", .produce),
        ]
        return phrases.map { (phrase: FoodText.words($0.0), category: $0.1) }
    }()

    /// Step 4: one of these words followed by "milk" is a drink.
    private static let plantMilkWords: Set<String> = ["almond", "oat", "soy", "rice", "cashew", "hemp"]

    /// Step 5: the last of these words in the name decides.
    private static let productWords: [String: FoodCategory] = {
        let lists: [(FoodCategory, [String])] = [
            (.beverages, ["juice", "soda", "coffee", "tea", "water", "wine", "beer", "kombucha", "lemonade", "ale"]),
            (.pantry, ["broth", "stock", "bouillon", "sauce", "paste", "vinegar", "oil", "flour", "sugar", "rice", "pasta",
                       "noodle", "bean", "lentil", "chickpea", "quinoa", "oat", "cereal", "jam", "jelly"]),
            (.spices, ["powder", "flake", "seasoning", "spice", "salt", "ketchup", "mustard", "mayo", "mayonnaise"]),
            (.snacks, ["chip", "cracker", "cookie", "popcorn", "pretzel", "granola", "candy", "chocolate"]),
            (.bakery, ["bread", "bun", "bagel", "tortilla", "muffin", "croissant", "pita", "baguette", "roll"]),
        ]
        var words: [String: FoodCategory] = [:]
        for (category, list) in lists {
            for word in list {
                for stemmed in FoodText.words(word) { words[stemmed] = category }
            }
        }
        return words
    }()

    /// Step 6: checked in order, earlier rules win when a name matches several. Whole stemmed words, never substrings,
    /// with the words the old substring test caught inside longer words added as words of their own.
    private static let rules: [(category: FoodCategory, phrases: [[String]])] = {
        let lists: [(FoodCategory, [String])] = [
            (.frozen, ["frozen"]),
            (.dairy, ["milk", "cheese", "yogurt", "yoghurt", "butter", "cream", "egg", "kefir",
                      "buttermilk", "cheddar", "mozzarella", "parmesan"]),
            (.seafood, ["salmon", "tuna", "shrimp", "fish", "cod", "tilapia", "crab", "scallop", "prawn"]),
            (.meat, ["chicken", "beef", "pork", "bacon", "sausage", "turkey", "ham", "steak", "lamb", "chorizo"]),
            (.spices, ["salt", "cumin", "paprika", "oregano", "cinnamon", "spice", "seasoning", "ketchup", "mustard", "mayo", "hot sauce", "soy sauce"]),
            (.produce, ["apple", "banana", "lettuce", "spinach", "tomato", "onion", "garlic", "potato", "carrot", "pepper",
                        "avocado", "lemon", "lime", "berry", "strawberry", "blueberry", "raspberry", "blackberry", "cranberry",
                        "cilantro", "parsley", "basil", "broccoli", "cucumber", "mushroom", "orange", "grape", "kale", "celery",
                        "zucchini", "melon", "ginger", "scallion", "cabbage", "corn on the cob",
                        "pineapple", "watermelon", "grapefruit", "cantaloupe", "honeydew", "mango", "pear", "peach",
                        "cauliflower", "asparagus", "leek", "shallot", "romaine"]),
            (.bakery, ["bread", "bagel", "tortilla", "bun", "muffin", "croissant", "pita", "baguette"]),
            (.beverages, ["juice", "soda", "coffee", "tea", "water", "wine", "beer", "kombucha"]),
            (.snacks, ["chips", "cracker", "cookie", "popcorn", "nuts", "granola", "pretzel", "chocolate",
                       "walnut", "peanut", "hazelnut", "almond", "cashew", "pecan", "pistachio"]),
            (.household, ["paper towel", "toilet", "soap", "detergent", "foil", "trash bag", "sponge", "napkin", "wrap"]),
            (.pantry, ["rice", "pasta", "flour", "sugar", "oil", "beans", "sauce", "cereal", "oats", "vinegar", "broth",
                       "honey", "lentil", "quinoa", "noodle", "stock", "canned"]),
        ]
        return lists.map { list in (category: list.0, phrases: list.1.map { FoodText.words($0) }) }
    }()

    /// Spec (g8), on whole stemmed words: "frozen", then "canned"/"tinned", then the exact phrases, plant milks, the
    /// last product word, the rule lists, and `.other`.
    static func guess(_ name: String) -> FoodCategory {
        let words = FoodText.words(name)
        guard !words.isEmpty else { return .other }
        // Steps 2 and 3, checked before step 1 so "Frozen green beans" and "Canned butternut squash" keep their aisle.
        if words.contains("frozen") { return .frozen }
        if words.contains("canned") || words.contains("tinned") { return .pantry }
        for match in exactMatches where FoodText.contains(match.phrase, in: words) {
            return match.category
        }
        for index in words.indices.dropLast() where words[index + 1] == "milk" && plantMilkWords.contains(words[index]) {
            return .beverages
        }
        for word in words.reversed() {
            if let category = productWords[word] { return category }
        }
        for rule in rules where rule.phrases.contains(where: { FoodText.contains($0, in: words) }) {
            return rule.category
        }
        return .other
    }
}
