import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// An item found in a receipt or fridge photo.
struct ScannedItem: Decodable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var quantity: Double
    var unit: String
    var category: String
    var location: String
    /// Kept so older answers and callers still work. No scan asks for it any more ("Sous" round: no expiry dates),
    /// so it decodes as 0 when missing and nothing shows it.
    var shelfLifeDays: Int
    /// Rough position of the item in the photo (0–1), for the pins; nil or negative when unknown.
    var x: Double? = nil
    var y: Double? = nil
    /// The item's box in the photo as [ymin, xmin, ymax, xmax] on a 0–1000 scale (the AI's own format);
    /// nil or empty for receipts and when unknown.
    var box: [Double]? = nil
    /// CEO round, all optional so older answers still decode. The brand on the package ("Tillamook"); "" or nil when
    /// it cannot be read.
    var brand: String? = nil
    /// The exact type ("Shredded low-moisture mozzarella", "Large cage-free brown eggs"); "" or nil when unsure.
    var variety: String? = nil
    /// How sure the AI is, 0–1. Below `ScannedItem.confirmBelow` the review screen asks the cook to check it.
    var confidence: Double? = nil
    /// Photo and video scans: which photo or frame (0-based, in the order sent) shows the item best; `box` is in it.
    var frame: Int? = nil
    var include = true

    enum CodingKeys: String, CodingKey {
        case name, quantity, unit, category, location, shelfLifeDays, x, y, box, brand, variety, confidence, frame
    }

    /// Items the AI is less sure of than this are flagged "Is this right?" in the confirm step.
    static let confirmBelow = 0.75

    /// True when the confirm step should ask about this item: low or missing confidence.
    var needsConfirm: Bool { (confidence ?? 0) < Self.confirmBelow }

    /// "Tillamook · Medium cheddar" or "".
    var brandLine: String { ItemDetails.line(brand: brand ?? "", variety: variety ?? "") }

    var pinPosition: CGPoint? {
        guard let x, let y, (0...1).contains(x), (0...1).contains(y) else { return nil }
        return CGPoint(x: x, y: y)
    }

    /// "2 · Fish" line under each found item: the amount (when there is one) and the food group. No dates.
    var detailLine: String {
        let amount = quantity > 1 || !unit.isEmpty ? "\(Quantity.format(quantity, unit: unit)) · " : ""
        return amount + foodCategory.label
    }

    var foodCategory: FoodCategory {
        FoodCategory(rawValue: category) ?? CategoryGuesser.guess(name)
    }

    var storage: StorageLocation {
        StorageLocation(rawValue: location) ?? foodCategory.defaultLocation
    }

    /// `box` as a unit rectangle (0–1, origin top-left, y down) for cropping; nil when `box` is missing, has not
    /// exactly 4 numbers, is inverted, or is smaller than 1% of the photo on either side. Values are clamped to 0...1000.
    var cropRect: CGRect? {
        guard let box, box.count == 4 else { return nil }
        let edges = box.map { min(max($0, 0), 1000) }
        let (ymin, xmin, ymax, xmax) = (edges[0], edges[1], edges[2], edges[3])
        // At least 10 of 1000 on both sides; this also rules out inverted boxes (and NaN, which compares false).
        guard xmax - xmin >= 10, ymax - ymin >= 10 else { return nil }
        return CGRect(x: xmin / 1000, y: ymin / 1000, width: (xmax - xmin) / 1000, height: (ymax - ymin) / 1000)
    }
}

extension ScannedItem {
    /// Lenient: `shelf_life_days` is no longer asked for, so it defaults to 0; every other key as before.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        quantity = (try? container.decode(Double.self, forKey: .quantity)) ?? 1
        unit = (try? container.decode(String.self, forKey: .unit)) ?? ""
        category = (try? container.decode(String.self, forKey: .category)) ?? ""
        location = (try? container.decode(String.self, forKey: .location)) ?? ""
        shelfLifeDays = (try? container.decode(Int.self, forKey: .shelfLifeDays)) ?? 0
        x = try? container.decode(Double.self, forKey: .x)
        y = try? container.decode(Double.self, forKey: .y)
        box = try? container.decode([Double].self, forKey: .box)
        brand = try? container.decode(String.self, forKey: .brand)
        variety = try? container.decode(String.self, forKey: .variety)
        confidence = try? container.decode(Double.self, forKey: .confidence)
        frame = try? container.decode(Int.self, forKey: .frame)
    }
}

