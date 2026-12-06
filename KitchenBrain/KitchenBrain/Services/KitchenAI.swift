import Foundation

/// An item found in a receipt or fridge photo.
struct ScannedItem: Decodable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var quantity: Double
    var unit: String
    var category: String
    var location: String
    var shelfLifeDays: Int
    /// Rough position of the item in the photo (0–1), for the pins; nil or negative when unknown.
    var x: Double? = nil
    var y: Double? = nil
    var include = true

    enum CodingKeys: String, CodingKey {
        case name, quantity, unit, category, location, shelfLifeDays, x, y
    }

    var pinPosition: CGPoint? {
        guard let x, let y, (0...1).contains(x), (0...1).contains(y) else { return nil }
        return CGPoint(x: x, y: y)
    }

    /// "Use tomorrow · Fish" line under each found item.
    var detailLine: String {
        let freshness: String
        switch shelfLifeDays {
        case ...0: freshness = "Keeps for months"
        case 1: freshness = "Use tomorrow"
        case 2...5: freshness = "Use within \(shelfLifeDays) days"
        default: freshness = "Keeps \(shelfLifeDays) days"
        }
        let amount = quantity > 1 || !unit.isEmpty ? "\(Quantity.format(quantity, unit: unit)) · " : ""
        return amount + freshness + " · " + foodCategory.label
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
    /// Names of everything in the kitchen and of what expires soon (used by demo answers).
    var pantryNames: [String] = []
    var expiringNames: [String] = []
}

/// What the app asks of its AI. Real answers come from Claude; demo answers need no key.
protocol KitchenAIService {
    var isDemo: Bool { get }
    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft]
    func scanGroceries(jpeg: Data?) async throws -> ScanResult
    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String
}

enum KitchenAI {
    /// Claude when an API key is available; otherwise free demo answers.
    static func make() -> KitchenAIService {
        if let key = APIKeyStore.key {
            return ClaudeKitchenAI(client: ClaudeClient(apiKey: key, model: ClaudeModel.selected))
        }
        return DemoKitchenAI()
    }

    static var isUsingDemo: Bool { APIKeyStore.key == nil }
}

/// Kitchen prompts and schemas on top of `ClaudeClient`.
struct ClaudeKitchenAI: KitchenAIService {
    let client: ClaudeClient

    var isDemo: Bool { false }

    static let systemPrompt = """
    You are Kitchen Brain, the AI sous chef inside a home kitchen app. You know what is in the user's \
    kitchen and who is at their table. Plan one meal that works for everyone, use food before it spoils, \
    and keep shopping lists short. Allergies are hard rules. Use US measurements unless asked otherwise.
    """

    // MARK: Dinner ideas

    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft] {
        struct Envelope: Decodable {
            let recipes: [RecipeDraft]
        }

        var asks = ["Suggest \(request.count) different \(request.mealType.rawValue) ideas, each one dish for the whole table, servings = \(household.headcount)."]
        if !request.preferences.isEmpty {
            asks.append("What we're in the mood for: \(request.preferences)")
        }
        if request.prioritizeExpiring {
            asks.append("Build them around what expires soonest.")
        }

        let prompt = """
        What's in my kitchen:
        \(inventory)

        \(household.promptText)

        \(asks.joined(separator: "\n"))

        Lean on what I have. Treat salt, black pepper, cooking oil and water as always available. \
        Set in_pantry true only for ingredients in my kitchen above (or those staples). \
        In uses_expiring, list the kitchen items close to expiring that the dish uses. \
        If someone at the table can't eat the main dish as written, add one line per person to adaptations, \
        like "Maya (vegan): roast a tray of chickpeas with the same spices". Leave adaptations empty if everyone can eat it. \
        Set style to the dish's main kind: meat, fish, dairy, vegetarian, vegan or pareve.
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
            "summary": JSONSchema.string("One or two appetizing sentences; mention what it uses up."),
            "minutes": JSONSchema.integer("Total time in minutes."),
            "servings": JSONSchema.integer(),
            "difficulty": JSONSchema.enumeration(["easy", "medium", "hard"]),
            "style": JSONSchema.enumeration(["meat", "fish", "dairy", "vegetarian", "vegan", "pareve"]),
            "uses_expiring": JSONSchema.array(JSONSchema.string()),
            "ingredients": JSONSchema.array(ingredient),
            "steps": JSONSchema.array(JSONSchema.string(), "Short cooking steps."),
            "tip": JSONSchema.string("One practical tip, or an empty string."),
            "adaptations": JSONSchema.array(JSONSchema.string(), "One line per person who needs a change."),
            "estimated_cost": JSONSchema.number("Rough US grocery cost in dollars for the whole recipe at these servings."),
        ])
        return JSONSchema.object(["recipes": JSONSchema.array(recipe)])
    }

    // MARK: Scanning

    func scanGroceries(jpeg: Data?) async throws -> ScanResult {
        guard let jpeg else { throw ClaudeError.emptyResponse }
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
            "x": JSONSchema.number("Horizontal center of the item in the photo, 0 (left) to 1 (right); -1 for a receipt."),
            "y": JSONSchema.number("Vertical center of the item in the photo, 0 (top) to 1 (bottom); -1 for a receipt."),
        ])
        return JSONSchema.object([
            "items": JSONSchema.array(item),
            "summary": JSONSchema.string(),
        ])
    }

    // MARK: Chat

    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String {
        let system = """
        \(Self.systemPrompt)

        The user's kitchen right now:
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
