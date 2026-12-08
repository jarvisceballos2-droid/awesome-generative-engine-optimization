import Foundation

/// How adventurous tonight's ideas should be.
enum CookingMood: String, CaseIterable, Identifiable {
    case mix, familiar, explore, gourmet

    var id: String { rawValue }

    var label: String {
        switch self {
        case .mix: return "Mix it up"
        case .familiar: return "Family favorites"
        case .explore: return "Something new"
        case .gourmet: return "Gourmet"
        }
    }

    /// The small label above the hero card's title.
    var pickLabel: String {
        switch self {
        case .mix, .familiar: return "Tonight's pick"
        case .explore: return "Try something new"
        case .gourmet: return "Gourmet pick"
        }
    }

    /// What the AI is asked for.
    var promptText: String {
        switch self {
        case .mix:
            return "Mix it up: include at least one dish the family surely knows and at least one from a cuisine they may not cook often."
        case .familiar:
            return "Family favorites: dishes most kids and adults already know and love, made the best way they can be."
        case .explore:
            return "Help the family try something new: real dishes from cuisines they may not cook often, made approachable."
        case .gourmet:
            return "Gourmet: special-occasion, restaurant-level dishes with a standout technique or sauce that are still doable in a home kitchen. Put a plating or make-ahead note in the tip."
        }
    }
}

/// One ingredient of a library recipe.
struct LibraryIngredient: Decodable {
    let name: String
    let amount: String
    /// Lowercase word matched against kitchen item names.
    let keyword: String
    let category: String
    let staple: Bool?

    var isStaple: Bool { staple ?? false }
}

/// A recipe from the cookbook bundled with the app (RecipeLibrary.json).
struct LibraryRecipe: Decodable {
    let title: String
    let cuisine: String
    let meals: [String]
    /// "familiar", "new" or "adventurous": how well a typical family already knows the dish.
    let level: String
    let gourmet: Bool
    /// Links a less familiar dish to one the family knows, e.g. "If you like teriyaki, start here".
    let bridge: String
    let summary: String
    let minutes: Int
    let difficulty: String
    let style: String
    let serves: Int
    let costPerServing: Double
    /// Allergy and house-rule flags: pork, shellfish, alcohol, nuts, peanuts, gluten, dairy, egg, soy, sesame, fish.
    let contains: [String]
    let ingredients: [LibraryIngredient]
    let steps: [String]
    let tip: String
    /// What a vegetarian at the table eats instead (for meat and fish dishes), or a vegan swap.
    let swap: String

    var isFamiliar: Bool { level == "familiar" }

    func has(_ flag: String) -> Bool { contains.contains(flag) }

    func fits(_ meal: MealType) -> Bool { meals.contains(meal.rawValue) }

    /// Title, cuisine and summary in lowercase, for matching what the family asked for.
    var searchText: String {
        "\(title) \(cuisine) \(summary) \(ingredients.map(\.name).joined(separator: " "))".lowercased()
    }

    func draft(have: [String], expiringNames: [String], household: Household) -> RecipeDraft {
        let recipeIngredients = ingredients.map { ingredient in
            RecipeIngredient(
                name: ingredient.name,
                amount: ingredient.amount,
                inPantry: ingredient.isStaple || have.contains { $0.contains(ingredient.keyword) },
                category: FoodCategory(rawValue: ingredient.category)?.rawValue ?? CategoryGuesser.guess(ingredient.name).rawValue
            )
        }
        let usesExpiring = expiringNames.filter { name in
            ingredients.contains { !$0.isStaple && name.lowercased().contains($0.keyword) }
        }
        return RecipeDraft(
            title: title,
            summary: summary,
            minutes: minutes,
            servings: serves,
            difficulty: difficulty,
            style: style,
            usesExpiring: usesExpiring,
            ingredients: recipeIngredients,
            steps: steps,
            tip: tip,
            adaptations: adaptations(for: household),
            estimatedCost: (costPerServing * Double(serves)).rounded(),
            cuisine: cuisine,
            bridge: bridge.isEmpty ? nil : bridge
        )
    }

