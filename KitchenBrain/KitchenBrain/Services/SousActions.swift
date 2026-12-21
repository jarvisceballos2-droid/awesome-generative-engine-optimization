// SousActions.swift
// Kitchen Brain: what Sous does for the cook ("Sous" round, ask 5). Runs on the main actor.
//
// Each action in a `SousReply` is carried out here and becomes a receipt in the chat ("Added milk to your list") with,
// where it makes sense, Undo. The undo work is kept in memory for this run of the app only; a receipt read back from
// disk shows without Undo.

import Foundation
import SwiftData

/// One thing Sous did, shown under her answer.
struct SousReceipt: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var text: String
    /// True when the action did not happen (a poll with too few people); drawn without the check.
    var isNote = false
    var undone = false
}

/// What the actions act on: the app's live data and the router, from the screen that sent the question.
@MainActor
struct SousWorld {
    let household: Household
    let context: ModelContext
    let groceries: [GroceryItem]
    let recipes: [Recipe]
    let pantryNames: [String]
    let router: PilotRouter?
    var now: Date = .now
    /// True when Sous is a sheet (over a recipe, cooking, or any tab): before she opens another place, her sheet and
    /// the sheets under it close.
    var inSheet = false
    /// Closes Sous's own sheet (her `dismiss`); nil on the Sous tab.
    var closeSheet: (@MainActor () -> Void)? = nil

    /// The recipes as they are now in the store, not as they were when the question was sent.
    var liveRecipes: [Recipe] {
        (try? context.fetch(FetchDescriptor<Recipe>())) ?? recipes
    }

    /// The grocery list as it is now in the store.
    var liveGroceries: [GroceryItem] {
        (try? context.fetch(FetchDescriptor<GroceryItem>())) ?? groceries
    }
}

/// A recipe Sous wants on screen (`open_recipe`).
struct SousRecipeRequest: Identifiable, Equatable {
    let id = UUID()
    let draft: RecipeDraft
}

@MainActor
final class SousActions {
    static let shared = SousActions()

    /// Receipt id -> how to take it back. In memory only.
    private var undos: [UUID: @MainActor () -> Void] = [:]

    func canUndo(_ receipt: SousReceipt) -> Bool {
        !receipt.undone && undos[receipt.id] != nil
    }

    /// Takes back what the receipt did; returns false when it can't any more.
    @discardableResult
    func undo(_ receipt: SousReceipt) -> Bool {
        guard let work = undos.removeValue(forKey: receipt.id) else { return false }
        work()
        return true
    }

    /// Carries out `actions` in order. Returns the receipts, and a recipe to open when one was asked for. Places Sous
    /// opens (the camera, a tab, delivery) are opened after her sheet and any sheet under it are down, and only get a
    /// receipt when there is a router to open them.
    func apply(_ actions: [SousReply.Action], in world: SousWorld) -> (receipts: [SousReceipt], open: SousRecipeRequest?) {
        var receipts: [SousReceipt] = []
        var open: SousRecipeRequest?
        /// Days planned in this turn: a second plan_dinner for the same day is dropped, so one dinner a day sticks.
        var plannedDays: Set<Date> = []
        for action in actions {
            switch action.type {
            case .addToList:
                receipts += addToList(action.items, in: world)
            case .planDinner:
                if let receipt = planDinner(action.dish, day: action.day, in: world, plannedDays: &plannedDays) {
                    receipts.append(receipt)
                }
            case .startPoll:
                receipts.append(startPoll(action.dishes, in: world))
            case .openRecipe:
                let title = action.dish.trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty, let draft = draft(for: title, in: world), draft.ingredients.isEmpty == false {
                    open = SousRecipeRequest(draft: draft)
                    receipts.append(SousReceipt(text: SousText.openedRecipe(draft.title)))
                }
            case .openGroceries:
                if leave(world, then: { $0.tab = .groceries }) {
                    receipts.append(SousReceipt(text: SousText.openedGroceries))
                }
            case .openDelivery:
                let count = world.liveGroceries.filter { !$0.isChecked }.count
                if count == 0 {
                    receipts.append(SousReceipt(text: SousText.nothingToDeliver, isNote: true))
                } else if leave(world, then: { router in
                    router.tab = .groceries
                    router.showsDelivery = true
                }) {
                    receipts.append(SousReceipt(text: SousText.openedDelivery(count)))
                }
            case .scanKitchen:
                if leave(world, then: { $0.showsScan = true }) {
                    receipts.append(SousReceipt(text: SousText.openedScan))
                }
            }
        }
        try? world.context.save()
        return (receipts, open)
    }

