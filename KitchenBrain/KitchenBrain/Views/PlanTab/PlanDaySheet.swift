// PlanDaySheet.swift
// Kitchen Brain, direction "Pilot": Plan's day sheet, "Dinner for <day>" (screens spec 9.2, KB-17). Package V3b.
// Saved recipes whose titles match, then the cookbook dishes the table can eat (`CookbookIndex.browse`), drafted
// against the kitchen off the main thread (`await RecipeLibrary.ready()`, then a detached task). A pick goes back to
// PlanView, which plans it (one dinner a day), closes the sheet, plays the haptic and shows the toast.
// The words are in PlanText.swift (Foundation only, tested on Linux).

import SwiftData
import SwiftUI
import UIKit

/// What the day sheet hands back to Plan.
enum PlanPick {
    /// A saved recipe: Plan moves its `plannedFor` to the day.
    case saved(Recipe)
    /// A cookbook dish drafted for this kitchen and table: Plan inserts it as a `Recipe` (KB-17).
    case cookbook(RecipeDraft)
}

/// The day the sheet plans, and the dish on it now (Swap), which "Saved" leaves out.
struct PlanSheetDay: Identifiable {
    let date: Date
    let currentID: PersistentIdentifier?

    var id: Date { date }
}

/// One "From the cookbook" row, worked out off the main thread: the dish as it would be planned, its meta line
/// (`DishText.meta(…, style: .row)` against the kitchen) and its tile.
struct PlanCookbookRow: Identifiable, Sendable {
    let draft: RecipeDraft
    let meta: String
    let art: DishArt

    var id: UUID { draft.id }
}

/// The cookbook half of the day sheet, away from the main actor.
enum PlanCookbook {
    /// Everything the rows read, copied on the main actor.
    struct Input: Sendable {
        let text: String
        /// Every kitchen item's name, past-date items included (KB-11).
        let kitchen: [String]
        /// Items to use first (0–3 days), soonest first (screens spec 1.8).
        let expiring: [String]
        let household: Household
        let loved: Set<String>
        let now: Date
    }

    /// The day sheet asks for at most this many cookbook dishes (9.2).
    static let limit = 30

    /// Up to 30 dishes the table can eat whose title or cuisine words match, each drafted for the kitchen and the
    /// table (AmountScaler scales a dish up to the table's plates inside `draft`, KB-23). Never on the main actor.
    static func rows(index: CookbookIndex, input: Input) -> [PlanCookbookRow] {
        let found = index.browse(matching: input.text, household: input.household, limit: limit)
        guard !found.isEmpty else { return [] }
        let kitchen = input.kitchen.map { PantryTerm($0) }
        let expiring = input.expiring.map { PantryTerm($0) }
        let screen = TableScreen(input.household)
        return found.map { recipe -> PlanCookbookRow in
            let draft = recipe.draft(kitchen: kitchen, expiring: expiring, household: input.household)
            let fit = screen.fit(draft.facts(for: input.household))
            let meta = DishText.meta(draft, fit: fit, household: input.household, loved: input.loved,
                                     mustUse: input.expiring, now: input.now, style: .row)
            return PlanCookbookRow(draft: draft, meta: meta, art: DishArt.of(recipe))
        }
    }
}

/// What the cookbook rows depend on: the words, the kitchen and the table.
private struct PlanSearchKey: Equatable {
    let text: String
    let kitchen: [String]
    let household: Household
}

/// "Dinner for Thursday": the search field, "Saved" and "From the cookbook" as `DishRow(style: .plain)`s.
/// Detent large. Not focused on open, so the keyboard does not cover the rows (as the Pilot search field, 4.1).
struct PlanDaySheet: View {
    let day: Date
    let now: Date
    let currentID: PersistentIdentifier?
    /// Saved recipes' tiles, worked out by Plan from their stored ingredients.
    let arts: [PersistentIdentifier: DishArt]
    let onPick: (PlanPick) -> Void

    init(day: Date, now: Date, currentID: PersistentIdentifier?, arts: [PersistentIdentifier: DishArt],
         photos: [String: UIImage], onPick: @escaping (PlanPick) -> Void) {
        self.day = day
        self.now = now
        self.currentID = currentID
        self.arts = arts
        self.onPick = onPick
        _photos = State(initialValue: photos)
    }

