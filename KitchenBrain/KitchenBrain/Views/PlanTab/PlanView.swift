// PlanView.swift
// Kitchen Brain, direction "Pilot": the Plan tab, this week's dinners (screens spec 9.1, shot 12-plan). Package V3b.
// `PlanView()` keeps its init. A planned day opens the recipe (08) with `saved:`; an empty day and Swap open the day
// sheet (PlanDaySheet.swift, 9.2). One dinner a day: planning a day takes its old dish off (deleted when it is not
// saved), and a full week celebrates once (spec (f6)). Rows read stored fields only (KB-15): the short title, the
// kind and the time; the tiles come from the stored ingredients, decoded off the main thread.
// The words are in PlanText.swift (Foundation only, tested on Linux).
//
// CEO round (package Plan): the Plan tab is where the group lives. Top to bottom: the household (members, the admin,
// who is using this phone, Manage members, Invite), this week, suggestions, this week's ingredients checked against the
// kitchen, dinner polls, then Saved. Only the admin changes the plan (plan, swap, unplan) and starts polls; anyone else
// who picks a dinner for a day sends it to the admin as a suggestion. Who is using the phone comes from
// `HouseholdSyncCenter.shared` (this phone today, iCloud later). Group words are in HouseholdText.swift.

import SwiftData
import SwiftUI
import UIKit

