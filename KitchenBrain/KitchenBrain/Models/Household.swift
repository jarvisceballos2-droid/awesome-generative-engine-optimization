import Foundation

enum LifeStage: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case adult, teen, kid, toddler, baby, senior

    var id: String { rawValue }

    /// "Adult", "Teen", "Kid", "Toddler", "Baby", "65+".
    var label: String {
        switch self {
        case .adult: return "Adult"
        case .teen: return "Teen"
        case .kid: return "Kid"
        case .toddler: return "Toddler"
        case .baby: return "Baby"
        case .senior: return "65+"
        }
    }

    /// The word in AI role labels: "Adult", "Teen", "Kid", "Toddler", "Baby", "Senior".
    var promptWord: String {
        switch self {
        case .adult: return "Adult"
        case .teen: return "Teen"
        case .kid: return "Kid"
        case .toddler: return "Toddler"
        case .baby: return "Baby"
        case .senior: return "Senior"
        }
    }

    /// Share of a plate: adult, teen, senior 1; kid 0.75; toddler 0.5; baby 0.
    var plateShare: Double {
        switch self {
        case .adult, .teen, .senior: return 1
        case .kid: return 0.75
        case .toddler: return 0.5
        case .baby: return 0
        }
    }

    /// Who a poll asks by default: everyone but `.baby` (spec (f5)).
    var votesByDefault: Bool { self != .baby }
}

enum EatingStyle: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case everything, meatLover, noRedMeat, pescatarian, vegetarian, vegan

    var id: String { rawValue }

    /// "Everything", "Meat with every dinner", "No red meat", "Pescatarian", "Vegetarian", "Vegan".
    var label: String {
        switch self {
        case .everything: return "Everything"
        case .meatLover: return "Meat with every dinner"
        case .noRedMeat: return "No red meat"
        case .pescatarian: return "Pescatarian"
        case .vegetarian: return "Vegetarian"
        case .vegan: return "Vegan"
        }
    }
}

/// "Doesn't eat" choices.
enum Avoid: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case pork, beef, spicy, mushrooms, onions, cilantro, olives

    var id: String { rawValue }

    /// "Pork", "Beef", "Spicy food", "Mushrooms", "Onions", "Cilantro", "Olives".
    var label: String {
        switch self {
        case .pork: return "Pork"
        case .beef: return "Beef"
        case .spicy: return "Spicy food"
        case .mushrooms: return "Mushrooms"
        case .onions: return "Onions"
        case .cilantro: return "Cilantro"
        case .olives: return "Olives"
        }
    }

    var tag: FoodTag {
        switch self {
        case .pork: return .pork
        case .beef: return .beef
        case .spicy: return .spicy
        case .mushrooms: return .mushrooms
        case .onions: return .onions
        case .cilantro: return .cilantro
        case .olives: return .olives
        }
    }
}

/// Pre-v2 diet choice. Kept for old JSON and the legacy picker (SettingsView.swift:366-370). Unchanged.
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

/// Who runs the household on the Plan tab. Exactly one member is the admin (e.g. Mom): the admin starts and closes
/// polls, approves the shopping list and edits the table. Everyone else is a member.
enum HouseholdRole: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case admin, member

    var id: String { rawValue }

    var label: String {
        switch self {
        case .admin: return "Admin"
        case .member: return "Member"
        }
    }
}

/// How a person belongs to the household.
enum MemberKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case family, roommate

    var id: String { rawValue }

    var label: String {
        switch self {
        case .family: return "Family"
        case .roommate: return "Roommate"
        }
    }
}

/// What kind of household this is. Roommates split groceries and cook for themselves more often; a family shares one
/// dinner. New members take the household's kind (`defaultMemberKind`).
enum HouseholdKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case family, roommates

    var id: String { rawValue }

    var label: String {
        switch self {
        case .family: return "Family"
        case .roommates: return "Roommates"
        }
    }

    var defaultMemberKind: MemberKind { self == .roommates ? .roommate : .family }
}

