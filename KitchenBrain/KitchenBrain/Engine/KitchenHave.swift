import Foundation

/// Brand and type words for rows and prompts. Foundation only (tested on Linux).
enum ItemDetails {
    /// "Tillamook · Medium cheddar", "Tillamook", "Medium cheddar" or "". Brand first, as on a shelf label.
    static func line(brand: String, variety: String) -> String {
        let parts = [brand, variety]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.joined(separator: " \u{00B7} ")
    }

    /// The name with its brand and type for the AI: "Cheese (Tillamook, medium cheddar)". A type that already
    /// repeats the name ("Large brown eggs" for "Eggs") is used alone in the brackets.
    static func described(name: String, brand: String, variety: String) -> String {
        let extras = [brand, variety]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !extras.isEmpty else { return name }
        return "\(name) (\(extras.joined(separator: ", ")))"
    }
}

/// "Do we already have it?" for a grocery line, a plan ingredient or a poll dish: matches a wanted name against the
/// kitchen the way recipes do (`PantryMatch`: whole words, singular and plural alike, "chicken broth" is not
/// "chicken"), so "eggs" finds "Large brown eggs" and "cheddar" finds "Cheese (medium cheddar)".
/// Foundation only; `GroceryItem.alreadyHave(in:)` is the SwiftData-side wrapper.
enum KitchenHave {
    /// One kitchen item as the matcher sees it.
    struct Candidate: Hashable, Sendable {
        var name: String
        var variety: String = ""
        /// Items at 0 (used up) never count as had.
        var quantity: Double = 1

        init(name: String, variety: String = "", quantity: Double = 1) {
            self.name = name
            self.variety = variety
            self.quantity = quantity
        }
    }

    /// The index in `kitchen` of the first item that covers `wanted`, or nil. An item whose name (or type) is the same
    /// words as the wanted name wins over a looser match. `variety` is the wanted type, if any; it is tried after the
    /// plain name, so "Eggs" with variety "Large brown eggs" still matches a kitchen "Eggs".
    static func matchIndex(for wanted: String, variety: String = "", in kitchen: [Candidate]) -> Int? {
        let wantedKeys = [wanted, variety]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !wantedKeys.isEmpty else { return nil }
        let usable = kitchen.indices.filter { kitchen[$0].quantity > 0 }

        // 1. Same words (singular and plural alike).
        let wantedWords = Set(wantedKeys.map { FoodText.words($0) })
        if let exact = usable.first(where: { index in
            let item = kitchen[index]
            return wantedWords.contains(FoodText.words(item.name)) || (!item.variety.isEmpty && wantedWords.contains(FoodText.words(item.variety)))
        }) {
            return exact
        }

        // 2. Recipe matching, both ways round (PantryMatch has a forward and a reverse rule).
        for key in wantedKeys {
            let ingredient = IngredientKey(keyword: nil, name: key)
            if let found = usable.first(where: { index in
                let item = kitchen[index]
                if PantryMatch.matches(ingredient, PantryTerm(item.name)) { return true }
                return !item.variety.isEmpty && PantryMatch.matches(ingredient, PantryTerm(item.variety))
            }) {
                return found
            }
        }
        return nil
    }

    /// Convenience: the matching kitchen item's name, or nil.
    static func match(_ wanted: String, in kitchen: [Candidate]) -> Candidate? {
        matchIndex(for: wanted, in: kitchen).map { kitchen[$0] }
    }
}
