import Foundation

/// The cookbook with everything matching needs worked out once.
struct CookbookIndex: Sendable {
    let recipes: [LibraryRecipe]
    /// Same order as `recipes`.
    let facts: [DishFacts]
    /// Same order as `recipes`; per recipe, one key per ingredient in `ingredients` order.
    let keys: [[IngredientKey]]

    /// Lookups derived from the arrays above, plus small per-household caches. Not part of the interface.
    private let lookup: IndexLookup

    init(recipes: [LibraryRecipe]) {
        var facts: [DishFacts] = []
        var keys: [[IngredientKey]] = []
        var nonStapleKeyIDs: [[Int]] = []
        var distinctKeys: [IngredientKey] = []
        var keyIDs: [String: Int] = [:]
        facts.reserveCapacity(recipes.count)
        keys.reserveCapacity(recipes.count)
        nonStapleKeyIDs.reserveCapacity(recipes.count)
        for recipe in recipes {
            facts.append(recipe.facts)
            var row: [IngredientKey] = []
            var nonStaple: [Int] = []
            row.reserveCapacity(recipe.ingredients.count)
            for ingredient in recipe.ingredients {
                // About 3,200 distinct (keyword, name) pairs across 19,000 lines: each pair is split once.
                let text = ingredient.keyword + "\u{1F}" + ingredient.name
                let id: Int
                if let known = keyIDs[text] {
                    id = known
                } else {
                    id = distinctKeys.count
                    distinctKeys.append(IngredientKey(keyword: ingredient.keyword, name: ingredient.name))
                    keyIDs[text] = id
                }
                row.append(distinctKeys[id])
                if !ingredient.isStaple {
                    nonStaple.append(id)
                }
            }
            keys.append(row)
            nonStapleKeyIDs.append(nonStaple)
        }
        self.recipes = recipes
        self.facts = facts
        self.keys = keys
        self.lookup = IndexLookup(recipes: recipes, keys: keys, distinctKeys: distinctKeys, nonStapleKeyIDs: nonStapleKeyIDs)
    }

    func recipe(titled title: String) -> LibraryRecipe? {
        lookup.row(titled: title).map { recipes[$0] }
    }

    func facts(titled title: String) -> DishFacts? {
        lookup.row(titled: title).map { facts[$0] }
    }

    /// spec (f) "Ranking": hard filter, tiers, score, variety.
    func suggest(_ request: RecipeRequest, household: Household, count: Int) -> [LibraryRecipe] {
        let start = DispatchTime.now().uptimeNanoseconds
        let ranked = rank(request, household: household, count: count, fewestSwaps: false)
        let milliseconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        PerfLog.shared.log("plan.suggest", milliseconds: milliseconds, note: "tier: \(ranked.tier)")
        return ranked.rows.map { recipes[$0] }
    }

    /// The ask entry point: cookbook answers for a query, best first. With `everyoneUnchanged` and no dish that every
    /// member eats unchanged, falls back to the dishes with the fewest swaps (`everyoneWithSwaps`), so the
    /// "Everyone can eat it" shortcut never comes back empty while any dish passes the hard filter.
    ///
    /// The query is laid over `request`: its `maxMinutes` and `mood` replace the request's when set; its `mustUse`
    /// and `everyoneUnchanged` add to the request's. Spec (f8): titles holding every word come first.
    func search(_ query: AskQuery, request: RecipeRequest, household: Household, count: Int) -> [LibraryRecipe] {
        guard count > 0, !recipes.isEmpty else { return [] }
        var request = request
        if let maxMinutes = query.maxMinutes {
            request.maxMinutes = maxMinutes
        }
        if let mood = query.mood {
            request.mood = mood
        }
        for name in query.mustUse where !request.mustUse.contains(name) {
            request.mustUse.append(name)
        }
        request.everyoneUnchanged = request.everyoneUnchanged || query.everyoneUnchanged

        // `words` are FoodText words already; splitting again keeps hand-built queries ("Colombian") working.
        let words = IndexLookup.matchWords(query.words.flatMap { FoodText.words($0) })
        if words.isEmpty {
            // Same as `suggest` with the query's constraints.
            let ranked = rank(request, household: household, count: count, fewestSwaps: false).rows
            if !ranked.isEmpty || !request.everyoneUnchanged {
                return ranked.map { recipes[$0] }
            }
            return rank(request, household: household, count: count, fewestSwaps: true).rows.map { recipes[$0] }
        }
        return searchRows(words, request: request, household: household, count: count).map { recipes[$0] }
    }