/// This week's dinners, one per day, today first; then the saved recipes not planned this week.
struct PlanView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PilotRouter.self) private var router: PilotRouter?
    @AppStorage(Effects.settingKey) private var effectsOn = true

    /// Matched to the seven days in memory (9.1). Past days were cleared at launch (`Recipe.clearPastPlans`, KB-17).
    @Query(filter: #Predicate<Recipe> { $0.plannedFor != nil }, sort: \Recipe.createdOn) private var planned: [Recipe]
    /// Oldest first, so the rail keeps its order.
    @Query(filter: #Predicate<Recipe> { $0.isFavorite == true }, sort: \Recipe.createdOn) private var saved: [Recipe]

    /// Today, refreshed when the tab appears and when the app comes back.
    @State private var now = Date()
    /// Each shown recipe's tile, from its stored ingredients, worked out off the main thread.
    @State private var arts: [PersistentIdentifier: DishArt] = [:]
    /// Bundled dish photos by asset name (DishPhotos, KB-24).
    @State private var photos: [String: UIImage] = [:]
    @State private var sheetDay: PlanSheetDay? = nil
    @State private var opened: PlanOpened? = nil
    @State private var toast: PilotToastItem? = nil
    /// Counts plans made from the day sheet, for the `.selection` haptic (9.2).
    @State private var picks = 0

    // CEO round: the group.
    @AppStorage(Household.storageKey) private var household = Household()
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @Query(filter: #Predicate<GroceryItem> { $0.isChecked == false }, sort: \GroceryItem.addedOn) private var groceries: [GroceryItem]
    /// Who is using the phone (`HouseholdSyncCenter.shared.currentMemberID`), read when the tab appears.
    @State private var holderID: UUID? = nil
    @State private var groupSheet: PlanGroupSheet? = nil
    @State private var pollLaunch: PlanPollLaunch? = nil
    /// Dishes picked for a poll; the poll cover opens once the pick sheet has gone.
    @State private var pendingPollDishes: [RecipeDraft]? = nil
    @State private var cookAfterPoll: RecipeDraft? = nil
    @State private var pollCancelled = false
    /// This week's ingredients against the kitchen and the list, worked out off the main thread.
    @State private var needs = WeekNeeds()
    private var suggestions: PlanSuggestionStore { PlanSuggestionStore.shared }

    init() {}

    var body: some View {
        let week = PlanWeek(days: RecipeScreenText.weekDays(from: now), planned: planned)
        let rail = railRecipes(week)
        let artIDs = (planned + saved).map(\.persistentModelID)
        let photoNames = photoWants
        let needsKey = needsInput(week)
        return VStack(spacing: 0) {
            PilotNavBar(.root(title: PlanText.title)) {
                PilotIconButton(.settings, label: PlanText.settings) { router?.showsSettings = true }
                    .padding(.trailing, -PilotSpace.m)
            }
            ScrollView {
                weekContent(week, rail: rail)
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .pilotToast($toast)
        .sheet(item: $sheetDay) { day in
            PlanDaySheet(day: day.date, now: now, currentID: day.currentID, arts: arts, photos: photos) { pick in
                plan(pick, on: day.date)
            }
        }
        .fullScreenCover(item: $opened) { opening in
            RecipeDetailView(draft: opening.draft, saved: opening.recipe, onCooked: { item in toast = item })
        }
        .sheet(item: $groupSheet, onDismiss: groupSheetClosed) { which in groupSheetView(which, week: week) }
        .background {
            Color.clear
                .fullScreenCover(item: $pollLaunch, onDismiss: pollClosed) { launch in
                    PollFlowView(dishes: launch.dishes, onCook: { dish in
                        cookAfterPoll = dish
                        pollLaunch = nil
                    }, onCancel: { pollCancelled = true }, backTitle: HouseholdText.backToPlan)
                }
        }
        .task(id: needsKey) { await loadNeeds(needsKey) }
        .onChange(of: router?.openPollID, initial: true) { _, _ in takePollRequest() }
        .onChange(of: router?.tab) { _, _ in takePollRequest() }
        .sensoryFeedback(trigger: picks) { _, _ in Effects.feedback(.selection) }
        .task(id: artIDs) { await loadArts() }
        .task(id: photoNames) { await loadPhotos(photoNames) }
        .onAppear {
            now = Date()
            holderID = HouseholdSyncCenter.shared.currentMemberID
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = Date() }
        }
        .pilotRoot()
    }

    // MARK: - Layout (9.1)

    /// The count at 8 under the title row, the days at +12 (8 apart), "Saved" at +32, 24 at the end.
    private func weekContent(_ week: PlanWeek, rail: [Recipe]) -> some View {
        let holder = HouseholdHolder.member(holderID, in: household)
        let isAdmin = holderIsAdmin
        return VStack(alignment: .leading, spacing: 0) {
            PlanHouseholdSection(household: household, holder: holder, holderIsAdmin: isAdmin,
                                 onSwitch: { groupSheet = .holder })
            SectionHeader(HouseholdText.weekHead, kind: .head, detail: PlanText.countLine(planned: week.plannedCount))
                .padding(.top, PilotSpace.xxl)
            if !isAdmin {
                Text(HouseholdText.memberWeekNote(HouseholdHolder.adminName(household)))
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.xs)
            }
            VStack(spacing: KBDesign.isYolk ? 0 : PilotSpace.s) {
                ForEach(week.entries) { entry in
                    dayRow(entry)
                }
            }
            .padding(.top, KBDesign.isYolk ? PilotSpace.l : PilotSpace.m)
            if !suggestions.items.isEmpty {
                PlanSuggestionsSection(suggestions: suggestions.items, household: household, holderID: holder?.id,
                                       holderIsAdmin: isAdmin, now: now,
                                       onPlan: { accept($0) }, onRemove: { dismissSuggestion($0) })
                    .padding(.top, PilotSpace.xxl)
            }
            if week.plannedCount > 0 && !needs.isEmpty {
                PlanWeekNeedsSection(needs: needs) { addNeedsToGroceries() }
                    .padding(.top, PilotSpace.xxl)
            }
            PlanPollSection(household: household, holderIsAdmin: isAdmin,
                            onStart: { groupSheet = .pollPick },
                            onOpen: { pollLaunch = PlanPollLaunch(dishes: []) })
                .padding(.top, PilotSpace.xxl)
            if !rail.isEmpty {
                savedRail(rail)
                    .padding(.top, PilotSpace.xxl)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, PilotLayout.rootContentTop)
        .padding(.bottom, PilotSpace.xl)
    }

    @ViewBuilder private func dayRow(_ entry: PlanDay) -> some View {
        // Sous round: the household's spice-it-up night says so on its day line, and an empty one asks for something new.
        let isSpice = household.rules.isSpiceNight(entry.date)
        let plainLine = PlanText.dayLine(entry.date, now: now)
        // Pilot draws the spice night as a flame chip; Yolk keeps it on the day line.
        let dayLine = isSpice && KBDesign.isYolk ? PlanText.spiceDayLine(plainLine) : plainLine
        let isToday = Calendar.current.isDate(entry.date, inSameDayAs: now)
        let isFirst = entry.id == RecipeScreenText.weekDays(from: now).first
        if let recipe = entry.recipe {
            PlanPlannedRow(title: DishText.split(recipe.title).short, detail: dayLine, media: media(for: recipe),
                           placeholder: placeholder(for: recipe),
                           swapLabel: holderIsAdmin ? PlanText.swap : HouseholdText.suggestAnother,
                           onOpen: { open(recipe) },
                           onSwap: { sheetDay = PlanSheetDay(date: entry.date, currentID: recipe.persistentModelID) },
                           onUnplan: holderIsAdmin ? { unplan(recipe) } : nil,
                           time: PlanText.timeTag(minutes: recipe.minutes), isToday: isToday, isFirst: isFirst,
                           spice: isSpice)
        } else {
            PlanEmptyDayRow(detail: dayLine,
                            label: isSpice ? PlanText.emptySpiceDayLabel(entry.date, now: now)
                                           : PlanText.emptyDayLabel(entry.date, now: now),
                            heading: isSpice ? PlanText.emptySpiceDay : PlanText.emptyDay,
                            isToday: isToday, isFirst: isFirst, spice: isSpice) {
                sheetDay = PlanSheetDay(date: entry.date, currentID: nil)
            }
        }
    }

    /// "Saved": a rail of the saved recipes not planned this week; hidden when there are none.
    private func savedRail(_ recipes: [Recipe]) -> some View {
        VStack(alignment: .leading, spacing: PilotSpace.m) {
            SectionHeader(PlanText.saved)
            PilotRail {
                ForEach(recipes) { recipe in
                    DishCard(title: DishText.split(recipe.title).short,
                             detail: PlanText.kindLabel(cuisine: recipe.cuisine, style: recipe.style),
                             media: media(for: recipe),
                             tag: PlanText.timeTag(minutes: recipe.minutes),
                             placeholder: placeholder(for: recipe)) {
                        open(recipe)
                    }
                }
            }
        }
    }

    private func railRecipes(_ week: PlanWeek) -> [Recipe] {
        let shown = Set(week.entries.compactMap { $0.recipe?.persistentModelID })
        return saved.filter { !shown.contains($0.persistentModelID) }
    }

    /// The bundled photo for an exact title (KB-24), else the dish's tile.
    private func media(for recipe: Recipe) -> DishMedia {
        if let name = DishPhotos.asset(for: recipe.title), let photo = photos[name] {
            return .photo(photo)
        }
        let art = arts[recipe.persistentModelID] ?? DishArt.of(title: recipe.title, style: recipe.style, ingredients: [])
        return .tile(art.motif, tint: art.tint)
    }

    /// What a photo fades in over: the dish's tint ground, from the same art as its tile.
    private func placeholder(for recipe: Recipe) -> Color {
        let art = arts[recipe.persistentModelID] ?? DishArt.of(title: recipe.title, style: recipe.style, ingredients: [])
        return art.tint.background
    }

    // MARK: - Actions

    /// The recipe as saved, worked out once on the tap (never per row, KB-15).
    private func open(_ recipe: Recipe) {
        opened = PlanOpened(recipe: recipe, draft: recipe.draft)
    }

    /// One dinner a day: the day's other dish loses its plan and is deleted when it is not saved (9.2, DECISION 9.1).
    /// Then the `.selection` haptic and "Planned for <weekday>.", or, the first time this week every day is planned,
    /// the `.success` haptic and "Your week is planned." (spec (f6)).
    private func plan(_ pick: PlanPick, on day: Date) {
        guard holderIsAdmin else {
            suggest(pick, on: day)
            return
        }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        var plannedDays: [Date] = [start]
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            let recipe: Recipe
            switch pick {
            case .saved(let chosen):
                recipe = chosen
            case .cookbook(let draft):
                recipe = Recipe(draft: draft)
                context.insert(recipe)
            }
            for other in planned where other !== recipe {
                guard let date = other.plannedFor else { continue }
                if calendar.isDate(date, inSameDayAs: start) {
                    other.plannedFor = nil
                    if !other.isFavorite {
                        context.delete(other)
                    }
                } else {
                    plannedDays.append(date)
                }
            }
            recipe.plannedFor = start
            try? context.save()
        }
        sheetDay = nil
        if Celebration.isWeekFullyPlanned(plannedDays), Celebration.weekPlanned.shouldCelebrate() {
            Effects.play(.success)
            toast = PilotToastItem(text: RecipeScreenText.weekPlannedToast)
            Celebration.weekPlanned.markCelebrated()
        } else {
            picks += 1
            toast = PilotToastItem(text: RecipeScreenText.plannedToast(start, now: Date()))
        }
    }

    /// Unplan: off the plan, and deleted when it is not saved either (DECISION 9.1). "Unplanned <short title>."
    private func unplan(_ recipe: Recipe) {
        let title = recipe.title
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            recipe.plannedFor = nil
            if !recipe.isFavorite {
                context.delete(recipe)
            }
            try? context.save()
        }
        toast = PilotToastItem(text: RecipeScreenText.unplannedToast(title: title))
    }

    // MARK: - The group (CEO round)

    /// True when the person using the phone is the household's admin (nobody chosen yet = the admin).
    private var holderIsAdmin: Bool { HouseholdHolder.isAdmin(holderID, in: household) }

    @ViewBuilder private func groupSheetView(_ which: PlanGroupSheet, week: PlanWeek) -> some View {
        switch which {
        case .holder:
            HouseholdMemberPickSheet(head: HouseholdText.holderHead, detail: HouseholdText.holderDetail,
                                     household: household,
                                     selected: HouseholdHolder.member(holderID, in: household)?.id) { id in
                HouseholdSyncCenter.shared.currentMemberID = id
                holderID = id
            }
        case .manage:
            HouseholdEditorView()
                .presentationDetents([.large])
                .pilotSheet()
        case .invite:
            HouseholdInviteSheet()
        case .pollPick:
            PlanPollPickSheet(planned: plannedCandidates(week), suggested: suggestedCandidates(),
                              saved: savedCandidates(week)) { dishes in
                pendingPollDishes = dishes
            }
        }
    }

    /// The poll opens once the pick sheet is gone (a cover cannot open over a closing sheet).
    private func groupSheetClosed() {
        holderID = HouseholdSyncCenter.shared.currentMemberID
        guard let dishes = pendingPollDishes else { return }
        pendingPollDishes = nil
        pollLaunch = PlanPollLaunch(dishes: PollStore.shared.current == nil ? dishes : [])
    }

    /// The poll closed on a dish: open its recipe; or say the poll was cancelled.
    private func pollClosed() {
        if pollCancelled {
            pollCancelled = false
            toast = PilotToastItem(text: PollFlowRules.cancelledToast)
        }
        guard let dish = cookAfterPoll else { return }
        cookAfterPoll = nil
        let match = (planned + saved).first { $0.title.caseInsensitiveCompare(dish.title) == .orderedSame }
        opened = PlanOpened(recipe: match, draft: dish)
    }

    /// A poll reminder routed to Plan: open today's poll when it is the one the reminder named. The request is used up.
    private func takePollRequest() {
        guard let router, router.tab == .plan, let id = router.openPollID else { return }
        router.openPollID = nil
        guard PollStore.shared.current?.id == id, pollLaunch == nil else { return }
        groupSheet = nil
        sheetDay = nil
        opened = nil
        pollLaunch = PlanPollLaunch(dishes: [])
    }

    /// Not the admin: the pick goes to the admin as a suggestion for that day.
    private func suggest(_ pick: PlanPick, on day: Date) {
        guard let holder = HouseholdHolder.member(holderID, in: household) else { return }
        let draft: RecipeDraft
        var fromSaved = false
        switch pick {
        case .saved(let recipe):
            draft = recipe.draft
            fromSaved = true
        case .cookbook(let chosen):
            draft = chosen
        }
        suggestions.add(PlanSuggestion(draft: draft, fromSaved: fromSaved, byID: holder.id, byName: holder.name,
                                       day: Calendar.current.startOfDay(for: day)))
        sheetDay = nil
        picks += 1
        toast = PilotToastItem(text: HouseholdText.suggestedToast(HouseholdHolder.adminName(household)))
    }

    /// The admin plans a suggestion: on its day when that is still this week, else on the first open day (today when
    /// the week is full). A suggestion from the saved recipes moves that recipe instead of adding a copy.
    private func accept(_ suggestion: PlanSuggestion) {
        guard holderIsAdmin else { return }
        let calendar = Calendar.current
        let days = RecipeScreenText.weekDays(from: now)
        let week = PlanWeek(days: days, planned: planned)
        var day: Date
        if let wanted = suggestion.day, PlanText.dayIndex(of: wanted, in: days, calendar: calendar) != nil {
            day = wanted
        } else {
            day = week.entries.first { $0.recipe == nil }?.date ?? calendar.startOfDay(for: now)
        }
        day = calendar.startOfDay(for: day)
        let pick: PlanPick
        if suggestion.fromSaved,
           let recipe = saved.first(where: { $0.title.caseInsensitiveCompare(suggestion.draft.title) == .orderedSame }) {
            pick = .saved(recipe)
        } else {
            pick = .cookbook(suggestion.draft)
        }
        suggestions.remove(suggestion.id)
        plan(pick, on: day)
    }

    private func dismissSuggestion(_ suggestion: PlanSuggestion) {
        suggestions.remove(suggestion.id)
        toast = PilotToastItem(text: HouseholdText.dismissedToast)
    }

    // MARK: Poll candidates

    private func plannedCandidates(_ week: PlanWeek) -> [PlanPollCandidate] {
        week.entries.compactMap { entry in
            guard let recipe = entry.recipe else { return nil }
            return PlanPollCandidate(draft: recipe.draft, detail: PlanText.plannedOn(entry.date, now: now))
        }
    }

    private func suggestedCandidates() -> [PlanPollCandidate] {
        suggestions.items.map { item in
            PlanPollCandidate(draft: item.draft, detail: HouseholdText.suggestedBy(item.byName, dayWords: nil))
        }
    }

    private func savedCandidates(_ week: PlanWeek) -> [PlanPollCandidate] {
        railRecipes(week).map { recipe in
            PlanPollCandidate(draft: recipe.draft,
                              detail: PlanText.kindLabel(cuisine: recipe.cuisine, style: recipe.style))
        }
    }

    // MARK: This week's ingredients

    /// What the check reads, copied on the main actor: the week's stored ingredients, the kitchen and the list.
    private func needsInput(_ week: PlanWeek) -> PlanNeedsInput {
        PlanNeedsInput(ingredients: week.entries.compactMap { $0.recipe?.ingredientsData },
                       kitchen: pantry.map { KitchenHave.Candidate(name: $0.name, variety: $0.variety, quantity: $0.quantity) },
                       list: groceries.map(\.name))
    }

    private func loadNeeds(_ input: PlanNeedsInput) async {
        let made = await Task.detached(priority: .utility) { () -> WeekNeeds in
            let decoder = JSONDecoder()
            var all: [(name: String, isStaple: Bool)] = []
            for data in input.ingredients {
                let stored = (try? decoder.decode([RecipeIngredient].self, from: data)) ?? []
                all += stored.map { (name: $0.name, isStaple: $0.isStaple) }
            }
            return WeekNeeds.make(ingredients: all, kitchen: input.kitchen, list: input.list)
        }.value
        guard !Task.isCancelled else { return }
        needs = made
    }

    /// Only the "To buy" lines go on the list: anything already in the kitchen or on the list is left off.
    private func addNeedsToGroceries() {
        let names = needs.toBuy
        guard !names.isEmpty else { return }
        for name in names {
            context.insert(GroceryItem(name: name))
        }
        try? context.save()
        picks += 1
        toast = PilotToastItem(text: HouseholdText.addedToast(names.count))
    }

    // MARK: - Tiles and photos

    /// Every recipe Plan can show (planned or saved), once each, as stored fields.
    private var artSources: [PlanArtSource] {
        var seen = Set<PersistentIdentifier>()
        var sources: [PlanArtSource] = []
        for recipe in planned + saved where seen.insert(recipe.persistentModelID).inserted {
            sources.append(PlanArtSource(id: recipe.persistentModelID, title: recipe.title, style: recipe.style,
                                         ingredients: recipe.ingredientsData))
        }
        return sources
    }

    /// Decodes the stored ingredients and runs the motif rule in a detached task; only recipes without a tile yet.
    private func loadArts() async {
        let wanted = artSources.filter { arts[$0.id] == nil }
        guard !wanted.isEmpty else { return }
        let made = await Task.detached(priority: .userInitiated) { () -> [PersistentIdentifier: DishArt] in
            PlanArt.make(wanted)
        }.value
        guard !Task.isCancelled else { return }
        arts.merge(made) { _, new in new }
    }

    private var photoWants: [String] {
        var names = Set<String>()
        for recipe in planned + saved {
            if let name = DishPhotos.asset(for: recipe.title) { names.insert(name) }
        }
        return names.sorted()
    }

    private func loadPhotos(_ names: [String]) async {
        for name in names where photos[name] == nil {
            guard let image = await DishPhotoLoader.image(named: name), !Task.isCancelled else { continue }
            photos[name] = image
        }
    }
}

// MARK: - The group's sheets and covers

private enum PlanGroupSheet: String, Identifiable {
    case holder, manage, invite, pollPick

    var id: String { rawValue }
}

/// The poll cover. `dishes` empty opens today's poll (the PollFlowView contract).
private struct PlanPollLaunch: Identifiable {
    let id = UUID()
    let dishes: [RecipeDraft]
}

/// This week's ingredients check, as plain values (Hashable, so it reruns only when something changed).
private struct PlanNeedsInput: Hashable, Sendable {
    let ingredients: [Data]
    let kitchen: [KitchenHave.Candidate]
    let list: [String]
}

// MARK: - The week

/// One of the seven days and its dish.
private struct PlanDay: Identifiable {
    let date: Date
    let recipe: Recipe?

    var id: Date { date }
}

/// The seven days from today, each with the dish planned on it (the newest plan wins a shared day, PlanText.slots).
private struct PlanWeek {
    let entries: [PlanDay]

    init(days: [Date], planned: [Recipe]) {
        let dated: [(recipe: Recipe, day: Date)] = planned.compactMap { recipe in
            guard let day = recipe.plannedFor else { return nil }
            return (recipe: recipe, day: day)
        }
        let slots = PlanText.slots(days: days, planned: dated.map { (day: $0.day, created: $0.recipe.createdOn) })
        entries = days.indices.map { index in
            PlanDay(date: days[index], recipe: slots[index].map { dated[$0].recipe })
        }
    }

    var plannedCount: Int { entries.filter { $0.recipe != nil }.count }
}

/// The recipe a row opened: the model (for `saved:`) and its draft, made once on the tap.
private struct PlanOpened: Identifiable {
    /// Nil for a dish that came from a poll and is not saved.
    let recipe: Recipe?
    let draft: RecipeDraft

    var id: UUID { draft.id }
}

/// A shown recipe's stored fields, copied on the main actor for the detached decode.
private struct PlanArtSource: Sendable {
    let id: PersistentIdentifier
    let title: String
    let style: String
    let ingredients: Data
}

/// The motif rule over stored ingredients (motif-map.md 2), away from the main actor.
private enum PlanArt {
    static func make(_ sources: [PlanArtSource]) -> [PersistentIdentifier: DishArt] {
        let decoder = JSONDecoder()
        var arts: [PersistentIdentifier: DishArt] = [:]
        for source in sources {
            let stored = (try? decoder.decode([RecipeIngredient].self, from: source.ingredients)) ?? []
            let ingredients = stored.map { DishArt.Ingredient(name: $0.name, keyword: $0.keyword, isStaple: $0.isStaple) }
            arts[source.id] = DishArt.of(title: source.title, style: source.style, ingredients: ingredients)
        }
        return arts
    }
}

// MARK: - Rows

/// A planned day: `DishRow(.plain)` with the short title and the day. A tap opens the recipe; the context menu and
/// VoiceOver's actions offer Open, Swap and Unplan (9.1).
private struct PlanPlannedRow: View {
    let title: String
    let detail: String
    let media: DishMedia
    var placeholder: Color = PilotColor.surface
    /// "Swap" for the admin, "Suggest another dinner" for everyone else.
    var swapLabel: String = PlanText.swap
    let onOpen: () -> Void
    let onSwap: () -> Void
    /// Nil when the person using the phone is not the admin (only the admin changes the plan).
    let onUnplan: (() -> Void)?

    /// Yolk (38-plan-after-poll): the cooking time at the trailing edge, today's day line in ink 700, and the hairline
    /// between rows from the words to the edge.
    var time: String? = nil
    var isToday: Bool = false
    var isFirst: Bool = false
    var spice: Bool = false

    var body: some View {
        row
            .contextMenu {
                Button(PlanText.open, action: onOpen)
                Button(swapLabel, action: onSwap)
                if let onUnplan {
                    Button(PlanText.unplan, action: onUnplan)
                }
            }
            .accessibilityActions {
                Button(swapLabel, action: onSwap)
                if let onUnplan {
                    Button(PlanText.unplan, action: onUnplan)
                }
            }
    }

    @ViewBuilder private var row: some View {
        if KBDesign.isYolk {
            Button(action: onOpen) {
                HStack(spacing: 16) {
                    DishMediaView(media, cornerRadius: 14, placeholder: placeholder)
                        .frame(width: 64, height: 64)
                        .clipShape(PilotRadius.shape(14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).pilotText(.label).foregroundStyle(PilotColor.ink).lineLimit(2)
                        PlanYolkDayLine(text: detail, isToday: isToday)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let time {
                        Text(time).pilotText(.body).foregroundStyle(PilotColor.ink2).lineLimit(1)
                    }
                }
                .padding(EdgeInsets(top: 8, leading: PilotLayout.margin, bottom: 8, trailing: PilotLayout.margin))
                .frame(minHeight: 80)
                .overlay(alignment: .top) { if !isFirst { PlanYolkRowRule() } }
            }
            .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Rectangle()), rest: PilotColor.canvas,
                                           pressed: PilotColor.surface, outlined: false))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text([title, detail, time].compactMap { $0 }.map(pilotSentence).joined(separator: " ")))
            .accessibilityAddTraits(.isButton)
        } else {
            DishRow(title: title, detail: detail, media: media, style: .plain, placeholder: placeholder, spice: spice,
                    action: onOpen)
        }
    }
}

