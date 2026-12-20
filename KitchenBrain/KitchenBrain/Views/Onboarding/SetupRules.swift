// SetupRules.swift
// Kitchen Brain, direction "Pilot": the rules behind 03, 04 and 09 (screens spec 2.2, 2.3, 2.4 and 11.2) that need no
// SwiftUI: who is the cook, adding, renaming and removing people, 03's grid rows, 04's chips and Allergies value,
// 09's cuisine list, and the unfinished first run's draft (SetupDraft). Package V4. Foundation only, so every rule is
// tested on Linux (eng/tests/V4b).
//
// The screens change a local copy of the household with these; FirstRunFlow and HouseholdEditorView save it once, at
// the end (PERF-07). Until then the first run keeps its answers in a draft, so iOS ending the app mid-flow loses
// nothing.

import Foundation

enum SetupRules {
    /// 03's life-stage chips, youngest first (screens spec 2.2 MISMATCH: the engine's six, not the still's four).
    static let stageOrder: [LifeStage] = [.baby, .toddler, .kid, .teen, .adult, .senior]
    /// The name `Household()` gives the cook until they type their own.
    static let unnamedCookName = "Me"
    /// A typed name is cut to this many characters, so a long paste cannot break the cards apart.
    static let nameLimit = 40
    /// 04's person pills spread across the width up to this many people, then scroll (design-system 3.5).
    static let spreadPills = 5

    // MARK: - People (03)

    /// Each person's colour (design-system 1.5), with the cook (the first member) first, so a new household's cook gets
    /// honey. Reads and, when someone new arrives, writes "pilot.personTints".
    static func tints(_ household: Household, defaults: UserDefaults = .standard) -> [UUID: PersonTint] {
        let ids = household.members.map(\.id)
        return PersonTints.resolve(ids, cook: ids.first, defaults: defaults)
    }