    /// Dinners (meal "dinner") this table can eat: passes `TableScreen`; with `everyoneUnchanged`, `everyoneCanEat`;
    /// within `maxMinutes` when given. For "Building your kitchen brain" (`BrainLines`).
    func dinnerCount(for household: Household, maxMinutes: Int?, everyoneUnchanged: Bool = false) -> Int {
        let screened = lookup.screened(for: household, facts: facts)
        let dinner = IndexLookup.bit(for: .dinner)
        var total = 0
        for row in recipes.indices where lookup.mealMask[row] & dinner != 0 && screened[row].allowed {
            if everyoneUnchanged && !screened[row].everyoneCanEat { continue }
            if let maxMinutes, recipes[row].minutes > maxMinutes { continue }
            total += 1
        }
        return total
    }

    /// Cookbook dishes for the plan picker (KB-17): title or cuisine words match `text` (all dishes when empty),
    /// allowed for the table, dinners first, then by title.
    ///
    /// Whole words, except that the last word may be the start of a word, so the list narrows while the cook types
    /// ("tac" already finds tacos).
    func browse(matching text: String, household: Household, limit: Int) -> [LibraryRecipe] {
        guard limit > 0, !recipes.isEmpty else { return [] }
        let words = IndexLookup.matchWords(FoodText.words(text))
        let whole = words.dropLast()
        let last = words.last
        let screened = lookup.screened(for: household, facts: facts)
        var rows: [Int] = []
        for row in recipes.indices where screened[row].allowed {
            let titleWords = lookup.titleWords[row]
            let cuisineWords = lookup.cuisineWords[row]
            guard whole.allSatisfy({ titleWords.contains($0) || cuisineWords.contains($0) }) else { continue }
            if let last {
                let starts: (String) -> Bool = { $0.hasPrefix(last) }
                guard titleWords.contains(where: starts) || cuisineWords.contains(where: starts) else { continue }
            }
            rows.append(row)
        }
        let dinner = IndexLookup.bit(for: .dinner)
        let mealMask = lookup.mealMask
        rows.sort { a, b in
            let aDinner = mealMask[a] & dinner != 0
            let bDinner = mealMask[b] & dinner != 0
            if aDinner != bDinner { return aDinner }
            let order = recipes[a].title.compare(recipes[b].title, options: [.caseInsensitive, .diacriticInsensitive])
            if order != .orderedSame { return order == .orderedAscending }
            return a < b
        }
        return rows.prefix(limit).map { recipes[$0] }
    }

    // MARK: Ranking

    /// Rows of the best `count` dishes and the tier they came from. With `fewestSwaps`, `everyoneUnchanged` reads
    /// "nobody left out" (`everyoneWithSwaps`) and each swap costs more than every other score term together, so the
    /// dishes with the fewest swaps come first (the `search` fallback).
    private func rank(_ request: RecipeRequest, household: Household, count: Int, fewestSwaps: Bool) -> (rows: [Int], tier: String) {
        let lookup = self.lookup
        let recipes = self.recipes
        guard count > 0, !recipes.isEmpty else { return ([], "none") }
        let screened = lookup.screened(for: household, facts: facts)
        let rules = RankRules(request, household: household, recipes: recipes, facts: facts, lookup: lookup)

        var candidates: [Int] = []
        candidates.reserveCapacity(recipes.count)
        for row in recipes.indices where rules.passesScreen(screened[row], fewestSwaps: fewestSwaps) {
            let title = lookup.titleLower[row]
            if rules.avoid.contains(title) || rules.notAgain.contains(title) { continue }
            if !rules.usesEveryMustUse(row) { continue }
            candidates.append(row)
        }

        // Loosen the mood, then the time cap, then the meal, only when they leave too few dishes. Rules never loosen.
        let meal = IndexLookup.bit(for: request.mealType)
        let mood = request.mood
        let maxMinutes = request.maxMinutes
        let fitsMeal: (Int) -> Bool = { lookup.mealMask[$0] & meal != 0 }
        let fitsMood: (Int) -> Bool = { lookup.fits(mood, row: $0) }
        let fitsTime: (Int) -> Bool = { row in maxMinutes.map { recipes[row].minutes <= $0 } ?? true }
        let tiers: [(name: String, test: (Int) -> Bool)] = [
            ("meal + mood + time", { fitsMeal($0) && fitsMood($0) && fitsTime($0) }),
            ("meal + time", { fitsMeal($0) && fitsTime($0) }),
            ("meal + mood", { fitsMeal($0) && fitsMood($0) }),
            ("meal", fitsMeal),
            ("mood", fitsMood),
        ]
        var pool = candidates
        var tier = "all"
        for candidateTier in tiers {
            let rows = candidates.filter(candidateTier.test)
            if rows.count >= count {
                pool = rows
                tier = candidateTier.name
                break
            }
        }

        var scored: [(row: Int, score: Double)] = pool.map { row in
            var score = rules.score(row, screened[row])
            if fewestSwaps {
                score -= Double(screened[row].swaps) * 100
            }
            return (row, score)
        }
        scored.sort { $0.score != $1.score ? $0.score > $1.score : $0.row < $1.row }
        // Only the strongest few hundred are worth comparing for variety.
        var shortlist = Array(scored.prefix(300))

        let recentCuisines = request.avoidTitles.suffix(6).compactMap { title in
            lookup.row(titled: title).map { recipes[$0].cuisine }
        }
        var picks: [Int] = []
        while picks.count < count, !shortlist.isEmpty {
            var bestIndex = 0
            var bestValue = -Double.infinity
            for (index, candidate) in shortlist.enumerated() {
                let value = candidate.score - varietyPenalty(candidate.row, picks: picks, recentCuisines: recentCuisines, mood: mood)
                if value > bestValue {
                    bestValue = value
                    bestIndex = index
                }
            }
            picks.append(shortlist.remove(at: bestIndex).row)
        }
        return (picks, tier)
    }