struct ScanResult: Decodable, Sendable {
    let items: [ScannedItem]
    let summary: String
    /// New: "receipt", "haul" or "fridge" as the AI saw it; nil from older answers.
    var kind: String? = nil
    /// New: true only for the labelled sample fridge (never from a real photo).
    var isSample = false
    /// Video scans: one short coaching line when the frames were hard to read ("Slow down and hold each shelf for a
    /// second."); nil or "" when the video was fine. Shown to the cook as is.
    var tip: String? = nil

    enum CodingKeys: String, CodingKey {
        case items, summary, kind, tip
    }

    init(items: [ScannedItem], summary: String, kind: String? = nil, isSample: Bool = false, tip: String? = nil) {
        self.items = items
        self.summary = summary
        self.kind = kind
        self.isSample = isSample
        self.tip = tip
    }

    /// `tip` trimmed, or nil when there is nothing to say.
    var coaching: String? {
        let text = (tip ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// A fridge or pantry photo shows what is there now (stock with `.replace`); receipts and hauls are new
    /// purchases (stock with `.add`).
    var isFridgePhoto: Bool { kind == "fridge" }
}

/// What the app asks of its AI. Unchanged requirements plus `chatStream`.
/// `chat` and `chatStream` send every user message through `household.maskingNames(in:)` first (names never reach
/// the AI); the caller restores names in the answer with `household.restoringNames(in:)`.
protocol KitchenAIService {
    var isDemo: Bool { get }
    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft]
    func scanGroceries(jpeg: Data?) async throws -> ScanResult
    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String
    /// New: the answer in pieces as they arrive. Each element is the next piece (not the whole text so far).
    func chatStream(history: [ChatMessage], inventory: String, household: Household) -> AsyncThrowingStream<String, Error>

    // MARK: CEO round (KitchenAIShopping.swift has the types and prompts)

    /// Reads a fridge, freezer or pantry from several frames of a short video (JPEGs, oldest first, at most
    /// `KitchenPrompts.maxVideoFrames`; extra frames are dropped evenly). Items carry brand, variety, confidence and the
    /// best `frame`; `ScanResult.tip` says when the cook should slow down, add light or get closer. An empty array
    /// returns the labelled sample (demo) or throws.
    func scanVideoFrames(_ frames: [Data]) async throws -> ScanResult
    /// "Sous" round: reads a fridge, freezer and pantry from several photos the cook took in a row (JPEGs in the order
    /// taken, at most `KitchenPrompts.maxPhotos`), in one call. Each item is listed once; `frame` is the photo that
    /// shows it best and `box` is in that photo. An empty array returns the labelled sample (demo) or throws.
    func scanPhotos(_ photos: [Data]) async throws -> ScanResult
    /// Types and common brands for a generic name ("cheese" → shredded mozzarella, sharp cheddar…; Tillamook, Kraft,
    /// Publix…), for the stores in `shopping` near its area. No web search: from the model's knowledge.
    func itemOptions(for name: String, shopping: ShoppingPrefs) async throws -> ItemOptions
    /// Current prices for `items` at `shopping.activeStores` near `shopping.areaLine`, looked up with web search on the
    /// stores' own sites. Never invents a price: an item the search could not price comes back `found == false`.
    /// `PriceReport.recommendation` (computed on the phone) says the cheapest store and the best split.
    func lookUpPrices(_ items: [PriceLookupItem], shopping: ShoppingPrefs) async throws -> PriceReport
}

extension KitchenAIService {
    /// Default: one piece, from `chat`.
    func chatStream(history: [ChatMessage], inventory: String, household: Household) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    continuation.yield(try await chat(history: history, inventory: inventory, household: household))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Thrown by the default CEO-round methods below, for a `KitchenAIService` (a test fake) that does not implement them.
struct AIFeatureMissing: LocalizedError, Sendable {
    var errorDescription: String? { "This needs a newer AI setup. Try again after updating Kitchen Brain." }
}

extension KitchenAIService {
    // Defaults so older fakes keep compiling; ClaudeKitchenAI, GeminiKitchenAI and DemoKitchenAI implement all three.
    func scanVideoFrames(_ frames: [Data]) async throws -> ScanResult { throw AIFeatureMissing() }
    func scanPhotos(_ photos: [Data]) async throws -> ScanResult { throw AIFeatureMissing() }
    func itemOptions(for name: String, shopping: ShoppingPrefs) async throws -> ItemOptions { throw AIFeatureMissing() }
    func lookUpPrices(_ items: [PriceLookupItem], shopping: ShoppingPrefs) async throws -> PriceReport { throw AIFeatureMissing() }
}

enum KitchenAI {
    /// KB-06: the selected provider when it has a key; otherwise the first provider in `AIProvider.allCases` order
    /// that has a key; nil when none has one. Pure, for tests.
    static func activeProvider(selected: AIProvider, hasKey: (AIProvider) -> Bool) -> AIProvider? {
        if hasKey(selected) {
            return selected
        }
        return AIProvider.allCases.first { hasKey($0) }
    }

