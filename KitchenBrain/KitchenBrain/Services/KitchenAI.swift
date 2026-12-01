import Foundation

/// An item Claude found in a receipt or fridge photo.
struct ScannedItem: Decodable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var quantity: Double
    var unit: String
    var category: String
    var location: String
    var shelfLifeDays: Int
    var include = true

    enum CodingKeys: String, CodingKey {
        case name, quantity, unit, category, location, shelfLifeDays
    }

    var foodCategory: FoodCategory {
        FoodCategory(rawValue: category) ?? CategoryGuesser.guess(name)
    }

    var storage: StorageLocation {
        StorageLocation(rawValue: location) ?? foodCategory.defaultLocation
    }
}

struct ScanResult: Decodable {
    let items: [ScannedItem]
    let summary: String
}

struct RecipeRequest {
    var mealType: MealType
    var preferences: String
    var prioritizeExpiring: Bool
    var count = 3
}

/// The kitchen-specific prompts and schemas that sit on top of `ClaudeClient`.
struct KitchenAI {
    let client: ClaudeClient

    static func make() throws -> KitchenAI {
        guard let key = APIKeyStore.key, !key.isEmpty else { throw ClaudeError.missingAPIKey }
        return KitchenAI(client: ClaudeClient(apiKey: key))
    }

    static let systemPrompt = """
    You are Kitchen Brain, the cooking and grocery assistant inside a home kitchen app. \
    The user shares their current kitchen inventory with you. Be practical: favor food a home cook \
    can make tonight with what they have, use up ingredients before they spoil, and keep shopping \
    lists short. Use US measurements unless the user asks otherwise.
    """

    // MARK: Recipe ideas

    func suggestRecipes(inventory: String, household: HouseholdProfile, request: RecipeRequest) async throws -> [RecipeDraft] {
        struct Envelope: Decodable {
            let recipes: [RecipeDraft]
        }

        var asks: [String] = ["Suggest \(request.count) different \(request.mealType.rawValue) recipes."]
        if !request.preferences.isEmpty {
            asks.append("What I'm in the mood for: \(request.preferences)")
        }
        if request.prioritizeExpiring {
            asks.append("Build them around the items that expire soonest.")
        }

        let prompt = """
        My kitchen right now:
        \(inventory)

        \(household.promptText)

        \(asks.joined(separator: "\n"))

        Lean on what I already have. Treat salt, black pepper, cooking oil and water as always available. \
        Set in_pantry to true only for ingredients that are in my inventory above (or are those staples). \
        In uses_expiring, list the inventory items close to expiring that the recipe uses.
        """

        let envelope = try await client.sendJSON(
            Envelope.self,
            system: Self.systemPrompt,
            messages: [ClaudeContent.message(role: "user", text: prompt)],
            schema: Self.recipeSchema,
            effort: "medium"
        )
        return envelope.recipes
    }

    static var recipeSchema: [String: Any] {
        let ingredient = JSONSchema.object([
            "name": JSONSchema.string("Plain ingredient name, e.g. 'chicken thighs'."),
            "amount": JSONSchema.string("Amount with unit, e.g. '1 lb' or '2 tbsp'."),
            "in_pantry": JSONSchema.boolean("True only if the user already has it."),
            "category": JSONSchema.enumeration(FoodCategory.allCases.map(\.rawValue)),
        ])
        let recipe = JSONSchema.object([
            "title": JSONSchema.string(),
            "summary": JSONSchema.string("One or two appetizing sentences."),
            "minutes": JSONSchema.integer("Total time in minutes."),
            "servings": JSONSchema.integer(),
            "difficulty": JSONSchema.enumeration(["easy", "medium", "hard"]),
            "uses_expiring": JSONSchema.array(JSONSchema.string()),
            "ingredients": JSONSchema.array(ingredient),
            "steps": JSONSchema.array(JSONSchema.string(), "Short, numbered-style cooking steps."),
            "tip": JSONSchema.string("One practical tip, or an empty string."),
        ])
        return JSONSchema.object(["recipes": JSONSchema.array(recipe)])
    }

    // MARK: Scanning

    func scanGroceries(jpeg: Data) async throws -> ScanResult {
        let instructions = """
        This photo shows groceries: a store receipt, a haul on the counter, or the inside of a fridge or pantry. \
        List each distinct food or household item you can identify. Use the plain name a person would write on a \
        list ("Greek yogurt", not "CHOBANI 0% PLN 32OZ"). Use the quantity and unit when you can read them, \
        otherwise 1 and an empty unit. Choose where it should be stored, and estimate how many days it stays good \
        from today (0 for shelf-stable items that keep for months). Skip taxes, totals, discounts and bag fees. \
        In summary, write one short sentence about what you found.
        """

        let blocks = [ClaudeContent.jpeg(jpeg), ClaudeContent.text(instructions)]
        return try await client.sendJSON(
            ScanResult.self,
            system: Self.systemPrompt,
            messages: [ClaudeContent.message(role: "user", blocks: blocks)],
            schema: Self.scanSchema,
            effort: "medium"
        )
    }

    static var scanSchema: [String: Any] {
        let item = JSONSchema.object([
            "name": JSONSchema.string(),
            "quantity": JSONSchema.number(),
            "unit": JSONSchema.string("e.g. 'lb', 'oz', 'pack', or empty."),
            "category": JSONSchema.enumeration(FoodCategory.allCases.map(\.rawValue)),
            "location": JSONSchema.enumeration(StorageLocation.allCases.map(\.rawValue)),
            "shelf_life_days": JSONSchema.integer("Days it stays good from today; 0 if shelf-stable."),
        ])
        return JSONSchema.object([
            "items": JSONSchema.array(item),
            "summary": JSONSchema.string(),
        ])
    }

    // MARK: Chat

    func chat(history: [ChatMessage], inventory: String, household: HouseholdProfile) async throws -> String {
        let system = """
        \(Self.systemPrompt)

        The user's kitchen inventory right now:
        \(inventory)

        \(household.promptText)

        Keep answers short and easy to skim on a phone: a few sentences or a brief list.
        """

        let messages = history.map { ClaudeContent.message(role: $0.role.rawValue, text: $0.text) }
        let response = try await client.send(system: system, messages: messages, effort: "low")
        let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ClaudeError.emptyResponse }
        return text
    }
}