    private func varietyPenalty(_ row: Int, picks: [Int], recentCuisines: [String], mood: CookingMood) -> Double {
        let recipe = recipes[row]
        let familiar = lookup.familiar
        var penalty = 0.0
        penalty += Double(picks.filter { recipes[$0].cuisine == recipe.cuisine }.count) * 8
        penalty += Double(recentCuisines.filter { $0 == recipe.cuisine }.count) * 3
        penalty += Double(picks.filter { recipes[$0].style == recipe.style }.count) * 1.5
        if mood == .mix && !picks.isEmpty {
            // At least one dish they know and at least one to try.
            if familiar[row] && picks.allSatisfy({ familiar[$0] }) {
                penalty += 5
            }
            if !familiar[row] && !picks.contains(where: { familiar[$0] }) {
                penalty += 5
            }
        }
        return penalty
    }

    /// Spec (f8) with words. First, titles holding every word (those that use every `mustUse` item first, so "chicken
    /// tacos" with chicken in the kitchen starts with chicken tacos; then the best `suggest` score): they ignore the
    /// time cap, "Not again", the meal, `everyoneUnchanged` and, as a filter, `mustUse`, but not the hard filter or
    /// `avoidTitles` (today's "Not tonight"). Then dishes matching words in the cuisine or its group (4), title (5),
    /// ingredient names (2) and summary (1), summed over the words; dishes for the meal before others of the same
    /// weight; then the `suggest` score. The time cap, `mustUse` and `everyoneUnchanged` filter only that second group;
    /// when `everyoneUnchanged` leaves it empty, it is worked out again with nobody left out, fewest swaps first. Whole
    /// words only (KB-12).
    private func searchRows(_ words: [String], request: RecipeRequest, household: Household, count: Int) -> [Int] {
        let lookup = self.lookup
        let recipes = self.recipes
        let screened = lookup.screened(for: household, facts: facts)
        let rules = RankRules(request, household: household, recipes: recipes, facts: facts, lookup: lookup)
        let wordSets = lookup.recipeWords()
        let groups = words.map { IndexLookup.cuisines(namedBy: $0) }
        let meal = IndexLookup.bit(for: request.mealType)

        var titleRows: [(row: Int, usesKitchen: Bool, score: Double)] = []
        var others: [Int] = []
        for row in recipes.indices where screened[row].allowed {
            let title = lookup.titleLower[row]
            if rules.avoid.contains(title) { continue }
            let titleWords = lookup.titleWords[row]
            if words.allSatisfy({ titleWords.contains($0) }) {
                titleRows.append((row, rules.usesEveryMustUse(row), rules.score(row, screened[row])))
            } else if !rules.notAgain.contains(title) {
                others.append(row)
            }
        }
        titleRows.sort { a, b in
            if a.usesKitchen != b.usesKitchen { return a.usesKitchen }
            if a.score != b.score { return a.score > b.score }
            return a.row < b.row
        }

        func matching(fewestSwaps: Bool) -> [Int] {
            var found: [(row: Int, swaps: Int, weight: Int, meal: Bool, score: Double)] = []
            for row in others where rules.passesScreen(screened[row], fewestSwaps: fewestSwaps) {
                if let maxMinutes = request.maxMinutes, recipes[row].minutes > maxMinutes { continue }
                let titleWords = lookup.titleWords[row]
                let cuisineWords = lookup.cuisineWords[row]
                let cuisine = lookup.cuisineLower[row]
                var weight = 0
                for (index, word) in words.enumerated() {
                    if cuisineWords.contains(word) || groups[index].contains(cuisine) { weight += 4 }
                    if titleWords.contains(word) { weight += 5 }
                    if wordSets[row].ingredients.contains(word) { weight += 2 }
                    if wordSets[row].summary.contains(word) { weight += 1 }
                }
                guard weight > 0, rules.usesEveryMustUse(row) else { continue }
                let swaps = fewestSwaps ? screened[row].swaps : 0
                found.append((row, swaps, weight, lookup.mealMask[row] & meal != 0, rules.score(row, screened[row])))
            }
            found.sort { a, b in
                if a.swaps != b.swaps { return a.swaps < b.swaps }
                if a.weight != b.weight { return a.weight > b.weight }
                if a.meal != b.meal { return a.meal }
                if a.score != b.score { return a.score > b.score }
                return a.row < b.row
            }
            return found.map { $0.row }
        }

        var otherRows = matching(fewestSwaps: false)
        if otherRows.isEmpty && request.everyoneUnchanged {
            otherRows = matching(fewestSwaps: true)
        }
        return Array((titleRows.map { $0.row } + otherRows).prefix(count))
    }
}