/// Yolk's day line under a row's title: today in ink 700 (yolk.css .day-row:first-child .day-sub), else ink 2.
private struct PlanYolkDayLine: View {
    let text: String
    let isToday: Bool

    var body: some View {
        Text(text)
            .pilotText(isToday ? .metaStrong : .meta)
            .foregroundStyle(isToday ? PilotColor.ink : PilotColor.ink2)
    }
}

/// The hairline between Yolk's day rows: from the words (20 + 64 + 16) to the trailing edge.
private struct PlanYolkRowRule: View {
    var body: some View {
        Rectangle()
            .fill(PilotColor.hair)
            .frame(height: PilotLine.hairline)
            .padding(.leading, PilotLayout.margin + 64 + 16)
            .accessibilityHidden(true)
    }
}

/// An empty day in the planned row's frame (min 80, padding 8 20, gap 12): the dashed 64 pt slot, "Plan a dinner" in
/// ink 2 and the day under it. Pressed: the row shades to surface, as `DishRow(.plain)`. Opens the day sheet.
private struct PlanEmptyDayRow: View {
    let detail: String
    /// "Plan a dinner for Thursday, Dec 11"
    let label: String
    /// "Plan a dinner", or "Try something new" on the spice-it-up night.
    var heading: String = PlanText.emptyDay
    var isToday: Bool = false
    var isFirst: Bool = false
    var spice: Bool = false
    let action: () -> Void