    /// `activeProvider(selected: AIProvider.selected, hasKey: { APIKeyStore.key(for: $0) != nil })`.
    static var activeProvider: AIProvider? {
        activeProvider(selected: AIProvider.selected, hasKey: { APIKeyStore.key(for: $0) != nil })
    }

    /// A client for `activeProvider` (Gemini with `GeminiModel.selected`, Claude with `ClaudeModel.selected`), or
    /// free demo answers when no provider has a key. Tapping the other provider in Settings never turns a working
    /// key off (KB-06).
    static func make() -> KitchenAIService {
        // The same choice as `activeProvider`, reading each key once (Keychain, then bundle) and reusing it.
        var read: [AIProvider: String?] = [:]
        func key(_ provider: AIProvider) -> String? {
            if let known = read[provider] {
                return known
            }
            let found = APIKeyStore.key(for: provider)
            read[provider] = .some(found)
            return found
        }
        guard let provider = activeProvider(selected: AIProvider.selected, hasKey: { key($0) != nil }),
              let apiKey = key(provider) else {
            return DemoKitchenAI()
        }
        switch provider {
        case .gemini:
            return GeminiKitchenAI(client: GeminiClient(apiKey: apiKey, model: GeminiModel.selected))
        case .claude:
            return ClaudeKitchenAI(client: ClaudeClient(apiKey: apiKey, model: ClaudeModel.selected))
        }
    }

    /// Unchanged name: `activeProvider == nil`.
    static var isUsingDemo: Bool { activeProvider == nil }
}

/// Thrown by `DemoKitchenAI.scanGroceries` for a real photo when there is no key (KB-01).
enum DemoAIError: LocalizedError, Equatable, Sendable {
    case needsKey

    var errorDescription: String? { AIFailure.noKey.message(provider: "") }
}

/// Numbers with their unit for lists and rows: 2 → "2", 1.5 lb → "1.5 lb". Moved here from Models/Helpers.swift
/// unchanged, so the Foundation-only build of this file (spec (d1)) finds it.
enum Quantity {
    static func format(_ value: Double, unit: String) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...2)))
        return unit.isEmpty ? number : "\(number) \(unit)"
    }
}

/// The prompts and answer shapes shared by every AI provider.
enum KitchenPrompts {
    static let system = """
    You are Kitchen Brain, the AI sous chef inside a home kitchen app. You know what is in the user's \
    kitchen and who is at their table. Plan one meal that works for everyone, use what they already have, \
    and keep shopping lists short. Allergies are hard rules. Use US measurements unless asked otherwise.

    Every dish you suggest must taste truly great. Only suggest real, time-tested dishes from any of the \
    world's cuisines, never invented mash-ups. Cook like a great chef teaching a home cook: brown meat \
    well, bloom spices in fat, deglaze and reduce, season with real salt amounts, balance acid, sweetness \
    and heat, and finish with fresh herbs, citrus or good oil. Keep authentic flavors and put milder \
    options for kids in the tip. Steps give sensory cues with times and °F temperatures (chicken 165°F, \
    ground meat 160°F, pork 145°F, fish 145°F). Help families try foods they don't know yet.
    """

    // MARK: Dinner ideas

