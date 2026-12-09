import Foundation
import Observation

// `PlanInputs` lives in Services/PlanInputs.swift.

/// Tonight's ideas, kept for each mood, so switching moods is instant and never reloads.
///
/// Cookbook picks come first and are worked out off the main thread, so taps never freeze. The AI is asked only when
/// the cook taps "Write ideas for my fridge" (`writeIdeas`) or "Ask the AI" (`askAI`): one request for at most 3
/// dishes, each checked against the table's rules before it is shown (spec (f4)). Nothing here ever disables a button
/// or replaces the card you're on.
@MainActor
@Observable
final class TonightPlanner {
    private(set) var lists: [CookingMood: [RecipeDraft]] = [:]
    private(set) var positions: [CookingMood: Int] = [:]
    /// Moods whose first picks are being worked out. Only ever a moment.
    private(set) var finding: Set<CookingMood> = []
    /// Moods getting more cookbook picks right now (also a moment).
    private(set) var extending: Set<CookingMood> = []
    /// Moods the AI is writing for. Only ever set by `writeIdeas`.
    private(set) var writing: Set<CookingMood> = []
    /// A plain sentence (always `AIFailure.message(provider:)` or a sentence from this spec), never raw error text.
    var aiProblem: String?

    // The ask.
    /// The ask on screen; nil when none.
    private(set) var askQuery: AskQuery? = nil
    /// Cookbook answers for `askQuery` (at most 6), then AI dishes from `askAI`.
    private(set) var askResults: [RecipeDraft] = []
    /// True while cookbook answers for `askQuery` are being worked out.
    private(set) var asking = false
    /// True while `askAI` waits for the AI.
    private(set) var askWriting = false
    /// For an ask with `wantsTable`: "Ask the family about these 3 dishes." (two or more members), else
    /// "Add at least two people to ask the family."; nil otherwise. The poll UI itself is the redesign's.
    private(set) var askNote: String? = nil

    /// True when a tap can reach an AI now. Stored, so a view body never reads the Keychain or bundle: set by
    /// `refreshAIAvailability()`.
    private(set) var canWriteIdeas = false

    private let makeAI: () -> KitchenAIService
    private let defaults: UserDefaults

    /// The newest inputs any call brought: answers that arrive later are marked and screened against these.
    @ObservationIgnored private var latest: PlanInputs? = nil
    /// Bumped by `refreshOnHand`, `replan`, `show`, `ask` and `clear`: a refresh that finishes after any of them is
    /// discarded (spec (b2)).
    @ObservationIgnored private var generation = 0
    /// Bumped by `refreshOnHand`, `replan` and `clear`, the calls that re-mark (or empty) every list themselves.
    @ObservationIgnored private var refreshEpoch = 0
    /// Bumped by `replan` and `clear`: cookbook picks worked out for an older plan are dropped.
    @ObservationIgnored private var planEpoch = 0
    /// Bumped only by `clear`: AI dishes outlive a `replan` (the cook never pays twice for the same ideas).
    @ObservationIgnored private var aiEpoch = 0
    /// Bumped by every new ask (also the one `replan` runs again), `clearAsk` and `clear`.
    @ObservationIgnored private var askEpoch = 0
    /// Bumped by `ask`, `clearAsk` and `clear`, not by `replan`, so AI answers to the same ask survive a replan.
    @ObservationIgnored private var askAIEpoch = 0
    /// AI dishes waiting for their mood's cookbook picks (kept through a `replan`, or written while the mood was being
    /// planned). They are screened again for the table and kitchen of the moment they are shown.
    @ObservationIgnored private var waiting: [CookingMood: [RecipeDraft]] = [:]
    @ObservationIgnored private var aiTasks: [CookingMood: Task<Void, Never>] = [:]
    @ObservationIgnored private var askTask: Task<Void, Never>? = nil

    /// "tonight.firstIdeas" is logged once per process.
    private static var loggedFirstIdeas = false

    /// `makeAI` is how the planner gets an AI client; `defaults` holds the AI pause and today's "Not tonight" titles.
    /// Tests and previews pass a fake client and `UserDefaults(suiteName: "t-\(UUID())")!`.
    init(makeAI: @escaping () -> KitchenAIService = { KitchenAI.make() }, defaults: UserDefaults = .standard) {
        self.makeAI = makeAI
        self.defaults = defaults
    }

