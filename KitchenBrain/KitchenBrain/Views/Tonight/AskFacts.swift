// AskFacts.swift
// Kitchen Brain, direction "Pilot": what Ask's cards know from the cookbook (screens.md 4.1 "Counts"). Package V1.
// `AskEngine` gives the shortcuts but no counts; one detached task works out each card's dinner count and its first
// answers, drafted for the kitchen (for the cards' media and "Something new"'s detail). TonightView keeps the last
// result (`AskCardCache`) until the kitchen, the table or the shortcuts change. `AskCardPicker` chooses which of those
// answers each card pictures, so one dish does not lead every card (05b). Foundation only: tested on Linux against the
// real cookbook (eng/tests/V1, eng/tests/visual-V1).

import Foundation

/// One card's cookbook facts.
struct AskCardFact: Sendable {
    /// Dinners that fit: `.useUp`, `.readyBy` and `.everyoneCanEat` only; nil for the cards without a count.
    var count: Int?
    /// The shortcut's first answers (at most 3), drafted for the kitchen. Empty for "Ask the table" and a count of 0.
    var firsts: [RecipeDraft]
    /// The answers a tap on the card shows (at most `AskCardWork.poolSize`, `firsts` leading them): the dishes the
    /// card may picture (`AskCardPicker`).
    var pool: [RecipeDraft] = []
}

/// One card for `AskCardPicker`: its id (`AskShortcut.id`), its answers in order, and how many pictures of them it
/// shows (3 for the use-up card's thumbs, 1 for a card's media, 0 for a card that shows none).
struct AskCardSlot: Sendable {
    let id: String
    let pool: [RecipeDraft]
    let shows: Int
}

/// Chooses the dishes the cards picture, down the screen, so a picture shows once when the answers allow it (05b: the
/// stew, the grain bowls and Kaddo bourani, not one dish on every card). A card takes, in its answers' order, the dishes
/// whose picture is not on screen yet; then other dishes not on screen yet; then its first answers. Every pictured dish
/// is one of the answers the card's tap shows. DECISION (screenshot round): 4.1 says "the first answer's media"; with
/// the kale to use up, the first answer is the same kale dish on every card.
enum AskCardPicker {
    /// The dishes each card shows, by card id, in its answers' order. `picture` names what a dish looks like on a card
    /// (its photo, else its tile's motif); `onScreen` holds pictures already showing (the use-up item's own motif).
    static func pick(_ slots: [AskCardSlot], onScreen: Set<String> = [],
                     picture: (RecipeDraft) -> String) -> [String: [RecipeDraft]] {
        var pictures = onScreen
        var dishes = Set<String>()
        var picked: [String: [RecipeDraft]] = [:]
        for slot in slots {
            let wanted = min(max(slot.shows, 0), slot.pool.count)
            guard wanted > 0 else {
                picked[slot.id] = []
                continue
            }
            var chosen = Set<Int>()
            // 1. A picture not on screen yet, of a dish not on screen yet.
            for (offset, draft) in slot.pool.enumerated() where chosen.count < wanted {
                let look = picture(draft)
                let dish = dishKey(draft)
                guard !pictures.contains(look), !dishes.contains(dish) else { continue }
                chosen.insert(offset)
                pictures.insert(look)
                dishes.insert(dish)
            }
            // 2. Another dish, though its picture shows already.
            for (offset, draft) in slot.pool.enumerated() where chosen.count < wanted && !chosen.contains(offset) {
                let dish = dishKey(draft)
                guard !dishes.contains(dish) else { continue }
                chosen.insert(offset)
                pictures.insert(picture(draft))
                dishes.insert(dish)
            }
            // 3. The first answers.
            for offset in slot.pool.indices where chosen.count < wanted && !chosen.contains(offset) {
                chosen.insert(offset)
            }
            picked[slot.id] = chosen.sorted().map { slot.pool[$0] }
        }
        return picked
    }

    /// A dish once, whatever its case or spacing.
    private static func dishKey(_ draft: RecipeDraft) -> String {
        draft.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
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
    /// How many answers a card knows (`AskCardFact.pool`): as many as the planner's ask shows for a tap.
    static let poolSize = 6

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
    /// - The answers: `search(q, request: inputs.request(mood: q.mood ?? .mix, avoiding: []), count: poolSize)`,
    ///   drafted with `draft(kitchen:expiring:household:)`, as the planner's own ask drafts them; `firsts` are the
    ///   first three.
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
            case .fromKitchen, .useUp:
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
                fact.pool = index.search(query, request: request, household: household, count: poolSize).map {
                    $0.draft(kitchen: kitchen, expiring: expiring, household: household)
                }
                fact.firsts = Array(fact.pool.prefix(3))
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