    /// The dinner-ideas prompt (spec (f4) step 5). It asks for at most 3 dishes (PERF-01), sized for the household's
    /// plates, describes the table by role labels only (names never reach the AI), and never waits for the cookbook.
    static func recipes(inventory: String, household: Household, request: RecipeRequest) -> String {
        let count = min(max(request.count, 1), 3)
        var asks = ["Suggest \(count) different \(request.mealType.rawValue) ideas, each one dish for the whole table, servings = \(household.plates)."]
        if !request.preferences.isEmpty {
            // The planner masks names before it builds the request; masking again here costs nothing and keeps the
            // promise for every caller.
            asks.append("What we're in the mood for: \(household.maskingNames(in: request.preferences))")
        }
        if request.isSpiceNight {
            asks.append("Tonight is the household's spice-it-up night: suggest something new to them that is still easy for a weeknight.")
        } else if !request.rotationTitles.isEmpty {
            asks.append("Easy favourites this household makes on repeat (lean on these or dishes like them): \(request.rotationTitles.joined(separator: "; ")).")
        }
        // What the household eats (CEO round): its cooking history, so ideas learn from it.
        let memory = KitchenMemory(request: request).promptText
        if !memory.isEmpty {
            asks.append(memory)
        }
        asks.append(request.mood.promptText)
        if !request.avoidTitles.isEmpty {
            // The most recent 60 keep the prompt short; older ones are unlikely to come back anyway.
            let shown = request.avoidTitles.suffix(60).joined(separator: "; ")
            asks.append("Already suggested, so don't repeat these or close variations, and vary the cuisine, protein and cooking method: \(shown)")
        }
        // Proven dishes from the app's cookbook that fit this kitchen and table, as a starting point. Only when the
        // cookbook has already loaded: writing the prompt never waits for it.
        if let cookbook = RecipeLibrary.loadedIndex?.suggest(request, household: household, count: 8), !cookbook.isEmpty {
            let list = cookbook.map { "\($0.title) (\($0.cuisine))" }.joined(separator: "; ")
            asks.append("Good fits from the Kitchen Brain cookbook: \(list). Cook from these or other real dishes like them, adapted to what I have.")
        }

        return """
        What's in my kitchen:
        \(inventory)

        Every dish must suit the household rules below. When a person needs a change, add one adaptation line that \
        starts with their role label, like "Adult 2: use beans instead of chorizo".
        \(household.promptText)

        \(asks.joined(separator: "\n"))

        Lean on what I have. Treat salt, black pepper, cooking oil and water as always available. \
        Set in_pantry true only for ingredients in my kitchen above (or those staples). \
        Leave uses_expiring as an empty array. \
        Leave adaptations empty if everyone can eat it as written. \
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
            "summary": JSONSchema.string("One or two appetizing sentences; mention what it uses from the kitchen."),
            "minutes": JSONSchema.integer("Total time in minutes."),
            "servings": JSONSchema.integer(),
            "difficulty": JSONSchema.enumeration(["easy", "medium", "hard"]),
            "style": JSONSchema.enumeration(["meat", "fish", "dairy", "vegetarian", "vegan", "pareve"]),
            "uses_expiring": JSONSchema.array(JSONSchema.string(), "Always an empty array."),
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
    otherwise 1 and an empty unit. Choose where it should be stored. Skip taxes, totals, discounts and bag fees. \
    For each item you can see in the photo, set box to [ymin, xmin, ymax, xmax] around it, each from 0 to 1000 \
    with 0, 0 at the top left; for a receipt, set box to an empty array. \
    Set kind to "receipt" for a store receipt, "haul" for groceries just brought home and laid out, or "fridge" \
    for the inside of a fridge, freezer or pantry. \
    \(specifics)
    In summary, write one short sentence about what you found.
    """

    /// Shared by the photo, photos and video scans: be specific about type and brand (CEO round).
    static let specifics = """
    Be specific. In variety, write the exact type a shopper would ask for, like "Shredded low-moisture mozzarella", \
    "Sharp cheddar block", "Large cage-free brown eggs" or "2% reduced-fat milk"; leave it empty when you can't tell. \
    In brand, write the brand you can read on the package, like "Tillamook" or "Publix"; leave it empty rather than \
    guess. Set confidence from 0 to 1 for how sure you are of the name and type.
    """

    static var scanSchema: [String: Any] {
        JSONSchema.object([
            "items": JSONSchema.array(scanItemSchema(withFrame: false)),
            "summary": JSONSchema.string(),
            "kind": JSONSchema.enumeration(["receipt", "haul", "fridge"], "What the photo shows: a store receipt, a grocery haul, or the inside of a fridge or pantry."),
        ])
    }

    /// One found item. The photos and video scans add `frame`, the photo or frame the box belongs to.
    static func scanItemSchema(withFrame: Bool) -> [String: Any] {
        var properties: [String: [String: Any]] = [
            "name": JSONSchema.string(),
            "quantity": JSONSchema.number(),
            "unit": JSONSchema.string("e.g. 'lb', 'oz', 'pack', or empty."),
            "category": JSONSchema.enumeration(FoodCategory.allCases.map(\.rawValue)),
            "location": JSONSchema.enumeration(StorageLocation.allCases.map(\.rawValue)),
            "box": JSONSchema.array(JSONSchema.number(), "[ymin, xmin, ymax, xmax] of the item in the photo, each 0-1000; empty array for receipts"),
            "brand": JSONSchema.string("Brand read on the package, or empty."),
            "variety": JSONSchema.string("Exact type, e.g. 'Large cage-free brown eggs', or empty."),
            "confidence": JSONSchema.number("0 to 1: how sure you are of the name and type."),
        ]
        if withFrame {
            properties["frame"] = JSONSchema.integer("0-based index of the frame that shows the item best; box is in that frame.")
        }
        return JSONSchema.object(properties)
    }

    // MARK: Chat

    static func chatSystem(inventory: String, household: Household) -> String {
        """
        \(system)

        The user's kitchen right now:
        \(inventory)

        \(household.promptText)
        \(memoryBlock)
        Keep answers short and easy to skim on a phone: a few sentences or a brief list.
        """
    }

    /// The household's cooking history for the chat (`KitchenMemoryBox.shared`, kept current by MealHistory), with a
    /// blank line after it; "" when nothing is known yet.
    private static var memoryBlock: String {
        let text = KitchenMemoryBox.shared.current.promptText
        return text.isEmpty ? "" : text + "\n"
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
    /// Records each scan attempt as `PerfLog` "scan.attempt" (spec (h5), PERF-16). Tests pass their own.
    var logAttempt: @Sendable (_ start: Date, _ note: String) -> Void = { start, note in
        PerfLog.shared.log("scan.attempt", since: start, note: note)
    }

    var isDemo: Bool { false }

    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft] {
        let prompt = KitchenPrompts.recipes(inventory: inventory, household: household, request: request)
        let envelope = try await client.sendJSON(
            KitchenPrompts.RecipeEnvelope.self,
            system: KitchenPrompts.system,
            messages: [ClaudeContent.message(role: "user", text: prompt)],
            schema: KitchenPrompts.recipeSchema,
            effort: "low"
        )
        return envelope.recipes
    }

    /// One attempt (spec (h5) step 5): no retries and 40 s, so a slow or failed scan ends inside the scan's 45 s and
    /// the cook can try again with the same photo.
    func scanGroceries(jpeg: Data?) async throws -> ScanResult {
        guard let jpeg else { throw ClaudeError.emptyResponse }
        var scanner = client
        scanner.retries = 0
        scanner.timeout = 40
        scanner.job = KitchenServer.scanJob
        let blocks = [ClaudeContent.jpeg(jpeg), ClaudeContent.text(KitchenPrompts.scan)]
        let start = Date()
        do {
            let result = try await scanner.sendJSON(
                ScanResult.self,
                system: KitchenPrompts.system,
                messages: [ClaudeContent.message(role: "user", blocks: blocks)],
                schema: KitchenPrompts.scanSchema,
                effort: "low"
            )
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: jpeg.count, error: nil))
            if KitchenServer.isCode(client.apiKey) { KitchenServer.scanned(scanner.job) }
            return result
        } catch {
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: jpeg.count, error: error))
            throw error
        }
    }

    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String {
        let system = KitchenPrompts.chatSystem(inventory: inventory, household: household)
        let messages = Self.chatMessages(history: history) { household.maskingNames(in: $0) }
        var talker = client
        talker.job = "chat"
        let response = try await talker.send(system: system, messages: messages, effort: "low")
        let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ClaudeError.emptyResponse }
        return text
    }

    /// The chat answer as it arrives (spec (h8)): the same conversation as `chat`, effort "low", the client's output
    /// cap. `open` reads the response lines; in the app that is `URLSession.bytes(for:)` (Services/ChatStreaming.swift).
    func streamChat<Lines: AsyncSequence>(
        history: [ChatMessage],
        inventory: String,
        household: Household,
        open: @escaping @Sendable (URLRequest) async throws -> (Int, Lines)
    ) -> AsyncThrowingStream<String, Error> where Lines.Element == String {
        let system = KitchenPrompts.chatSystem(inventory: inventory, household: household)
        let messages = Self.chatMessages(history: history) { household.maskingNames(in: $0) }
        var talker = client
        talker.job = "chat"
        return talker.stream(system: system, messages: messages, effort: "low", open: open)
    }

    // MARK: CEO round

    /// One attempt, 60 s: several frames take longer to upload than one photo.
    func scanVideoFrames(_ frames: [Data]) async throws -> ScanResult {
        var picked = KitchenPrompts.pickFrames(frames)
        if KitchenServer.isCode(client.apiKey) { picked = KitchenServer.fitting(picked) }
        guard !picked.isEmpty else { throw ClaudeError.emptyResponse }
        var scanner = client
        scanner.retries = 0
        scanner.timeout = 60
        scanner.job = KitchenServer.scanJob
        var blocks = picked.map { ClaudeContent.jpeg($0) }
        blocks.append(ClaudeContent.text(KitchenPrompts.videoScan(frameCount: picked.count)))
        let bytes = picked.reduce(0) { $0 + $1.count }
        let start = Date()
        do {
            let result = try await scanner.sendJSON(
                ScanResult.self,
                system: KitchenPrompts.system,
                messages: [ClaudeContent.message(role: "user", blocks: blocks)],
                schema: KitchenPrompts.videoScanSchema,
                effort: "low"
            )
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: bytes, error: nil))
            if KitchenServer.isCode(client.apiKey) { KitchenServer.scanned(scanner.job) }
            return result
        } catch {
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: bytes, error: error))
            throw error
        }
    }

    /// "Sous" round: every photo in one call, each after a "Photo N:" label, on the scan model at medium effort.
    /// 90 s and one retry: several full photos take a while to upload and read, and a scan is worth a second try.
    func scanPhotos(_ photos: [Data]) async throws -> ScanResult {
        var picked = Array(photos.prefix(KitchenPrompts.maxPhotos))
        if KitchenServer.isCode(client.apiKey) { picked = KitchenServer.fitting(picked) }
        guard !picked.isEmpty else { throw ClaudeError.emptyResponse }
        var scanner = client
        scanner.model = ClaudeModel.scanModel
        scanner.retries = 1
        scanner.timeout = 90
        scanner.job = KitchenServer.scanJob
        var blocks: [[String: Any]] = []
        for (index, photo) in picked.enumerated() {
            blocks.append(ClaudeContent.text("Photo \(index + 1):"))
            blocks.append(ClaudeContent.jpeg(photo))
        }
        blocks.append(ClaudeContent.text(KitchenPrompts.photoScan(count: picked.count)))
        let bytes = picked.reduce(0) { $0 + $1.count }
        let start = Date()
        do {
            let result = try await scanner.sendJSON(
                ScanResult.self,
                system: KitchenPrompts.system,
                messages: [ClaudeContent.message(role: "user", blocks: blocks)],
                schema: KitchenPrompts.photoScanSchema,
                effort: "medium"
            )
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: bytes, error: nil))
            if KitchenServer.isCode(client.apiKey) { KitchenServer.scanned(scanner.job) }
            return result
        } catch {
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: bytes, error: error))
            throw error
        }
    }

    func itemOptions(for name: String, shopping: ShoppingPrefs) async throws -> ItemOptions {
        try await client.sendJSON(
            ItemOptions.self,
            system: KitchenPrompts.system,
            messages: [ClaudeContent.message(role: "user", text: KitchenPrompts.itemOptions(for: name, shopping: shopping))],
            schema: KitchenPrompts.itemOptionsSchema,
            effort: "low"
        )
    }

    /// Web search on, in batches of `KitchenPrompts.priceBatchSize` items (up to `priceSearchesPerBatch` searches
    /// each), 180 s, one retry for a busy server. A price counts only when the search results back it up.
    func lookUpPrices(_ items: [PriceLookupItem], shopping: ShoppingPrefs) async throws -> PriceReport {
        var searcher = client
        searcher.timeout = 180
        searcher.retries = 1
        let configured = searcher
        return try await KitchenPrompts.checkPrices(
            items,
            shopping: shopping,
            checkedAt: Date(),
            search: .webSearch,
            ask: { prompt in
                try await configured.sendWithWebSearch(
                    system: KitchenPrompts.priceSystem,
                    prompt: prompt,
                    maxUses: KitchenPrompts.priceSearchesPerBatch
                )
            },
            invalidJSON: { ClaudeError.invalidJSON(String(describing: $0)) }
        )
    }

    /// The conversation in the Messages API shape, each message's text passed through `mask` first. The answers shown
    /// earlier are masked too: they may carry names the app put back in, and names never reach the AI.
    static func chatMessages(history: [ChatMessage], mask: (String) -> String) -> [[String: Any]] {
        history.map { ClaudeContent.message(role: $0.role.rawValue, text: mask($0.text)) }
    }
}

