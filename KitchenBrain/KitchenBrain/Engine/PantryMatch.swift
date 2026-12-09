import Foundation

/// A kitchen item's name, split once for matching.
struct PantryTerm: Hashable, Sendable {
    let name: String
    let words: [String]

    init(_ name: String) {
        self.name = name
        self.words = FoodText.words(name)
    }
}

/// A recipe ingredient, split once for matching.
struct IngredientKey: Hashable, Sendable {
    /// `FoodText.words` of the cookbook keyword, or of the name when there is no keyword (AI dishes).
    let keyword: [String]
    /// `FoodText.words` of the full ingredient name.
    let name: [String]

    init(keyword: String?, name: String) {
        let nameWords = FoodText.words(name)
        let keywordWords = keyword.map(FoodText.words) ?? []
        self.keyword = keywordWords.isEmpty ? nameWords : keywordWords
        self.name = nameWords
    }
}

/// Decides "is this ingredient in the kitchen?" (spec (g7), KB-12): whole words, singular and plural alike, with
/// vetoes for the words that turn a food into another product (chicken broth is not chicken, coconut milk is not milk).
enum PantryMatch {
    /// True when the kitchen item is this ingredient (spec (g) "On-hand matching").
    static func matches(_ ingredient: IngredientKey, _ item: PantryTerm) -> Bool {
        // Both rules need a word the item shares with the ingredient; most pairs share none.
        guard sharesWord(item.words, ingredient) else { return false }
        // Rule 1. An AI ingredient has no keyword, so its whole name is the key: its descriptors ("fresh spinach",
        // "shredded cheddar") are dropped first. A cookbook keyword is used as written.
        let key = ingredient.keyword == ingredient.name ? withoutDescriptors(ingredient.keyword) : ingredient.keyword
        if forwardMatch(key, in: item.words, ownName: ingredient.name) { return true }
        // Rule 2.
        return reverseMatch(withoutDescriptors(item.words), in: withoutDescriptors(ingredient.name))
    }

    /// The first kitchen item that is this ingredient.
    static func firstMatch(for ingredient: IngredientKey, in kitchen: [PantryTerm]) -> PantryTerm? {
        kitchen.first { matches(ingredient, $0) }
    }

    /// A kitchen item from the same `FoodRules.swapGroups` group ("kale" for "spinach"); nil when nothing fits.
    /// Callers ask only after `firstMatch` found nothing.
    static func standIn(for ingredient: IngredientKey, in kitchen: [PantryTerm]) -> PantryTerm? {
        let wanted = groups(of: ingredient.name)
        guard wanted != 0 else { return nil }
        return kitchen.first { groups(of: $0.words) & wanted != 0 }
    }

    // MARK: - Private

    /// Rule 1 "next" words: a word right after the food that makes it another product (chicken broth, lemon juice,
    /// corn tortillas, ice cream, cream of tartar).
    private static let nextWords: Set<String> = stems([
        "broth", "stock", "bouillon", "juice", "vinegar", "curd", "jam", "jelly", "soup", "sauce", "paste", "powder",
        "extract", "oil", "milk", "butter", "flour", "starch", "noodle", "chip", "cracker", "tortilla", "water",
        "cider", "jerky", "syrup", "wine", "soda", "tea", "seed", "leaf", "zest", "cream", "ale", "of",
    ])

    /// Rule 2 "next" words: rule 1's without juice and zest (fresh lemons do give lemon juice and zest).
    private static let reverseNextWords: Set<String> = nextWords.subtracting(stems(["juice", "zest"]))

    /// Rule 1 "previous" words: a word right before the food that makes it another food (coconut milk, peanut
    /// butter, sour cream). "eyed" is added for the (g7) fixture "Black-eyed peas" ≠ "pea".
    private static let previousWords: Set<String> = stems([
        "coconut", "almond", "soy", "oat", "cashew", "peanut", "sour", "ice", "evaporated", "condensed", "eyed",
    ])

    /// Rule 2 descriptors, dropped from both sides before the reverse comparison.
    private static let descriptors: Set<String> = stems([
        "fresh", "large", "small", "medium", "boneless", "skinless", "chopped", "diced", "minced", "sliced", "ripe",
        "raw", "whole", "organic", "finely", "roughly", "peeled", "shredded", "grated", "crushed", "cooked", "leftover",
    ])

    /// One-word kitchen items too vague for the reverse rule ("Pepper" is not "red bell pepper").
    private static let vagueItems: Set<String> = stems([
        "pepper", "oil", "sauce", "vinegar", "cheese", "bean", "nut", "seed", "flour", "sugar", "salt", "spice", "herb",
        "stock", "broth",
    ])