    /// One line per person who needs a change, e.g. "Maya (vegan): Use chickpeas instead of the chicken".
    private func adaptations(for household: Household) -> [String] {
        let animalExtras = has("dairy") || has("egg")
        var lines: [String] = []
        for member in household.members {
            let name = member.name
            switch member.diet {
            case .vegan:
                if ["meat", "fish"].contains(style) {
                    let extra = animalExtras ? " Leave out the dairy and eggs." : ""
                    lines.append("\(name) (vegan): \(sentence(swap))\(extra)")
                } else if animalExtras {
                    lines.append(swap.isEmpty
                        ? "\(name) (vegan): this one has dairy or eggs, so set some aside before they go in."
                        : "\(name) (vegan): \(sentence(swap))")
                }
            case .vegetarian:
                if ["meat", "fish"].contains(style) {
                    lines.append("\(name) (vegetarian): \(sentence(swap))")
                }
            case .pescatarian:
                if style == "meat" {
                    lines.append("\(name) (pescatarian): \(sentence(swap))")
                }
            case .dairyFree:
                if has("dairy") {
                    let dairy = ingredients.filter { $0.category == "dairy" && !$0.name.lowercased().contains("egg") }
                    let names = dairy.map { $0.name.lowercased() }.joined(separator: ", ")
                    lines.append("\(name) (dairy-free): use a dairy-free swap for the \(names.isEmpty ? "dairy" : names).")
                }
            case .glutenFree:
                if has("gluten") {
                    let gluten = ingredients.filter { ingredient in
                        Self.glutenWords.contains { ingredient.name.lowercased().contains($0) }
                    }
                    let names = gluten.map { $0.name.lowercased() }.joined(separator: ", ")
                    lines.append("\(name) (gluten-free): use gluten-free \(names.isEmpty ? "versions" : names).")
                }
            case .anything:
                break
            }

            let allergy = member.allergies.trimmingCharacters(in: .whitespacesAndNewlines)
            if !allergy.isEmpty {
                // Dishes with an allergen never reach the table (see RecipeLibrary.isSafe).
                lines.append("\(name): no \(allergy.lowercased()) in this dish")
            }
        }
        return lines
    }

    private func sentence(_ text: String) -> String {
        guard !text.isEmpty else { return "make them a simple side tonight." }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return trimmed.hasSuffix(".") ? trimmed : trimmed + "."
    }

    private static let glutenWords = [
        "flour", "bread", "pasta", "spaghetti", "noodle", "tortilla", "soy sauce", "couscous", "bulgur", "panko",
        "pita", "naan", "barley", "farro", "orzo", "udon", "ramen", "phyllo", "pastry", "bun", "roll", "crust",
        "breadcrumb", "wrapper", "semolina", "hoisin", "beer", "penne", "rigatoni", "macaroni", "lasagna", "gnocchi",
    ]
}

/// The cookbook bundled with the app: about 1,500 dishes from 150 cuisines, written for Kitchen Brain.
/// Demo answers come straight from it, and the AI uses it as a starting point.
enum RecipeLibrary {
    /// Every recipe in the app. Loaded once, on first use.
    static let all: [LibraryRecipe] = load()

    private static func load() -> [LibraryRecipe] {
        guard let url = Bundle.main.url(forResource: "RecipeLibrary", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            assertionFailure("RecipeLibrary.json is missing from the app bundle")
            return []
        }
        do {
            return try JSONDecoder().decode([LibraryRecipe].self, from: data)
        } catch {
            assertionFailure("RecipeLibrary.json didn't decode: \(error)")
            return []
        }
    }

    private static let byTitle: [String: LibraryRecipe] = Dictionary(
        all.map { ($0.title.lowercased(), $0) },
        uniquingKeysWith: { first, _ in first }
    )

    static func recipe(titled title: String) -> LibraryRecipe? {
        byTitle[title.lowercased()]
    }

    /// Loads the cookbook off the main thread so the first plan is instant.
    static func preload() {
        Task.detached(priority: .utility) {
            _ = all.count
        }
    }

    // MARK: Picking recipes