struct HouseholdMember: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var stage: LifeStage
    var eating: EatingStyle
    /// "Never include": hard rules, never relaxed.
    var neverInclude: Set<Allergen>
    /// "Never include → Something else" free text; also the pre-v2 allergies field.
    var allergies: String
    /// "Doesn't eat".
    var avoids: Set<Avoid>
    /// "Doesn't eat → Something else" free text.
    var dislikes: String
    /// Keeps kosher or halal personally ("Only some of us"); the whole table is `HouseRules.kosher`/`halal`.
    var keepsKosher: Bool
    var keepsHalal: Bool
    /// CEO round. Admin or member; `Household.adminID` keeps exactly one admin. Missing in older JSON = member.
    var role: HouseholdRole = .member
    /// Family or roommate. Missing in older JSON = family.
    var kind: MemberKind = .family

    init(
        id: UUID = UUID(),
        name: String,
        stage: LifeStage = .adult,
        eating: EatingStyle = .everything,
        neverInclude: Set<Allergen> = [],
        allergies: String = "",
        avoids: Set<Avoid> = [],
        dislikes: String = "",
        keepsKosher: Bool = false,
        keepsHalal: Bool = false,
        role: HouseholdRole = .member,
        kind: MemberKind = .family
    ) {
        self.id = id
        self.name = name
        self.stage = stage
        self.eating = eating
        self.neverInclude = neverInclude
        self.allergies = allergies
        self.avoids = avoids
        self.dislikes = dislikes
        self.keepsKosher = keepsKosher
        self.keepsHalal = keepsHalal
        self.role = role
        self.kind = kind
    }

    enum CodingKeys: String, CodingKey {
        case id, name, stage, eating, neverInclude, allergies, avoids, dislikes, keepsKosher, keepsHalal, diet, role, kind
    }

    var isAdmin: Bool { role == .admin }

    /// Reads v1 ({id, name, diet, allergies}) and v2 JSON. Every key is optional; unknown enum strings are skipped.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? container.decode(String.self, forKey: .name)) ?? ""
        stage = (try? container.decode(String.self, forKey: .stage)).flatMap { LifeStage(rawValue: $0) } ?? .adult
        let legacy = (try? container.decode(String.self, forKey: .diet)).flatMap { Diet(rawValue: $0) }
        if let style = (try? container.decode(String.self, forKey: .eating)).flatMap({ EatingStyle(rawValue: $0) }) {
            eating = style
        } else {
            switch legacy {
            case .vegetarian?: eating = .vegetarian
            case .vegan?: eating = .vegan
            case .pescatarian?: eating = .pescatarian
            default: eating = .everything
            }
        }
        var never = Set(lenientStrings(container, .neverInclude).compactMap { Allergen(rawValue: $0) })
        if legacy == .glutenFree { never.insert(.wheatGluten) }
        if legacy == .dairyFree { never.insert(.milk) }
        neverInclude = never
        allergies = (try? container.decode(String.self, forKey: .allergies)) ?? ""
        avoids = Set(lenientStrings(container, .avoids).compactMap { Avoid(rawValue: $0) })
        dislikes = (try? container.decode(String.self, forKey: .dislikes)) ?? ""
        keepsKosher = (try? container.decode(Bool.self, forKey: .keepsKosher)) ?? false
        keepsHalal = (try? container.decode(Bool.self, forKey: .keepsHalal)) ?? false
        role = (try? container.decode(String.self, forKey: .role)).flatMap { HouseholdRole(rawValue: $0) } ?? .member
        kind = (try? container.decode(String.self, forKey: .kind)).flatMap { MemberKind(rawValue: $0) } ?? .family
    }

    /// Writes the v2 keys, plus "diet" (the closest legacy value) and "allergies", so an older build still decodes it.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(stage, forKey: .stage)
        try container.encode(eating, forKey: .eating)
        // allCases order, so the same member always gives the same text.
        try container.encode(Allergen.allCases.filter { neverInclude.contains($0) }, forKey: .neverInclude)
        try container.encode(allergies, forKey: .allergies)
        try container.encode(Avoid.allCases.filter { avoids.contains($0) }, forKey: .avoids)
        try container.encode(dislikes, forKey: .dislikes)
        try container.encode(keepsKosher, forKey: .keepsKosher)
        try container.encode(keepsHalal, forKey: .keepsHalal)
        try container.encode(diet, forKey: .diet)
        try container.encode(role, forKey: .role)
        try container.encode(kind, forKey: .kind)
    }

    /// Bridge for the pre-v2 Diet picker. Get: vegan/vegetarian/pescatarian from `eating`; otherwise glutenFree when
    /// `neverInclude` has wheatGluten, dairyFree when it has milk, else anything. Set: spec (c) "Legacy diet bridge".
    var diet: Diet {
        get {
            switch eating {
            case .vegan: return .vegan
            case .vegetarian: return .vegetarian
            case .pescatarian: return .pescatarian
            case .everything, .meatLover, .noRedMeat:
                if neverInclude.contains(.wheatGluten) { return .glutenFree }
                if neverInclude.contains(.milk) { return .dairyFree }
                return .anything
            }
        }
        set {
            switch newValue {
            case .anything:
                eating = .everything
                neverInclude.remove(.wheatGluten)
                neverInclude.remove(.milk)
            case .vegetarian:
                eating = .vegetarian
            case .vegan:
                eating = .vegan
            case .pescatarian:
                eating = .pescatarian
            case .glutenFree:
                eating = .everything
                neverInclude.insert(.wheatGluten)
            case .dairyFree:
                eating = .everything
                // The picker holds one diet: picking Dairy-free replaces an earlier Gluten-free, so the getter (which
                // checks wheat first) returns the value just set.
                neverInclude.remove(.wheatGluten)
                neverInclude.insert(.milk)
            }
        }
    }

    /// `neverInclude` plus the classes named in `allergies`.
    var allAllergens: Set<Allergen> {
        neverInclude.union(AllergyText.parse(allergies).classes)
    }

    /// "Vegetarian · never tree nuts · no mushrooms" (shown in Settings).
    var summary: String {
        var parts = [eating.label]
        let never = Allergen.allCases.filter { allAllergens.contains($0) }.map { $0.noun }
        if !never.isEmpty { parts.append("never " + spokenList(never, last: "or")) }
        let avoided = Avoid.allCases.filter { avoids.contains($0) }.map { $0.label.lowercased() }
        if !avoided.isEmpty { parts.append("no " + spokenList(avoided, last: "or")) }
        if keepsKosher { parts.append("keeps kosher") }
        if keepsHalal { parts.append("keeps halal") }
        return parts.joined(separator: " · ")
    }

    /// A copy of `self` that eats like `other` ("Same as Elena"): eating, neverInclude, allergies, avoids, dislikes,
    /// keepsKosher, keepsHalal. Keeps id, name and stage.
    func eatingLike(_ other: HouseholdMember) -> HouseholdMember {
        var copy = self
        copy.eating = other.eating
        copy.neverInclude = other.neverInclude
        copy.allergies = other.allergies
        copy.avoids = other.avoids
        copy.dislikes = other.dislikes
        copy.keepsKosher = other.keepsKosher
        copy.keepsHalal = other.keepsHalal
        return copy
    }
}