// MARK: - Private helpers

/// One dish as a household's `TableScreen` sees it.
private struct Screened: Sendable {
    var allowed: Bool
    var everyoneCanEat: Bool
    var everyoneWithSwaps: Bool
    var doesNotFit: Int
    var swaps: Int
}

/// The words of one recipe, for search and the "Anything specific?" box.
private struct RecipeWords: Sendable {
    var summary: Set<String>
    var ingredients: Set<String>
    /// Title, cuisine, summary and ingredient names together.
    var all: Set<String>
}

/// Lookups worked out once per index, plus small caches. Immutable except the caches, which the lock guards.
private final class IndexLookup: @unchecked Sendable {
    let titleLower: [String]
    let titleWords: [[String]]
    let cuisineLower: [String]
    let cuisineWords: [[String]]
    let mealMask: [UInt8]
    let familiar: [Bool]
    let gourmet: [Bool]
    /// FNV-1a state after "<title>|", so the daily shuffle only hashes the day on each call.
    let titleSeeds: [UInt64]
    let keys: [[IngredientKey]]
    let distinctKeys: [IngredientKey]
    /// Every word of each distinct key's keyword and name. Spec (g7) rules 1 and 2 both look for the item's words
    /// among the ingredient's or the other way round, so a kitchen item only ever matches a key it shares a word with.
    let keyWords: [[String]]
    /// Per recipe, the distinct key of each non-staple ingredient.
    let nonStapleKeyIDs: [[Int]]
    private let summaries: [String]
    private let rows: [String: Int]

    private let lock = NSLock()
    private var screens: [(household: Household, rows: [Screened])] = []
    private var wordSets: [RecipeWords]?

