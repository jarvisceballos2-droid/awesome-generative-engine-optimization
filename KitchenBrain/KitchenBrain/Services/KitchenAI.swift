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
    /// Titles already shown, so "more ideas" never repeats one.
    var avoidTitles: [String] = []
    /// Family favorites, something new, gourmet, or a mix.
    var mood: CookingMood = .mix
}

/// What the app asks of its AI. Real answers come from Gemini or Claude; demo answers need no key.
protocol KitchenAIService {
    var isDemo: Bool { get }
    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft]
    func scanGroceries(jpeg: Data?) async throws -> ScanResult
    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String
}

enum KitchenAI {
    /// The AI picked in Settings when it has a key; otherwise free demo answers.
    static func make() -> KitchenAIService {
        let provider = AIProvider.selected
        guard let key = APIKeyStore.key(for: provider) else { return DemoKitchenAI() }
        switch provider {
        case .gemini:
            return GeminiKitchenAI(client: GeminiClient(apiKey: key, model: GeminiModel.selected))
        case .claude:
            return ClaudeKitchenAI(client: ClaudeClient(apiKey: key, model: ClaudeModel.selected))
        }
    }

    static var isUsingDemo: Bool { APIKeyStore.key(for: AIProvider.selected) == nil }
}

/// The prompts and answer shapes shared by every AI provider.
enum KitchenPrompts {
    static let system = """
    You are Kitchen Brain, the AI sous chef inside a home kitchen app. You know what is in the user's \
    kitchen and who is at their table. Plan one meal that works for everyone, use food before it spoils, \
    and keep shopping lists short. Allergies are hard rules. Use US measurements unless asked otherwise.

    Every dish you suggest must taste truly great. Only suggest real, time-tested dishes from any of the \
    world's cuisines, never invented mash-ups. Cook like a great chef teaching a home cook: brown meat \
    well, bloom spices in fat, deglaze and reduce, season with real salt amounts, balance acid, sweetness \
    and heat, and finish with fresh herbs, citrus or good oil. Keep authentic flavors and put milder \
    options for kids in the tip. Steps give sensory cues with times and °F temperatures (chicken 165°F, \
    ground meat 160°F, pork 145°F, fish 145°F). Help families try foods they don't know yet.
    """

    // MARK: Dinner ideas

    static func recipes(inventory: String, household: Household, request: RecipeRequest) -> String {
        var asks = ["Suggest \(request.count) different \(request.mealType.rawValue) ideas, each one dish for the whole table, servings = \(household.headcount)."]
        if !request.preferences.isEmpty {
            asks.append("What we're in the mood for: \(request.preferences)")
        }
        if request.prioritizeExpiring {
            asks.append("Build them around what expires soonest.")
        }
        asks.append(request.mood.promptText)
        if !request.avoidTitles.isEmpty {
            // The most recent 60 keep the prompt short; older ones are unlikely to come back anyway.
            let shown = request.avoidTitles.suffix(60).joined(separator: "; ")
            asks.append("Already suggested, so don't repeat these or close variations, and vary the cuisine, protein and cooking method: \(shown)")
        }
        // Proven dishes from the app's cookbook that fit this kitchen and table, as a starting point.
        let cookbook = RecipeLibrary.suggest(for: request, household: household, count: 12)
        if !cookbook.isEmpty {
            let list = cookbook.map { "\($0.title) (\($0.cuisine))" }.joined(separator: "; ")
            asks.append("Good fits from the Kitchen Brain cookbook: \(list). Cook from these or other real dishes like them, adapted to what I have.")
        }

        return """
        What's in my kitchen:
        \(inventory)

        \(household.promptText)

        \(asks.joined(separator: "\n"))

        Lean on what I have. Treat salt, black pepper, cooking oil and water as always available. \
        Set in_pantry true only for ingredients in my kitchen above (or those staples). \
        In uses_expiring, list the kitchen items close to expiring that the dish uses. \
        If someone at the table can't eat the main dish as written, add one line per person to adaptations, \
        like "Maya (vegan): roast a tray of chickpeas with the same spices". Leave adaptations empty if everyone can eat it. \
        Set style to the dish's main kind: meat, fish, dairy, vegetarian, vegan or pareve. \
        Set cuisine to the dish's cuisine, like "Korean" or "Southern". \
        For a dish most American families wouldn't know, set bridge to one short line linking it to one they do, \
        like "If you like chicken noodle soup, try this"; otherwise leave bridge empty.
        """
    }

