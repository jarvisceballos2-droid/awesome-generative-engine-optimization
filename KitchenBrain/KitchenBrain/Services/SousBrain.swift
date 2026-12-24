// SousBrain.swift
// Kitchen Brain: one Sous turn ("Sous" round, asks 4, 5, 8). Foundation only.
//
// Provider-neutral and structured: the model answers one JSON object (`SousReply`) that carries her words, up to three
// dishes, follow-up chips and the actions the app should take. JSON works the same on Claude and Gemini, where forced
// tool choice does not. With no AI key, `SousDemo` answers the sample prompts from the cookbook on the phone.
// Effort is low and the timeout short: chat is the most frequent call and has to feel quick.

import Foundation

/// What Sous says back, as the model writes it (names still masked).
struct SousReply: Codable, Equatable, Sendable {
    struct Item: Codable, Equatable, Sendable {
        var name: String
        var quantity: Double
        var unit: String

        init(name: String, quantity: Double = 1, unit: String = "") {
            self.name = name
            self.quantity = quantity
            self.unit = unit
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = (try? c.decode(String.self, forKey: .name)) ?? ""
            let amount = (try? c.decode(Double.self, forKey: .quantity)) ?? 1
            quantity = amount.isFinite && amount > 0 ? amount : 1
            unit = (try? c.decode(String.self, forKey: .unit)) ?? ""
        }
    }

    struct Action: Codable, Equatable, Sendable {
        enum Kind: String, Codable, CaseIterable, Sendable {
            case addToList = "add_to_list"
            case planDinner = "plan_dinner"
            case startPoll = "start_poll"
            case openRecipe = "open_recipe"
            case openGroceries = "open_groceries"
            case openDelivery = "open_delivery"
            case scanKitchen = "scan_kitchen"
        }

        var type: Kind
        var items: [Item] = []
        /// "YYYY-MM-DD" or "".
        var day: String = ""
        var dish: String = ""
        var dishes: [String] = []

        init(type: Kind, items: [Item] = [], day: String = "", dish: String = "", dishes: [String] = []) {
            self.type = type
            self.items = items
            self.day = day
            self.dish = dish
            self.dishes = dishes
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            type = try c.decode(Kind.self, forKey: .type)
            items = (try? c.decode([Item].self, forKey: .items)) ?? []
            day = (try? c.decode(String.self, forKey: .day)) ?? ""
            dish = (try? c.decode(String.self, forKey: .dish)) ?? ""
            dishes = (try? c.decode([String].self, forKey: .dishes)) ?? []
        }
    }

    var reply: String
    var dishes: [String] = []
    var suggestions: [String] = []
    var actions: [Action] = []

    init(reply: String, dishes: [String] = [], suggestions: [String] = [], actions: [Action] = []) {
        self.reply = reply
        self.dishes = dishes
        self.suggestions = suggestions
        self.actions = actions
    }

