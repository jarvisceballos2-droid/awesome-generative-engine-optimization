import Foundation

enum Diet: String, Codable, CaseIterable, Identifiable {
    case anything, vegetarian, vegan, pescatarian, glutenFree, dairyFree

    var id: String { rawValue }

    var label: String {
        switch self {
        case .anything: return "Eats anything"
        case .vegetarian: return "Vegetarian"
        case .vegan: return "Vegan"
        case .pescatarian: return "Pescatarian"
        case .glutenFree: return "Gluten-free"
        case .dairyFree: return "Dairy-free"
        }
    }

    /// True when this diet can't eat a dish of the given style ("meat", "fish", "dairy"...).
    func excludes(style: String) -> Bool {
        switch self {
        case .vegan: return ["meat", "fish", "dairy"].contains(style)
        case .vegetarian: return ["meat", "fish"].contains(style)
        case .pescatarian: return style == "meat"
        case .dairyFree: return style == "dairy"
        case .anything, .glutenFree: return false
        }
    }
}

struct HouseholdMember: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var diet: Diet = .anything
    var allergies: String = ""

    var summary: String {
        var parts = [diet.label]
        if !allergies.isEmpty {
            parts.append("allergic to \(allergies)")
        }
        return parts.joined(separator: " · ")
    }
}

struct HouseRules: Codable, Equatable {
    var kosher = false
    var halal = false
    var budget = false
    var dislikes = ""
    /// Weekly grocery budget in dollars, for the Groceries ring.
    var weeklyBudget: Double = 90

    init() {}

    // Decodes each field if present, so rules saved by an older build still load.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kosher = try container.decodeIfPresent(Bool.self, forKey: .kosher) ?? false
        halal = try container.decodeIfPresent(Bool.self, forKey: .halal) ?? false
        budget = try container.decodeIfPresent(Bool.self, forKey: .budget) ?? false
        dislikes = try container.decodeIfPresent(String.self, forKey: .dislikes) ?? ""
        weeklyBudget = try container.decodeIfPresent(Double.self, forKey: .weeklyBudget) ?? 90
    }

    var summary: String? {
        var parts: [String] = []
        if kosher { parts.append("Kosher") }
        if halal { parts.append("Halal") }
        if budget { parts.append("Budget") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Who's eating and the house rules. Stored as JSON in UserDefaults so views can use `@AppStorage`.
///
/// Deliberately not `Codable` itself: a type that is both `Codable` and `RawRepresentable`
/// picks up the standard library's raw-value coding and would recurse.
struct Household: Equatable, RawRepresentable {
    /// No dots: AppStorage watches UserDefaults by key path, and a dot would split it.
    static let storageKey = "householdV1"
    private static let oldStorageKey = "household.v1"

    /// Carries a household saved by an earlier build over to the new key.
    static func migrateStorageKey(_ defaults: UserDefaults = .standard) {
        guard defaults.string(forKey: storageKey) == nil,
              let old = defaults.string(forKey: oldStorageKey) else { return }
        defaults.set(old, forKey: storageKey)
        defaults.removeObject(forKey: oldStorageKey)
    }

    var members: [HouseholdMember]
    var rules: HouseRules

    init(members: [HouseholdMember] = [HouseholdMember(name: "Me")], rules: HouseRules = HouseRules()) {
        self.members = members
        self.rules = rules
    }

    private struct Payload: Codable {
        var members: [HouseholdMember]
        var rules: HouseRules
    }

    init?(rawValue: String) {
        guard let data = rawValue.data(using: .utf8),
              let payload = try? JSONDecoder().decode(Payload.self, from: data) else { return nil }
        self.members = payload.members
        self.rules = payload.rules
    }

    var rawValue: String {
        let payload = Payload(members: members, rules: rules)
        guard let data = try? JSONEncoder().encode(payload) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func current(_ defaults: UserDefaults = .standard) -> Household {
        defaults.string(forKey: storageKey).flatMap { Household(rawValue: $0) } ?? Household()
    }

    static func save(_ household: Household, _ defaults: UserDefaults = .standard) {
        defaults.set(household.rawValue, forKey: storageKey)
    }

    var headcount: Int { max(members.count, 1) }

    var headcountLabel: String {
        headcount == 1 ? "1 person" : "\(headcount) people"
    }

    /// Household description handed to the AI.
    var promptText: String {
        var lines = ["Household (\(headcountLabel)):"]
        for member in members {
            var line = "- \(member.name): \(member.diet.label.lowercased())"
            if !member.allergies.isEmpty {
                line += "; allergic to \(member.allergies) (never include)"
            }
            lines.append(line)
        }
        if rules.kosher {
            lines.append("House rule: kosher. Never mix meat and dairy in one meal; no pork or shellfish.")
        }
        if rules.halal {
            lines.append("House rule: halal. No pork or alcohol; halal meat only.")
        }
        if rules.budget {
            lines.append("Keep it budget-friendly: cheap staples, minimal extra shopping.")
        }
        if !rules.dislikes.isEmpty {
            lines.append("Avoid: \(rules.dislikes).")
        }
        return lines.joined(separator: "\n")
    }

    /// The family from the Mise deck, for demos.
    static let sample = Household(
        members: [
            HouseholdMember(name: "Me"),
            HouseholdMember(name: "Sam"),
            HouseholdMember(name: "Maya", diet: .vegan),
            HouseholdMember(name: "Eli", allergies: "tree nuts"),
        ],
        rules: HouseRules()
    )
}
