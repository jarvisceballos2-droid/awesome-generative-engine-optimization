import Foundation

/// The pure core of `KitchenStore.addMissing` ("Add all N to list", KB-29). Foundation-only.
enum GroceryMerge {
    /// The ingredients of a dish to put on the grocery list: not staples, not on hand in `kitchen` (`PantryMatch`, a
    /// stand-in counts as on hand) and not already on `list` (an unchecked list item whose trimmed, case-insensitive
    /// name equals the ingredient's, or that `PantryMatch` matches to it). Recipe order, at most one per name.
    static func missing(_ ingredients: [RecipeIngredient], kitchen: [PantryTerm], list: [String]) -> [RecipeIngredient] {
        guard !ingredients.isEmpty else { return [] }
        let listTerms = list.map { PantryTerm($0) }
        // The names on the list, then each name added here: at most one per name.
        var names = Set(list.map(normalized))
        var result: [RecipeIngredient] = []
        for ingredient in ingredients where !ingredient.isStaple {
            let name = normalized(ingredient.name)
            guard !name.isEmpty, !names.contains(name) else { continue }
            let key = IngredientKey(keyword: ingredient.keyword, name: ingredient.name)
            if PantryMatch.firstMatch(for: key, in: kitchen) != nil { continue }
            if PantryMatch.standIn(for: key, in: kitchen) != nil { continue }
            if listTerms.contains(where: { PantryMatch.matches(key, $0) }) { continue }
            result.append(ingredient)
            // Only the same name counts as added. Green onions after an onion are another food the dish needs, so both
            // go on the list even though PantryMatch would match one to the other.
            names.insert(name)
        }
        return result
    }

    private static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