    private static let sweet = FoodText.stem("sweet")
    private static let potato = FoodText.stem("potato")
    private static let cream = FoodText.stem("cream")
    private static let cheese = FoodText.stem("cheese")

    /// The stand-in groups' phrases by first word: (group index, phrase words).
    private static let groupPhrases: [String: [(group: Int, words: [String])]] = {
        var index: [String: [(group: Int, words: [String])]] = [:]
        for (group, phrases) in FoodRules.swapGroups.enumerated() {
            for phrase in phrases {
                guard let first = phrase.first else { continue }
                index[first, default: []].append((group, phrase))
            }
        }
        return index
    }()

    private static func stems(_ words: [String]) -> Set<String> {
        Set(words.map { FoodText.stem($0) })
    }

    /// True when some item word is a word of the ingredient's keyword or name.
    private static func sharesWord(_ itemWords: [String], _ ingredient: IngredientKey) -> Bool {
        for word in itemWords where ingredient.name.contains(word) || ingredient.keyword.contains(word) {
            return true
        }
        return false
    }

    /// `words` without the descriptors; the same array when it holds none.
    private static func withoutDescriptors(_ words: [String]) -> [String] {
        guard words.contains(where: { descriptors.contains($0) }) else { return words }
        return words.filter { !descriptors.contains($0) }
    }

    /// True when `needle` (not empty) starts at `start` in `hay`, with `start + needle.count <= hay.count`.
    private static func occurs(_ needle: [String], in hay: [String], at start: Int) -> Bool {
        var offset = 0
        while offset < needle.count {
            if hay[start + offset] != needle[offset] { return false }
            offset += 1
        }
        return true
    }

    /// Rule 1: `key` occurs in the item's words and no veto applies at that occurrence.
    private static func forwardMatch(_ key: [String], in item: [String], ownName: [String]) -> Bool {
        let count = key.count
        guard count > 0, count <= item.count else { return false }
        for start in 0...(item.count - count) where occurs(key, in: item, at: start) {
            if forwardKeeps(key, in: item, at: start, ownName: ownName) { return true }
        }
        return false
    }

    /// Rule 1's vetoes for `key` found at `start` in `item`. A neighbouring word that is part of the ingredient's own
    /// name never vetoes ("Toasted sesame seeds" is met by Sesame seeds). A stand-in phrase passes an empty name.
    private static func forwardKeeps(_ key: [String], in item: [String], at start: Int, ownName: [String]) -> Bool {
        let end = start + key.count
        if end < item.count {
            let next = item[end]
            if !ownName.contains(next) {
                if nextWords.contains(next) { return false }                       // chicken broth is not chicken
                if key.count == 1, key[0] == cream, next == cheese { return false } // cream cheese is not cream
            }
        }
        if start > 0 {
            let previous = item[start - 1]
            if !ownName.contains(previous) {
                if previousWords.contains(previous) { return false }               // coconut milk is not milk
                if previous == sweet, key[0] == potato { return false }            // sweet potatoes are not potatoes
                if previous == cream, key[0] == cheese { return false }            // cream cheese is not plain cheese
            }
        }
        return true
    }

    /// Rule 2: the item's words occur in the ingredient's name (both without descriptors) and no veto applies.
    private static func reverseMatch(_ item: [String], in name: [String]) -> Bool {
        let count = item.count
        guard count > 0, count <= name.count else { return false }
        if count == 1, vagueItems.contains(item[0]) { return false }
        for start in 0...(name.count - count) where occurs(item, in: name, at: start) {
            let end = start + count
            if end < name.count {
                let next = name[end]
                if reverseNextWords.contains(next) { continue }                    // Garlic is not garlic powder
                if count == 1, item[0] == cream, next == cheese { continue }        // Cream is not cream cheese
            }
            if start > 0 {
                let previous = name[start - 1]
                if previousWords.contains(previous) { continue }                   // Milk is not coconut milk
                if previous == sweet, item[0] == potato { continue }               // Potatoes are not sweet potatoes
                if previous == cream, item[0] == cheese { continue }               // Cheese is not cream cheese
            }
            return true
        }
        return false
    }

    /// The stand-in groups whose phrases occur in `words` by rule 1, as a bit set (bit i = group i).
    private static func groups(of words: [String]) -> Int {
        let plain = withoutDescriptors(words)
        var found = 0
        for (start, word) in plain.enumerated() {
            guard let candidates = groupPhrases[word] else { continue }
            for candidate in candidates where found & (1 << candidate.group) == 0 {
                guard start + candidate.words.count <= plain.count, occurs(candidate.words, in: plain, at: start),
                      forwardKeeps(candidate.words, in: plain, at: start, ownName: []) else { continue }
                found |= 1 << candidate.group
            }
        }
        return found
    }
}