    init(recipes: [LibraryRecipe], keys: [[IngredientKey]], distinctKeys: [IngredientKey], nonStapleKeyIDs: [[Int]]) {
        var rows: [String: Int] = [:]
        var cuisineWordsByName: [String: [String]] = [:]
        var titleLower: [String] = []
        var titleWords: [[String]] = []
        var cuisineLower: [String] = []
        var cuisineWords: [[String]] = []
        var mealMask: [UInt8] = []
        var familiar: [Bool] = []
        var gourmet: [Bool] = []
        var titleSeeds: [UInt64] = []
        for (row, recipe) in recipes.enumerated() {
            let title = recipe.title.lowercased()
            if rows[title] == nil {
                rows[title] = row
            }
            titleLower.append(title)
            titleWords.append(FoodText.words(recipe.title))
            cuisineLower.append(recipe.cuisine.lowercased())
            if let known = cuisineWordsByName[recipe.cuisine] {
                cuisineWords.append(known)
            } else {
                let split = FoodText.words(recipe.cuisine)
                cuisineWordsByName[recipe.cuisine] = split
                cuisineWords.append(split)
            }
            var mask: UInt8 = 0
            for meal in recipe.meals {
                if let type = MealType(rawValue: meal) {
                    mask |= Self.bit(for: type)
                }
            }
            mealMask.append(mask)
            familiar.append(recipe.level == "familiar")
            gourmet.append(recipe.gourmet)
            titleSeeds.append(Self.fnv(Array((recipe.title + "|").utf8), from: Self.fnvStart))
        }
        self.rows = rows
        self.titleLower = titleLower
        self.titleWords = titleWords
        self.cuisineLower = cuisineLower
        self.cuisineWords = cuisineWords
        self.mealMask = mealMask
        self.familiar = familiar
        self.gourmet = gourmet
        self.titleSeeds = titleSeeds
        self.keys = keys
        self.distinctKeys = distinctKeys
        self.keyWords = distinctKeys.map { key in
            var words: [String] = []
            for word in key.keyword + key.name where !words.contains(word) {
                words.append(word)
            }
            return words
        }
        self.nonStapleKeyIDs = nonStapleKeyIDs
        self.summaries = recipes.map { $0.summary }
    }

    func row(titled title: String) -> Int? {
        rows[title.lowercased()]
    }

    func fits(_ mood: CookingMood, row: Int) -> Bool {
        switch mood {
        case .mix: return true
        case .familiar: return familiar[row] && !gourmet[row]
        case .explore: return !familiar[row]
        case .gourmet: return gourmet[row]
        }
    }

    /// Each dish's verdict for this household, worked out once and kept for the last four households, so moods,
    /// "more", asks and counts for the same table never screen the cookbook again.
    func screened(for household: Household, facts: [DishFacts]) -> [Screened] {
        lock.lock()
        if let hit = screens.first(where: { $0.household == household }) {
            lock.unlock()
            return hit.rows
        }
        lock.unlock()

        // Worked out outside the lock; two callers at the same moment may both do it, with the same result.
        let screen = TableScreen(household)
        let result: [Screened] = facts.map { dish in
            guard screen.allows(dish) else {
                return Screened(allowed: false, everyoneCanEat: false, everyoneWithSwaps: false, doesNotFit: 0, swaps: 0)
            }
            let fit = screen.fit(dish)
            return Screened(
                allowed: true,
                everyoneCanEat: fit.everyoneCanEat,
                everyoneWithSwaps: fit.everyoneWithSwaps,
                doesNotFit: fit.members.filter { $0.verdict == .doesNotFit }.count,
                swaps: fit.swapCount
            )
        }

        lock.lock()
        screens.removeAll { $0.household == household }
        screens.insert((household, result), at: 0)
        if screens.count > 4 {
            screens.removeLast(screens.count - 4)
        }
        lock.unlock()
        return result
    }

    /// Summary and ingredient-name words per recipe, worked out on first use (only asks and the "Anything specific?"
    /// box need them).
    func recipeWords() -> [RecipeWords] {
        lock.lock()
        if let wordSets {
            lock.unlock()
            return wordSets
        }
        lock.unlock()

        var built: [RecipeWords] = []
        built.reserveCapacity(keys.count)
        for row in keys.indices {
            let summary = Set(FoodText.words(summaries[row]))
            var ingredients = Set<String>()
            for key in keys[row] {
                ingredients.formUnion(key.name)
            }
            var all = summary.union(ingredients)
            all.formUnion(titleWords[row])
            all.formUnion(cuisineWords[row])
            built.append(RecipeWords(summary: summary, ingredients: ingredients, all: all))
        }

        lock.lock()
        if wordSets == nil {
            wordSets = built
        }
        let result = wordSets ?? built
        lock.unlock()
        return result
    }

    // MARK: Tables

    /// Joining words never decide a match: "chicken and rice" finds "Chicken & rice".
    static let joiningWords: Set<String> = ["and", "or", "of", "with", "the", "a", "an"]

    /// The words that take part in matching, in order, without joining words and repeats.
    static func matchWords(_ words: [String]) -> [String] {
        var result: [String] = []
        for word in words where !joiningWords.contains(word) && !result.contains(word) {
            result.append(word)
        }
        return result
    }

    static func bit(for meal: MealType) -> UInt8 {
        switch meal {
        case .breakfast: return 1
        case .lunch: return 2
        case .dinner: return 4
        case .snack: return 8
        }
    }

    static let fnvStart: UInt64 = 0xcbf29ce484222325

