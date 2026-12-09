// AskFacts.swift
// Kitchen Brain, direction "Pilot": what Ask's cards know from the cookbook (screens.md 4.1 "Counts"). Package V1.
// `AskEngine` gives the shortcuts but no counts; one detached task works out each card's dinner count and its first
// three answers, drafted for the kitchen (for the cards' media and "Something new"'s detail). TonightView keeps the
// last result (`AskCardCache`) until the kitchen, the table or the shortcuts change. Foundation only: tested on Linux
// against the real cookbook (eng/tests/V1).

import Foundation

/// One card's cookbook facts.
struct AskCardFact: Sendable {
    /// Dinners that fit: `.useUp`, `.readyBy` and `.everyoneCanEat` only; nil for the cards without a count.
    var count: Int?
    /// The shortcut's first answers (at most 3), drafted for the kitchen. Empty for "Ask the table" and a count of 0.
    var firsts: [RecipeDraft]
}

/// Every card's facts for one moment, by `AskShortcut.id`, and the cookbook's size for the count line (4.2).
struct AskCardFacts: Sendable {
    var cards: [String: AskCardFact]
    var total: Int

    func fact(for shortcut: AskShortcut) -> AskCardFact? { cards[shortcut.id] }
}

/// What a set of facts was worked out for. Another key works them out again: a kitchen or table change, other
/// shortcuts, or a "Ready by" whose minutes moved with the clock.
struct AskCardKey: Equatable, Sendable {
    let household: Household
    let pantryNames: [String]
    let expiringNames: [String]
    let queries: [AskQuery]
    let shortcuts: [AskShortcut]
}

/// The facts last worked out, kept by TonightView for the life of the tab, so Ask opened again on the same kitchen
/// and table shows its counts at once.
@MainActor
final class AskCardCache {
    private var key: AskCardKey? = nil
    private var stored: AskCardFacts? = nil

    init() {}

    /// The stored facts when they were worked out for `key`; nil otherwise.
    func facts(for key: AskCardKey) -> AskCardFacts? {
        key == self.key ? stored : nil
    }

    func store(_ facts: AskCardFacts, for key: AskCardKey) {
        self.key = key
        stored = facts
    }
}

/// Works the facts out. `facts(for:context:inputs:)` waits for the one cookbook load and runs everything else in one
/// detached `.userInitiated` task, never on the main thread.
enum AskCardWork {
    /// The key for these shortcuts in this context. Built from values a view already holds (no MealHistory read),
    /// so a body can use it as a task's id. `expiringNames` are the context's (the kitchen's use-first rows).
    static func key(for shortcuts: [AskShortcut], context: AskContext, pantryNames: [String]) -> AskCardKey {
        AskCardKey(household: context.household, pantryNames: pantryNames,
                   expiringNames: context.expiring.map(\.name),
                   queries: shortcuts.map { AskEngine.query(for: $0, context: context) }, shortcuts: shortcuts)
    }

    static func facts(for shortcuts: [AskShortcut], context: AskContext, inputs: PlanInputs) async -> AskCardFacts {
        let index = await RecipeLibrary.ready()
        return await Task.detached(priority: .userInitiated) {
            compute(shortcuts, context: context, inputs: inputs, index: index)
        }.value
    }

    /// The facts on the calling thread (the detached task above; the Linux suite).
    /// - `.useUp`: `search(q, request: inputs.request(mood: .mix, avoiding: []), count: 1_000).count`.
    /// - `.readyBy`: `dinnerCount(for:maxMinutes: q.maxMinutes)`.
    /// - `.everyoneCanEat`: `dinnerCount(for:maxMinutes: nil, everyoneUnchanged: true)`.
    /// - The first answers: `search(q, request: inputs.request(mood: q.mood ?? .mix, avoiding: []), count: 3)`,
    ///   drafted with `draft(kitchen:expiring:household:)`, as the planner's own ask drafts them.
    static func compute(_ shortcuts: [AskShortcut], context: AskContext, inputs: PlanInputs,
                        index: CookbookIndex) -> AskCardFacts {
        let household = inputs.household
        let kitchen = inputs.pantryNames.map { PantryTerm($0) }
        let expiring = inputs.expiringNames.map { PantryTerm($0) }
        var cards: [String: AskCardFact] = [:]
        for shortcut in shortcuts {
            let query = AskEngine.query(for: shortcut, context: context)
            var fact = AskCardFact(count: nil, firsts: [])
            switch shortcut {
            case .useUp:
                let request = inputs.request(mood: .mix, avoiding: [])
                fact.count = index.search(query, request: request, household: household, count: 1_000).count
            case .readyBy:
                fact.count = index.dinnerCount(for: household, maxMinutes: query.maxMinutes)
            case .everyoneCanEat:
                fact.count = index.dinnerCount(for: household, maxMinutes: nil, everyoneUnchanged: true)
            case .somethingNew, .askTheTable:
                break
            }
            if !query.wantsTable && fact.count != 0 {
                let request = inputs.request(mood: query.mood ?? .mix, avoiding: [])
                fact.firsts = index.search(query, request: request, household: household, count: 3).map {
                    $0.draft(kitchen: kitchen, expiring: expiring, household: household)
                }
            }
            cards[shortcut.id] = fact
        }
        return AskCardFacts(cards: cards, total: index.recipes.count)
    }

    /// `AskContext.expiring` from the kitchen's use-first rows (4.1 bindings): rows 0 to 3 days from their date,
    /// soonest first, kitchen order on a tie. A row with no date or past its date is left out (KB-11).
    static func expiring(_ rows: [(name: String, daysLeft: Int?)]) -> [ExpiringItem] {
        rows.enumerated()
            .compactMap { offset, row -> (offset: Int, item: ExpiringItem)? in
                guard let days = row.daysLeft, (0...3).contains(days),
                      !row.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                return (offset, ExpiringItem(name: row.name, daysLeft: days))
            }
            .sorted { $0.item.daysLeft != $1.item.daysLeft ? $0.item.daysLeft < $1.item.daysLeft : $0.offset < $1.offset }
            .map(\.item)
    }
}