    // MARK: - Reading the plan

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

    // MARK: - Cookbook (never AI)

    /// Rebuilds the cookbook part of the list; AI dishes already on screen are kept when they still pass
    /// `TableScreen` for `inputs.household` (re-marked with `refreshed`), in their old order after the card on screen.
    func replan(mood: CookingMood, inputs: PlanInputs) {
        latest = inputs
        for (listMood, list) in lists {
            let written = list.filter { $0.origin == .ai }
            if !written.isEmpty {
                wait(written, for: listMood)
            }
        }
        planEpoch += 1
        generation += 1
        refreshEpoch += 1
        lists = [:]
        positions = [:]
        finding = []
        extending = []
        aiProblem = nil
        if let query = askQuery {
            if query.wantsTable {
                askNote = Self.tableNote(for: inputs.household)
            } else {
                runAsk(query, inputs: inputs, keeping: askResults.filter { $0.origin == .ai })
            }
        }
        show(mood: mood, inputs: inputs)
    }

    /// Forgets every plan, for an empty kitchen. Also clears the ask.
    func clear() {
        planEpoch += 1
        aiEpoch += 1
        generation += 1
        refreshEpoch += 1
        for task in aiTasks.values {
            task.cancel()
        }
        aiTasks = [:]
        waiting = [:]
        lists = [:]
        positions = [:]
        finding = []
        extending = []
        writing = []
        aiProblem = nil
        clearAsk()
    }

    /// Cookbook only (never AI). Waits for `RecipeLibrary.ready()` off the main thread. A mood planned before shows
    /// at once; a mood whose plan came back empty tries again.
    func show(mood: CookingMood, inputs: PlanInputs) {
        latest = inputs
        refreshAIAvailability()
        guard lists[mood]?.isEmpty ?? true, !finding.contains(mood) else { return }
        finding.insert(mood)
        generation += 1
        let epoch = planEpoch
        let request = inputs.request(mood: mood, avoiding: hiddenTitles(on: inputs.now))
        Task {
            let picks = await Self.cookbookPicks(request, inputs: inputs)
            guard epoch == planEpoch else { return }
            let current = latest ?? inputs
            let held = waiting[mood] ?? []
            let prepared = await Self.prepare(picks, pickedWith: inputs, written: held, for: current)
            guard epoch == planEpoch else { return }
            // Dishes that started waiting during the last step were screened when they arrived.
            let heldIDs = Set(held.map(\.id))
            let arrived = (waiting[mood] ?? []).filter { !heldIDs.contains($0.id) }
            waiting[mood] = nil
            finding.remove(mood)
            let list = Self.compose(cookbook: prepared.picks, written: prepared.written + arrived,
                                    hidden: hiddenKeys(on: current.now), writtenAfterFirst: true)
            lists[mood] = list
            positions[mood] = 0
            noteFirstIdeas(list.count)
        }
    }

    /// Cookbook only (never AI). With `showFirstNew`, the card moves to the first new idea (or back to the first one
    /// if none are left).
    func more(mood: CookingMood, inputs: PlanInputs, showFirstNew: Bool) {
        latest = inputs
        guard lists[mood] != nil else {
            show(mood: mood, inputs: inputs)
            return
        }
        guard !extending.contains(mood) else { return }
        extending.insert(mood)
        let epoch = planEpoch
        let request = inputs.request(mood: mood, avoiding: ideas(for: mood).map(\.title) + hiddenTitles(on: inputs.now))
        Task {
            let picks = await Self.cookbookPicks(request, inputs: inputs)
            guard epoch == planEpoch else { return }
            let prepared = await Self.prepare(picks, pickedWith: inputs, written: [], for: latest ?? inputs)
            guard epoch == planEpoch else { return }
            extending.remove(mood)
            var list = lists[mood] ?? []
            var seen = hiddenKeys(on: (latest ?? inputs).now).union(list.map { Self.titleKey($0.title) })
            let new = prepared.picks.filter { seen.insert(Self.titleKey($0.title)).inserted }
            let firstNew = list.count
            list.append(contentsOf: new)
            lists[mood] = list
            if showFirstNew {
                positions[mood] = new.isEmpty ? 0 : firstNew
            }
        }
    }

