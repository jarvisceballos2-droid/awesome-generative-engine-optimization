// TonightView.swift
// Kitchen Brain, direction "Pilot": the top of the Recipes tab (was the Tonight tab, screens.md 3). Package V1; CEO
// round: Kitchen opens first now, and this view lives in `RecipesTabView`. Under the ideas it hosts the cookbook search
// and "For you" (`RecipesLibrarySections`), and its planner inputs tell the AI what is missing (used up, on the list).
// TonightView keeps `init(selection:)` (the wave-2 contract) and is the home's brain: the planner, the kitchen, the
// table, the router, the covers and the sheets. TonightHome (TonightHome.swift) draws what it works out; the facts,
// pictures, words and the Ask seam are in the other Tonight*.swift files.
//
// Main thread: no cookbook load, file read, image decode or AI call happens here. The planner works off the main
// thread (cookbook picks, kitchen marks, AI), pictures load in detached tasks (TonightImages), and `KitchenAI`,
// `MealHistory` and `PollStore` are first read in `.task`, never in an initializer (KB-15, PERF-06).

import Combine
import SwiftData
import SwiftUI
import UIKit

// MARK: - Presentation items and the fixed state

/// A home in a fixed state, for screenshots and previews (DEBUG `TonightView(selection:fixed:)`). The planner is never
/// called: the hero is `ideas[position]`, and "Not tonight" and the rail move through `ideas` only.
struct TonightFixedState {
    var ideas: [RecipeDraft]
    var position: Int
    var usingDemo: Bool
    /// Shows the loading state (3.8) instead of the ideas.
    var loading: Bool
    /// The AI line under "Write ideas".
    var aiProblem: String?
    /// Opens Ask over the home at once (shot "ask"), on `askShortcut` when it is set, or with `askText` in the field,
    /// searched as typed words (shot "search").
    var opensAsk: Bool
    var askShortcut: AskShortcut?
    var askText: String?
    /// A fixed clock for the planner inputs and Ask ("Ready by"); nil reads the time.
    var now: Date?

    init(ideas: [RecipeDraft], position: Int = 0, usingDemo: Bool = false, loading: Bool = false,
         aiProblem: String? = nil, opensAsk: Bool = false, askShortcut: AskShortcut? = nil, askText: String? = nil,
         now: Date? = nil) {
        self.ideas = ideas
        self.position = position
        self.usingDemo = usingDemo
        self.loading = loading
        self.aiProblem = aiProblem
        self.opensAsk = opensAsk
        self.askShortcut = askShortcut
        self.askText = askText
        self.now = now
    }
}

/// The recipe cover: a dish and the saved recipe of the same title, if any (3.6).
struct TonightRecipeOpen: Identifiable {
    let id = UUID()
    let draft: RecipeDraft
    let saved: Recipe?
}

/// The poll cover. `dishes` empty opens today's poll (the PollFlowView contract).
struct TonightPollLaunch: Identifiable {
    let id = UUID()
    let dishes: [RecipeDraft]
}

// MARK: - Tonight