/// Kitchen requests sent to Gemini. Same prompts and answer shapes as Claude.
struct GeminiKitchenAI: KitchenAIService {
    let client: GeminiClient
    /// Records each scan attempt as `PerfLog` "scan.attempt" (spec (h5), PERF-16). Tests pass their own.
    var logAttempt: @Sendable (_ start: Date, _ note: String) -> Void = { start, note in
        PerfLog.shared.log("scan.attempt", since: start, note: note)
    }
    /// Where the scan remembers to skip Flash-Lite for a while. Tests pass their own suite.
    var defaults: UserDefaults = .standard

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

    /// Spec (h5) step 5. Reading groceries in a photo doesn't need the bigger model, and Flash-Lite answers about twice
    /// as fast, so it goes first with 20 s. If it fails for any reason another model could get past, the chosen model
    /// reads the same bytes with 25 s; a missing or refused key, no connection or a cancel ends the scan at once. If
    /// Flash-Lite isn't available (404) or its free quota is used up (429), later scans skip it for a while (7 days,
    /// 30 minutes). When Flash-Lite is skipped or is the chosen model, the one attempt gets 40 s. No attempt retries.
    func scanGroceries(jpeg: Data?) async throws -> ScanResult {
        guard let jpeg else { throw GeminiError.emptyResponse }
        let parts = [GeminiContent.jpeg(jpeg), GeminiContent.text(KitchenPrompts.scan)]
        let contents = [GeminiContent.message(role: "user", parts: parts)]

        let skipUntil = defaults.double(forKey: Self.skipLiteKey)
        guard client.model != .flashLite, Date().timeIntervalSince1970 >= skipUntil else {
            return try await read(contents, model: client.model, timeout: 40, attempt: 1, bytes: jpeg.count)
        }
        do {
            return try await read(contents, model: .flashLite, timeout: 20, attempt: 1, bytes: jpeg.count)
        } catch {
            if let gemini = error as? GeminiError, case .http(let status, _) = gemini, status == 404 || status == 429 {
                let wait: TimeInterval = status == 404 ? 7 * 24 * 3600 : 30 * 60
                defaults.set(Date().timeIntervalSince1970 + wait, forKey: Self.skipLiteKey)
            }
            switch AIFailure(error) {
            case .noKey, .keyRejected, .offline, .cancelled:
                throw error
            default:
                try Task.checkCancellation()
            }
        }
        return try await read(contents, model: client.model, timeout: 25, attempt: 2, bytes: jpeg.count)
    }

