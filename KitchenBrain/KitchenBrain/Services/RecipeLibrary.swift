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

    /// Unchanged signature (used by DemoKitchenAI.swift:13); now matches with PantryMatch.
    func draft(have: [String], expiringNames: [String], household: Household) -> RecipeDraft {
        draft(
            kitchen: have.map { PantryTerm($0) },
            expiring: expiringNames.map { PantryTerm($0) },
            household: household
        )
    }

    /// Fast path for many recipes: kitchen and expiring names already split.
    ///
    /// Spec (f3) step 5: servings = max(plates, serves), amounts scaled only up (KB-19); `inPantry` = staple, on hand
    /// or a stand-in; `usesExpiring` = expiring items on hand for a non-staple ingredient; one adaptation line per
    /// member who is not `.fits` (KB-02: nothing is claimed that was not checked).
    func draft(kitchen: [PantryTerm], expiring: [PantryTerm], household: Household) -> RecipeDraft {
        let plates = household.plates
        let servings = max(plates, serves)
        let factor = serves > 0 && plates > serves ? Double(plates) / Double(serves) : 1
        var nonStapleKeys: [IngredientKey] = []
        var recipeIngredients: [RecipeIngredient] = []
        recipeIngredients.reserveCapacity(ingredients.count)
        for ingredient in ingredients {
            var inPantry = ingredient.isStaple
            var standIn: String? = nil
            if !ingredient.isStaple {
                let key = IngredientKey(keyword: ingredient.keyword, name: ingredient.name)
                nonStapleKeys.append(key)
                if PantryMatch.firstMatch(for: key, in: kitchen) != nil {
                    inPantry = true
                } else if let item = PantryMatch.standIn(for: key, in: kitchen) {
                    inPantry = true
                    standIn = item.name
                }
            }
            recipeIngredients.append(RecipeIngredient(
                name: ingredient.name,
                amount: factor == 1 ? ingredient.amount : AmountScaler.scale(ingredient.amount, by: factor),
                inPantry: inPantry,
                category: FoodCategory(rawValue: ingredient.category)?.rawValue ?? CategoryGuesser.guess(ingredient.name).rawValue,
                staple: ingredient.isStaple,
                keyword: ingredient.keyword,
                standIn: standIn
            ))
        }
        let usesExpiring = expiring
            .filter { item in nonStapleKeys.contains { PantryMatch.matches($0, item) } }
            .map(\.name)
        return RecipeDraft(
            title: title,
            summary: summary,
            minutes: minutes,
            servings: servings,
            difficulty: difficulty,
            style: style,
            usesExpiring: usesExpiring,
            ingredients: recipeIngredients,
            steps: steps,
            tip: tip,
            adaptations: Self.fitLines(TableScreen(household).fit(facts), household: household),
            estimatedCost: costPerServing * Double(servings),
            cuisine: cuisine,
            bridge: bridge.isEmpty ? nil : bridge,
            origin: .cookbook,
            contains: contains,
            swapHint: swap
        )
    }

    /// Built with `scansTitle: false` (spec (g2) step 4).
    var facts: DishFacts {
        DishFacts(
            title: title,
            style: style,
            ingredientNames: ingredients.map(\.name),
            cookbookFlags: contains,
            swapHint: swap,
            scansTitle: false
        )
    }

    /// "<name>: <swap>" for a member who can eat it with a swap, "Not for <name>: <reason>" for one who can't.
    private static func fitLines(_ fit: TableFit, household: Household) -> [String] {
        var lines: [String] = []
        for memberFit in fit.members where memberFit.verdict != .fits {
            guard let member = household.members.first(where: { $0.id == memberFit.memberID }) else { continue }
            switch memberFit.verdict {
            case .fits:
                break
            case .fitsWithSwap:
                lines.append("\(member.name): \(memberFit.swap)")
            case .doesNotFit:
                lines.append("Not for \(member.name): \(memberFit.reason)")
            }
        }
        return lines
    }
}

/// The cookbook bundled with the app: about 1,500 dishes from 150 cuisines, written for Kitchen Brain.
/// Demo answers come straight from it, and the AI uses it as a starting point.
///
/// Spec (h3): one load per process on a GCD `.userInitiated` queue (never a Swift task, so the blocking accessors
/// below can wait on it without starving the cooperative pool). Read, decode and `CookbookIndex` happen once.
enum RecipeLibrary {
    /// Every recipe. Calls `preload()` first, then blocks until loaded: never read on the main thread (spec (a)).
    static var all: [LibraryRecipe] { waitForIndex().recipes }