    // MARK: - AI (only on a tap)

    /// `canWriteIdeas = !makeAI().isDemo && AIPause.until(defaults: defaults) == nil &&
    /// Membership.shared.paywallReason(for: .recipeIdeas) == nil`. Called by the planner in `show`, after
    /// `writeIdeas`/`askAI` finish, and by V1 when the scene becomes active and after Settings closes (key saved or cleared).
    func refreshAIAvailability() {
        refreshAIAvailability(using: makeAI())
    }

    /// "Not tonight": hides `title` for the rest of the calendar day (stored per day in `defaults` under
    /// "notTonight.<yyyy-MM-dd>"; older days are removed), adds it to `avoidTitles` for every later `show`, `more`,
    /// `ask` and AI request today, and moves the card on screen to the next idea.
    func notTonight(_ title: String, mood: CookingMood) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let key = Self.notTonightKey(for: Date())
        var titles = defaults.stringArray(forKey: key) ?? []
        let hidden = Self.titleKey(trimmed)
        if !titles.contains(where: { Self.titleKey($0) == hidden }) {
            titles.append(trimmed)
        }
        for name in defaults.dictionaryRepresentation().keys where name.hasPrefix(Self.notTonightPrefix) && name != key {
            defaults.removeObject(forKey: name)
        }
        defaults.set(titles, forKey: key)