    /// The best `count` recipes for this request: safe for everyone at the table, built on what's in
    /// the kitchen, matched to the mood, never repeating `request.avoidTitles`, and varied in cuisine.
    static func suggest(for request: RecipeRequest, household: Household, count: Int) -> [LibraryRecipe] {
        let avoid = Set(request.avoidTitles.map { $0.lowercased() })
        let safety = Safety(household: household)
        let safe = all.filter { !avoid.contains($0.title.lowercased()) && safety.allows($0) }

        // Loosen the mood, then the meal, only if they leave too few dishes. Safety rules never loosen.
        let tiers: [[LibraryRecipe]] = [
            safe.filter { $0.fits(request.mealType) && matches(request.mood, $0) },
            safe.filter { $0.fits(request.mealType) },
            safe.filter { matches(request.mood, $0) },
            safe,
        ]
        let pool = tiers.first { $0.count >= count } ?? safe

        let have = KeywordMatcher(request.pantryNames)
        let expiring = KeywordMatcher(request.expiringNames)
        let wants = Wants(request.preferences)
        let day = Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0

        var scored = pool.map { recipe in
            (recipe: recipe, score: score(recipe, have: have, expiring: expiring, request: request, wants: wants, household: household, day: day))
        }
        scored.sort { $0.score > $1.score }
        // Only the strongest few hundred are worth comparing for variety.
        var candidates = Array(scored.prefix(300))

        let recentCuisines = request.avoidTitles.suffix(6).compactMap { recipe(titled: $0)?.cuisine }
        var picks: [LibraryRecipe] = []
        while picks.count < count, !candidates.isEmpty {
            var bestIndex = 0
            var bestValue = -Double.infinity
            for (index, candidate) in candidates.enumerated() {
                let value = candidate.score - varietyPenalty(candidate.recipe, picks: picks, recentCuisines: recentCuisines, mood: request.mood)
                if value > bestValue {
                    bestValue = value
                    bestIndex = index
                }
            }
            picks.append(candidates.remove(at: bestIndex).recipe)
        }
        return picks
    }

    private static func matches(_ mood: CookingMood, _ recipe: LibraryRecipe) -> Bool {
        switch mood {
        case .mix: return true
        case .familiar: return recipe.isFamiliar && !recipe.gourmet
        case .explore: return !recipe.isFamiliar
        case .gourmet: return recipe.gourmet
        }
    }

    /// Answers "is this keyword in one of these kitchen items?" and remembers each answer. The cookbook
    /// shares a few hundred keywords across 15,000 ingredient lines, so this keeps a pick to milliseconds.
    private final class KeywordMatcher {
        private let names: [String]
        private var answers: [String: Bool] = [:]

        init(_ names: [String]) {
            self.names = names.map { $0.lowercased() }
        }

        func contains(_ keyword: String) -> Bool {
            if let known = answers[keyword] { return known }
            let found = names.contains { $0.contains(keyword) }
            answers[keyword] = found
            return found
        }
    }

    private static func score(
        _ recipe: LibraryRecipe,
        have: KeywordMatcher,
        expiring: KeywordMatcher,
        request: RecipeRequest,
        wants: Wants,
        household: Household,
        day: Int
    ) -> Double {
        var score = 0.0
        var missing = 0
        for ingredient in recipe.ingredients where !ingredient.isStaple {
            if have.contains(ingredient.keyword) {
                score += 2
            } else {
                missing += 1
            }
            if request.prioritizeExpiring && expiring.contains(ingredient.keyword) {
                score += 5
            }
        }
        // Fewer things to buy is better.
        score -= Double(missing) * 0.4

        score += wants.bonus(for: recipe)

        if household.rules.budget {
            score += recipe.costPerServing <= 3 ? 3 : (recipe.costPerServing > 6 ? -4 : 0)
        }
        if request.mealType != .dinner && recipe.minutes > 45 {
            score -= 3
        }
        if request.mood == .explore && recipe.gourmet {
            score -= 2
        }
        // A steady shuffle that changes each day, so the same kitchen doesn't always get the same picks.
        score += Double(stableHash("\(recipe.title)|\(day)") % 1000) / 1000 * 6
        return score
    }