    /// FNV-1a, so the daily shuffle is the same on every launch (Swift's hashValue changes per launch).
    static func fnv(_ bytes: [UInt8], from state: UInt64) -> UInt64 {
        var hash = state
        for byte in bytes {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return hash
    }

    /// Spec (f3) step 4: questionnaire label → the cookbook's cuisines.
    static let cuisineGroups: [(label: String, cuisines: [String])] = [
        ("Italian", ["Italian", "Italian-American"]),
        ("Mexican", ["Mexican", "Tex-Mex", "New Mexican"]),
        ("Latin American", ["Peruvian", "Brazilian", "Argentine", "Colombian", "Cuban", "Puerto Rican", "Venezuelan", "Chilean", "Dominican", "Guatemalan", "Costa Rican", "Ecuadorian", "Salvadoran", "Nicaraguan", "Panamanian", "Honduran", "Bolivian", "Uruguayan", "Paraguayan"]),
        ("Indian", ["Indian", "Pakistani", "Sri Lankan", "Bangladeshi", "Nepali", "Bhutanese"]),
        ("Chinese", ["Chinese", "Chinese-American", "Sichuan", "Cantonese", "Hong Kong", "Taiwanese", "Shanghainese", "Yunnan", "Hunan", "Dongbei", "Beijing", "Xinjiang", "Hakka", "Shandong", "Fujian"]),
        ("Japanese", ["Japanese"]),
        ("Korean", ["Korean"]),
        ("Thai and Vietnamese", ["Thai", "Vietnamese", "Cambodian", "Laotian"]),
        ("Mediterranean", ["Greek", "Spanish", "Portuguese", "Cypriot", "Mediterranean", "Moroccan", "Tunisian", "Algerian"]),
        ("Middle Eastern", ["Turkish", "Iranian", "Lebanese", "Egyptian", "Syrian", "Palestinian", "Iraqi", "Jordanian", "Israeli", "Saudi", "Omani", "Emirati", "Kuwaiti", "Yemeni", "Levantine", "Afghan"]),
        ("French", ["French", "Québécois", "Belgian", "Swiss"]),
        ("American comfort", ["American", "Southern", "Soul food", "Cajun", "Creole", "Midwestern", "New England", "Barbecue", "Pacific Northwest", "Hawaiian", "Canadian"]),
    ]

    /// Lowercased cookbook cuisines liked through these questionnaire labels (a label that is itself a cuisine counts).
    static func likedCuisines(_ labels: [String]) -> Set<String> {
        var liked = Set<String>()
        for label in labels {
            let lower = label.lowercased()
            liked.insert(lower)
            for group in cuisineGroups where group.label.lowercased() == lower {
                for cuisine in group.cuisines {
                    liked.insert(cuisine.lowercased())
                }
            }
        }
        return liked
    }

    /// Group label words ("Thai and Vietnamese" → thai, vietnamese) with each group's lowercased cuisines.
    private static let groupWords: [(words: Set<String>, cuisines: Set<String>)] = cuisineGroups.map { group in
        (Set(matchWords(FoodText.words(group.label))), Set(group.cuisines.map { $0.lowercased() }))
    }

    /// Lowercased cuisines of every group whose label holds `word` ("chinese" → Sichuan, Cantonese, …).
    static func cuisines(namedBy word: String) -> Set<String> {
        var found = Set<String>()
        for group in groupWords where group.words.contains(word) {
            found.formUnion(group.cuisines)
        }
        return found
    }
}

/// Answers "is this ingredient one of these kitchen items?" for one ranking call, remembering each distinct key.
/// Only items sharing a word with the key are tried (see `IndexLookup.keyWords`).
private final class KitchenMatcher {
    private let items: [PantryTerm]
    private let lookup: IndexLookup
    private var itemsByWord: [String: [Int]] = [:]
    /// Per distinct key: 0 not asked yet, 1 in the kitchen, 2 not.
    private var answers: [UInt8]

    init(_ names: [String], lookup: IndexLookup) {
        let items = names.map { PantryTerm($0) }
        self.items = items
        self.lookup = lookup
        self.answers = items.isEmpty ? [] : [UInt8](repeating: 0, count: lookup.distinctKeys.count)
        for (index, item) in items.enumerated() {
            for word in item.words where itemsByWord[word]?.last != index {
                itemsByWord[word, default: []].append(index)
            }
        }
    }