    var body: some View {
        let yolk: Bool = KBDesign.isYolk
        Button(action: action) {
            HStack(spacing: yolk ? 16 : PilotSpace.m) {
                PlanEmptySlot()
                VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                    // Yolk (31-plan-top): "Plan a dinner" is a quiet 400 line; the day under it, today in ink 700.
                    Text(heading).pilotText(yolk ? .body : .label).foregroundStyle(PilotColor.ink2)
                    if yolk {
                        PlanYolkDayLine(text: detail, isToday: isToday)
                    } else {
                        Text(detail).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                        if spice { SpiceNightChip().padding(.top, 4) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(EdgeInsets(top: PilotSpace.s, leading: PilotLayout.margin, bottom: PilotSpace.s,
                                trailing: PilotLayout.margin))
            .frame(minHeight: 80)
            .overlay(alignment: .top) { if yolk && !isFirst { PlanYolkRowRule() } }
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Rectangle()), rest: PilotColor.canvas,
                                       pressed: PilotColor.surface, outlined: false))
        .accessibilityLabel(Text(label))
    }
}

/// The empty day's slot: 64 pt, radius 12, 1.5 pt `line` dashes 4/3, the plus in ink 2 centred (9.1).
private struct PlanEmptySlot: View {
    var body: some View {
        PilotRadius.shape(PilotRadius.small)
            .strokeBorder(PilotColor.line, style: StrokeStyle(lineWidth: PilotLine.dash, dash: PilotLine.dashPattern))
            .overlay { PilotSymbol(.plus).foregroundStyle(PilotColor.ink2) }
            .frame(width: 64, height: 64)
            .accessibilityHidden(true)
    }
}