    /// Decodes cookbook JSON. Exposed for tests.
    static func decode(_ data: Data) throws -> [LibraryRecipe] {
        try JSONDecoder().decode([LibraryRecipe].self, from: data)
    }

    /// Starts the single shared load (read, decode, build `CookbookIndex`) at `.userInitiated`. Safe to call repeatedly.
    static func preload() {
        loader.start()
    }

    /// Calls `preload()` first, then awaits the shared load; never decodes twice.
    static func ready() async -> CookbookIndex {
        preload()
        if let index = loader.index {
            return index
        }
        return await withCheckedContinuation { continuation in
            loader.whenLoaded(continuation)
        }
    }

    /// The index if loading has finished, else nil. Never blocks; safe in a view body.
    static var loadedIndex: CookbookIndex? { loader.index }

    /// How long read + decode + index took, once loaded.
    static var loadMilliseconds: Double? { loader.milliseconds }

    /// Unchanged signatures; both call `preload()` and block until loaded, so call them off the main thread only.
    static func recipe(titled title: String) -> LibraryRecipe? {
        waitForIndex().recipe(titled: title)
    }

    static func suggest(for request: RecipeRequest, household: Household, count: Int) -> [LibraryRecipe] {
        waitForIndex().suggest(request, household: household, count: count)
    }

    /// How many times this process has read and decoded the cookbook (always 0 or 1). Internal for the PERF-06 test.
    static var loadCount: Int { loader.loadCount }

    private static let loader = CookbookLoader()

    private static func waitForIndex() -> CookbookIndex {
        preload()
        return loader.waitForIndex()
    }
}

/// The one shared cookbook load. Every member is safe from any thread.
private final class CookbookLoader: @unchecked Sendable {
    /// Guards everything below; also wakes the blocking readers.
    private let condition = NSCondition()
    private var started = false
    private var loaded: CookbookIndex?
    private var loadTime: Double?
    private var loads = 0
    private var waiters: [CheckedContinuation<CookbookIndex, Never>] = []

    var index: CookbookIndex? {
        condition.lock()
        defer { condition.unlock() }
        return loaded
    }

    var milliseconds: Double? {
        condition.lock()
        defer { condition.unlock() }
        return loadTime
    }

    var loadCount: Int {
        condition.lock()
        defer { condition.unlock() }
        return loads
    }

    /// Queues the load the first time; later calls return at once.
    func start() {
        condition.lock()
        let first = !started
        started = true
        condition.unlock()
        guard first else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            self.load()
        }
    }

    /// Resumes `continuation` with the index now if it is loaded, otherwise when the load finishes.
    func whenLoaded(_ continuation: CheckedContinuation<CookbookIndex, Never>) {
        condition.lock()
        if let loaded {
            condition.unlock()
            continuation.resume(returning: loaded)
        } else {
            waiters.append(continuation)
            condition.unlock()
        }
    }

    /// Blocks the calling thread until the index exists. Never call it on the main thread.
    func waitForIndex() -> CookbookIndex {
        condition.lock()
        defer { condition.unlock() }
        while true {
            if let loaded {
                return loaded
            }
            condition.wait()
        }
    }

    private func load() {
        let start = DispatchTime.now().uptimeNanoseconds
        condition.lock()
        loads += 1
        condition.unlock()

        let recipes = Self.readCookbook()
        let index = CookbookIndex(recipes: recipes)
        let milliseconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000

        condition.lock()
        loaded = index
        loadTime = milliseconds
        let resumes = waiters
        waiters = []
        condition.broadcast()
        condition.unlock()

        for waiter in resumes {
            waiter.resume(returning: index)
        }
        PerfLog.shared.log("cookbook.load", milliseconds: milliseconds, note: "\(recipes.count) recipes")
    }

    /// A missing or undecodable cookbook gives an empty index, so Tonight shows its empty state instead of hanging.
    private static func readCookbook() -> [LibraryRecipe] {
        guard let url = Bundle.main.url(forResource: "RecipeLibrary", withExtension: "json"),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            assertionFailure("RecipeLibrary.json is missing from the app bundle")
            return []
        }
        do {
            return try RecipeLibrary.decode(data)
        } catch {
            assertionFailure("RecipeLibrary.json didn't decode: \(error)")
            return []
        }
    }
}