    private static func varietyPenalty(_ recipe: LibraryRecipe, picks: [LibraryRecipe], recentCuisines: [String], mood: CookingMood) -> Double {
        var penalty = 0.0
        penalty += Double(picks.filter { $0.cuisine == recipe.cuisine }.count) * 8
        penalty += Double(recentCuisines.filter { $0 == recipe.cuisine }.count) * 3
        penalty += Double(picks.filter { $0.style == recipe.style }.count) * 1.5
        if mood == .mix {
            // At least one dish they know and at least one to try.
            if !picks.isEmpty && picks.allSatisfy(\.isFamiliar) && recipe.isFamiliar {
                penalty += 5
            }
            if !picks.isEmpty && !picks.contains(where: \.isFamiliar) && !recipe.isFamiliar {
                penalty += 5
            }
        }
        return penalty
    }

    /// FNV-1a, so the daily shuffle is the same on every launch (Swift's hashValue changes per launch).
    private static func stableHash(_ text: String) -> Int {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return Int(hash % 1_000_000)
    }

    // MARK: Safety

    /// House rules, allergies, dislikes and diets everyone shares. These always apply.
    private struct Safety {
        let kosher: Bool
        let halal: Bool
        let flags: Set<String>
        let words: [String]
        let dislikes: [String]
        let members: [HouseholdMember]

        init(household: Household) {
            kosher = household.rules.kosher
            halal = household.rules.halal
            members = household.members
            var flags = Set<String>()
            var words: [String] = []
            for member in household.members {
                for term in Self.terms(member.allergies) {
                    let found = Self.flags(for: term)
                    if found.isEmpty {
                        words.append(term)
                    } else {
                        flags.formUnion(found)
                    }
                }
            }
            self.flags = flags
            self.words = words
            dislikes = Self.terms(household.rules.dislikes)
        }

        func allows(_ recipe: LibraryRecipe) -> Bool {
            if kosher {
                if recipe.has("pork") || recipe.has("shellfish") { return false }
                if recipe.style == "meat" && (recipe.has("dairy") || recipe.has("fish")) { return false }
            }
            if halal && (recipe.has("pork") || recipe.has("alcohol")) { return false }
            if recipe.contains.contains(where: { flags.contains($0) }) { return false }
            // Building lowercase text for 1,500 recipes isn't free, so only when there's something to look for.
            if !words.isEmpty || !dislikes.isEmpty {
                let names = recipe.ingredients.map { $0.name.lowercased() }
                if words.contains(where: { word in names.contains { $0.contains(word) } }) { return false }
                let text = recipe.title.lowercased() + " " + names.joined(separator: " ")
                if dislikes.contains(where: { text.contains($0) }) { return false }
            }
            // A dish nobody at the table can eat as written isn't worth suggesting.
            if !members.isEmpty && members.allSatisfy({ $0.diet.excludes(style: recipe.style) }) { return false }
            if !members.isEmpty && members.allSatisfy({ $0.diet == .glutenFree }) && recipe.has("gluten") { return false }
            if !members.isEmpty && members.allSatisfy({ $0.diet == .vegan }) && (recipe.has("dairy") || recipe.has("egg")) { return false }
            return true
        }

        /// "Tree nuts, shellfish and kiwi" -> ["tree nut", "shellfish", "kiwi"].
        static func terms(_ text: String) -> [String] {
            text.lowercased()
                .replacingOccurrences(of: " and ", with: ",")
                .replacingOccurrences(of: ";", with: ",")
                .replacingOccurrences(of: "/", with: ",")
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { $0.count >= 3 }
                .map { term in
                    // "peanuts" -> "peanut", but keep words like "fish" and "molasses".
                    term.hasSuffix("s") && !term.hasSuffix("ss") && term.count > 4 ? String(term.dropLast()) : term
                }
        }