struct HouseRules: Codable, Equatable, Sendable {
    /// Everyone at the table keeps kosher / halal (hard filter).
    var kosher = false
    var halal = false
    var budget = false
    /// "Never cook with…" (hard filter).
    var dislikes = ""
    /// Weekly grocery budget in dollars, for the Groceries ring.
    var weeklyBudget: Double = 90
    /// Monday–Thursday dinner cap in minutes: 30, 45 or 60; nil = "As long as it takes".
    var weeknightMinutes: Int? = nil
    /// Questionnaire cuisine labels (`HouseRules.cuisineChoices`); empty = "Surprise us". Ranking only.
    var cuisines: [String] = []
    /// "Food traditions → Something else". Sent to the AI; not checked on the phone.
    var traditionNote = ""
    /// "What's on repeat at your house?": `RotationStaple` ids, in the order picked. Empty = none picked.
    var rotation: [String] = []
    /// "Spice it up" night: a Calendar weekday (1 = Sunday … 7 = Saturday); nil = "No thanks".
    var spiceDay: Int? = nil

    static let cuisineChoices = ["Italian", "Mexican", "Latin American", "Indian", "Chinese", "Japanese", "Korean", "Thai and Vietnamese", "Mediterranean", "Middle Eastern", "French", "American comfort"]
    /// The first run's shorter list (six everyday cuisines after "Surprise us"); Settings keeps `cuisineChoices`.
    static let setupCuisineChoices = ["Italian", "Mexican", "Chinese", "Mediterranean", "Indian", "American comfort"]
    static let weeknightChoices: [Int?] = [30, 45, 60, nil]