    /// Lenient: a missing list is empty, and an action of an unknown type is dropped instead of failing the answer.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reply = (try? c.decode(String.self, forKey: .reply)) ?? ""
        dishes = (try? c.decode([String].self, forKey: .dishes)) ?? []
        suggestions = (try? c.decode([String].self, forKey: .suggestions)) ?? []
        var parsed: [Action] = []
        if var list = try? c.nestedUnkeyedContainer(forKey: .actions) {
            while !list.isAtEnd {
                if let action = try? list.decode(Action.self) {
                    parsed.append(action)
                } else {
                    _ = try? list.decode(SousSkip.self)
                }
            }
        }
        actions = parsed
    }

    /// The answer as the app keeps it: trimmed, at most 3 dishes and 3 suggestions, names restored.
    func cleaned(for household: Household) -> SousReply {
        func tidy(_ text: String) -> String {
            household.restoringNames(in: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        var out = self
        out.reply = tidy(reply)
        out.dishes = Array(dishes.map(tidy).filter { !$0.isEmpty }.prefix(3))
        out.suggestions = Array(suggestions.map(tidy).filter { !$0.isEmpty }.prefix(3))
        return out
    }

    /// The JSON shape every provider is asked for. Every key is required; unused ones are "" or [].
    static var schema: [String: Any] {
        let item = JSONSchema.object([
            "name": JSONSchema.string("What to buy, e.g. 'milk'."),
            "quantity": JSONSchema.number("How many, 1 when unsure."),
            "unit": JSONSchema.string("'gallon', 'lb', 'dozen' or '' for a count."),
        ])
        let action = JSONSchema.object([
            "type": JSONSchema.enumeration(Action.Kind.allCases.map(\.rawValue)),
            "items": JSONSchema.array(item, "For add_to_list; otherwise []."),
            "day": JSONSchema.string("For plan_dinner: YYYY-MM-DD; otherwise ''."),
            "dish": JSONSchema.string("For plan_dinner and open_recipe: the dish title; otherwise ''."),
            "dishes": JSONSchema.array(JSONSchema.string(), "For start_poll: 2 or 3 dish titles; otherwise []."),
        ])
        return JSONSchema.object([
            "reply": JSONSchema.string("What Sous says: 1 to 4 short, warm sentences."),
            "dishes": JSONSchema.array(JSONSchema.string(), "Up to 3 dish titles recommended now, or []."),
            "suggestions": JSONSchema.array(JSONSchema.string(), "Up to 3 short follow-ups the cook might tap."),
            "actions": JSONSchema.array(action, "What the app should do now, or []."),
        ])
    }
}

/// Skips one element of an unkeyed container that failed to decode.
private struct SousSkip: Decodable {}

/// One turn of the conversation as the brain reads it.
struct SousTurn: Sendable, Equatable {
    var isUser: Bool
    var text: String
}

/// The AI a turn uses, chosen off the main thread (the Keychain is read there).
enum SousBrain {
    enum Client: @unchecked Sendable {
        case claude(ClaudeClient)
        case gemini(GeminiClient)
        case demo
    }

    /// The provider's name for failure sentences ("Claude", "Gemini").
    static func providerLabel(_ client: Client) -> String {
        switch client {
        case .claude: return AIProvider.claude.label
        case .gemini: return AIProvider.gemini.label
        case .demo: return AIProvider.selected.label
        }
    }

    /// The active provider with its chat model (`KitchenAI.activeProvider`), or the demo with no key. Reads the
    /// Keychain: call off the main thread.
    static func makeClient() -> Client {
        var read: [AIProvider: String?] = [:]
        func key(_ provider: AIProvider) -> String? {
            if let known = read[provider] { return known }
            let found = APIKeyStore.key(for: provider)
            read[provider] = .some(found)
            return found
        }
        guard let provider = KitchenAI.activeProvider(selected: AIProvider.selected, hasKey: { key($0) != nil }),
              let apiKey = key(provider) else {
            return .demo
        }
        switch provider {
        case .claude:
            var client = ClaudeClient(apiKey: apiKey, model: ClaudeModel.chatModel)
            client.job = "chat"
            client.timeout = 30
            client.retries = 1
            return .claude(client)
        case .gemini:
            var client = GeminiClient(apiKey: apiKey, model: GeminiModel.selected)
            client.timeout = 30
            client.retries = 1
            return .gemini(client)
        }
    }

    /// One answer. `history` ends with the cook's newest message; names are masked here before anything is sent.
    static func reply(history: [SousTurn], snapshot: SousSnapshot, client: Client) async throws -> SousReply {
        let household = snapshot.household
        let turns = alternating(history).map { SousTurn(isUser: $0.isUser, text: household.maskingNames(in: $0.text)) }
        guard let last = turns.last, last.isUser else { throw SousBrainError.nothingToAnswer }

        switch client {
        case .demo:
            return SousDemo.reply(to: last.text, history: turns, snapshot: snapshot)
        case .claude(let claude):
            let system = SousContext.system(snapshot)
            let messages = turns.map { ClaudeContent.message(role: $0.isUser ? "user" : "assistant", text: $0.text) }
            let response = try await claude.send(system: system, messages: messages, effort: "low",
                                                  outputSchema: SousReply.schema, maxTokens: 4000)
            let text = response.text
            guard !text.isEmpty else { throw ClaudeError.emptyResponse }
            do {
                return try KitchenPrompts.decode(SousReply.self, from: text)
            } catch {
                throw ClaudeError.invalidJSON(String(describing: error))
            }
        case .gemini(let gemini):
            let system = SousContext.system(snapshot)
            let contents = turns.map { GeminiContent.message(role: $0.isUser ? "user" : "model", text: $0.text) }
            return try await gemini.sendJSON(SousReply.self, system: system, contents: contents,
                                             schema: SousReply.schema, thinking: .low)
        }
    }

    /// The last 20 turns, starting with the cook, never two of the same side in a row (a question that got no
    /// answer is dropped when the cook moved on), so both providers accept them.
    static func alternating(_ history: [SousTurn]) -> [SousTurn] {
        var out: [SousTurn] = []
        for turn in history where !turn.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let previous = out.last, previous.isUser == turn.isUser {
                out[out.count - 1] = turn
            } else {
                out.append(turn)
            }
        }
        var recent = Array(out.suffix(20))
        while let first = recent.first, !first.isUser {
            recent.removeFirst()
        }
        return recent
    }
}

enum SousBrainError: Error {
    case nothingToAnswer
}
