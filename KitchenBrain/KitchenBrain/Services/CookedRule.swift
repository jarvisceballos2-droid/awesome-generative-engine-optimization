import Foundation

/// Which kitchen items a cooked dinner used up (brief 4.5, KB-14). Foundation-only.
enum CookedRule {
    /// Indices into `kitchen` of the items to remove: each non-staple ingredient of the dish marked in the kitchen is
    /// matched with `PantryMatch` (its `standIn` name when set); a matched item is removed when its category is meat,
    /// seafood or produce. Each kitchen item is removed at most once. Dairy, bakery, pantry, frozen and the rest stay.
    static func usedUp(_ ingredients: [RecipeIngredient], kitchen: [(name: String, category: FoodCategory)]) -> [Int] {
        guard !ingredients.isEmpty, !kitchen.isEmpty else { return [] }
        let names = kitchen.map { $0.name }
        let terms = names.map { PantryTerm($0) }
        var removed = Set<Int>()
        for ingredient in ingredients where ingredient.inPantry && !ingredient.isStaple {
            guard let index = kitchenIndex(for: ingredient, names: names, terms: terms) else { continue }
            if usedUpCategories.contains(kitchen[index].category) {
                removed.insert(index)
            }
        }
        return removed.sorted()
    }

    /// Fresh food a dinner uses up. Everything else (dairy, bakery, pantry, frozen, spices…) usually outlasts one meal.
    private static let usedUpCategories: Set<FoodCategory> = [.meat, .seafood, .produce]

    /// The kitchen item this ingredient came from: the stand-in named on the ingredient ("Kale" for spinach) when there
    /// is one, otherwise the first item `PantryMatch` matches, as the on-hand marks were made.
    private static func kitchenIndex(for ingredient: RecipeIngredient, names: [String], terms: [PantryTerm]) -> Int? {
        if let standIn = ingredient.standIn?.trimmingCharacters(in: .whitespacesAndNewlines), !standIn.isEmpty {
            let wanted = standIn.lowercased()
            if let exact = names.firstIndex(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == wanted }) {
                return exact
            }
            let key = IngredientKey(keyword: nil, name: standIn)
            return terms.firstIndex { PantryMatch.matches(key, $0) }
        }
        let key = IngredientKey(keyword: ingredient.keyword, name: ingredient.name)
        return terms.firstIndex { PantryMatch.matches(key, $0) }
    }
}