    func matches(_ keyID: Int) -> Bool {
        guard !items.isEmpty else { return false }
        let known = answers[keyID]
        if known != 0 {
            return known == 1
        }
        let key = lookup.distinctKeys[keyID]
        var found = false
        search: for word in lookup.keyWords[keyID] {
            for index in itemsByWord[word] ?? [] where PantryMatch.matches(key, items[index]) {
                found = true
                break search
            }
        }
        answers[keyID] = found ? 1 : 2
        return found
    }
}

/// Everything one ranking call needs, worked out once per call.
private struct RankRules {
    let request: RecipeRequest
    let recipes: [LibraryRecipe]
    let facts: [DishFacts]
    let lookup: IndexLookup
    let budget: Bool
    let avoid: Set<String>
    let notAgain: Set<String>
    let loved: Set<String>
    let recent: Set<String>
    let liked: Set<String>
    let have: KitchenMatcher
    let expiring: KitchenMatcher?
    let mustUse: [KitchenMatcher]
    let wants: Wants
    let wantWords: [RecipeWords]
    let dayBytes: [UInt8]

    init(_ request: RecipeRequest, household: Household, recipes: [LibraryRecipe], facts: [DishFacts], lookup: IndexLookup) {
        self.request = request
        self.recipes = recipes
        self.facts = facts
        self.lookup = lookup
        budget = household.rules.budget
        avoid = Set(request.avoidTitles.map { $0.lowercased() })
        notAgain = Set(request.notAgainTitles.map { $0.lowercased() })
        loved = Set(request.lovedTitles.map { $0.lowercased() })
        recent = Set(request.recentTitles.map { $0.lowercased() })
        liked = IndexLookup.likedCuisines(request.likedCuisines)
        have = KitchenMatcher(request.pantryNames, lookup: lookup)
        expiring = request.prioritizeExpiring && !request.expiringNames.isEmpty
            ? KitchenMatcher(request.expiringNames, lookup: lookup)
            : nil
        mustUse = request.mustUse.map { KitchenMatcher([$0], lookup: lookup) }
        wants = Wants(request.preferences)
        wantWords = wants.readsRecipeWords ? lookup.recipeWords() : []
        // A steady shuffle that changes each day, so the same kitchen doesn't always get the same picks.
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        dayBytes = Array(String(day).utf8)
    }

    /// The hard filter (`TableScreen.allows`), plus `everyoneUnchanged` (with `fewestSwaps`: nobody left out).
    func passesScreen(_ screened: Screened, fewestSwaps: Bool) -> Bool {
        guard screened.allowed else { return false }
        if request.everyoneUnchanged {
            return fewestSwaps ? screened.everyoneWithSwaps : screened.everyoneCanEat
        }
        return true
    }

    /// Each "must use" kitchen item is in the kitchen for a non-staple ingredient of the dish.
    func usesEveryMustUse(_ row: Int) -> Bool {
        mustUse.allSatisfy { item in lookup.nonStapleKeyIDs[row].contains { item.matches($0) } }
    }

    /// Spec (f3) step 3: today's score with `PantryMatch`, plus the table's fit, liked cuisines, "Loved it" and
    /// dishes cooked lately.
    func score(_ row: Int, _ screened: Screened) -> Double {
        let recipe = recipes[row]
        var score = 0.0
        var missing = 0
        for keyID in lookup.nonStapleKeyIDs[row] {
            if have.matches(keyID) {
                score += 2
            } else {
                missing += 1
            }
            if let expiring, expiring.matches(keyID) {
                score += 5
            }
        }
        // Fewer things to buy is better.
        score -= Double(missing) * 0.4

        if !wants.isEmpty {
            score += wants.bonus(
                recipe,
                familiar: lookup.familiar[row],
                spicyTag: facts[row].tags[.spicy] != nil,
                words: row < wantWords.count ? wantWords[row].all : [],
                keys: lookup.keys[row]
            )
        }
        if budget {
            score += recipe.costPerServing <= 3 ? 3 : (recipe.costPerServing > 6 ? -4 : 0)
        }
        if request.mealType != .dinner && recipe.minutes > 45 {
            score -= 3
        }
        if request.mood == .explore && recipe.gourmet {
            score -= 2
        }
        let hash = IndexLookup.fnv(dayBytes, from: lookup.titleSeeds[row])
        score += Double(hash % 1000) / 1000 * 6

        if screened.everyoneCanEat {
            score += 4
        }
        score -= Double(screened.doesNotFit) * 3
        score -= Double(screened.swaps)
        if liked.contains(lookup.cuisineLower[row]) {
            score += 2
        }
        let title = lookup.titleLower[row]
        if loved.contains(title) {
            score += 2
        }
        if recent.contains(title) {
            score -= 6
        }
        return score
    }
}

/// Reads the "Anything specific?" box: "quick", "spicy", "Thai", "kid-friendly"… Every test compares whole
/// `FoodText.words` (KB-12): "egg" never finds "eggplant"; "eggs" finds "2 large eggs".
private struct Wants {
    /// The words to look for in a recipe (stemmed), without filler.
    let words: [String]
    let quick: Bool
    let spicy: Bool
    let kids: Bool
    let light: Bool
    let cheap: Bool
    let comfort: Bool

