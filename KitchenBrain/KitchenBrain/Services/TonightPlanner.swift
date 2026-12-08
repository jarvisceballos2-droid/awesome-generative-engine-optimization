import Foundation
import Observation

/// Everything Tonight plans from, captured at once so the work can run off the main thread.
struct PlanInputs {
    var inventory: String
    var pantryNames: [String]
    var expiringNames: [String]
    var household: Household
    var mealType: MealType
    var preferences: String
    var prioritizeExpiring: Bool
    var count: Int

    func request(mood: CookingMood, avoiding titles: [String]) -> RecipeRequest {
        RecipeRequest(
            mealType: mealType,
            preferences: preferences,
            prioritizeExpiring: prioritizeExpiring,
            count: count,
            pantryNames: pantryNames,
            expiringNames: expiringNames,
            avoidTitles: titles,
            mood: mood
        )
    }
}

/// Tonight's ideas, kept for each mood, so switching moods is instant and never reloads.
///
/// Cookbook picks come first: they're worked out off the main thread in milliseconds, so taps never
/// freeze. With a real AI key, ideas written for this exact fridge are added in the background,
/// right after the card on screen. Nothing here ever disables a button or replaces the card you're on.
@MainActor
@Observable
final class TonightPlanner {
    private(set) var lists: [CookingMood: [RecipeDraft]] = [:]
    private(set) var positions: [CookingMood: Int] = [:]
    /// Moods whose first picks are being worked out. Only ever a moment.
    private(set) var finding: Set<CookingMood> = []
    /// Moods getting more cookbook picks right now (also a moment).
    private(set) var extending: Set<CookingMood> = []
    /// Moods the AI is writing ideas for, in the background.
    private(set) var writing: Set<CookingMood> = []
    /// Why the AI's ideas didn't come, shown as a quiet note (never a pop-up that could land on
    /// another screen). Cookbook picks keep working either way.
    var aiProblem: String?

    /// Bumped by every fresh plan, so answers that belong to an older plan are dropped.
    private var session = 0
    private var aiTasks: [CookingMood: Task<Void, Never>] = [:]

    func ideas(for mood: CookingMood) -> [RecipeDraft] {
        lists[mood] ?? []
    }

    func position(for mood: CookingMood) -> Int {
        let count = lists[mood]?.count ?? 0
        guard count > 0 else { return 0 }
        return min(max(positions[mood] ?? 0, 0), count - 1)
    }

    func select(_ index: Int, for mood: CookingMood) {
        positions[mood] = index
    }

    /// Selects an idea by identity, so an AI idea slotting in at the same moment can't shift the tap.
    func select(id: RecipeDraft.ID, for mood: CookingMood) {
        if let index = lists[mood]?.firstIndex(where: { $0.id == id }) {
            positions[mood] = index
        }
    }

    var hasPlan: Bool {
        !lists.isEmpty || !finding.isEmpty
    }

    /// True while the card has nothing to show yet but something is on its way.
    func isBusy(_ mood: CookingMood) -> Bool {
        finding.contains(mood) || (ideas(for: mood).isEmpty && writing.contains(mood))
    }

    /// Starts over for new food, a new table or new options. Every mood plans again from scratch.
    func replan(mood: CookingMood, inputs: PlanInputs) {
        clear()
        show(mood: mood, inputs: inputs)
    }

    /// Forgets every plan, for an empty kitchen.
    func clear() {
        session += 1
        for task in aiTasks.values {
            task.cancel()
        }
        aiTasks = [:]
        lists = [:]
        positions = [:]
        finding = []
        extending = []
        writing = []
        aiProblem = nil
    }

    /// Shows a mood: instantly if it was planned before, otherwise cookbook picks first and AI ideas after.
    /// A mood whose plan came back empty tries again.
    func show(mood: CookingMood, inputs: PlanInputs) {
        guard lists[mood]?.isEmpty ?? true, !finding.contains(mood), !writing.contains(mood) else { return }
        finding.insert(mood)
        let session = self.session
        let request = inputs.request(mood: mood, avoiding: [])
        Task {
            let picks = await Self.cookbookIdeas(request, household: inputs.household)
            guard session == self.session else { return }
            finding.remove(mood)
            lists[mood] = picks
            positions[mood] = 0
            askAI(mood: mood, inputs: inputs)
        }
    }

    /// More ideas for a mood: cookbook picks right away, and more from the AI in the background.
    /// With `showFirstNew`, the card moves to the first new idea (or back to the first one if none are left).
    func more(mood: CookingMood, inputs: PlanInputs, showFirstNew: Bool) {
        guard lists[mood] != nil else {
            show(mood: mood, inputs: inputs)
            return
        }
        guard !extending.contains(mood) else { return }
        extending.insert(mood)
        let session = self.session
        let request = inputs.request(mood: mood, avoiding: ideas(for: mood).map(\.title))
        Task {
            let picks = await Self.cookbookIdeas(request, household: inputs.household)
            guard session == self.session else { return }
            extending.remove(mood)
            var list = lists[mood] ?? []
            let shown = Set(list.map { $0.title.lowercased() })
            let new = picks.filter { !shown.contains($0.title.lowercased()) }
            let firstNew = list.count
            list.append(contentsOf: new)
            lists[mood] = list
            if showFirstNew {
                positions[mood] = new.isEmpty ? 0 : firstNew
            }
            askAI(mood: mood, inputs: inputs)
        }
    }

    /// Asks the AI for ideas written for this fridge, unless it's already writing for this mood.
    /// They go right after the card on screen, so the next shuffle shows them.
    private func askAI(mood: CookingMood, inputs: PlanInputs) {
        guard !writing.contains(mood) else { return }
        let ai = KitchenAI.make()
        // Without a key there's no AI; cookbook picks are the whole answer. Out of credits: skip quietly.
        guard !ai.isDemo, Membership.shared.paywallReason(for: .recipeIdeas) == nil else { return }
        writing.insert(mood)
        let session = self.session
        let request = inputs.request(mood: mood, avoiding: ideas(for: mood).map(\.title))
        aiTasks[mood] = Task {
            do {
                let recipes = try await ai.suggestRecipes(inventory: inputs.inventory, household: inputs.household, request: request)
                guard session == self.session, !Task.isCancelled else { return }
                Membership.shared.charge(.recipeIdeas)
                aiProblem = nil
                insert(recipes, for: mood)
            } catch {
                guard session == self.session, !Task.isCancelled else { return }
                aiProblem = error.localizedDescription
            }
            writing.remove(mood)
            aiTasks[mood] = nil
        }
    }

    private func insert(_ recipes: [RecipeDraft], for mood: CookingMood) {
        var list = lists[mood] ?? []
        let shown = Set(list.map { $0.title.lowercased() })
        let new = recipes.filter { !shown.contains($0.title.lowercased()) }
        guard !new.isEmpty else { return }
        let index = list.isEmpty ? 0 : position(for: mood) + 1
        list.insert(contentsOf: new, at: min(index, list.count))
        lists[mood] = list
    }

    /// The cookbook's best fits, worked out on a background thread.
    nonisolated private static func cookbookIdeas(_ request: RecipeRequest, household: Household) async -> [RecipeDraft] {
        await Task.detached(priority: .userInitiated) {
            let have = request.pantryNames.map { $0.lowercased() }
            return RecipeLibrary.suggest(for: request, household: household, count: request.count).map {
                $0.draft(have: have, expiringNames: request.expiringNames, household: household)
            }
        }.value
    }
}