    /// "Me" in any case, spaces ignored: the cook has not given a name yet.
    static func isUnnamedCook(_ name: String) -> Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(unnamedCookName) == .orderedSame
    }

    /// The cook (the first member) while still called "Me": 04 says "You eat" to them.
    static func isYou(_ member: HouseholdMember, in household: Household) -> Bool {
        household.members.first?.id == member.id && isUnnamedCook(member.name)
    }

    /// A typed name: white space trimmed and runs of it made one space, at most `nameLimit` characters. "" when blank.
    static func cleanName(_ typed: String) -> String {
        let joined = typed.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard joined.count > nameLimit else { return joined }
        return String(joined.prefix(nameLimit)).trimmingCharacters(in: .whitespaces)
    }

    /// A resting card's detail: "You, the cook" (with "Tap to add your name." while the cook is "Me"), else the stage.
    static func detail(for member: HouseholdMember, isCook: Bool) -> String {
        guard isCook else { return SetupText.stageDetail(member.stage) }
        return isUnnamedCook(member.name) ? SetupText.unnamedCookDetail : SetupText.cookDetail
    }

    /// What VoiceOver reads for a resting card, and its hint: "Elena, You, the cook" / "Edit"; the cook still called
    /// "Me" reads "Me, You, the cook" with the hint "Adds your name" (screens spec 2.2).
    static func spoken(for member: HouseholdMember, isCook: Bool) -> (label: String, hint: String) {
        if isCook && isUnnamedCook(member.name) {
            return ("\(member.name), \(SetupText.cookDetail)", SetupText.unnamedCookHint)
        }
        return ("\(member.name), \(detail(for: member, isCook: isCook))", SetupText.cardHint)
    }

    /// Add someone: the cleaned name, or "Person n" (n = the count before adding, plus one) when it is blank. The new
    /// member starts as an adult (the `HouseholdMember` default). Returns their id.
    @discardableResult
    static func add(named typed: String, to household: inout Household) -> UUID {
        let name = cleanName(typed)
        let member = HouseholdMember(name: name.isEmpty ? "Person \(household.members.count + 1)" : name)
        household.members.append(member)
        return member.id
    }

    /// Rename, or the cook's name alert. A blank name keeps the old one.
    static func rename(_ id: UUID, to typed: String, in household: inout Household) {
        let name = cleanName(typed)
        guard !name.isEmpty, let index = household.members.firstIndex(where: { $0.id == id }) else { return }
        household.members[index].name = name
    }

    static func setStage(_ stage: LifeStage, of id: UUID, in household: inout Household) {
        guard let index = household.members.firstIndex(where: { $0.id == id }) else { return }
        household.members[index].stage = stage
    }

    /// "Remove from the table" is offered for everyone but the cook, so the last person can never go (KB-03) and the
    /// cook stays first (people are not reordered, 11.2).
    static func canRemove(_ id: UUID, from household: Household) -> Bool {
        household.members.count > 1 && household.members.first?.id != id && household.members.contains { $0.id == id }
    }

    @discardableResult
    static func remove(_ id: UUID, from household: inout Household) -> Bool {
        guard canRemove(id, from: household), let index = household.members.firstIndex(where: { $0.id == id }) else {
            return false
        }
        household.members.remove(at: index)
        return true
    }

    /// 03's grid, as rows of member indices in household order. With two columns, resting cards pair up and the asking
    /// card takes a row of its own (full width); a resting card left alone stays half width, leading (design-system
    /// 3.4). With one column (accessibility sizes) every card has its own row.
    static func rows(count: Int, asking: Int?, columns: Int) -> [[Int]] {
        guard count > 0 else { return [] }
        guard columns > 1 else { return (0..<count).map { [$0] } }
        var rows: [[Int]] = []
        var pending: [Int] = []
        for index in 0..<count {
            if index == asking {
                if !pending.isEmpty { rows.append(pending) }
                pending = []
                rows.append([index])
            } else {
                pending.append(index)
                if pending.count == 2 {
                    rows.append(pending)
                    pending = []
                }
            }
        }
        if !pending.isEmpty { rows.append(pending) }
        return rows
    }

    // MARK: - Eating (04)

    /// 04 opens on `requested` when that person is at the table, else on the cook.
    static func initialSelection(_ requested: UUID?, in household: Household) -> UUID? {
        if let requested, household.members.contains(where: { $0.id == requested }) { return requested }
        return household.members.first?.id
    }

    /// Up to five pills spread across the width; with six or more, or at accessibility sizes, they scroll.
    static func pillsScroll(count: Int, accessibilitySize: Bool) -> Bool {
        count > spreadPills || accessibilitySize
    }

    /// "No beef" replaces "More" once it is asked for, and from the start when beef is already avoided.
    static func showsNoBeef(_ member: HouseholdMember, revealed: Bool) -> Bool {
        revealed || member.avoids.contains(.beef)
    }

    /// The removable "doesn't eat" chips: every avoid but pork and beef (those are rule chips), in `Avoid.allCases`
    /// order, so one avoid never shows twice.
    static func dislikeChips(_ avoids: Set<Avoid>) -> [Avoid] {
        Avoid.allCases.filter { avoids.contains($0) && $0 != .pork && $0 != .beef }
    }

    /// The typed "doesn't eat" terms: the text split on commas, each trimmed, blanks dropped.
    static func typedTerms(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// A stable identity for each typed chip: the term in lower case and which time it occurs ("raisins#0",
    /// "raisins#1"), so removing one chip leaves the others' identities, and their places, alone.
    static func termKeys(_ terms: [String]) -> [String] {
        var seen: [String: Int] = [:]
        return terms.map { term in
            let folded = term.lowercased()
            let occurrence = seen[folded, default: 0]
            seen[folded] = occurrence + 1
            return "\(folded)#\(occurrence)"
        }
    }

    /// The text without the term at `index`, the rest joined with ", ".
    static func removingTerm(at index: Int, from text: String) -> String {
        var terms = typedTerms(text)
        guard terms.indices.contains(index) else { return text }
        terms.remove(at: index)
        return terms.joined(separator: ", ")
    }

    /// The Allergies row: "None", or the allergen labels in `Allergen.allCases` order and then the typed text, joined
    /// with ", " (the row shows one line with a tail ellipsis).
    static func allergiesValue(_ member: HouseholdMember) -> String {
        var parts = Allergen.allCases.filter { member.neverInclude.contains($0) }.map(\.label)
        let typed = member.allergies.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if !typed.isEmpty { parts.append(typed) }
        return parts.isEmpty ? SetupText.noAllergies : parts.joined(separator: ", ")
    }

    /// "Same as <cook>": the member eats like the cook (style, kosher, halal, avoids, dislikes, allergies); name and
    /// stage stay. False for the cook, who has no such button.
    @discardableResult
    static func copyCook(to id: UUID, in household: inout Household) -> Bool {
        guard let cook = household.members.first, cook.id != id,
              let index = household.members.firstIndex(where: { $0.id == id }) else { return false }
        household.members[index] = household.members[index].eatingLike(cook)
        return true
    }

    // MARK: - Eating in Yolk (04)

    /// Yolk's four allergy chips (setup.js YOLK_ALLERGIES): each turns its allergens on or off together.
    static let yolkAllergyGroups: [YolkAllergyGroup] = [
        YolkAllergyGroup(label: "Nuts", allergens: [.peanut, .treeNut]),
        YolkAllergyGroup(label: "Shellfish", allergens: [.shellfish]),
        YolkAllergyGroup(label: "Gluten", allergens: [.wheatGluten]),
        YolkAllergyGroup(label: "Dairy", allergens: [.milk]),
    ]

    /// Every other allergy the person has, as on chips: the allergens no group shows, then the typed ones.
    static func yolkOtherAllergies(_ member: HouseholdMember) -> [String] {
        let shown = yolkAllergyGroups.reduce(into: Set<Allergen>()) { $0.formUnion($1.allergens) }
        let others = Allergen.allCases.filter { member.neverInclude.contains($0) && !shown.contains($0) }.map(\.label)
        return others + typedTerms(member.allergies)
    }

    // MARK: - Cuisines (09)

    /// A cuisine chip: on adds the label, off removes it. Known labels keep `HouseRules.cuisineChoices` order; any
    /// other stored label is kept after them. "Surprise us" is on exactly when the list is empty.
    static func toggling(_ cuisine: String, in cuisines: [String]) -> [String] {
        if cuisines.contains(cuisine) { return cuisines.filter { $0 != cuisine } }
        let added = cuisines + [cuisine]
        let known = HouseRules.cuisineChoices.filter { added.contains($0) }
        let others = added.filter { !HouseRules.cuisineChoices.contains($0) }
        return known + others
    }
}

