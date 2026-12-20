// RecipesLibrarySections.swift
// Kitchen Brain: the two sections under tonight's pick in the Recipes tab.
// 1. "The cookbook": a search field over the 1,509 recipes (title or cuisine words), with cuisine starters while the
//    field is empty, and the matches as Pilot dish rows.
// 2. "For you": a rail of dishes ranked from what the household loved, cooks often and has in the kitchen
//    (`RecipesFinder.forYou`), each tagged with its reason. It is the seat of the future "For you" feed: the feed can
//    replace `RecipesFinder.forYou` and keep this rail.
//
// Main thread: the cookbook is read with `await RecipeLibrary.ready()` and searched and ranked in detached tasks.
// MealHistory is read only inside `.task`, never in the body (KB-15).

import SwiftUI
import UIKit

struct RecipesLibrarySections: View {
    let pantry: [PantryItem]
    let household: Household
    /// The home's dish photos, so nothing is loaded twice.
    let images: TonightImages
    /// Titles on screen above (tonight's pick and the other ideas), left out of "For you".
    let avoid: [String]
    /// Changes when the history may have changed (a recipe closed), so "For you" is worked out again.
    let stamp: Int
    let onOpen: (RecipeDraft) -> Void

    @State private var text = ""
    /// Matches for the current words; nil while they are being found.
    @State private var results: [RecipesDish]? = []
    @State private var forYou: [RecipesDish]? = nil
    /// True when nothing is known yet about how the table eats (no loved, often or recent dishes).
    @State private var newTable = false
    @FocusState private var searching: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            cookbook
            forYouBlock
        }
        .task(id: searchKey) { await runSearch() }
        .task(id: forYouKey) { await runForYou() }
    }

    // MARK: What the work depends on

    private struct SearchKey: Equatable {
        let text: String
        let kitchen: [String]
        let household: Household
    }

    private struct ForYouKey: Equatable {
        let kitchen: [String]
        let household: Household
        let avoid: [String]
        let stamp: Int
    }

    private var kitchenNames: [String] {
        pantry.filter { $0.quantity > 0 }.map(\.name)
    }

    private var searchKey: SearchKey {
        SearchKey(text: text.trimmingCharacters(in: .whitespacesAndNewlines), kitchen: kitchenNames, household: household)
    }

    private var forYouKey: ForYouKey {
        ForYouKey(kitchen: kitchenNames, household: household, avoid: avoid, stamp: stamp)
    }

    /// Built in tasks only: it reads MealHistory.
    private func input() -> RecipesFinder.Input {
        let expiring = pantry
            .filter { $0.quantity > 0 && $0.freshness.isUseFirst }
            .sorted { ($0.daysUntilExpiry ?? .max) < ($1.daysUntilExpiry ?? .max) }
            .map(\.name)
        let history = MealHistory.shared
        return RecipesFinder.Input(
            kitchen: kitchenNames,
            expiring: expiring,
            household: household,
            loved: history.lovedTitles,
            often: KitchenMemory(records: history.records).often,
            recent: history.recentTitles,
            notAgain: history.notAgainTitles,
            avoid: avoid,
            now: .now
        )
    }

    // MARK: Work

    private func runSearch() async {
        let words = searchKey.text
        guard !words.isEmpty else {
            results = []
            return
        }
        // The last matches stay while new ones are found, so rows never blink; "Looking…" only replaces nothing.
        if results?.isEmpty ?? true { results = nil }
        // Waits for typing to pause.
        try? await Task.sleep(for: .milliseconds(180))
        guard !Task.isCancelled else { return }
        let index = await RecipeLibrary.ready()
        let input = input()
        let found = await Task.detached(priority: .userInitiated) {
            RecipesFinder.search(words, index: index, input: input)
        }.value
        guard !Task.isCancelled else { return }
        results = found
    }

    private func runForYou() async {
        // After the first frame, and after a burst of kitchen changes settles.
        try? await Task.sleep(for: .milliseconds(forYou == nil ? 50 : 400))
        guard !Task.isCancelled else { return }
        let index = await RecipeLibrary.ready()
        let input = input()
        let picked = await Task.detached(priority: .utility) {
            RecipesFinder.forYou(index: index, input: input)
        }.value
        guard !Task.isCancelled else { return }
        newTable = input.loved.isEmpty && input.often.isEmpty && input.recent.isEmpty
        forYou = picked
    }

    // MARK: The cookbook

    private var cookbook: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(RecipesText.cookbookTitle, detail: RecipesText.cookbookDetail)
            RecipesSearchField(text: $text, focus: $searching)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.m)
            if searchKey.text.isEmpty {
                starters
            } else {
                matches
            }
        }
        .padding(.top, PilotSpace.xxl)
    }

    /// Cuisine chips: a tap puts the cuisine in the field.
    private var starters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PilotSpace.s) {
                ForEach(RecipesText.cuisineStarters, id: \.self) { cuisine in
                    PilotChip(cuisine) { text = cuisine }
                }
            }
            .padding(.horizontal, PilotLayout.margin)
        }
        .padding(.top, PilotSpace.m)
    }

    @ViewBuilder private var matches: some View {
        if let results {
            if results.isEmpty {
                metaLine(RecipesText.noResults(searchKey.text))
            } else {
                VStack(alignment: .leading, spacing: PilotSpace.s) {
                    Text(RecipesText.resultCount(results.count, limit: RecipesFinder.searchLimit))
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .padding(.horizontal, PilotLayout.margin)
                    ForEach(results) { dish in
                        DishRow(title: dish.draft.title, detail: dish.meta, media: media(for: dish),
                                placeholder: dish.art.tint.background) {
                            searching = false
                            onOpen(dish.draft)
                        }
                        .padding(.horizontal, PilotLayout.margin)
                    }
                }
                .padding(.top, PilotSpace.m)
            }
        } else {
            HStack(spacing: PilotSpace.s) {
                ProgressView().controlSize(.small).tint(PilotColor.ink)
                Text(RecipesText.looking).pilotText(.meta).foregroundStyle(PilotColor.ink2)
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
        }
    }

    // MARK: For you

    @ViewBuilder private var forYouBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(RecipesText.forYouTitle, detail: newTable ? RecipesText.forYouEmpty : RecipesText.forYouDetail)
            if let forYou {
                if !forYou.isEmpty {
                    PilotRail {
                        ForEach(forYou) { dish in
                            DishCard(title: DishText.split(dish.draft.title).short, detail: dish.meta,
                                     media: media(for: dish), tag: dish.tag.isEmpty ? nil : dish.tag,
                                     placeholder: dish.art.tint.background) {
                                onOpen(dish.draft)
                            }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(RecipesText.forYouTitle))
                    .padding(.top, PilotSpace.m)
                }
            } else {
                metaLine(RecipesText.forYouLoading)
            }
            metaLine(RecipesText.forYouSoon)
        }
        .padding(.top, PilotSpace.xxl)
    }

    // MARK: Parts

    private func media(for dish: RecipesDish) -> DishMedia {
        if let photo = images.photo(for: dish.draft.title) { return .photo(photo) }
        return .tile(dish.art.motif, tint: dish.art.tint)
    }

    private func metaLine(_ words: String) -> some View {
        Text(words)
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
    }
}

/// The cookbook's field: the Pilot search field's look (surface, 52 tall, radius 16, ink caret; Yolk radius 14),
/// inline in the page, so it has no Cancel. With text, the clear glyph.
private struct RecipesSearchField: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            PilotSymbol(.search).foregroundStyle(PilotColor.ink)
                .allowsHitTesting(false)
            TextField(RecipesText.searchLabel, text: $text,
                      prompt: Text(RecipesText.searchPrompt).foregroundStyle(PilotColor.ink2))
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .tint(PilotColor.ink)
                .focused(focus)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit { focus.wrappedValue = false }
            if !text.isEmpty {
                PilotIconButton(.clear, label: RecipesText.clearSearch, color: PilotColor.clearGlyph) { text = "" }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 0)
        .frame(minHeight: 52)
        .background {
            // Yolk's field (.field): surface, radius 14; Pilot's: surface, the card radius.
            PilotSurface(shape: AnyShape(PilotRadius.shape(KBDesign.isYolk ? PilotRadius.key : PilotRadius.card)),
                         color: PilotColor.surface)
                .onTapGesture { focus.wrappedValue = true }
        }
    }
}