    init() {}

    /// Every key optional (extends Household.swift:57-64).
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kosher = (try? container.decode(Bool.self, forKey: .kosher)) ?? false
        halal = (try? container.decode(Bool.self, forKey: .halal)) ?? false
        budget = (try? container.decode(Bool.self, forKey: .budget)) ?? false
        dislikes = (try? container.decode(String.self, forKey: .dislikes)) ?? ""
        let budgetValue = (try? container.decode(Double.self, forKey: .weeklyBudget)) ?? 90
        weeklyBudget = budgetValue.isFinite ? budgetValue : 90
        let minutes = try? container.decode(Int.self, forKey: .weeknightMinutes)
        weeknightMinutes = [30, 45, 60].contains(minutes ?? 0) ? minutes : nil
        cuisines = lenientStrings(container, .cuisines)
        traditionNote = (try? container.decode(String.self, forKey: .traditionNote)) ?? ""
        rotation = lenientStrings(container, .rotation)
        let day = try? container.decode(Int.self, forKey: .spiceDay)
        spiceDay = (1...7).contains(day ?? 0) ? day : nil
    }

    /// "Friday" for the spice-it-up night, nil when there is none.
    var spiceDayName: String? {
        guard let day = spiceDay, (1...7).contains(day) else { return nil }
        return Self.weekdayName(day)
    }

    /// The staples picked for "on repeat", in catalog order of picking; unknown ids are skipped.
    var rotationStaples: [RotationStaple] {
        rotation.compactMap { RotationStaples.staple(id: $0) }
    }

    /// True when `date` falls on the spice-it-up night.
    func isSpiceNight(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard let day = spiceDay else { return false }
        return calendar.component(.weekday, from: date) == day
    }

    /// English weekday name for a Calendar weekday (1 = Sunday). Fixed English, like the rest of the copy.
    static func weekdayName(_ weekday: Int) -> String {
        let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        return names[(max(1, min(7, weekday)) - 1)]
    }

    var summary: String? {
        var parts: [String] = []
        if kosher { parts.append("Kosher") }
        if halal { parts.append("Halal") }
        if budget { parts.append("Budget") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Who's eating and the house rules, stored as JSON in UserDefaults for `@AppStorage`.
///
/// Deliberately not `Codable` itself: a type that is both `Codable` and `RawRepresentable`
/// picks up the standard library's raw-value coding and would recurse.
struct Household: Equatable, RawRepresentable, Sendable {
    /// No dots: AppStorage watches UserDefaults by key path, and a dot would split it.
    static let storageKey = "householdV1"
    /// Where an unreadable saved household is copied before anything can overwrite it. No dots (AppStorage).
    static let unreadableKey = "householdUnreadable"
    private static let oldStorageKey = "household.v1"

    /// Carries a household saved by an earlier build over to the new key.
    static func migrateStorageKey(_ defaults: UserDefaults = .standard) {
        guard defaults.string(forKey: storageKey) == nil,
              let old = defaults.string(forKey: oldStorageKey) else { return }
        defaults.set(old, forKey: storageKey)
        defaults.removeObject(forKey: oldStorageKey)
    }

    /// Launch check (KB-28): when a saved household exists but cannot be read, copies the raw text to `unreadableKey`
    /// (never replacing an earlier copy) and returns one sentence for the cook; nil when all is well.
    static func protectUnreadableStorage(_ defaults: UserDefaults = .standard) -> String? {
        guard let text = defaults.string(forKey: storageKey),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              Household(rawValue: text) == nil else { return nil }
        if (defaults.string(forKey: unreadableKey) ?? "").isEmpty {
            defaults.set(text, forKey: unreadableKey)
        }
        return "Your household settings couldn't be read, so Kitchen Brain started with just you. The old settings were kept."
    }

    /// First-run flag for the redesign's questionnaire (its screens are deferred, KB-29). UserDefaults key.
    static let setupCompletedKey = "setupCompleted"

    /// True when `setupCompletedKey` is true or a household is already saved under `storageKey`, so people who
    /// already use the app never see the questionnaire.
    static func isSetupCompleted(_ defaults: UserDefaults = .standard) -> Bool {
        if defaults.bool(forKey: setupCompletedKey) { return true }
        for key in [storageKey, oldStorageKey] where !(defaults.string(forKey: key) ?? "").isEmpty {
            return true
        }
        return false
    }

    /// Sets `setupCompletedKey` to true (the questionnaire's last step, and "Look around first").
    static func markSetupCompleted(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: setupCompletedKey)
    }

    var members: [HouseholdMember]
    var rules: HouseRules
    /// CEO round: family or roommates. Missing in older JSON = family.
    var kind: HouseholdKind = .family

    init(members: [HouseholdMember] = [HouseholdMember(name: "Me")], rules: HouseRules = HouseRules(), kind: HouseholdKind = .family) {
        self.members = members
        self.rules = rules
        self.kind = kind
    }

    // MARK: Admin (Plan tab)

    /// The one admin: the first member marked admin, else the first member (on one phone that is the cook who set the
    /// app up). Nil only for an empty member list, which `init?(rawValue:)` never produces.
    var adminID: UUID? {
        members.first(where: { $0.role == .admin })?.id ?? members.first?.id
    }

    var admin: HouseholdMember? {
        adminID.flatMap { id in members.first { $0.id == id } }
    }

    func isAdmin(_ memberID: UUID?) -> Bool {
        memberID != nil && memberID == adminID
    }

    /// Makes `memberID` the only admin; everyone else becomes a member. Does nothing for an unknown id.
    mutating func makeAdmin(_ memberID: UUID) {
        guard members.contains(where: { $0.id == memberID }) else { return }
        for index in members.indices {
            members[index].role = members[index].id == memberID ? .admin : .member
        }
    }

    /// Sets the household kind and moves every member to its default member kind (family or roommate).
    mutating func setKind(_ newKind: HouseholdKind) {
        kind = newKind
        for index in members.indices {
            members[index].kind = newKind.defaultMemberKind
        }
    }

    /// Reads v1 and v2 JSON; an empty or missing member list becomes [HouseholdMember(name: "Me")] (KB-03).
    init?(rawValue: String) {
        guard let data = rawValue.data(using: .utf8),
              let stored = try? JSONDecoder().decode(StoredHousehold.self, from: data) else { return nil }
        var members = stored.members
        if members.isEmpty {
            members = [HouseholdMember(name: "Me")]
        }
        for index in members.indices where members[index].name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            members[index].name = index == 0 ? "Me" : "Person \(index + 1)"
        }
        // At most one admin survives a hand-edited or merged file: the first one listed.
        if let first = members.firstIndex(where: { $0.role == .admin }) {
            for index in members.indices where index != first && members[index].role == .admin {
                members[index].role = .member
            }
        }
        self.members = members
        self.rules = stored.rules
        self.kind = stored.kind
    }

    /// {"version": 2, "members": [...], "rules": {...}}.
    var rawValue: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        // A budget that is not a finite number must not make the whole household unsavable.
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        guard let data = try? encoder.encode(HouseholdPayload(version: 2, members: members, rules: rules, kind: kind)) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Compares the values, not their JSON (the `RawRepresentable` default would encode both sides on every check).
    static func == (lhs: Household, rhs: Household) -> Bool {
        lhs.members == rhs.members && lhs.rules == rhs.rules && lhs.kind == rhs.kind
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

    /// Plates for one dinner: the sum of `LifeStage.plateShare`, rounded up, at least 1.
    var plates: Int {
        let total = members.reduce(0.0) { $0 + $1.stage.plateShare }
        return max(Int(total.rounded(.up)), 1)
    }

    /// Role labels for the AI, one per member in order, numbered within each life stage:
    /// "Adult 1", "Adult 2", "Senior 1", "Teen 1", "Kid 1", "Toddler 1", "Baby 1". Names never go to the AI.
    var promptLabels: [String] {
        var counts: [LifeStage: Int] = [:]
        return members.map { member in
            let number = (counts[member.stage] ?? 0) + 1
            counts[member.stage] = number
            return "\(member.stage.promptWord) \(number)"
        }
    }

    /// Text for the AI (spec (f) "Household profiles"): one line per member as "<role label>: <rules>", then the
    /// house rules. Never contains a member's name.
    var promptText: String {
        let labels = promptLabels
        let plateWord = plates == 1 ? "1 plate" : "\(plates) plates"
        var lines = ["Household (\(headcountLabel), \(plateWord)):"]
        for (index, member) in members.enumerated() {
            if member.stage == .baby {
                lines.append("- \(labels[index]): under 1, eats their own food (not counted in servings).")
                continue
            }
            var line = "- \(labels[index]): \(Self.eatingPhrase(member.eating))"
            var never = Allergen.allCases.filter { member.neverInclude.contains($0) }.map { $0.noun }
            let allergies = typedRule(member.allergies)
            if !allergies.isEmpty { never.append(allergies) }
            if !never.isEmpty { line += "; never include: \(never.joined(separator: ", ")) (not even a trace)" }
            var doesNotEat = Avoid.allCases.filter { member.avoids.contains($0) }.map { $0.label.lowercased() }
            let dislikes = typedRule(member.dislikes)
            if !dislikes.isEmpty { doesNotEat.append(dislikes) }
            if !doesNotEat.isEmpty { line += "; doesn't eat \(doesNotEat.joined(separator: ", "))" }
            if member.keepsKosher { line += "; keeps kosher" }
            if member.keepsHalal { line += "; keeps halal" }
            lines.append(line + ".")
        }
        if rules.kosher {
            lines.append("House rule: kosher for everyone. No pork or shellfish; never meat with dairy.")
        }
        if rules.halal {
            lines.append("House rule: halal. No pork or alcohol; halal meat only.")
        }
        if rules.budget {
            lines.append("Keep it budget-friendly: cheap staples, minimal extra shopping.")
        }
        let houseDislikes = typedRule(rules.dislikes)
        if !houseDislikes.isEmpty {
            lines.append("Avoid: \(houseDislikes).")
        }
        if let minutes = rules.weeknightMinutes {
            lines.append("Weeknight dinners take at most \(minutes) minutes.")
        }
        // Not a food rule: a food-word name in it is masked like any other name.
        let tradition = typedRule(rules.traditionNote, keepingFoodWordNames: false)
        if !tradition.isEmpty {
            lines.append("Food tradition: \(tradition).")
        }
        let cuisines = rules.cuisines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !cuisines.isEmpty {
            lines.append("The table loves: \(cuisines.joined(separator: ", ")).")
        }
        let staples = rules.rotationStaples.map { $0.promptName }
        if !staples.isEmpty {
            lines.append("On repeat at home (easy everyday favourites, suggest these often): \(staples.joined(separator: ", ")).")
        }
        if let spice = rules.spiceDayName {
            lines.append("Spice-it-up night: \(spice). On that day suggest something new to them that is still easy for a weeknight.")
        }
        return lines.joined(separator: "\n")
    }

    /// Replaces each role label in AI text with that member's name: whole words, case-sensitive, longest label first
    /// ("Adult 10" before "Adult 1").
    func restoringNames(in text: String) -> String {
        let labels = promptLabels
        var swaps: [(pattern: String, replacement: String, length: Int)] = []
        for (index, member) in members.enumerated() {
            let name = member.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name != labels[index] else { continue }
            swaps.append((NSRegularExpression.escapedPattern(for: labels[index]), name, labels[index].count))
        }
        return Self.replaceWholeWords(in: text, swaps)
    }

    /// Replaces member names in text the cook typed with role labels before it goes to the AI: whole words, any case;
    /// names shorter than 2 letters and the default name "Me" are left alone. A name that is also a food word
    /// (Olive, Basil, Ginger, Sage, Honey, Rosemary, Thyme, Pepper, Saffron, Cherry, Clementine, Kale, Cinnamon,
    /// Juniper, Apple, Plum, Peach, Berry, Mint, Candy) is masked only where it is capitalised, so "olive oil" survives,
    /// and is never masked inside a member's `allergies`/`dislikes` or the house `dislikes` text in `promptText`, so a
    /// typed "Olive oil" still reaches the AI as a food. Applied to the preferences text, the ask text, every chat
    /// message the cook sends (spec (f4), E3 chat) and the typed rules in `promptText`.
    func maskingNames(in text: String) -> String {
        maskNames(in: text, keepingFoodWordNames: false)
    }

    /// Demo table from the round-2 design (design/round2-brief.md §8).
    static let sample = Household(
        members: [
            HouseholdMember(name: "Elena"),
            HouseholdMember(name: "Rosa", stage: .senior, eating: .pescatarian),
            HouseholdMember(name: "Mateo", stage: .teen),
            HouseholdMember(name: "Lucy", stage: .kid, eating: .vegetarian, avoids: [.mushrooms]),
            HouseholdMember(name: "Dad", avoids: [.pork]),
        ],
        rules: {
            var rules = HouseRules()
            rules.rotation = ["tacos", "spaghetti", "sheet-pan-chicken", "pizza"]
            rules.spiceDay = 6
            return rules
        }()
    )

    // MARK: - Private

    /// Names that are also food words: masked only where capitalised, never inside typed food rules.
    private static let foodWordNames: Set<String> = [
        "olive", "basil", "ginger", "sage", "honey", "rosemary", "thyme", "pepper", "saffron", "cherry", "clementine",
        "kale", "cinnamon", "juniper", "apple", "plum", "peach", "berry", "mint", "candy",
    ]

    private static func eatingPhrase(_ eating: EatingStyle) -> String {
        switch eating {
        case .everything: return "eats everything"
        case .meatLover: return "wants meat with every dinner"
        case .noRedMeat: return "no red meat (no beef, lamb or pork)"
        case .pescatarian: return "pescatarian (fish, no meat)"
        case .vegetarian: return "vegetarian"
        case .vegan: return "vegan"
        }
    }

    /// Typed text for `promptText`: one line, no trailing full stop, names masked. In typed food rules (allergies,
    /// dislikes, the house "Never cook with…") a name that is also a food word stays as typed.
    private func typedRule(_ text: String, keepingFoodWordNames: Bool = true) -> String {
        var line = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        while line.hasSuffix(".") { line.removeLast() }
        line = line.trimmingCharacters(in: .whitespaces)
        return line.isEmpty ? "" : maskNames(in: line, keepingFoodWordNames: keepingFoodWordNames)
    }

    private func maskNames(in text: String, keepingFoodWordNames: Bool) -> String {
        let labels = promptLabels
        var seen = Set<String>()
        var swaps: [(pattern: String, replacement: String, length: Int)] = []
        for (index, member) in members.enumerated() {
            let name = member.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let folded = name.lowercased()
            guard name.filter({ $0.isLetter }).count >= 2, folded != "me", seen.insert(folded).inserted else { continue }
            let escaped = NSRegularExpression.escapedPattern(for: name)
            if Self.foodWordNames.contains(folded) {
                if keepingFoodWordNames { continue }
                // Capitalised only: the first letter must be upper case, the rest may be any case.
                swaps.append(("(?=\\p{Lu})(?i:\(escaped))", labels[index], name.count))
            } else {
                swaps.append(("(?i:\(escaped))", labels[index], name.count))
            }
        }
        return Self.replaceWholeWords(in: text, swaps)
    }

    /// One pass over `text`: each whole-word match of a pattern (longest first) becomes its replacement, so a
    /// replacement is never matched again.
    private static func replaceWholeWords(in text: String, _ swaps: [(pattern: String, replacement: String, length: Int)]) -> String {
        guard !swaps.isEmpty, !text.isEmpty else { return text }
        let ordered = swaps.enumerated().sorted { ($0.element.length, -$0.offset) > ($1.element.length, -$1.offset) }.map { $0.element }
        let alternatives = ordered.map { "(\($0.pattern))" }.joined(separator: "|")
        guard let regex = try? NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}])(?:\(alternatives))(?![\\p{L}\\p{N}])") else {
            return text
        }
        let source = text as NSString
        var result = ""
        var cursor = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            guard let group = (1...ordered.count).first(where: { match.range(at: $0).location != NSNotFound }) else { continue }
            result += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            result += ordered[group - 1].replacement
            cursor = match.range.location + match.range.length
        }
        result += source.substring(from: cursor)
        return result
    }
}