    /// Today's filler words, plus short words that say nothing about food (three-letter words now count, so "egg"
    /// and "ham" are wants); compared as stems.
    private static let filler: Set<String> = stems([
        "something", "anything", "with", "that", "this", "tonight", "want", "like", "some", "make", "food", "dinner",
        "lunch", "meal", "please", "really", "very", "maybe",
        "the", "and", "for", "not", "but", "can", "has", "had", "you", "our", "its", "any", "all", "get", "got", "let",
        "out", "too", "try", "was", "are", "who", "how", "why", "one", "two", "lot", "bit", "day", "way", "hot", "kid",
    ])
    private static let quickWords = stems(["quick", "fast", "easy", "weeknight", "simple", "minutes"])
    private static let spicyWants = stems(["spicy", "spice", "hot", "heat", "chili", "kick"])
    private static let kidWords = stems(["kid", "child", "children", "picky", "toddler"])
    private static let lightWords = stems(["healthy", "light", "fresh", "lean", "salad"])
    private static let cheapWords = stems(["cheap", "budget", "inexpensive", "frugal"])
    private static let comfortWants = stems(["comfort", "cozy", "hearty", "warm"])
    /// Recipe words that make a dish spicy: today's list as whole words ("pepper flakes" is checked as a phrase).
    private static let spicyWords = stems(["chili", "chile", "jalapeño", "spicy", "cayenne", "gochujang", "harissa", "sriracha", "chipotle", "berbere"])
    private static let pepperFlakes = FoodText.words("pepper flakes")
    private static let comfortWords = stems(["stew", "soup", "braise", "braised", "bake", "baked", "casserole", "pie", "curry", "chili", "roast", "roasted"])

    private static func stems(_ list: [String]) -> Set<String> {
        Set(list.flatMap { FoodText.words($0) })
    }

    init(_ text: String) {
        let all = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : FoodText.words(text)
        let set = Set(all)
        var words: [String] = []
        for word in all where word.count >= 3 && !Self.filler.contains(word) && !words.contains(word) {
            words.append(word)
        }
        self.words = words
        quick = !set.isDisjoint(with: Self.quickWords)
        spicy = !set.isDisjoint(with: Self.spicyWants)
        kids = !set.isDisjoint(with: Self.kidWords)
        light = !set.isDisjoint(with: Self.lightWords)
        cheap = !set.isDisjoint(with: Self.cheapWords)
        comfort = !set.isDisjoint(with: Self.comfortWants)
    }

    var isEmpty: Bool {
        words.isEmpty && !quick && !spicy && !kids && !light && !cheap && !comfort
    }

    /// True when `bonus` looks at the recipe's words.
    var readsRecipeWords: Bool {
        !words.isEmpty || spicy || comfort
    }

    func bonus(_ recipe: LibraryRecipe, familiar: Bool, spicyTag: Bool, words recipeWords: Set<String>, keys: [IngredientKey]) -> Double {
        var bonus = 0.0
        for word in words where recipeWords.contains(word) {
            bonus += 6
        }
        if quick {
            bonus += recipe.minutes <= 30 ? 5 : (recipe.minutes > 60 ? -5 : 0)
        }
        if spicy {
            let hot = spicyTag
                || !recipeWords.isDisjoint(with: Self.spicyWords)
                || keys.contains { FoodText.contains(Self.pepperFlakes, in: $0.name) }
            if hot {
                bonus += 5
            }
        }
        if kids {
            bonus += familiar ? 4 : -2
        }
        if light && ["vegetarian", "vegan", "fish"].contains(recipe.style) {
            bonus += 3
        }
        if cheap {
            bonus += recipe.costPerServing <= 3 ? 4 : 0
        }
        if comfort && !recipeWords.isDisjoint(with: Self.comfortWords) {
            bonus += 4
        }
        return bonus
    }
}