    /// Opens another place through the router. In a sheet, Sous's sheet and the recipe or cooking sheets under it
    /// close first (`closeSheetsToken`) and `go` runs once they are down, so the camera or a tab is never opened
    /// behind them. False when there is no router (a preview), so no receipt claims it happened.
    @discardableResult
    private func leave(_ world: SousWorld, then go: @escaping @MainActor (PilotRouter) -> Void) -> Bool {
        guard let router = world.router else { return false }
        guard world.inSheet || router.showsSous else {
            go(router)
            return true
        }
        router.showsSous = false
        router.closeSheetsToken += 1
        world.closeSheet?()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            go(router)
        }
        return true
    }

    // MARK: - add_to_list

    private func addToList(_ items: [SousReply.Item], in world: SousWorld) -> [SousReceipt] {
        var onList = Set(world.liveGroceries.filter { !$0.isChecked }.map { Self.key($0.name) })
        var added: [GroceryItem] = []
        var already: [String] = []
        for item in items {
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let key = Self.key(name)
            if onList.contains(key) {
                already.append(name)
                continue
            }
            let grocery = GroceryItem(name: name.capitalizedFirstLetter, quantity: item.quantity,
                                      unit: item.unit.trimmingCharacters(in: .whitespacesAndNewlines))
            world.context.insert(grocery)
            added.append(grocery)
            onList.insert(key)
        }
        var receipts: [SousReceipt] = []
        if !added.isEmpty {
            let receipt = SousReceipt(text: SousText.added(added.map { $0.name.lowercased() }))
            let context = world.context
            undos[receipt.id] = {
                for grocery in added { context.delete(grocery) }
                try? context.save()
            }
            receipts.append(receipt)
        }
        if !already.isEmpty {
            receipts.append(SousReceipt(text: SousText.alreadyOnList(already.map { $0.capitalizedFirstLetter }), isNote: true))
        }
        return receipts
    }

    // MARK: - plan_dinner

    /// One dinner a day, as the Plan tab does: what was on that day comes off (and goes when it isn't saved);
    /// Undo puts it back. Reads the recipes as they are now (earlier actions of this turn included). A dish that is
    /// neither saved nor in the cookbook is saved as "Sous is writing this recipe…" and filled in by the AI.
    private func planDinner(_ dish: String, day text: String, in world: SousWorld,
                            plannedDays: inout Set<Date>) -> SousReceipt? {
        let title = dish.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: world.now)
        let day = calendar.startOfDay(for: Self.parseDay(text, calendar: calendar) ?? today)
        guard day >= today, !plannedDays.contains(day) else { return nil }

        let recipes = world.liveRecipes
        // Reuse a saved recipe with this title when there is one.
        let existing = recipes.first { $0.title.caseInsensitiveCompare(title) == .orderedSame }
        let recipe: Recipe
        var inserted = false
        var needsWriting = false
        if let existing {
            recipe = existing
        } else {
            guard var draft = draft(for: title, in: world) else { return nil }
            if draft.ingredients.isEmpty {
                draft.summary = SousText.writingRecipe
                needsWriting = true
            }
            recipe = Recipe(draft: draft)
            world.context.insert(recipe)
            inserted = true
        }
        let previousDay = recipe.plannedFor
        var displaced: [Recipe] = []
        for other in recipes where other !== recipe {
            guard let date = other.plannedFor, calendar.isDate(date, inSameDayAs: day) else { continue }
            other.plannedFor = nil
            displaced.append(other)
        }
        recipe.plannedFor = day
        plannedDays.insert(day)
        if needsWriting {
            writeRecipe(recipe, household: world.household, context: world.context)
        }

        let receipt = SousReceipt(text: SousText.planned(recipe.title, day: SousText.dayName(day, now: world.now)))
        let context = world.context
        undos[receipt.id] = {
            if inserted {
                context.delete(recipe)
            } else {
                recipe.plannedFor = previousDay
            }
            for other in displaced {
                other.plannedFor = day
            }
            try? context.save()
        }
        return receipt
    }

    /// Asks the AI for the full recipe of a dish the cookbook doesn't have and fills the saved row in. With no key
    /// (or no answer) the placeholder line is cleared, so the recipe reads as a title to cook from, not as stuck.
    private func writeRecipe(_ recipe: Recipe, household: Household, context: ModelContext) {
        let title = recipe.title
        let inventory = ((try? context.fetch(FetchDescriptor<PantryItem>())) ?? []).promptInventory
        Task { @MainActor in
            let written: RecipeDraft? = await Task.detached(priority: .userInitiated) { () async -> RecipeDraft? in
                guard !KitchenAI.isUsingDemo else { return nil }
                var request = RecipeRequest(mealType: .dinner,
                                            preferences: "Write the full recipe for exactly this dish: \(title).",
                                            prioritizeExpiring: false)
                request.count = 1
                let drafts = try? await KitchenAI.make().suggestRecipes(inventory: inventory, household: household,
                                                                         request: request)
                return drafts?.first { !$0.ingredients.isEmpty }
            }.value
            guard recipe.modelContext != nil, recipe.summary == SousText.writingRecipe else { return }
            if let written {
                recipe.summary = written.summary
                recipe.minutes = written.minutes
                recipe.servings = written.servings
                recipe.difficulty = written.difficulty
                recipe.ingredientsData = (try? JSONEncoder().encode(written.ingredients)) ?? Data()
                recipe.steps = written.steps
                recipe.tip = written.tip
                recipe.style = written.style
                recipe.adaptations = written.adaptations
                recipe.estimatedCost = written.estimatedCost
                recipe.cuisine = written.cuisine ?? ""
            } else {
                recipe.summary = ""
            }
            try? context.save()
        }
    }

    // MARK: - start_poll

    private func startPoll(_ dishes: [String], in world: SousWorld) -> SousReceipt {
        let drafts = dishes.prefix(3).compactMap { draft(for: $0, in: world) }
        let household = world.household
        let candidates = PollStarter.candidates(drafts, household: household, kitchen: [], daysSinceCooked: [:])
        let voters = PollStarter.voterIDs(household, asked: PollStarter.defaultAsked(household))
        let options = PollStarter.options(candidates, voterIDs: voters)
        guard let cook = household.adminID, Set(voters).count >= 2 else {
            return SousReceipt(text: SousText.pollNeedsPeople, isNote: true)
        }
        guard PollStarter.canStart(options: options, voterIDs: voters) else {
            return SousReceipt(text: SousText.pollNeedsDishes, isNote: true)
        }
        let poll = PollStarter.start(options: options, voterIDs: voters, cookID: cook)
        let receipt = SousReceipt(text: SousText.pollStarted(options.count))
        undos[receipt.id] = { PollStore.shared.cancel(poll.id) }
        leave(world) { router in
            router.openPollID = poll.id
            router.tab = .plan
        }
        return receipt
    }

    // MARK: - Helpers

    /// The cookbook's recipe for `title`, marked against the kitchen; else a plain draft with the title alone (an
    /// AI dish), so it can still be planned.
    func draft(for title: String, in world: SousWorld) -> RecipeDraft? {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        if let recipe = RecipeLibrary.recipe(titled: name) {
            return recipe.draft(have: world.pantryNames, expiringNames: [], household: world.household)
        }
        return RecipeDraft(title: name, summary: "", minutes: 30, servings: max(world.household.plates, 1),
                           difficulty: "Easy", style: "", usesExpiring: [], ingredients: [], steps: [], tip: "",
                           adaptations: [], origin: .ai)
    }

    /// "2026-12-24" in the cook's calendar; nil when it isn't a date.
    static func parseDay(_ text: String, calendar: Calendar = .current) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: String(trimmed.prefix(10)))
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

private extension String {
    var capitalizedFirstLetter: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