    private static let skipLiteKey = "ai.geminiScanSkipLiteUntil"

    /// One scan attempt with `model`: no retries, `timeout` seconds, thinking `.minimal`, the client's output cap.
    private func read(_ contents: [[String: Any]], model: GeminiModel, timeout: TimeInterval, attempt: Int, bytes: Int) async throws -> ScanResult {
        var scanner = client
        scanner.model = model
        scanner.retries = 0
        scanner.timeout = timeout
        let start = Date()
        do {
            let result = try await scanner.sendJSON(
                ScanResult.self,
                system: KitchenPrompts.system,
                contents: contents,
                schema: KitchenPrompts.scanSchema,
                thinking: .minimal
            )
            logAttempt(start, ScanLog.note(model: model.rawValue, attempt: attempt, bytes: bytes, error: nil))
            return result
        } catch {
            logAttempt(start, ScanLog.note(model: model.rawValue, attempt: attempt, bytes: bytes, error: error))
            throw error
        }
    }

    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String {
        let system = KitchenPrompts.chatSystem(inventory: inventory, household: household)
        let contents = Self.chatContents(history: history) { household.maskingNames(in: $0) }
        guard !contents.isEmpty else { throw GeminiError.emptyResponse }
        let response = try await client.send(system: system, contents: contents, thinking: .low)
        let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GeminiError.emptyResponse }
        return text
    }

    /// The chat answer as it arrives (spec (h8)): the same conversation as `chat`, thinking `.low` with the remembered
    /// fallback style, the client's output cap. `open` reads the response lines; in the app that is
    /// `URLSession.bytes(for:)` (Services/ChatStreaming.swift).
    func streamChat<Lines: AsyncSequence>(
        history: [ChatMessage],
        inventory: String,
        household: Household,
        open: @escaping @Sendable (URLRequest) async throws -> (Int, Lines)
    ) -> AsyncThrowingStream<String, Error> where Lines.Element == String {
        let system = KitchenPrompts.chatSystem(inventory: inventory, household: household)
        let contents = Self.chatContents(history: history) { household.maskingNames(in: $0) }
        guard !contents.isEmpty else {
            return AsyncThrowingStream { $0.finish(throwing: GeminiError.emptyResponse) }
        }
        return client.stream(system: system, contents: contents, thinking: .low, open: open)
    }

    // MARK: CEO round

    /// One attempt with the chosen model, 60 s, thinking `.minimal`.
    func scanVideoFrames(_ frames: [Data]) async throws -> ScanResult {
        let picked = KitchenPrompts.pickFrames(frames)
        guard !picked.isEmpty else { throw GeminiError.emptyResponse }
        var parts = picked.map { GeminiContent.jpeg($0) }
        parts.append(GeminiContent.text(KitchenPrompts.videoScan(frameCount: picked.count)))
        var scanner = client
        scanner.retries = 0
        scanner.timeout = 60
        scanner.job = KitchenServer.scanJob
        let bytes = picked.reduce(0) { $0 + $1.count }
        let start = Date()
        do {
            let result = try await scanner.sendJSON(
                ScanResult.self,
                system: KitchenPrompts.system,
                contents: [GeminiContent.message(role: "user", parts: parts)],
                schema: KitchenPrompts.videoScanSchema,
                thinking: .minimal
            )
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: bytes, error: nil))
            return result
        } catch {
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: bytes, error: error))
            throw error
        }
    }

    /// "Sous" round: every photo in one call, each after a "Photo N:" label, with the chosen model; 90 s, one retry,
    /// thinking `.low` (reading several photos together needs a little more than a single photo).
    func scanPhotos(_ photos: [Data]) async throws -> ScanResult {
        let picked = Array(photos.prefix(KitchenPrompts.maxPhotos))
        guard !picked.isEmpty else { throw GeminiError.emptyResponse }
        var parts: [[String: Any]] = []
        for (index, photo) in picked.enumerated() {
            parts.append(GeminiContent.text("Photo \(index + 1):"))
            parts.append(GeminiContent.jpeg(photo))
        }
        parts.append(GeminiContent.text(KitchenPrompts.photoScan(count: picked.count)))
        var scanner = client
        scanner.retries = 1
        scanner.timeout = 90
        scanner.job = KitchenServer.scanJob
        let bytes = picked.reduce(0) { $0 + $1.count }
        let start = Date()
        do {
            let result = try await scanner.sendJSON(
                ScanResult.self,
                system: KitchenPrompts.system,
                contents: [GeminiContent.message(role: "user", parts: parts)],
                schema: KitchenPrompts.photoScanSchema,
                thinking: .low
            )
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: bytes, error: nil))
            return result
        } catch {
            logAttempt(start, ScanLog.note(model: scanner.model.rawValue, attempt: 1, bytes: bytes, error: error))
            throw error
        }
    }

    func itemOptions(for name: String, shopping: ShoppingPrefs) async throws -> ItemOptions {
        try await client.sendJSON(
            ItemOptions.self,
            system: KitchenPrompts.system,
            contents: [GeminiContent.message(role: "user", text: KitchenPrompts.itemOptions(for: name, shopping: shopping))],
            schema: KitchenPrompts.itemOptionsSchema,
            thinking: .low
        )
    }

    /// Google Search grounding on, in batches of `KitchenPrompts.priceBatchSize` items, 120 s, one retry for a busy
    /// server. A price counts only when the grounding pages include the store's site.
    func lookUpPrices(_ items: [PriceLookupItem], shopping: ShoppingPrefs) async throws -> PriceReport {
        var searcher = client
        searcher.timeout = 120
        searcher.retries = 1
        let configured = searcher
        return try await KitchenPrompts.checkPrices(
            items,
            shopping: shopping,
            checkedAt: Date(),
            search: .googleSearch,
            ask: { prompt in
                try await configured.sendWithGoogleSearch(system: KitchenPrompts.priceSystem, prompt: prompt)
            },
            invalidJSON: { GeminiError.invalidJSON(String(describing: $0)) }
        )
    }

    /// The conversation as Gemini contents, each message's text passed through `mask` first. Gemini calls the
    /// assistant "model", and a conversation has to start with the user. The answers shown earlier are masked too:
    /// they may carry names the app put back in, and names never reach the AI.
    static func chatContents(history: [ChatMessage], mask: (String) -> String) -> [[String: Any]] {
        history.drop { $0.role != .user }.map { message in
            GeminiContent.message(role: message.role == .user ? "user" : "model", text: mask(message.text))
        }
    }
}

/// The note of a "scan.attempt" entry (spec (h1)): model, try number, upload size and status.
fileprivate enum ScanLog {
    static func note(model: String, attempt: Int, bytes: Int, error: Error?) -> String {
        "\(model), try \(attempt), \(max(1, (bytes + 512) / 1024)) KB, \(status(error))"
    }

    /// "ok", the HTTP status the provider answered with, or what went wrong.
    private static func status(_ error: Error?) -> String {
        guard let error else { return "ok" }
        if let gemini = error as? GeminiError, case .http(let code, _) = gemini {
            return "\(code)"
        }
        if let claude = error as? ClaudeError, case .http(let code, _) = claude {
            return "\(code)"
        }
        switch AIFailure(error) {
        case .noKey: return "no key"
        case .offline: return "offline"
        case .timedOut: return "timed out"
        case .cancelled: return "cancelled"
        case .unreadable: return "unreadable"
        case .declined: return "declined"
        default: return "failed"
        }
    }
}