        for (listMood, list) in lists where list.contains(where: { Self.titleKey($0.title) == hidden }) {
            let onScreen = position(for: listMood)
            let removedBefore = list.prefix(onScreen).filter { Self.titleKey($0.title) == hidden }.count
            lists[listMood] = list.filter { Self.titleKey($0.title) != hidden }
            // The idea after it slides into its place, so the card on screen moves to the next idea.
            positions[listMood] = max(onScreen - removedBefore, 0)
        }
        if askResults.contains(where: { Self.titleKey($0.title) == hidden }) {
            askResults.removeAll { Self.titleKey($0.title) == hidden }
        }
        for (waitingMood, dishes) in waiting {
            waiting[waitingMood] = dishes.filter { Self.titleKey($0.title) != hidden }
        }
    }

    /// The explicit "Write ideas for my fridge" tap: one request for `min(inputs.count, 3)` dishes for this mood,
    /// screened (spec (f) "AI screening"), inserted after the card on screen. Does nothing while writing or when
    /// `!canWriteIdeas` (then sets `aiProblem` to the pause sentence).
    func writeIdeas(mood: CookingMood, inputs: PlanInputs) {
        latest = inputs
        guard !writing.contains(mood) else { return }
        let ai = makeAI()
        refreshAIAvailability(using: ai)
        guard canWriteIdeas else {
            aiProblem = pauseSentence(for: ai)
            return
        }
        writing.insert(mood)
        aiProblem = nil
        let epoch = aiEpoch
        let household = inputs.household
        var request = inputs.request(mood: mood, avoiding: ideas(for: mood).map(\.title) + hiddenTitles(on: inputs.now))
        request.count = max(1, min(inputs.count, 3))
        request.preferences = household.maskingNames(in: inputs.preferences)
        aiTasks[mood] = Task {
            do {
                let drafts = try await ai.suggestRecipes(inventory: inputs.inventory, household: household, request: request)
                guard epoch == aiEpoch, !Task.isCancelled else { return }
                AIPause.clear(defaults)
                Membership.shared.charge(.recipeIdeas)
                let current = latest ?? inputs
                let screened = await Self.screenWritten(drafts, restoringNamesOf: household, for: current)
                guard epoch == aiEpoch else { return }
                writing.remove(mood)
                let shown = place(screened.kept, for: mood, hidden: hiddenKeys(on: current.now))
                aiProblem = Self.leftOutSentence(leftOut: screened.leftOut, shown: shown, total: drafts.count)
            } catch {
                guard epoch == aiEpoch else { return }
                writing.remove(mood)
                let failure = AIFailure(error)
                AIPause.note(failure, defaults: defaults)
                if failure != .cancelled {
                    aiProblem = failure.message(provider: providerName)
                }
            }
            aiTasks[mood] = nil
            refreshAIAvailability(using: ai)
        }
    }

    /// KB-08: re-marks on-hand ingredients in every list and in `askResults` against `inputs` (off the main thread,
    /// `RecipeDraft.refreshed`), keeping ids, order and positions. Call when the kitchen changes instead of `replan`.
    /// Results are applied by id; a refresh that finishes after a newer `replan`/`show`/`ask`/`clear` (a private
    /// generation counter changed) is discarded.
    func refreshOnHand(inputs: PlanInputs) {
        latest = inputs
        generation += 1
        refreshEpoch += 1
        let started = generation
        let epoch = refreshEpoch
        let drafts = lists.values.flatMap { $0 } + askResults
        guard !drafts.isEmpty else { return }
        Task {
            let marked = await Self.remark(drafts, for: inputs)
            guard started == generation else {
                // Only a `show` or an `ask` came in between: the lists they didn't build still need these marks, so
                // the refresh runs again for the newest kitchen. A `replan`, `clear` or newer refresh marks for itself.
                if epoch == refreshEpoch {
                    refreshOnHand(inputs: latest ?? inputs)
                }
                return
            }
            for (listMood, list) in lists {
                lists[listMood] = list.map { marked[$0.id] ?? $0 }
            }
            if !askResults.isEmpty {
                askResults = askResults.map { marked[$0.id] ?? $0 }
            }
        }
    }

    // MARK: - Ask

    /// Cookbook answers for an ask (typed text or a shortcut). Never calls AI. A query with `wantsTable` only sets
    /// `askQuery` (the poll UI is the redesign's).
    func ask(_ query: AskQuery, inputs: PlanInputs) {
        latest = inputs
        askAIEpoch += 1
        askTask?.cancel()
        askTask = nil
        askWriting = false
        runAsk(query, inputs: inputs, keeping: [])
    }

    /// The explicit "Ask the AI" tap under the ask answers: one request for up to 3 dishes for `askQuery`
    /// (its text goes into `RecipeRequest.preferences` after `household.maskingNames(in:)`), screened like `writeIdeas`.
    func askAI(inputs: PlanInputs) {
        latest = inputs
        guard let query = askQuery, !query.wantsTable, !askWriting else { return }
        let ai = makeAI()
        refreshAIAvailability(using: ai)
        guard canWriteIdeas else {
            aiProblem = pauseSentence(for: ai)
            return
        }
        askWriting = true
        aiProblem = nil
        let epoch = askAIEpoch
        let household = inputs.household
        var request = inputs.request(mood: query.mood ?? .mix, avoiding: askResults.map(\.title) + hiddenTitles(on: inputs.now))
        request.count = 3
        if let minutes = query.maxMinutes {
            request.maxMinutes = minutes
        }
        request.mustUse = query.mustUse
        request.everyoneUnchanged = query.everyoneUnchanged
        request.preferences = household.maskingNames(in: Self.askPreferences(query, options: inputs.preferences))
        askTask = Task {
            do {
                let drafts = try await ai.suggestRecipes(inventory: inputs.inventory, household: household, request: request)
                guard epoch == askAIEpoch, !Task.isCancelled else { return }
                AIPause.clear(defaults)
                Membership.shared.charge(.recipeIdeas)
                let current = latest ?? inputs
                let screened = await Self.screenWritten(drafts, restoringNamesOf: household, for: current)
                guard epoch == askAIEpoch else { return }
                askWriting = false
                var seen = hiddenKeys(on: current.now).union(askResults.map { Self.titleKey($0.title) })
                let new = screened.kept.filter { seen.insert(Self.titleKey($0.title)).inserted }
                askResults.append(contentsOf: new)
                aiProblem = Self.leftOutSentence(leftOut: screened.leftOut, shown: new.count, total: drafts.count)
            } catch {
                guard epoch == askAIEpoch else { return }
                askWriting = false
                let failure = AIFailure(error)
                AIPause.note(failure, defaults: defaults)
                if failure != .cancelled {
                    aiProblem = failure.message(provider: providerName)
                }
            }
            askTask = nil
            refreshAIAvailability(using: ai)
        }
    }

    func clearAsk() {
        askEpoch += 1
        askAIEpoch += 1
        askTask?.cancel()
        askTask = nil
        askQuery = nil
        askResults = []
        asking = false
        askWriting = false
        askNote = nil
    }

    // MARK: - Private: plan state

    private func refreshAIAvailability(using ai: KitchenAIService) {
        let available = !ai.isDemo
            && AIPause.until(defaults: defaults) == nil
            && Membership.shared.paywallReason(for: .recipeIdeas) == nil
        if canWriteIdeas != available {
            canWriteIdeas = available
        }
    }

    /// Why a tap can't reach the AI now, as one plain sentence (KB-22).
    private func pauseSentence(for ai: KitchenAIService) -> String {
        let provider = providerName
        if ai.isDemo {
            return AIFailure.noKey.message(provider: provider)
        }
        if let until = AIPause.until(defaults: defaults) {
            if AIPause.isQuota(defaults: defaults) {
                return AIFailure.quotaUsedUp.message(provider: provider)
            }
            // A rate limit pauses for 60 s, a busy provider for 30 s.
            return (until.timeIntervalSinceNow > 30 ? AIFailure.rateLimited : AIFailure.busy).message(provider: provider)
        }
        if let reason = Membership.shared.paywallReason(for: .recipeIdeas), let message = reason.message {
            return message
        }
        return AIFailure.busy.message(provider: provider)
    }

    /// "Gemini" or "Claude": the provider with a key, else the one picked in Settings.
    private var providerName: String {
        (KitchenAI.activeProvider ?? AIProvider.selected).label
    }

    /// Puts AI dishes after the card on screen (or keeps them for the mood's picks still being worked out). Titles
    /// already shown or hidden for today are dropped. Returns how many will show.
    private func place(_ dishes: [RecipeDraft], for mood: CookingMood, hidden: Set<String>) -> Int {
        if var list = lists[mood] {
            var seen = hidden.union(list.map { Self.titleKey($0.title) })
            let new = dishes.filter { seen.insert(Self.titleKey($0.title)).inserted }
            guard !new.isEmpty else { return 0 }
            let index = list.isEmpty ? 0 : position(for: mood) + 1
            list.insert(contentsOf: new, at: min(index, list.count))
            lists[mood] = list
            return new.count
        }
        if finding.contains(mood) {
            var seen = hidden.union((waiting[mood] ?? []).map { Self.titleKey($0.title) })
            let new = dishes.filter { seen.insert(Self.titleKey($0.title)).inserted }
            wait(new, for: mood)
            return new.count
        }
        var seen = hidden
        let new = dishes.filter { seen.insert(Self.titleKey($0.title)).inserted }
        guard !new.isEmpty else { return 0 }
        lists[mood] = new
        positions[mood] = 0
        return new.count
    }

    /// Keeps AI dishes for `mood` until its cookbook picks are shown; a dish already waiting is not added twice.
    private func wait(_ dishes: [RecipeDraft], for mood: CookingMood) {
        guard !dishes.isEmpty else { return }
        var list = waiting[mood] ?? []
        let ids = Set(list.map(\.id))
        list.append(contentsOf: dishes.filter { !ids.contains($0.id) })
        waiting[mood] = list
    }

    /// Cookbook answers for `query`; AI dishes in `keeping` (from a replan) come back after them if they still fit.
    private func runAsk(_ query: AskQuery, inputs: PlanInputs, keeping written: [RecipeDraft]) {
        askEpoch += 1
        generation += 1
        askQuery = query
        askResults = []
        guard !query.wantsTable else {
            asking = false
            askNote = Self.tableNote(for: inputs.household)
            return
        }
        askNote = nil
        asking = true
        let epoch = askEpoch
        let request = inputs.request(mood: query.mood ?? .mix, avoiding: hiddenTitles(on: inputs.now))
        Task {
            let found = await Self.askPicks(query, request: request, inputs: inputs)
            guard epoch == askEpoch else { return }
            let current = latest ?? inputs
            let prepared = await Self.prepare(found, pickedWith: inputs, written: written, for: current)
            guard epoch == askEpoch else { return }
            asking = false
            // AI answers to this ask that arrived while it was searched again (after a replan) stay.
            let arrived = askResults.filter { $0.origin == .ai }
            askResults = Self.compose(cookbook: prepared.picks, written: prepared.written + arrived,
                                      hidden: hiddenKeys(on: current.now), writtenAfterFirst: false)
        }
    }

    private func hiddenTitles(on day: Date) -> [String] {
        defaults.stringArray(forKey: Self.notTonightKey(for: day)) ?? []
    }

    private func hiddenKeys(on day: Date) -> Set<String> {
        Set(hiddenTitles(on: day).map { Self.titleKey($0) })
    }

    private func noteFirstIdeas(_ count: Int) {
        guard count > 0, !Self.loggedFirstIdeas else { return }
        Self.loggedFirstIdeas = true
        PerfLog.shared.sinceLaunch("tonight.firstIdeas", note: "\(count) ideas")
    }

    // MARK: - Private: work off the main thread and plain helpers

    private struct Prepared: Sendable {
        var picks: [RecipeDraft]
        var written: [RecipeDraft]
    }

    private struct Screened: Sendable {
        var kept: [RecipeDraft]
        /// Dropped because they don't pass `TableScreen` (spec (f4) step 3).
        var leftOut: Int
    }

    nonisolated private static var notTonightPrefix: String { "notTonight." }

    /// The cookbook's best fits, drafted for the kitchen in `inputs`, worked out on a background thread.
    nonisolated private static func cookbookPicks(_ request: RecipeRequest, inputs: PlanInputs) async -> [RecipeDraft] {
        let index = await RecipeLibrary.ready()
        return await Task.detached(priority: .userInitiated) {
            let kitchen = inputs.pantryNames.map { PantryTerm($0) }
            let expiring = inputs.expiringNames.map { PantryTerm($0) }
            return index.suggest(request, household: inputs.household, count: request.count).map {
                $0.draft(kitchen: kitchen, expiring: expiring, household: inputs.household)
            }
        }.value
    }

    /// At most 6 cookbook answers for an ask, drafted for the kitchen in `inputs`, on a background thread.
    nonisolated private static func askPicks(_ query: AskQuery, request: RecipeRequest, inputs: PlanInputs) async -> [RecipeDraft] {
        let index = await RecipeLibrary.ready()
        return await Task.detached(priority: .userInitiated) {
            let kitchen = inputs.pantryNames.map { PantryTerm($0) }
            let expiring = inputs.expiringNames.map { PantryTerm($0) }
            return index.search(query, request: request, household: inputs.household, count: 6).map {
                $0.draft(kitchen: kitchen, expiring: expiring, household: inputs.household)
            }
        }.value
    }

    /// Every draft re-marked for the kitchen in `inputs`, by id.
    nonisolated private static func remark(_ drafts: [RecipeDraft], for inputs: PlanInputs) async -> [UUID: RecipeDraft] {
        await Task.detached(priority: .userInitiated) {
            let kitchen = inputs.pantryNames.map { PantryTerm($0) }
            let expiring = inputs.expiringNames.map { PantryTerm($0) }
            var marked: [UUID: RecipeDraft] = [:]
            for draft in drafts {
                marked[draft.id] = draft.refreshed(kitchen: kitchen, expiring: expiring, household: inputs.household)
            }
            return marked
        }.value
    }

    /// Re-marks `picks` when the kitchen changed after they were drafted, and screens `written` (AI dishes that waited
    /// for this list) for the table and kitchen in `current`.
    nonisolated private static func prepare(_ picks: [RecipeDraft], pickedWith used: PlanInputs, written: [RecipeDraft],
                                            for current: PlanInputs) async -> Prepared {
        let kitchenChanged = used.pantryNames != current.pantryNames || used.expiringNames != current.expiringNames
        guard kitchenChanged || !written.isEmpty else { return Prepared(picks: picks, written: []) }
        return await Task.detached(priority: .userInitiated) {
            let kitchen = current.pantryNames.map { PantryTerm($0) }
            let expiring = current.expiringNames.map { PantryTerm($0) }
            let household = current.household
            let marked = kitchenChanged
                ? picks.map { $0.refreshed(kitchen: kitchen, expiring: expiring, household: household) }
                : picks
            var kept: [RecipeDraft] = []
            if !written.isEmpty {
                let screen = TableScreen(household)
                for dish in written {
                    let refreshed = dish.refreshed(kitchen: kitchen, expiring: expiring, household: household)
                    if screen.allows(refreshed.facts(for: household)) {
                        kept.append(refreshed)
                    }
                }
            }
            return Prepared(picks: marked, written: kept)
        }.value
    }

    /// Spec (f4) step 3, before titles are compared: names restored (`names` is the household the request was masked
    /// with), `origin = .ai`, on-hand marks recomputed, then `TableScreen.allows(draft.facts(for:))` or dropped.
    nonisolated private static func screenWritten(_ drafts: [RecipeDraft], restoringNamesOf names: Household,
                                                  for current: PlanInputs) async -> Screened {
        await Task.detached(priority: .userInitiated) {
            let household = current.household
            let screen = TableScreen(household)
            let kitchen = current.pantryNames.map { PantryTerm($0) }
            let expiring = current.expiringNames.map { PantryTerm($0) }
            var kept: [RecipeDraft] = []
            var leftOut = 0
            for answer in drafts {
                var draft = answer
                draft.summary = names.restoringNames(in: draft.summary)
                draft.tip = names.restoringNames(in: draft.tip)
                draft.bridge = draft.bridge.map { names.restoringNames(in: $0) }
                draft.steps = draft.steps.map { names.restoringNames(in: $0) }
                draft.adaptations = draft.adaptations.map { names.restoringNames(in: $0) }
                draft.origin = .ai
                // The cookbook's flags and swap line belong to cookbook dishes only (an AI dish is title-scanned).
                draft.contains = nil
                draft.swapHint = nil
                draft = draft.refreshed(kitchen: kitchen, expiring: expiring, household: household)
                if screen.allows(draft.facts(for: household)) {
                    kept.append(draft)
                } else {
                    leftOut += 1
                }
            }
            return Screened(kept: kept, leftOut: leftOut)
        }.value
    }

    /// Cookbook dishes with AI dishes after the first one (Tonight: after the card on screen) or after all of them
    /// (the ask). Hidden and repeated titles are dropped, the cookbook's copy winning.
    nonisolated private static func compose(cookbook: [RecipeDraft], written: [RecipeDraft], hidden: Set<String>,
                                            writtenAfterFirst: Bool) -> [RecipeDraft] {
        var seen = hidden
        let picks = cookbook.filter { seen.insert(titleKey($0.title)).inserted }
        let extra = written.filter { seen.insert(titleKey($0.title)).inserted }
        guard writtenAfterFirst, let first = picks.first else { return picks + extra }
        return [first] + extra + picks.dropFirst()
    }

    /// Spec (f4) step 3: nil when nothing was left out by the table's rules.
    nonisolated private static func leftOutSentence(leftOut: Int, shown: Int, total: Int) -> String? {
        guard leftOut > 0 else { return nil }
        if leftOut == total && shown == 0 {
            return "The AI's ideas didn't fit everyone's rules, so they were left out."
        }
        return leftOut == 1
            ? "1 written idea was left out: it didn't fit your table's rules."
            : "\(leftOut) written ideas were left out: they didn't fit your table's rules."
    }

    nonisolated private static func tableNote(for household: Household) -> String {
        household.members.count >= 2 ? "Ask the family about these 3 dishes." : "Add at least two people to ask the family."
    }

    /// The ask for the AI: the cook's words (a shortcut has none, so its rule is spelled out), then the Tonight options.
    nonisolated private static func askPreferences(_ query: AskQuery, options: String) -> String {
        var parts: [String] = []
        let text = query.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            parts.append(text)
        } else {
            if !query.mustUse.isEmpty {
                parts.append("Use the " + query.mustUse.map { $0.lowercased() }.joined(separator: " and the ") + ".")
            }
            if let minutes = query.maxMinutes {
                parts.append("Ready in \(minutes) minutes or less.")
            }
            if query.everyoneUnchanged {
                parts.append("Everyone at the table can eat it as written.")
            }
        }
        let options = options.trimmingCharacters(in: .whitespacesAndNewlines)
        if !options.isEmpty {
            parts.append(options)
        }
        return parts.joined(separator: " ")
    }

    nonisolated private static func titleKey(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// "notTonight.<yyyy-MM-dd>" for the calendar day of `day` (Gregorian digits, the phone's time zone).
    nonisolated private static func notTonightKey(for day: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return notTonightPrefix + String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