    /// The JSON answer for dinner ideas: `{"recipes": [...]}`.
    struct RecipeEnvelope: Decodable {
        let recipes: [RecipeDraft]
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
            "cuisine": JSONSchema.string("The dish's cuisine, e.g. 'Korean', 'Southern', 'Peruvian'."),
            "bridge": JSONSchema.string("For a less familiar dish, one short line linking it to a dish families know; else empty."),
        ])
        return JSONSchema.object(["recipes": JSONSchema.array(recipe)])
    }

    // MARK: Scanning

    static let scan = """
    This photo shows groceries: a store receipt, a haul on the counter, or the inside of a fridge or pantry. \
    List each distinct food or household item you can identify. Use the plain name a person would write on a \
    list ("Greek yogurt", not "CHOBANI 0% PLN 32OZ"). Use the quantity and unit when you can read them, \
    otherwise 1 and an empty unit. Choose where it should be stored, and estimate how many days it stays good \
    from today (0 for shelf-stable items that keep for months). Skip taxes, totals, discounts and bag fees. \
    In summary, write one short sentence about what you found.
    """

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

    static func chatSystem(inventory: String, household: Household) -> String {
        """
        \(system)

        The user's kitchen right now:
        \(inventory)

        \(household.promptText)

        Keep answers short and easy to skim on a phone: a few sentences or a brief list.
        """
    }

    // MARK: Reading answers

    /// Decodes a JSON answer. Keys arrive in snake_case (`in_pantry`), so they're converted to camelCase.
    /// A stray ```json fence around the answer is removed first.
    static func decode<T: Decodable>(_ type: T.Type, from text: String) throws -> T {
        var body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.hasPrefix("```") {
            body = body.components(separatedBy: "\n").dropFirst().joined(separator: "\n")
            if body.hasSuffix("```") {
                body = String(body.dropLast(3))
            }
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(body.utf8))
    }
}

/// Kitchen requests sent to Claude.
struct ClaudeKitchenAI: KitchenAIService {
    let client: ClaudeClient

    var isDemo: Bool { false }

    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft] {
        let prompt = KitchenPrompts.recipes(inventory: inventory, household: household, request: request)
        let envelope = try await client.sendJSON(
            KitchenPrompts.RecipeEnvelope.self,
            system: KitchenPrompts.system,
            messages: [ClaudeContent.message(role: "user", text: prompt)],
            schema: KitchenPrompts.recipeSchema,
            effort: "medium"
        )
        return envelope.recipes
    }

    func scanGroceries(jpeg: Data?) async throws -> ScanResult {
        guard let jpeg else { throw ClaudeError.emptyResponse }
        let blocks = [ClaudeContent.jpeg(jpeg), ClaudeContent.text(KitchenPrompts.scan)]
        return try await client.sendJSON(
            ScanResult.self,
            system: KitchenPrompts.system,
            messages: [ClaudeContent.message(role: "user", blocks: blocks)],
            schema: KitchenPrompts.scanSchema,
            effort: "low"
        )
    }

    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String {
        let system = KitchenPrompts.chatSystem(inventory: inventory, household: household)
        let messages = history.map { ClaudeContent.message(role: $0.role.rawValue, text: $0.text) }
        let response = try await client.send(system: system, messages: messages, effort: "low")
        let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ClaudeError.emptyResponse }
        return text
    }
}

/// Kitchen requests sent to Gemini. Same prompts and answer shapes as Claude.
struct GeminiKitchenAI: KitchenAIService {
    let client: GeminiClient

    var isDemo: Bool { false }

    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft] {
        let prompt = KitchenPrompts.recipes(inventory: inventory, household: household, request: request)
        let envelope = try await client.sendJSON(
            KitchenPrompts.RecipeEnvelope.self,
            system: KitchenPrompts.system,
            contents: [GeminiContent.message(role: "user", text: prompt)],
            schema: KitchenPrompts.recipeSchema,
            thinking: .low
        )
        return envelope.recipes
    }

    func scanGroceries(jpeg: Data?) async throws -> ScanResult {
        guard let jpeg else { throw GeminiError.emptyResponse }
        let parts = [GeminiContent.jpeg(jpeg), GeminiContent.text(KitchenPrompts.scan)]
        let contents = [GeminiContent.message(role: "user", parts: parts)]
        // Reading groceries in a photo doesn't need the bigger model, and Flash-Lite answers about twice
        // as fast. If Flash-Lite isn't available (404) or its free quota is used up (429), the chosen model
        // reads it, and later scans skip Flash-Lite for a while instead of paying for the failed try.
        let skipUntil = UserDefaults.standard.double(forKey: Self.skipLiteKey)
        if client.model != .flashLite && Date.now.timeIntervalSince1970 >= skipUntil {
            var quick = client
            quick.model = .flashLite
            do {
                return try await quick.sendJSON(
                    ScanResult.self,
                    system: KitchenPrompts.system,
                    contents: contents,
                    schema: KitchenPrompts.scanSchema,
                    thinking: .minimal
                )
            } catch let GeminiError.http(status, _) where status == 404 || status == 429 {
                let wait: TimeInterval = status == 404 ? 7 * 24 * 3600 : 30 * 60
                UserDefaults.standard.set(Date.now.timeIntervalSince1970 + wait, forKey: Self.skipLiteKey)
            }
        }
        return try await client.sendJSON(
            ScanResult.self,
            system: KitchenPrompts.system,
            contents: contents,
            schema: KitchenPrompts.scanSchema,
            thinking: .minimal
        )
    }

    private static let skipLiteKey = "ai.geminiScanSkipLiteUntil"

    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String {
        let system = KitchenPrompts.chatSystem(inventory: inventory, household: household)
        // Gemini calls the assistant "model", and a conversation has to start with the user.
        let turns = history.drop { $0.role != .user }
        let contents = turns.map { message in
            GeminiContent.message(role: message.role == .user ? "user" : "model", text: message.text)
        }
        guard !contents.isEmpty else { throw GeminiError.emptyResponse }
        let response = try await client.send(system: system, contents: Array(contents), thinking: .low)
        let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GeminiError.emptyResponse }
        return text
    }
}
