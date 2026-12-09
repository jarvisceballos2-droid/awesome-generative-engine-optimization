// PlanView.swift
// Kitchen Brain, direction "Pilot": the Plan tab, this week's dinners (screens spec 9.1, shot 12-plan). Package V3b.
// `PlanView()` keeps its init. A planned day opens the recipe (08) with `saved:`; an empty day and Swap open the day
// sheet (PlanDaySheet.swift, 9.2). One dinner a day: planning a day takes its old dish off (deleted when it is not
// saved), and a full week celebrates once (spec (f6)). Rows read stored fields only (KB-15): the short title, the
// kind and the time; the tiles come from the stored ingredients, decoded off the main thread.
// The words are in PlanText.swift (Foundation only, tested on Linux).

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

    init() {}

    var body: some View {
        let week = PlanWeek(days: RecipeScreenText.weekDays(from: now), planned: planned)
        let rail = railRecipes(week)
        let artIDs = (planned + saved).map(\.persistentModelID)
        let photoNames = photoWants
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
        .sensoryFeedback(trigger: picks) { _, _ in Effects.feedback(.selection) }
        .task(id: artIDs) { await loadArts() }
        .task(id: photoNames) { await loadPhotos(photoNames) }
        .onAppear { now = Date() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = Date() }
        }
        .pilotRoot()
    }

    // MARK: - Layout (9.1)

    /// The count at 8 under the title row, the days at +12 (8 apart), "Saved" at +32, 24 at the end.
    private func weekContent(_ week: PlanWeek, rail: [Recipe]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(PlanText.countLine(planned: week.plannedCount))
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .padding(.horizontal, PilotLayout.margin)
            VStack(spacing: PilotSpace.s) {
                ForEach(week.entries) { entry in
                    dayRow(entry)
                }
            }
            .padding(.top, PilotSpace.m)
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
        let dayLine = PlanText.dayLine(entry.date, now: now)
        if let recipe = entry.recipe {
            PlanPlannedRow(title: DishText.split(recipe.title).short, detail: dayLine, media: media(for: recipe),
                           placeholder: placeholder(for: recipe),
                           onOpen: { open(recipe) },
                           onSwap: { sheetDay = PlanSheetDay(date: entry.date, currentID: recipe.persistentModelID) },
                           onUnplan: { unplan(recipe) })
        } else {
            PlanEmptyDayRow(detail: dayLine, label: PlanText.emptyDayLabel(entry.date, now: now)) {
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
    let recipe: Recipe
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
    let onOpen: () -> Void
    let onSwap: () -> Void
    let onUnplan: () -> Void

    var body: some View {
        DishRow(title: title, detail: detail, media: media, style: .plain, placeholder: placeholder, action: onOpen)
            .contextMenu {
                Button(PlanText.open, action: onOpen)
                Button(PlanText.swap, action: onSwap)
                Button(PlanText.unplan, action: onUnplan)
            }
            .accessibilityAction(named: Text(PlanText.swap), onSwap)
            .accessibilityAction(named: Text(PlanText.unplan), onUnplan)
    }
}

/// An empty day in the planned row's frame (min 80, padding 8 20, gap 12): the dashed 64 pt slot, "Plan a dinner" in
/// ink 2 and the day under it. Pressed: the row shades to surface, as `DishRow(.plain)`. Opens the day sheet.
private struct PlanEmptyDayRow: View {
    let detail: String
    /// "Plan a dinner for Thursday, Dec 11"
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PilotSpace.m) {
                PlanEmptySlot()
                VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                    Text(PlanText.emptyDay).pilotText(.label).foregroundStyle(PilotColor.ink2)
                    Text(detail).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(EdgeInsets(top: PilotSpace.s, leading: PilotLayout.margin, bottom: PilotSpace.s,
                                trailing: PilotLayout.margin))
            .frame(minHeight: 80)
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