/// One of Yolk's allergy chips on 04: its word and the allergens it stands for.
struct YolkAllergyGroup: Hashable {
    let label: String
    let allergens: Set<Allergen>
}

// MARK: - The unfinished first run

/// The first run's answers while it is unfinished (screens spec 2: each step keeps the household as it changes), and
/// the step it is on. They live under their own keys, never under `Household.storageKey`: Household.isSetupCompleted()
/// is true as soon as a household is saved there, so a write mid-flow would skip the rest of the questionnaire on the
/// next launch. The gate never reads these keys. FirstRunFlow writes the draft at each step and whenever the app leaves
/// the foreground (iOS may end it in the background), picks up from it when the flow comes back, and removes it after
/// the one real save at the end. Read and written through UserDefaults only, never `@AppStorage`.
enum SetupDraft {
    static let key = "pilot.setupDraft"
    /// The step's name ("table", "diet" or "weeknights"); only read with a draft.
    static let stepKey = "pilot.setupDraftStep"

    /// The draft, when there is one and it can be read.
    static func read(_ defaults: UserDefaults = .standard) -> Household? {
        defaults.string(forKey: key).flatMap { Household(rawValue: $0) }
    }

    /// Where the first run starts: the draft and the step it was on; else the saved household (only the DEBUG
    /// `-firstRun` argument shows the flow over one) or a new one (just "Me"), with no step (the first).
    static func resume(_ defaults: UserDefaults = .standard) -> (household: Household, step: String?) {
        if let draft = read(defaults) {
            return (draft, defaults.string(forKey: stepKey))
        }
        return (Household.current(defaults), nil)
    }

    /// Keeps `household`, on `step`, as the draft; nothing is written for what is already there.
    static func write(_ household: Household, step: String, _ defaults: UserDefaults = .standard) {
        let text = household.rawValue
        if !text.isEmpty, defaults.string(forKey: key) != text {
            defaults.set(text, forKey: key)
        }
        if defaults.string(forKey: stepKey) != step {
            defaults.set(step, forKey: stepKey)
        }
    }

    /// After the real save: the next launch is not a first run, and nothing is left behind.
    static func clear(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: stepKey)
    }
}