// MARK: - Lenient decoding

/// The v1/v2 payload: a JSON object whose `members` and `rules` are each optional.
private struct StoredHousehold: Decodable {
    var members: [HouseholdMember] = []
    var rules = HouseRules()
    var kind: HouseholdKind = .family

    enum CodingKeys: String, CodingKey {
        case members, rules, kind
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)   // throws when the text is not an object
        if var list = try? container.nestedUnkeyedContainer(forKey: .members) {
            while !list.isAtEnd {
                if let member = try? list.decode(HouseholdMember.self) {
                    members.append(member)
                } else if (try? list.decode(SkippedValue.self)) == nil {
                    break
                }
            }
        }
        rules = (try? container.decode(HouseRules.self, forKey: .rules)) ?? HouseRules()
        kind = (try? container.decode(String.self, forKey: .kind)).flatMap { HouseholdKind(rawValue: $0) } ?? .family
    }
}

private struct HouseholdPayload: Encodable {
    let version: Int
    let members: [HouseholdMember]
    let rules: HouseRules
    let kind: HouseholdKind
}

/// Decodes any JSON value and keeps nothing: moves an unkeyed container past an element that did not decode.
private struct SkippedValue: Decodable {
    init(from decoder: Decoder) throws {}
}

/// An array of strings under `key`, skipping elements that are not strings; [] when the key is missing or not an array.
private func lenientStrings<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> [String] {
    guard var list = try? container.nestedUnkeyedContainer(forKey: key) else { return [] }
    var values: [String] = []
    while !list.isAtEnd {
        if let value = try? list.decode(String.self) {
            values.append(value)
        } else if (try? list.decode(SkippedValue.self)) == nil {
            break
        }
    }
    return values
}

/// "a", "a or b", "a, b or c".
private func spokenList(_ items: [String], last: String) -> String {
    guard items.count > 1 else { return items.first ?? "" }
    return items.dropLast().joined(separator: ", ") + " \(last) " + items[items.count - 1]
}
