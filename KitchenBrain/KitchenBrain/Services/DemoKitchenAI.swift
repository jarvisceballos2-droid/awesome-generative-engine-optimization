import Foundation

/// Free stand-in for the AI, used when no API key is set. Ideas come from the cookbook bundled with the app
/// (RecipeLibrary), ranked by what's in the kitchen and what the household makes on repeat, and adapted to it.
/// It never pretends to read a photo or the kitchen: a real photo needs a key (KB-01), and chat answers are
/// labelled as samples (KB-27). Nothing here waits on purpose (PERF-13).
struct DemoKitchenAI: KitchenAIService {
    /// The labelled sample fridge (it matches the sample fridge photo), `kind: "fridge"`, `isSample: true`.
    /// "Try the sample fridge" always uses this, offline, with or without a key, and never sends a photo.
    static let sampleScan = ScanResult(
        items: [
            ScannedItem(name: "Salmon fillets", quantity: 2, unit: "", category: "seafood", location: "fridge", shelfLifeDays: 1),
            ScannedItem(name: "Red bell peppers", quantity: 4, unit: "", category: "produce", location: "fridge", shelfLifeDays: 5),
            ScannedItem(name: "Cucumbers", quantity: 2, unit: "", category: "produce", location: "fridge", shelfLifeDays: 6),
            ScannedItem(name: "Strawberries", quantity: 1, unit: "lb", category: "produce", location: "fridge", shelfLifeDays: 3),
            ScannedItem(name: "Milk", quantity: 1, unit: "gallon", category: "dairy", location: "fridge", shelfLifeDays: 7),
            ScannedItem(name: "Eggs", quantity: 12, unit: "", category: "dairy", location: "fridge", shelfLifeDays: 21),
            ScannedItem(name: "Orange juice", quantity: 1, unit: "carton", category: "beverages", location: "fridge", shelfLifeDays: 7),
            ScannedItem(name: "Kale", quantity: 1, unit: "bunch", category: "produce", location: "fridge", shelfLifeDays: 5),
            ScannedItem(name: "Romaine lettuce", quantity: 1, unit: "head", category: "produce", location: "fridge", shelfLifeDays: 6),
            ScannedItem(name: "Lemon curd", quantity: 1, unit: "jar", category: "pantry", location: "fridge", shelfLifeDays: 14),
            ScannedItem(name: "Pickles", quantity: 1, unit: "jar", category: "pantry", location: "fridge", shelfLifeDays: 0),
            ScannedItem(name: "Strawberry jam", quantity: 1, unit: "jar", category: "pantry", location: "fridge", shelfLifeDays: 0),
        ],
        summary: "Sample fridge. Add a free Gemini key in Settings to scan your own.",
        kind: "fridge",
        isSample: true
    )

    var isDemo: Bool { true }

    /// Cookbook dishes for the table. Waits for the shared cookbook load (started here if nobody started it yet)
    /// instead of blocking a thread on it.
    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft] {
        let index = await RecipeLibrary.ready()
        let picks = index.suggest(request, household: household, count: request.count)
        return picks.map { recipe in
            recipe.draft(have: request.pantryNames, expiringNames: request.expiringNames, household: household)
        }
    }

    /// `jpeg == nil` → `Self.sampleScan`; any photo → throws `DemoAIError.needsKey`, so a sample is never shown as
    /// if it came from the cook's own photo (KB-01).
    func scanGroceries(jpeg: Data?) async throws -> ScanResult {
        guard jpeg == nil else { throw DemoAIError.needsKey }
        return Self.sampleScan
    }

    /// Every answer starts "Sample answer: " and claims nothing about this kitchen (KB-27).
    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String {
        let question = history.last(where: { $0.role == .user })?.text.lowercased() ?? ""
        return Self.answerPrefix + Self.answer(to: question)
    }

    // MARK: CEO round (samples only, labelled; DemoShoppingData.swift)

    /// No frames → the labelled sample fridge with brands (`DemoShoppingData.videoScan`); real frames need a key
    /// (KB-01: a sample is never shown as if it came from the cook's own video).
    func scanVideoFrames(_ frames: [Data]) async throws -> ScanResult {
        guard frames.isEmpty else { throw DemoAIError.needsKey }
        return DemoShoppingData.videoScan
    }

    /// "Sous" round: no photos → the same labelled sample fridge with brands; real photos need a key (KB-01).
    func scanPhotos(_ photos: [Data]) async throws -> ScanResult {
        guard photos.isEmpty else { throw DemoAIError.needsKey }
        var sample = DemoShoppingData.videoScan
        sample.tip = "Nice photos. Next time, take one more of the door shelves so every label can be read."
        return sample
    }

    /// Built-in types and brands for cheese, eggs, milk, yogurt and bread; other names get empty lists. `isSample`.
    func itemOptions(for name: String, shopping: ShoppingPrefs) async throws -> ItemOptions {
        DemoShoppingData.itemOptions(for: name)
    }

    /// Typical shelf prices marked as samples (`isSample`, note "Sample prices, not checked today…"); unknown items
    /// are "no price found". Never presented as checked.
    func lookUpPrices(_ items: [PriceLookupItem], shopping: ShoppingPrefs) async throws -> PriceReport {
        DemoShoppingData.prices(items, shopping: shopping)
    }

    private static let answerPrefix = "Sample answer: "

    private static func answer(to question: String) -> String {
        if question.contains("rice") && (question.contains("keep") || question.contains("last")) {
            return "Cooked rice keeps 3–4 days in a sealed container in the fridge. Cool it fast, refrigerate within an hour or two, and reheat until steaming hot."
        }
        if question.contains("buttermilk") {
            return "Stir 1 tablespoon of lemon juice or white vinegar into 1 cup of milk and let it sit 5 minutes. Plain yogurt thinned with a splash of milk works too."
        }
        if question.contains("20 minutes") || question.contains("quick") || question.contains("fast") {
            return "Three quick dinners to try:\n• Veggie fried rice, 20 min\n• Lemony pasta with peas, 20 min\n• Black bean and pepper tacos, 25 min\nWith \(KitchenServer.keyName), Kitchen Brain picks them from your own kitchen."
        }
        if question.contains("plan") || question.contains("dinners") || question.contains("week") {
            return "Three dinners to start a week:\n1. Za'atar chicken and crushed potatoes\n2. Black bean and pepper tacos\n3. Spinach and cheddar frittata\nWith \(KitchenServer.keyName), Kitchen Brain plans around what you actually have."
        }
        guard !KitchenServer.isOn else { return "Add your tester code in Settings and Sous will answer anything about cooking with what's in your kitchen." }
        return "Kitchen Brain can't read your question without an AI key. Add a free Gemini key in Settings → Advanced and it will answer anything about cooking with what's in your kitchen."
    }
}