    @AppStorage(Household.storageKey) private var household = Household()
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    /// Oldest first, as Plan's rail.
    @Query(filter: #Predicate<Recipe> { $0.isFavorite == true }, sort: \Recipe.createdOn) private var saved: [Recipe]

    @State private var text = ""
    /// The cookbook's rows for the current words; nil until the cookbook has answered once ("Looking…").
    @State private var results: [PlanCookbookRow]? = nil
    /// Bundled dish photos by asset name (DishPhotos, KB-24), starting from the ones Plan has.
    @State private var photos: [String: UIImage]

    var body: some View {
        let savedRows = savedMatches
        let key = searchKey
        let wants = photoWants
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(PlanText.sheetHead(day, now: now))
                    .pilotText(.head)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.xl)
                PlanSearchField(text: $text)
                    .padding(.top, PilotSpace.l)
                if !savedRows.isEmpty {
                    savedSection(savedRows)
                        .padding(.top, PilotSpace.l)
                }
                cookbookSection
                    .padding(.top, savedRows.isEmpty ? PilotSpace.l : PilotSpace.xl)
            }
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(PilotColor.canvas.ignoresSafeArea())
        .task(id: key) { await search(key) }
        .task(id: wants) { await loadPhotos(wants) }
        .presentationDetents([.large])
        .pilotSheet()
    }

    // MARK: Saved

    /// Saved recipes whose titles hold every typed word, without the dish already on this day.
    private var savedMatches: [Recipe] {
        saved.filter { recipe in
            recipe.persistentModelID != currentID && PlanText.matches(title: recipe.title, query: text)
        }
    }

    private func savedSection(_ recipes: [Recipe]) -> some View {
        VStack(alignment: .leading, spacing: PilotSpace.xs) {
            SectionHeader(PlanText.saved, kind: .label)
            LazyVStack(spacing: 0) {
                ForEach(recipes) { recipe in
                    DishRow(title: recipe.title, detail: savedDetail(recipe), media: media(for: recipe),
                            style: .plain, placeholder: placeholder(for: recipe)) {
                        onPick(.saved(recipe))
                    }
                }
            }
        }
    }

    /// "Planned for Friday" when it is on another day this week; otherwise its kind from stored fields (KB-15).
    private func savedDetail(_ recipe: Recipe) -> String {
        if let date = recipe.plannedFor, (0..<7).contains(RecipeScreenText.dayOffset(date, from: now)) {
            return PlanText.plannedOn(date, now: now)
        }
        return PlanText.kindLabel(cuisine: recipe.cuisine, style: recipe.style)
    }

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

    // MARK: From the cookbook

    private var cookbookSection: some View {
        VStack(alignment: .leading, spacing: PilotSpace.xs) {
            SectionHeader(PlanText.fromCookbook, kind: .label)
            if let rows = results {
                if rows.isEmpty {
                    note(PlanText.noMatches)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { row in
                            DishRow(title: row.draft.title, detail: row.meta, media: media(for: row), style: .plain,
                                    placeholder: row.art.tint.background) {
                                onPick(.cookbook(row.draft))
                            }
                        }
                    }
                }
            } else {
                note(PlanText.looking)
            }
        }
    }

    private func media(for row: PlanCookbookRow) -> DishMedia {
        if let name = DishPhotos.asset(for: row.draft.title), let photo = photos[name] {
            return .photo(photo)
        }
        return .tile(row.art.motif, tint: row.art.tint)
    }

    /// "Looking in the cookbook…" and "Nothing in the cookbook matches that." in the count line's place (as x6).
    private func note(_ words: String) -> some View {
        Text(words)
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.vertical, PilotSpace.xs)
    }

    // MARK: Loading

    private var searchKey: PlanSearchKey {
        PlanSearchKey(text: text.trimmingCharacters(in: .whitespacesAndNewlines), kitchen: pantry.map(\.name),
                      household: household)
    }

    /// Items to use first, soonest first (screens spec 1.8).
    private var expiringNames: [String] {
        pantry.filter { $0.freshness.isUseFirst }
            .sorted { ($0.daysUntilExpiry ?? .max) < ($1.daysUntilExpiry ?? .max) }
            .map(\.name)
    }

    /// Waits for the cookbook (never decoding on the main actor), then drafts the rows in a detached task. While the
    /// cook types, the old rows stay until the new ones are ready, 150 ms after the last key.
    private func search(_ key: PlanSearchKey) async {
        if results != nil {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
        }
        let index = await RecipeLibrary.ready()
        guard !Task.isCancelled else { return }
        let input = PlanCookbook.Input(text: key.text, kitchen: key.kitchen, expiring: expiringNames,
                                       household: key.household, loved: Set(MealHistory.shared.lovedTitles),
                                       now: Date())
        let rows = await Task.detached(priority: .userInitiated) { () -> [PlanCookbookRow] in
            PlanCookbook.rows(index: index, input: input)
        }.value
        guard !Task.isCancelled else { return }
        results = rows
    }

    /// The bundled photos the rows can show (DishPhotos; exact cookbook titles only).
    private var photoWants: [String] {
        var names = Set<String>()
        for recipe in saved {
            if let name = DishPhotos.asset(for: recipe.title) { names.insert(name) }
        }
        for row in results ?? [] {
            if let name = DishPhotos.asset(for: row.draft.title) { names.insert(name) }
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

// MARK: - Search field

/// The day sheet's field: the Pilot search field's look (design-system 3.11: surface, 52 tall, radius 16, ink caret,
/// the clear glyph once there is text) without its camera and Cancel, which the sheet has no use for (9.2 passes
/// nil for both; `PilotSearchField` takes neither as optional). A tap on the glyph or the padding focuses it.
private struct PlanSearchField: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: PilotSpace.s) {
            PilotSymbol(.search)
                .foregroundStyle(PilotColor.ink)
                .allowsHitTesting(false)
            TextField(PlanText.searchPrompt, text: $text,
                      prompt: Text(PlanText.searchPrompt).foregroundStyle(PilotColor.ink2))
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .tint(PilotColor.ink)
                .focused($focused)
                .submitLabel(.search)
            if !text.isEmpty {
                PilotIconButton(.clear, label: PlanText.clearSearch, color: PilotColor.clearGlyph) { text = "" }
            }
        }
        .padding(.leading, PilotSpace.s14)
        .padding(.trailing, text.isEmpty ? PilotSpace.s14 : 0)
        .frame(minHeight: 52)
        .background {
            PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface)
                .onTapGesture { focused = true }
        }
        .padding(.horizontal, PilotLayout.margin)
    }
}