        static func flags(for term: String) -> Set<String> {
            var flags = Set<String>()
            let peanut = term.contains("peanut")
            if peanut { flags.insert("peanuts") }
            if term.contains("tree nut") || ["almond", "cashew", "walnut", "pecan", "pistachio", "hazelnut", "macadamia", "pine nut"].contains(where: { term.contains($0) }) {
                flags.insert("nuts")
            } else if !peanut && (term == "nut" || term.hasSuffix(" nut")) {
                flags.formUnion(["nuts", "peanuts"])
            }
            if ["shellfish", "shrimp", "prawn", "crab", "lobster", "clam", "mussel", "oyster", "scallop", "squid"].contains(where: { term.contains($0) }) {
                flags.insert("shellfish")
            }
            if term == "fish" || term.hasSuffix(" fish") || ["salmon", "tuna", "cod", "anchov"].contains(where: { term.contains($0) }) {
                if term != "shellfish" { flags.insert("fish") }
            }
            if ["gluten", "wheat", "celiac", "coeliac"].contains(where: { term.contains($0) }) { flags.insert("gluten") }
            if ["dairy", "milk", "lactose", "cheese", "casein"].contains(where: { term.contains($0) }) { flags.insert("dairy") }
            if term.contains("egg") { flags.insert("egg") }
            if term.contains("soy") { flags.insert("soy") }
            if term.contains("sesame") { flags.insert("sesame") }
            if term.contains("pork") { flags.insert("pork") }
            if term.contains("alcohol") { flags.insert("alcohol") }
            return flags
        }
    }

    // MARK: What the family asked for

    /// Reads the "Anything specific?" box: "quick", "spicy", "Thai", "kid-friendly"...
    private struct Wants {
        let words: [String]
        let quick: Bool
        let spicy: Bool
        let kids: Bool
        let light: Bool
        let cheap: Bool
        let comfort: Bool

        init(_ text: String) {
            let lower = text.lowercased()
            let filler: Set<String> = ["something", "anything", "with", "that", "this", "tonight", "want", "like", "some", "make", "food", "dinner", "lunch", "meal", "please", "really", "very", "maybe"]
            words = lower
                .components(separatedBy: CharacterSet.letters.inverted)
                .filter { $0.count >= 4 && !filler.contains($0) }
            quick = ["quick", "fast", "easy", "weeknight", "simple", "minutes"].contains(where: { lower.contains($0) })
            spicy = ["spicy", "spice", "hot", "heat", "chili", "kick"].contains(where: { lower.contains($0) })
            kids = ["kid", "child", "picky", "toddler"].contains(where: { lower.contains($0) })
            light = ["healthy", "light", "fresh", "lean", "salad"].contains(where: { lower.contains($0) })
            cheap = ["cheap", "budget", "inexpensive", "frugal"].contains(where: { lower.contains($0) })
            comfort = ["comfort", "cozy", "hearty", "warm"].contains(where: { lower.contains($0) })
        }

        var isEmpty: Bool {
            words.isEmpty && !quick && !spicy && !kids && !light && !cheap && !comfort
        }

        func bonus(for recipe: LibraryRecipe) -> Double {
            guard !isEmpty else { return 0 }
            var bonus = 0.0
            let text = recipe.searchText
            for word in words where text.contains(word) {
                bonus += 6
            }
            if quick { bonus += recipe.minutes <= 30 ? 5 : (recipe.minutes > 60 ? -5 : 0) }
            if spicy && ["chili", "chile", "jalapeño", "jalapeno", "spicy", "cayenne", "gochujang", "harissa", "sriracha", "chipotle", "pepper flakes", "berbere"].contains(where: { text.contains($0) }) {
                bonus += 5
            }
            if kids { bonus += recipe.isFamiliar ? 4 : -2 }
            if light && ["vegetarian", "vegan", "fish"].contains(recipe.style) { bonus += 3 }
            if cheap { bonus += recipe.costPerServing <= 3 ? 4 : 0 }
            if comfort && ["stew", "soup", "braise", "bake", "casserole", "pie", "curry", "chili", "roast"].contains(where: { text.contains($0) }) {
                bonus += 4
            }
            return bonus
        }
    }
}