/// "Tonight": one dinner the whole table can eat, made from the kitchen, with one slide to start cooking (05, 05c).
struct TonightView: View {
    @Binding var selection: AppTab

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PilotRouter.self) private var router: PilotRouter?
    @AppStorage(Effects.settingKey) private var effectsOn = true

    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    /// The shopping list: what the kitchen is missing, for the AI (`RecipesFinder.promptAddendum`).
    @Query(sort: \GroceryItem.addedOn) private var groceries: [GroceryItem]
    @AppStorage(Household.storageKey) private var household = Household()

    /// Ideas for tonight. Lives as long as the tab, so nothing reloads when you come back.
    @State private var planner = TonightPlanner()
    @State private var images = TonightImages()
    @State private var fits = TonightFits()
    @State private var fixed: TonightFixedState? = nil

    // Read in `.task` and at the moments 3.6 names, never in a body or an initializer (KB-15).
    @State private var usingDemo = false
    @State private var tints: [UUID: PersonTint] = [:]
    /// True after the first `.task`: the planner has been asked, and MealHistory and PollStore may be read.
    @State private var started = false
    /// The table the plan was made for; another one replans (3.6).
    @State private var plannedHousehold: Household? = nil
    /// The kitchen the on-hand marks were made for; another one refreshes them (KB-08).
    @State private var markedPantry: String? = nil
    /// The kitchen when Scan opened; a scan that changed it replans when Scan closes.
    @State private var pantryAtScan: String? = nil
    /// The calendar day of the plan; becoming active on another day plans again.
    @State private var plannedDay = Date()

    // Covers, sheets and the pilot.
    @State private var cooking = false
    @State private var pilotID = 0
    @State private var recipe: TonightRecipeOpen? = nil
    @State private var poll: TonightPollLaunch? = nil
    @State private var cookAfterPoll: RecipeDraft? = nil
    /// The cook cancelled the poll (5.2): "Poll cancelled." shows once its cover has gone.
    @State private var pollCancelled = false
    @State private var showsWho = false
    @State private var ask: TonightAskRequest? = nil
    /// Ask's card facts, kept for the life of the tab (4.1 "Counts").
    @State private var askCache = AskCardCache()
    @State private var toast: PilotToastItem? = nil
    /// Who is using the phone (`HouseholdSyncCenter.shared.currentMemberID`), read when the tab appears. Only the
    /// household admin starts polls; anyone else's "ask the table" goes to the admin as suggestions.
    @State private var holderID: UUID? = nil
    /// Moves when a recipe closes (it may have been cooked or rated), so "For you" is worked out again.
    @State private var libraryStamp = 0
    /// The ask pill and Ask's search field share a frame here (`TonightAskMorph`).
    @Namespace private var askSpace

    init(selection: Binding<AppTab>) {
        _selection = selection
    }

    #if DEBUG
    /// Starts the home in a fixed state for screenshots and previews; the planner is never called.
    init(selection: Binding<AppTab>, fixed: TonightFixedState) {
        _selection = selection
        _fixed = State(initialValue: fixed)
    }
    #endif

    var body: some View {
        let screen = screenState()
        lifecycle(presentations(home(screen.model)), crops: screen.crops)
    }

    // MARK: - The plan on screen

    private var ideas: [RecipeDraft] {
        fixed?.ideas ?? planner.ideas(for: .mix)
    }

    private var position: Int {
        if let fixed { return min(max(fixed.position, 0), max(fixed.ideas.count - 1, 0)) }
        return planner.position(for: .mix)
    }

    /// Tonight's pick: `planner.ideas(for: .mix)[planner.position(for: .mix)]` (3.6).
    private var hero: RecipeDraft? {
        let list = ideas
        let index = position
        return list.indices.contains(index) ? list[index] : nil
    }

    /// Also while more ideas are found for a list that "Not tonight" emptied, so the home shows the loading state
    /// rather than claiming nothing fits (3.8).
    private var isLoading: Bool {
        if let fixed { return fixed.loading }
        return !started || planner.isBusy(.mix)
            || (planner.extending.contains(.mix) && planner.ideas(for: .mix).isEmpty)
    }

    private var aiProblem: String? {
        if let fixed { return fixed.aiProblem }
        return planner.aiProblem
    }

    /// Tonight's pick first, then the other ideas, at most 8 (5.1).
    private var tonightIdeas: [RecipeDraft] {
        let list = ideas
        guard let hero else { return Array(list.prefix(8)) }
        return Array(([hero] + list.filter { $0.id != hero.id }).prefix(8))
    }

    /// Changes when a kitchen row's name, amount or date changes: what the plan and the on-hand marks read.
    private var pantrySignature: String {
        pantry.map { item in
            "\(item.name)|\(item.quantity)|\(item.expiresOn?.timeIntervalSinceReferenceDate ?? 0)"
        }
        .joined(separator: "\u{1E}")
    }

    /// What the planner works from, right now (screens.md 1.8). Built in actions and tasks only, never in a body:
    /// it reads MealHistory.
    private var inputs: PlanInputs {
        let expiring = pantry
            .filter { $0.freshness.isUseFirst }
            .sorted { ($0.daysUntilExpiry ?? .max) < ($1.daysUntilExpiry ?? .max) }
            .map(\.name)
        let history = MealHistory.shared
        // What's there (`promptInventory`, with brands) and what's missing: used up, and on the shopping list. How the
        // table eats goes in through the titles below and, for "cooks often", the addendum.
        let addendum = RecipesFinder.promptAddendum(
            usedUp: pantry.filter { $0.quantity <= 0 }.map(\.describedName),
            toBuy: groceries.filter { !$0.isChecked }
                .map { ItemDetails.described(name: $0.name, brand: $0.brand, variety: $0.variety) },
            often: KitchenMemoryBox.shared.current.often
        )
        return PlanInputs(
            inventory: RecipesFinder.inventory(pantry.promptInventory, addendum: addendum),
            pantryNames: pantry.map(\.name),
            expiringNames: expiring,
            household: household,
            mealType: .dinner,
            preferences: "",
            prioritizeExpiring: true,
            count: Membership.shared.effectivePlan.recipesPerAsk,
            recentTitles: history.recentTitles,
            notAgainTitles: history.notAgainTitles,
            now: fixed?.now ?? .now,
            lovedTitles: history.lovedTitles
        )
    }

    // MARK: - What the home draws

    /// The home's model and the kitchen crops it wants loaded.
    private func screenState() -> (model: TonightHomeModel, crops: [TonightCropRequest]) {
        let hero = self.hero
        let phase: TonightHomeModel.Phase = isLoading ? .loading : (hero == nil ? .emptyPlan : .ready)
        var model = TonightHomeModel(
            phase: phase, hero: hero, heroMedia: nil, fromFridge: nil, fit: TableFit(members: []),
            household: household, rows: [], kitchenIsEmpty: pantry.isEmpty, rail: [], showsMore: false,
            findingMore: false, tableRow: .hidden, writing: false, aiProblem: aiProblem, usingDemo: usingDemo,
            busyTitle: TonightText.busyTitle(.dinner)
        )
        var crops: [TonightCropRequest] = []
        if phase == .ready, let hero {
            let rows = TonightKitchen.rows(for: hero, in: pantry, terms: fits.terms(for: pantry))
            model.rows = rows
            model.fit = fits.fit(for: hero, household: household)
            // The thumbs the facts block shows (TonightFacts.mediaRow), in its order.
            crops = TonightKitchen.thumbRows(rows).prefix(3)
                .compactMap { $0.photoFileName }
                .filter { !$0.isEmpty }
                .map { TonightCropRequest.thumb($0) }
            if let photo = images.photo(for: hero.title) {
                model.heroMedia = .photo(photo, focus: UnitPoint(x: 0.5, y: 0.58))
                model.heroPlaceholder = DishArt.of(hero).tint.background
            } else if !images.photoPending(for: hero.title) {
                let art = DishArt.of(hero)
                model.heroMedia = .tile(art.motif, tint: art.tint)
                // The fridge group rides on a tile hero only (3.6). It shows from the first frame, so the motif takes
                // its with-crop place at once and never jumps: the crop fades in over a surface square when it is
                // decoded (loaded first), and a crop whose file is gone shows the item's own art (an empty UIImage).
                if let row = TonightKitchen.fridgeRow(for: hero, rows: rows), let file = row.photoFileName {
                    let request = TonightCropRequest.fridge(file)
                    crops.insert(request, at: 0)
                    model.fromFridge = DishHero.FromFridge(label: TonightText.fromYourFridge,
                                                           crop: images.cropOrPlaceholder(request) ?? UIImage(),
                                                           ingredient: row.name.lowercased())
                }
            }
            model.rail = railItems(besides: hero)
        }
        model.showsMore = ideas.count < 12
        model.findingMore = fixed == nil && planner.extending.contains(.mix)
        model.writing = fixed == nil && planner.writing.contains(.mix)
        model.tableRow = tableRow(for: phase)
        return (model, crops)
    }

    /// The rail: every idea but tonight's pick, in the planner's order (3.7).
    private func railItems(besides hero: RecipeDraft) -> [TonightRailItem] {
        let loved: Set<String> = started ? Set(MealHistory.shared.lovedTitles) : []
        let now = Date()
        return ideas.filter { $0.id != hero.id }.map { draft in
            let media: DishMedia
            var placeholder: Color = PilotColor.surface
            if let photo = images.photo(for: draft.title) {
                media = .photo(photo)
                placeholder = DishArt.of(draft).tint.background
            } else {
                let art = DishArt.of(draft)
                media = .tile(art.motif, tint: art.tint)
            }
            let fit = fits.fit(for: draft, household: household)
            return TonightRailItem(
                id: draft.id,
                title: DishText.split(draft.title).short,
                detail: DishText.meta(draft, fit: fit, household: household, loved: loved, mustUse: [], now: now,
                                      style: .rail),
                media: media,
                tag: TonightText.railTag(draft),
                placeholder: placeholder
            )
        }
    }

    /// "Ask the table" with a voter besides the cook and two ideas; the poll row while a poll is on (3.3).
    private func tableRow(for phase: TonightHomeModel.Phase) -> TonightHomeModel.TableRow {
        guard started else { return .hidden }
        if PollStore.shared.current != nil { return .pollRow }
        guard HouseholdHolder.isAdmin(holderID, in: household) else { return .hidden }
        guard PollPlanner.defaultVoters(household).count >= 2 else { return .hidden }
        switch phase {
        case .loading: return .askTheTable(enabled: false)
        case .ready: return ideas.count >= 2 ? .askTheTable(enabled: true) : .hidden
        case .emptyPlan: return .hidden
        }
    }

    private var homeActions: TonightHomeActions {
        TonightHomeActions(
            openAsk: { openAsk(nil) },
            scan: { router?.showsScan = true },
            settings: { router?.showsSettings = true },
            openHero: { openHero() },
            seat: { seated() },
            notTonight: { notTonight() },
            who: { showsWho = true },
            addMissing: { addMissing() },
            askTable: { startPoll(tonightIdeas) },
            openPoll: { poll = TonightPollLaunch(dishes: []) },
            pick: { id in pick(id) },
            more: { more() },
            writeIdeas: { writeIdeas() }
        )
    }

    // MARK: - Layers

    private func home(_ model: TonightHomeModel) -> some View {
        TonightHome(model: model, images: images, actions: homeActions, cooking: $cooking, pilotID: pilotID,
                    asking: ask != nil, askSpace: morphSpace, library: library)
            // Under Ask, the home is out of VoiceOver's way.
            .accessibilityHidden(ask != nil)
            .overlay { askLayer }
            .pilotToast($toast)
            .pilotRoot()
    }

    /// The Recipes tab's cookbook search and "For you", under the ideas.
    private var library: AnyView {
        AnyView(
            RecipesLibrarySections(pantry: pantry, household: household, images: images,
                                   avoid: tonightIdeas.map(\.title), stamp: libraryStamp,
                                   onOpen: { draft in openRecipe(draft) })
        )
    }

    /// Ask (05b, x6) over the home: AskView (TonightAskSlot.swift, AskView.swift). A new request is a new Ask.
    @ViewBuilder private var askLayer: some View {
        if let ask {
            TonightAskOverlay(hooks: askHooks(ask))
                .id(ask.id)
                .transition(.opacity)
        }
    }

    /// The pill-to-field morph runs with full motion only (Effects on, Reduce Motion off); otherwise Ask fades in
    /// (Reduce Motion) or appears (Effects off) (4.1).
    private var morphSpace: Namespace.ID? {
        PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) ? askSpace : nil
    }

    /// `.snappy(duration: 0.25)` with full motion, the 150 ms fade under Reduce Motion, nil with Effects off (4.1).
    private var askMotion: Animation? {
        PilotMotion.gated(.snappy(duration: 0.25), effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    private func askHooks(_ request: TonightAskRequest) -> TonightAskHooks {
        TonightAskHooks(
            request: request,
            planner: planner,
            inputs: { inputs },
            tonightIdeas: tonightIdeas,
            scan: { router?.showsScan = true },
            openRecipe: { draft in openRecipe(draft) },
            askTable: { dishes in startPoll(dishes) },
            close: { closeAsk() },
            household: household,
            pantry: pantry,
            tints: tints,
            loved: started ? Set(MealHistory.shared.lovedTitles) : [],
            images: images,
            fits: fits,
            cache: askCache,
            settings: { router?.showsSettings = true },
            fixedNow: fixed?.now,
            morph: morphSpace
        )
    }

    private func presentations<Content: View>(_ content: Content) -> some View {
        content
            .sheet(isPresented: $showsWho) { whoSheet }
            .fullScreenCover(item: $poll, onDismiss: pollClosed) { launch in
                PollFlowView(dishes: launch.dishes, onCook: { dish in cookFromPoll(dish) },
                             onCancel: { pollCancelled = true })
            }
            .background {
                // A second cover needs its own host view.
                Color.clear
                    .fullScreenCover(item: $recipe, onDismiss: recipeClosed) { open in
                        // After "We cooked this" the recipe closes and Tonight shows its toast (8.3 step 6).
                        RecipeDetailView(draft: open.draft, saved: open.saved, onCooked: { item in toast = item })
                    }
            }
    }

    private func lifecycle<Content: View>(_ content: Content, crops: [TonightCropRequest]) -> some View {
        let signature = pantrySignature
        return content
            .sensoryFeedback(trigger: aiProblem) { old, new in
                // An AI failure under "Write ideas" buzzes once as it appears (3.8, spec (f6)).
                guard let new, !new.isEmpty, new != old else { return nil }
                return Effects.feedback(.error)
            }
            .onAppear { holderID = HouseholdSyncCenter.shared.currentMemberID }
            .task { await firstAppearance() }
            .task(id: hero?.title) { if let title = hero?.title { await images.loadPhoto(for: title) } }
            .task(id: household) { await tableChanged() }
            .task(id: signature) { await kitchenChanged(signature) }
            .task(id: crops) { await images.loadCrops(crops) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { becameActive() }
            }
            .onChange(of: router?.showsScan) { old, new in scanChanged(from: old, to: new) }
            .onReceive(NotificationCenter.default.publisher(for: ScanEvents.didAdd).receive(on: RunLoop.main)) { note in
                scanAdded(note)
            }
            .onChange(of: router?.showsSettings) { old, new in
                if old == true && new != true { settingsClosed() }
            }
            .onChange(of: router?.pendingAsk, initial: true) { _, shortcut in
                if let shortcut { openPendingAsk(shortcut) }
            }
            .onChange(of: router?.openPollID, initial: true) { _, id in
                if let id { openPoll(fromReminder: id) }
            }
            .onChange(of: hero, initial: true) { _, pick in
                router?.tonightPick = pick
            }
    }

    private var whoSheet: some View {
        let hero = self.hero
        return TonightWhoSheet(
            title: hero.map { DishText.split($0.title).short } ?? "",
            fit: hero.map { fits.fit(for: $0, household: household) } ?? TableFit(members: []),
            household: household,
            tints: tints
        )
    }

    // MARK: - Lifecycle (3.6)

    /// First appearance: the demo flag, the AI availability and the first plan. Later appearances (a cover closing)
    /// only make sure the dish photos are loaded.
    private func firstAppearance() async {
        if !started {
            // The first frame draws before the stores, the Keychain and the planner are touched.
            await Task.yield()
            if !started { start() }
        }
        await images.loadPhotos()
    }

    private func start() {
        // The two JSON stores read their small files on first touch: here, after the first frame, so the body (which
        // reads them once `started` is true) never is the first touch. ContentView's launch usually got there first.
        _ = MealHistory.shared
        _ = PollStore.shared
        tints = PersonTints.resolve(household.members.map(\.id), cook: household.members.first?.id)
        plannedHousehold = household
        markedPantry = pantrySignature
        plannedDay = .now
        if let fixed {
            usingDemo = fixed.usingDemo
            started = true
            if fixed.opensAsk { openAsk(fixed.askShortcut, text: fixed.askText, animated: false) }
            return
        }
        usingDemo = KitchenAI.isUsingDemo
        planner.refreshAIAvailability()
        planner.show(mood: .mix, inputs: inputs)
        started = true
    }

    /// Another table plans again, half a second after the last change (3.6).
    private func tableChanged() async {
        guard started else { return }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        tints = PersonTints.resolve(household.members.map(\.id), cook: household.members.first?.id)
        guard fixed == nil, plannedHousehold != household else { return }
        plannedHousehold = household
        planner.replan(mood: .mix, inputs: inputs)
    }

    /// Any other kitchen change re-marks what is on hand, half a second after the last change (KB-08). A scan is
    /// handled when it closes.
    private func kitchenChanged(_ signature: String) async {
        guard started, fixed == nil, signature != markedPantry else { return }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled, router?.showsScan != true else { return }
        markedPantry = signature
        planner.refreshOnHand(inputs: inputs)
    }

    private func scanChanged(from old: Bool?, to new: Bool?) {
        if new == true {
            pantryAtScan = pantrySignature
        } else if old == true {
            scanClosed()
        }
    }

    /// Scan closed (`router.showsScan` back to false, where the old cover's dismiss was): a key may have been saved
    /// inside Scan (7.3), and a scan that changed the kitchen plans again.
    private func scanClosed() {
        let before = pantryAtScan
        pantryAtScan = nil
        guard fixed == nil else { return }
        usingDemo = KitchenAI.isUsingDemo
        planner.refreshAIAvailability()
        let now = pantrySignature
        guard started, before != now else { return }
        markedPantry = now
        planner.replan(mood: .mix, inputs: inputs)
    }

    /// Settings closed: a key may have been saved or cleared, so the demo line and "Write ideas" follow (KB-01).
    /// A table change made there replans through `tableChanged`.
    private func settingsClosed() {
        guard fixed == nil else { return }
        usingDemo = KitchenAI.isUsingDemo
        planner.refreshAIAvailability()
    }

    private func becameActive() {
        guard started, fixed == nil else { return }
        usingDemo = KitchenAI.isUsingDemo
        planner.refreshAIAvailability()
        if !Calendar.current.isDate(plannedDay, inSameDayAs: .now) {
            plannedDay = .now
            planner.replan(mood: .mix, inputs: inputs)
        }
    }

    // MARK: - Ask

    /// The pill grows into Ask's field (4.1); the tab bar goes in the same moment.
    private func openAsk(_ shortcut: AskShortcut?, text: String? = nil, animated: Bool = true) {
        withAnimation(animated ? askMotion : nil) {
            ask = TonightAskRequest(shortcut: shortcut, text: text)
            router?.hidesTabBar = true
        }
    }

    /// Cancel: the field goes back into the pill, the tab bar returns and the planner's ask is cleared (4.1).
    private func closeAsk() {
        withAnimation(askMotion) {
            ask = nil
            router?.hidesTabBar = false
        }
        if fixed == nil { planner.clearAsk() }
    }

    /// Kitchen's use-first tap (6.1): Ask opens on that shortcut, and the request is used up.
    private func openPendingAsk(_ shortcut: AskShortcut) {
        router?.pendingAsk = nil
        selection = .recipes
        openAsk(shortcut)
    }

    // MARK: - Actions

    private func openHero() {
        guard let hero else { return }
        openRecipe(hero)
    }

    private func openRecipe(_ draft: RecipeDraft) {
        guard recipe == nil else { return }
        recipe = TonightRecipeOpen(draft: draft, saved: savedRecipe(titled: draft.title))
    }

    /// The pilot seated: the recipe opens 400 ms later, so the seat is seen (3.6). Nothing is recorded here.
    private func seated() {
        guard let draft = hero else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard cooking, recipe == nil else { return }
            recipe = TonightRecipeOpen(draft: draft, saved: savedRecipe(titled: draft.title))
        }
    }

    /// A scan started from Recipes says what went in (7.4), as Kitchen does on its own tab. Only while Recipes is the
    /// tab in front and nothing covers it: a recipe or the poll shows its own toast.
    private func scanAdded(_ note: Notification) {
        guard (router?.tab ?? .recipes) == .recipes, recipe == nil, poll == nil else { return }
        let count = ScanEvents.count(in: note)
        toast = PilotToastItem(text: count > 0 ? ScanText.addedToast(count) : ScanText.nothingNewToast)
    }

    /// The recipe closed: a fresh pilot at rest, with no animation.
    private func recipeClosed() {
        libraryStamp += 1
        guard cooking else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            cooking = false
            pilotID += 1
        }
    }

    private func savedRecipe(titled title: String) -> Recipe? {
        var descriptor = FetchDescriptor<Recipe>(predicate: #Predicate<Recipe> { recipe in recipe.title == title })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    private func notTonight() {
        guard let hero else { return }
        if var state = fixed {
            state.ideas.removeAll { $0.id == hero.id }
            state.position = min(state.position, max(state.ideas.count - 1, 0))
            fixed = state
            return
        }
        planner.notTonight(hero.title, mood: .mix)
        // The planner never refills a list: when that was the last idea, find more at once (cookbook only, avoiding
        // today's "Not tonight" titles), and the card moves to the first new one. Only if the cookbook has nothing
        // else that fits does the home say so (3.8 "Empty plan").
        if planner.ideas(for: .mix).isEmpty {
            planner.more(mood: .mix, inputs: inputs, showFirstNew: true)
        }
    }

    private func pick(_ id: RecipeDraft.ID) {
        if var state = fixed {
            if let index = state.ideas.firstIndex(where: { $0.id == id }) {
                state.position = index
                fixed = state
            }
            return
        }
        planner.select(id: id, for: .mix)
    }

    private func more() {
        guard fixed == nil else { return }
        planner.more(mood: .mix, inputs: inputs, showFirstNew: false)
    }

    private func writeIdeas() {
        guard fixed == nil else { return }
        planner.writeIdeas(mood: .mix, inputs: inputs)
    }

    /// "Add <name> to list" (3.2): what the kitchen and the list lack goes on the list; the toast says what happened.
    /// No haptic.
    private func addMissing() {
        guard let hero else { return }
        let kitchen = pantry.map { PantryTerm($0.name) }
        let list = ((try? context.fetch(FetchDescriptor<GroceryItem>())) ?? [])
            .filter { !$0.isChecked }
            .map(\.name)
        let names = GroceryMerge.missing(hero.ingredients, kitchen: kitchen, list: list).map(\.name)
        let added = KitchenStore.addMissing(hero, in: context)
        try? context.save()
        toast = PilotToastItem(text: TonightText.addedToast(count: added, names: names))
    }

    /// One poll at a time: while one is on, the poll opens instead of a new one starting (5.1). Only the household
    /// admin starts a poll: for anyone else the first dishes go to the admin as suggestions (as on Plan).
    private func startPoll(_ dishes: [RecipeDraft]) {
        if PollStore.shared.current != nil {
            poll = TonightPollLaunch(dishes: [])
            return
        }
        let holder = HouseholdSyncCenter.shared.currentMemberID
        holderID = holder
        guard HouseholdHolder.isAdmin(holder, in: household) else {
            suggestToAdmin(dishes, by: holder)
            return
        }
        poll = TonightPollLaunch(dishes: dishes)
    }

    /// Not the admin: up to three dishes land under "Suggestions" on Plan, for any day.
    private func suggestToAdmin(_ dishes: [RecipeDraft], by holderID: UUID?) {
        guard let member = HouseholdHolder.member(holderID, in: household), !dishes.isEmpty else { return }
        for dish in dishes.prefix(3).reversed() {
            PlanSuggestionStore.shared.add(PlanSuggestion(draft: dish, byID: member.id, byName: member.name, day: nil))
        }
        toast = PilotToastItem(text: HouseholdText.suggestedToast(HouseholdHolder.adminName(household)))
    }

    /// A poll reminder (5.7): open today's poll when it is the one the reminder named. The request is used up.
    /// Only while the reminder routed to Recipes: once polls live in Plan (the root sends reminders to `.plan`), Plan
    /// takes the request and this view leaves it alone.
    private func openPoll(fromReminder id: UUID) {
        guard (router?.tab ?? .recipes) == .recipes else { return }
        router?.openPollID = nil
        guard PollStore.shared.current?.id == id else { return }
        selection = .recipes
        poll = TonightPollLaunch(dishes: [])
    }

    /// The poll closed on a dish: its cover goes, then the recipe opens (the PollFlowView contract).
    private func cookFromPoll(_ dish: RecipeDraft) {
        cookAfterPoll = dish
        poll = nil
    }

    private func pollClosed() {
        if pollCancelled {
            pollCancelled = false
            toast = PilotToastItem(text: PollFlowRules.cancelledToast)
        }
        guard let dish = cookAfterPoll else { return }
        cookAfterPoll = nil
        recipe = TonightRecipeOpen(draft: dish, saved: nil)
    }
}
