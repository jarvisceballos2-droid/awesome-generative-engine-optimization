import Foundation

/// Free stand-in for the AI, used when no API key is set. Ideas come from the cookbook bundled with the app
/// (RecipeLibrary), ranked by what's in the kitchen and what expires first, and adapted to the household.
struct DemoKitchenAI: KitchenAIService {
    var isDemo: Bool { true }

    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft] {
        try await Task.sleep(for: .seconds(0.8))
        let have = request.pantryNames.map { $0.lowercased() }
        let picks = RecipeLibrary.suggest(for: request, household: household, count: request.count)
        return picks.map { recipe in
            recipe.draft(have: have, expiringNames: request.expiringNames, household: household)
        }
    }

    func scanGroceries(jpeg: Data?) async throws -> ScanResult {
        try await Task.sleep(for: .seconds(1.6))
        // Matches the sample fridge photo shown during a demo scan.
        return ScanResult(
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
            summary: "Sample fridge photo. Add a free Gemini key in Settings → AI to scan your own."
        )
    }

    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String {
        try await Task.sleep(for: .seconds(0.9))
        let question = history.last(where: { $0.role == .user })?.text.lowercased() ?? ""

        if question.contains("rice") && (question.contains("keep") || question.contains("last")) {
            return "Cooked rice keeps 3–4 days in a sealed container in the fridge. Cool it fast, refrigerate within an hour or two, and reheat until steaming hot."
        }
        if question.contains("buttermilk") {
            return "Stir 1 tablespoon of lemon juice or white vinegar into 1 cup of milk and let it sit 5 minutes. Plain yogurt thinned with a splash of milk works too."
        }
        if question.contains("20 minutes") || question.contains("quick") || question.contains("fast") {
            return "Quick picks from your kitchen:\n• Veggie fried rice, 20 min\n• Lemony pasta with peas, 20 min\n• Black bean and pepper tacos, 25 min"
        }
        if question.contains("plan") || question.contains("dinners") || question.contains("week") {
            return "Three dinners from what you have:\n1. Za'atar chicken and crushed potatoes (uses the chicken first)\n2. Black bean and pepper tacos\n3. Spinach and cheddar frittata\nTap Plan tonight for the full recipes, sized for \(household.headcountLabel)."
        }
        return "This is a demo answer, so it can't read your question yet. Add a free Gemini key in Settings → AI and Kitchen Brain will answer anything about cooking with what's in your fridge."
    }
}
