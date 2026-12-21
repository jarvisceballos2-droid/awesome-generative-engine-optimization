// AskView.swift
// Kitchen Brain, direction "Pilot": Ask 05b "What's for dinner?" and its answers x6 (screens.md 4.1, 4.2), one overlay
// over the Tonight home. Package V1. It works through the home's planner (`TonightAskHooks.planner`) and never makes
// its own: a shortcut or typed words go to `planner.ask`, "Ask the AI for more" to `planner.askAI`, and Cancel and the
// clear button end the ask (`planner.clearAsk`). The cards' counts and first answers come from the cookbook in one
// detached task (AskFacts.swift), kept by the home until the kitchen or the table changes. Chat (4.3) opens as a sheet
// from the chat card, or from the "Ask the kitchen" row with the question in Chat's field, unsent.
//
// Main thread: no cookbook read, file read, image decode or AI call happens here. The body works out the clock, the
// shortcuts and the words from values already in memory; MealHistory is read only through `hooks.inputs()`, in actions
// and tasks.

import SwiftData
import SwiftUI
import UIKit

struct AskView: View {
    let hooks: TonightAskHooks
    /// Sous lives on her own tab: the chat card and "Ask Sous: …" go there (`askSous`). Without a router (a preview or
    /// a Debug shot) the old chat sheet opens instead.
    @Environment(PilotRouter.self) private var router: PilotRouter?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @FocusState private var fieldFocused: Bool

    @State private var text = ""
    /// The shortcut whose title the field shows (4.2 DECISION); nil once that text is edited.
    @State private var shortcut: AskShortcut? = nil
    @State private var shortcutText = ""
    /// The shortcut of the ask last sent to the planner, and of the answers on screen (nil: typed words).
    @State private var askedShortcut: AskShortcut? = nil
    @State private var rowsShortcut: AskShortcut? = nil
    /// The answers on screen. The last ones stay while new ones are found (4.2 "Loading").
    @State private var rows: [RecipeDraft] = []
    /// Where the rows that are new in the answer on screen start, so they arrive one after another (spec (f6)).
    @State private var revealFrom = 0
    /// True once a search has taken over 300 ms (4.2 "Loading").
    @State private var slow = false
    /// "Ask the AI" was tapped for the ask on screen, so `planner.aiProblem` is about it.
    @State private var askedAI = false
    /// The clock Ask reads. It moves once a minute while Ask is open, so "Ready by" stays right (4.1).
    @State private var clock = Date()
    @State private var facts: AskCardFacts? = nil
    /// The dishes each card pictures, by `AskShortcut.id` (`cardPictures`), set with `facts`.
    @State private var pictured: [String: [RecipeDraft]] = [:]
    @State private var showsChat = false
    @State private var started = false
    /// Taps that play a haptic: a card (`.selection`) and a row (`.light`) (spec (f6)).
    @State private var picks = 0
    @State private var opens = 0

    /// Keeps a line's height while its words are on their way, so cards never move (4.1).
    private static let reserved = "\u{00A0}"

    private var planner: TonightPlanner { hooks.planner }

    var body: some View {
        let now = hooks.fixedNow ?? clock
        let context = askContext(now: now)
        let shortcuts = AskEngine.shortcuts(context)
        let key = AskCardWork.key(for: shortcuts, context: context, pantryNames: hooks.pantry.map(\.name))
        lifecycle(screen(shortcuts, context: context, now: now), shortcuts: shortcuts, context: context, key: key)
    }

    // MARK: - Layout (4.1, 4.2)

    private func screen(_ shortcuts: [AskShortcut], context: AskContext, now: Date) -> some View {
        VStack(spacing: 0) {
            AskSearchRow(text: $text, focus: $fieldFocused, morph: hooks.morph, onCamera: scan, onCancel: cancel)
                .padding(.top, PilotLayout.askPillTop)
            if showsAnswers {
                answers(now: now)
            } else {
                cards(shortcuts, context: context)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PilotColor.canvas.ignoresSafeArea())
    }

    private func lifecycle<Content: View>(_ content: Content, shortcuts: [AskShortcut], context: AskContext,
                                          key: AskCardKey) -> some View {
        let crop = cardCrop(shortcuts)
        return content
            .onAppear { appeared() }
            .task(id: key) { await loadFacts(shortcuts, context: context, key: key) }
            .task(id: text) { await typed(text) }
            .task(id: planner.asking) { await watchSlow() }
            .task(id: crop) { await loadCrop(crop) }
            .task { await tick() }
            .onChange(of: text) { _, value in textChanged(value) }
            .onChange(of: planner.asking) { _, asking in
                if !asking { answered(planner.askResults) }
            }
            .onChange(of: planner.askResults) { _, results in
                if !planner.asking { answered(results) }
            }
            .sensoryFeedback(trigger: picks) { _, _ in Effects.feedback(.selection) }
            .sensoryFeedback(trigger: opens) { _, _ in Effects.feedback(.light) }
            .sheet(isPresented: $showsChat) { chat }
    }

    /// Cards while the field is empty, answers once there is text or a chosen shortcut (4 intro).
    private var showsAnswers: Bool {
        shortcut != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Cards (4.1)

    private func cards(_ shortcuts: [AskShortcut], context: AskContext) -> some View {
        ScrollView(.vertical) {
            VStack(spacing: PilotLayout.gridGap) {
                ForEach(visible(shortcuts)) { item in
                    card(item, context: context)
                }
                AskKitchenCard { openChat(with: nil) }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.l)
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    /// One card per shortcut, in the engine's order; a card whose count came back 0 is left out (4.1 DECISION).
    private func visible(_ shortcuts: [AskShortcut]) -> [AskShortcut] {
        shortcuts.filter { item in
            guard let count = facts?.fact(for: item)?.count else { return true }
            return count > 0
        }
    }

    @ViewBuilder
    private func card(_ item: AskShortcut, context: AskContext) -> some View {
        switch item {
        case .fromKitchen:
            DishRow(title: AskText.fromKitchen, detail: kitchenDetail(item), count: countText(item),
                    media: firstMedia(item), placeholder: firstPlaceholder(item)) { choose(item) }
                .overlay(alignment: .leading) { waitingIcon(item, .tabKitchen) }
        case .useUp(let name):
            useUpCard(item, name: name, context: context)
        case .readyBy:
            DishRow(title: item.title, detail: readyDetail(item, context: context), count: countText(item),
                    media: firstMedia(item), placeholder: firstPlaceholder(item)) { choose(item) }
                .overlay(alignment: .leading) { waitingIcon(item, .timer) }
        case .everyoneCanEat:
            DishRow(title: AskText.everyoneCanEat, detail: everyoneDetail, count: countText(item),
                    media: firstMedia(item), placeholder: firstPlaceholder(item)) { choose(item) }
                .overlay(alignment: .leading) { waitingIcon(item, .people) }
        case .somethingNew:
            DishRow(title: AskText.somethingNew, detail: newDetail(item), media: firstMedia(item),
                    placeholder: firstPlaceholder(item)) { choose(item) }
                .overlay(alignment: .leading) { waitingIcon(item, .sparkle) }
        case .askTheTable:
            AskTableCard(people: tablePeople) { askTable() }
        }
    }

    /// "Use the kale": the item's crop card when it has a photo, else a card row with its motif (or its glyph). The
    /// engine's title ("Use the kale before it turns") is the hint (4.1 MISMATCH).
    @ViewBuilder
    private func useUpCard(_ item: AskShortcut, name: String, context: AskContext) -> some View {
        let tag: String? = nil   // no "Best today" tags: expiry dates were removed
        if let file = photoFile(named: name) {
            IngredientCard(title: AskText.useUpTitle(name), count: countText(item), tag: tag,
                           crop: hooks.images.crop(.card(file)) ?? AskMedia.surface, dishes: thumbs(item),
                           dishPlaceholders: thumbPlaceholders(item)) {
                choose(item)
            }
            .accessibilityHint(Text(item.title))
        } else {
            DishRow(title: AskText.useUpTitle(name), detail: tag ?? Self.reserved, count: countText(item),
                    media: itemMedia(name)) { choose(item) }
                .overlay(alignment: .leading) { itemGlyph(name) }
                .accessibilityHint(Text(item.title))
        }
    }

    /// Until a card's dishes arrive (or when it has none), its picture slot shows the card's Pilot icon on a
    /// surface 2 tile instead of an empty square.
    @ViewBuilder
    private func waitingIcon(_ item: AskShortcut, _ icon: PilotIcon) -> some View {
        if shownDishes(item)?.first == nil {
            PilotRadius.shape(PilotRadius.small)
                .fill(PilotColor.surface2)
                .overlay { PilotSymbol(icon).foregroundStyle(PilotColor.ink) }
                .frame(width: 72, height: 72)
                .padding(.leading, 12)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func itemGlyph(_ name: String) -> some View {
        if DishMotif.forItem(named: name) == nil, let item = pantryItem(named: name) {
            AskItemGlyph(symbol: item.category.symbol)
                .padding(.leading, PilotSpace.m)
        }
    }

    private func itemMedia(_ name: String) -> DishMedia {
        guard let motif = DishMotif.forItem(named: name) else { return .photo(AskMedia.surface) }
        return .tile(motif)
    }

    /// "1 dinner", "14 dinners"; the line is kept, empty, until the count arrives.
    private func countText(_ item: AskShortcut) -> String {
        guard let count = facts?.fact(for: item)?.count else { return Self.reserved }
        return AskText.dinners(count)
    }

    private func readyDetail(_ item: AskShortcut, context: AskContext) -> String {
        AskText.minutesOrLess(AskEngine.query(for: item, context: context).maxMinutes ?? 0)
    }

    /// `TableText.rulesLine` ("No meat or mushrooms"). A table whose only rules have no noun there (an allergy, a
    /// kosher kitchen) gets the names of the people it is for.
    private var everyoneDetail: String {
        if let line = TableText.rulesLine(hooks.household) { return line }
        let eaters = hooks.household.members.filter { $0.stage != .baby }.map(\.id)
        return TableText.names(eaters, in: hooks.household)
    }

    /// "What can I make with what I have?" names the dish its card pictures, as "Something new" does.
    private func kitchenDetail(_ item: AskShortcut) -> String {
        guard let first = shownDishes(item)?.first else { return AskText.fromKitchenDetail }
        return AskText.newDetail(first.title)
    }

    /// "Something new" names the dish its card pictures, so the words and the picture agree.
    private func newDetail(_ item: AskShortcut) -> String {
        guard let first = shownDishes(item)?.first else { return Self.reserved }
        return AskText.newDetail(first.title)
    }

    private func firstMedia(_ item: AskShortcut) -> DishMedia {
        guard let first = shownDishes(item)?.first else { return .photo(AskMedia.surface) }
        return media(for: first)
    }

    /// The use-up card's three answers as 44 pt thumbs; three surface squares until they arrive.
    private func thumbs(_ item: AskShortcut) -> [DishMedia] {
        guard let dishes = shownDishes(item) else {
            return Array(repeating: DishMedia.photo(AskMedia.surface), count: 3)
        }
        return dishes.prefix(3).map { media(for: $0) }
    }

    /// What the card's photo fades in over (`placeholder(for:)`).
    private func firstPlaceholder(_ item: AskShortcut) -> Color {
        guard let first = shownDishes(item)?.first else { return PilotColor.surface }
        return placeholder(for: first)
    }

    /// What each thumb's photo fades in over, in `thumbs(_:)`'s order.
    private func thumbPlaceholders(_ item: AskShortcut) -> [Color] {
        guard let dishes = shownDishes(item) else { return [] }
        return dishes.prefix(3).map { placeholder(for: $0) }
    }

    /// The dishes a card pictures: its share of `cardPictures`, else its first answers; nil until the facts arrive.
    private func shownDishes(_ item: AskShortcut) -> [RecipeDraft]? {
        guard let cardFact = facts?.fact(for: item) else { return nil }
        if let chosen = pictured[item.id], !chosen.isEmpty { return chosen }
        return cardFact.firsts
    }

    /// Which answers each card pictures, down the screen (`AskCardPicker`): the use-up card's three thumbs when its
    /// item has a photo (else the item's own motif is the card's picture), then one dish for each other card.
    private func cardPictures(_ shortcuts: [AskShortcut], facts found: AskCardFacts) -> [String: [RecipeDraft]] {
        var onScreen = Set<String>()
        var slots: [AskCardSlot] = []
        for item in shortcuts {
            let pool = found.fact(for: item)?.pool ?? []
            switch item {
            case .useUp(let name):
                if photoFile(named: name) != nil {
                    slots.append(AskCardSlot(id: item.id, pool: pool, shows: 3))
                } else if let motif = DishMotif.forItem(named: name) {
                    onScreen.insert(Self.motifPicture(motif))
                }
            case .fromKitchen, .readyBy, .everyoneCanEat, .somethingNew:
                slots.append(AskCardSlot(id: item.id, pool: pool, shows: 1))
            case .askTheTable:
                break
            }
        }
        return AskCardPicker.pick(slots, onScreen: onScreen) { draft in pictureName(draft) }
    }

    /// What a dish looks like on a card, for `AskCardPicker`: its bundled photo, else its tile's motif.
    private func pictureName(_ draft: RecipeDraft) -> String {
        if let bundled = TonightPhotos.asset(for: draft.title) { return "photo:" + bundled }
        return Self.motifPicture(DishArt.of(draft).motif)
    }

    private static func motifPicture(_ motif: DishMotif) -> String { "motif:" + motif.rawValue }

    /// The voters other than the cook (`PollPlanner.defaultVoters` minus `members.first`), in their colours.
    private var tablePeople: [PersonRef] {
        let household = hooks.household
        let cook = household.members.first?.id
        let voters = Set(PollPlanner.defaultVoters(household))
        return household.members
            .filter { voters.contains($0.id) && $0.id != cook }
            .map { PersonRef($0, tint: hooks.tints[$0.id] ?? .honey) }
    }

    // MARK: - Answers (4.2)

    private func answers(now: Date) -> some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                if planner.askQuery?.wantsTable == true {
                    tableAnswer
                } else {
                    found(now: now)
                }
                kitchenRow
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, PilotSpace.m)
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private enum AnswerState { case waiting, empty, rows }

    private var answerState: AnswerState {
        if !rows.isEmpty { return .rows }
        if planner.asking || planner.askQuery == nil { return .waiting }
        return .empty
    }

    @ViewBuilder
    private func found(now: Date) -> some View {
        switch answerState {
        case .waiting:
            // Nothing changes for the first 300 ms (4.2 "Loading").
            if slow { countLine(AskText.looking) }
        case .empty:
            Text(emptySentence)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.l)          // y 147: 28 below the field
            aiRow
        case .rows:
            countLine(slow && planner.asking ? AskText.looking : countLineText)
            rowList(now: now)
            aiRow
        }
    }

    /// The count line: meta ink 2, margin 4 20 4, a header (4.2).
    private func countLine(_ line: String) -> some View {
        Text(line)
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: PilotSpace.xs, leading: PilotLayout.margin, bottom: PilotSpace.xs,
                                trailing: PilotLayout.margin))
            .accessibilityAddTraits(.isHeader)
    }

    /// "14 dinners" or "Best 6 of 14 dinners" for a shortcut with a count; "4 of 1,509 recipes" or "Best 6 of 1,509
    /// recipes" for typed words and "Something new". Only the cookbook's answers are counted; AI dishes add rows.
    private var countLineText: String {
        let shown = rows.filter { $0.origin != .ai }.count
        if let item = rowsShortcut, let count = facts?.fact(for: item)?.count {
            return AskText.shortcutLine(count: count, shown: shown)
        }
        let total = facts?.total ?? RecipeLibrary.loadedIndex?.recipes.count ?? shown
        return AskText.typedLine(found: shown, total: total)
    }

    private var emptySentence: String {
        if rowsShortcut != nil { return AskText.nothingFits }
        return AskText.nothingMatches(planner.askQuery?.text ?? text)
    }

    private func rowList(now: Date) -> some View {
        let mustUse = planner.askQuery?.mustUse ?? []
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, draft in
                row(draft, mustUse: mustUse, now: now)
                    .modifier(AskRowReveal(order: max(index - revealFrom, 0), effectsOn: effectsOn,
                                           reduceMotion: reduceMotion))
            }
        }
    }

    /// `DishRow(style: .plain)`: the full title, `DishText.meta(… style: .row)`, the dish's photo or tile; AI dishes
    /// carry the small "New" tag on their media (4.2 DECISION). Reads "<title>. <meta>." with "Opens the recipe".
    private func row(_ draft: RecipeDraft, mustUse: [String], now: Date) -> some View {
        let household = hooks.household
        let fit = hooks.fits.fit(for: draft, household: household)
        let meta = DishText.meta(draft, fit: fit, household: household, loved: hooks.loved, mustUse: mustUse, now: now,
                                 style: .row)
        let isNew = draft.origin == .ai
        return DishRow(title: draft.title, detail: meta, media: media(for: draft), style: .plain,
                       placeholder: placeholder(for: draft)) { open(draft) }
            .overlay(alignment: .leading) {
                if isNew { newTag }
            }
            .accessibilityValue(isNew ? Text(AskText.newTag) : Text(""))
            .accessibilityHint(Text(AskText.rowHint))
    }

    /// The small tag at leading 4, bottom 4 inside the row's 64 pt media.
    private var newTag: some View {
        PhotoTag(AskText.newTag, size: .small)
            .padding([.leading, .bottom], PilotSpace.xs)
            .frame(width: 64, height: 64, alignment: .bottomLeading)
            .padding(.leading, PilotLayout.margin)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// "Ask the AI for more" in the rows' frame with no media, and under it "Up to 3 new dishes for this." or the
    /// AI's sentence (`planner.aiProblem`, ink). Hidden for an ask of the table (the caller leaves it out). The button
    /// keeps its 44 pt target but is laid out at its text's height, so the line under it sits right below its words.
    private var aiRow: some View {
        let problem = askedAI ? planner.aiProblem.flatMap { $0.isEmpty ? nil : $0 } : nil
        let tagOverhang = TonightRows.overhang(for: .tag, typeSize: typeSize)
        return VStack(alignment: .leading, spacing: 0) {
            Button(action: askAI) {
                HStack(spacing: PilotSpace.s) {
                    Text(planner.askWriting ? AskText.askingAI : AskText.askAI)
                    if planner.askWriting {
                        ProgressView()
                            .controlSize(.small)
                            .tint(PilotColor.ink)
                    }
                }
            }
            .buttonStyle(.pilotQuiet(.small))
            .disabled(planner.askWriting || planner.asking || planner.askQuery == nil)
            .padding(.leading, -PilotSpace.m)
            .padding(.vertical, -tagOverhang)
            Text(problem ?? AskText.askAIDetail)
                .pilotText(.meta)
                .foregroundStyle(problem == nil ? PilotColor.ink2 : PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: PilotSpace.s, leading: PilotLayout.margin, bottom: PilotSpace.s,
                            trailing: PilotLayout.margin))
        .padding(.top, PilotSpace.s)
    }

    /// Question-like words get "Ask the kitchen: “…”", which opens Chat with them in its field, unsent (4.2). Its words
    /// sit 8 below the row above, the 44 pt target hanging over the gap, as the AI row's button does.
    @ViewBuilder private var kitchenRow: some View {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let tagOverhang = TonightRows.overhang(for: .tag, typeSize: typeSize)
        if shortcut == nil && AskText.isQuestionLike(words) {
            Button(AskText.askKitchen(words)) { openChat(with: words) }
                .buttonStyle(.pilotQuiet(.small))
                .padding(.leading, PilotLayout.margin - PilotSpace.m)
                .padding(.trailing, PilotSpace.s)
                .padding(.vertical, -tagOverhang)
                .padding(.top, PilotSpace.s)
        }
    }

    /// Typed "ask the table": the table card alone with two or more people; with one, how to add someone. The
    /// planner's `askNote` is not shown (4.2 MISMATCH: the design's "table" wins over the engine's "family").
    @ViewBuilder private var tableAnswer: some View {
        if hooks.household.members.count >= 2 {
            AskTableCard(people: tablePeople) { askTable() }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.xs)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(AskText.addSomeone)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                Button(AskText.openSettings, action: openSettings)
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.leading, -PilotSpace.m)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.xs)
        }
    }

    /// `ChatView()` sets its own `[.large]` detent and `.pilotSheet()` (4.3).
    private var chat: some View {
        ChatView()
    }

    // MARK: - Pictures

    /// A dish's bundled photo once loaded, else its tile (3.6, 3.13). While the photo loads the tile shows, so no
    /// blank square is ever on screen; the photo takes its place when it arrives.
    private func media(for draft: RecipeDraft) -> DishMedia {
        if let photo = hooks.images.photo(for: draft.title) { return .photo(photo) }
        let art = DishArt.of(draft)
        return .tile(art.motif, tint: art.tint)
    }

    /// What a dish photo fades in over: the dish's tint ground (memoized `DishArt`); the surface for anything else.
    private func placeholder(for draft: RecipeDraft) -> Color {
        guard hooks.images.photo(for: draft.title) != nil else { return PilotColor.surface }
        return DishArt.of(draft).tint.background
    }

    private func pantryItem(named name: String) -> PantryItem? {
        hooks.pantry.first { $0.name == name }
    }

    private func photoFile(named name: String) -> String? {
        guard let file = pantryItem(named: name)?.photoFileName, !file.isEmpty else { return nil }
        return file
    }

    /// The use-up card's crop at card size, when its item has a photo.
    private func cardCrop(_ shortcuts: [AskShortcut]) -> TonightCropRequest? {
        for item in shortcuts {
            if case .useUp(let name) = item, let file = photoFile(named: name) {
                return .card(file)
            }
        }
        return nil
    }

    // MARK: - The moment Ask reads (4.1 bindings)

    /// `AskContext(now:, expiring:, household:, kitchenIsEmpty:, kitchenNames:)`; `expiring` is the kitchen's
    /// use-first rows, soonest first.
    private func askContext(now: Date) -> AskContext {
        let useFirst = hooks.pantry
            .filter { $0.freshness.isUseFirst }
            .map { (name: $0.name, daysLeft: $0.daysUntilExpiry) }
        return AskContext(now: now, expiring: AskCardWork.expiring(useFirst), household: hooks.household,
                          kitchenIsEmpty: hooks.pantry.isEmpty, kitchenNames: hooks.pantry.map(\.name))
    }

    private var currentContext: AskContext { askContext(now: hooks.fixedNow ?? clock) }

    // MARK: - Actions

    /// A shortcut from the home (Kitchen's use-first tap, 4.1) runs at once, with no haptic: nobody tapped here.
    /// Words from the request (the "search" shot) go into the field and are searched as typed (4.2).
    private func appeared() {
        guard !started else { return }
        started = true
        if let first = hooks.request.shortcut {
            choose(first, haptic: false)
        } else if let words = hooks.request.text, !words.isEmpty {
            text = words
        }
    }

    /// A card: `.selection`, its title in the field, then its answers (4.1, 4.2).
    private func choose(_ item: AskShortcut, haptic: Bool = true) {
        if case .askTheTable = item {
            askTable()
            return
        }
        if haptic { picks += 1 }
        let title = AskText.fieldText(for: item)
        shortcut = item
        shortcutText = title
        text = title
        fieldFocused = false
        askedAI = false
        askedShortcut = item
        planner.ask(AskEngine.query(for: item, context: currentContext), inputs: hooks.inputs())
    }

    /// Typed words: 250 ms after the last change, `planner.ask(AskEngine.query(parsing:context:))` (4.2).
    /// Words the planner already holds are not asked again: this task restarts each time a full-screen cover over Ask
    /// (a recipe, the poll, Scan) closes, and asking again would drop the AI answers and replay every row.
    /// `AskEngine.query(parsing:)` keeps the words trimmed in `AskQuery.text`; a shortcut's text is "".
    private func typed(_ value: String) async {
        let words = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, shortcut == nil || value != shortcutText, planner.askQuery?.text != words else { return }
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        askedAI = false
        askedShortcut = nil
        planner.ask(AskEngine.query(parsing: words, context: currentContext), inputs: hooks.inputs())
    }

    /// Editing a shortcut's title makes it a typed search; an empty field brings the cards back (4.2).
    private func textChanged(_ value: String) {
        if shortcut != nil && value != shortcutText {
            shortcut = nil
        }
        guard value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        shortcut = nil
        shortcutText = ""
        askedShortcut = nil
        rowsShortcut = nil
        askedAI = false
        rows = []
        slow = false
        planner.clearAsk()
    }

    /// The planner's answers for the ask last sent. Rows already on screen stay put; the new ones arrive in order.
    private func answered(_ results: [RecipeDraft]) {
        let kept = Set(rows.map(\.id))
        if let first = results.firstIndex(where: { !kept.contains($0.id) }) {
            revealFrom = first
        }
        rows = results
        rowsShortcut = askedShortcut
    }

    private func askAI() {
        askedAI = true
        planner.askAI(inputs: hooks.inputs())
    }

    /// A row: `.light`, then the recipe over the overlay, which stays (4.2).
    private func open(_ draft: RecipeDraft) {
        opens += 1
        fieldFocused = false
        hooks.openRecipe(draft)
    }

    /// The poll with tonight's ideas (5.1). A home with fewer than two ideas lends the answers on screen, then the
    /// cards' first answers, so the poll has dinners to offer.
    private func askTable() {
        fieldFocused = false
        var dishes = hooks.tonightIdeas
        if dishes.count < 2 {
            var seen = Set(dishes.map { $0.title.lowercased() })
            let shortcuts = AskEngine.shortcuts(currentContext)
            let firsts = shortcuts.flatMap { facts?.fact(for: $0)?.firsts ?? [] }
            for dish in rows + firsts where seen.insert(dish.title.lowercased()).inserted {
                dishes.append(dish)
            }
        }
        hooks.askTable(Array(dishes.prefix(8)))
    }

    /// Sous, on her tab: the question (from the "Ask Sous: …" row) is sent there once. Without a router, the old chat
    /// sheet with the question in its field, not sent (4.3, spec (h4)).
    private func openChat(with question: String?) {
        fieldFocused = false
        if let router {
            hooks.close()
            router.askSous(question)
            return
        }
        if let question {
            ChatSession.shared.draft = question
        }
        showsChat = true
    }

    private func openSettings() {
        fieldFocused = false
        hooks.settings()
    }

    private func scan() {
        fieldFocused = false
        hooks.scan()
    }

    private func cancel() {
        fieldFocused = false
        hooks.close()
    }

    // MARK: - Tasks

    /// The cards' counts and first answers: the home's cached ones when they are for this moment, else worked out
    /// off the main thread; they fade in with Effects on and appear with Effects off (4.1). The cards' pictures are
    /// chosen from them here, once (a few memoized lookups, no file read).
    private func loadFacts(_ shortcuts: [AskShortcut], context: AskContext, key: AskCardKey) async {
        if let known = hooks.cache.facts(for: key) {
            pictured = cardPictures(shortcuts, facts: known)
            facts = known
            return
        }
        let inputs = hooks.inputs()
        let found = await AskCardWork.facts(for: shortcuts, context: context, inputs: inputs)
        guard !Task.isCancelled else { return }
        hooks.cache.store(found, for: key)
        let chosen = cardPictures(shortcuts, facts: found)
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            pictured = chosen
            facts = found
        }
    }

    /// "Looking in the cookbook…" once a search has taken 300 ms.
    private func watchSlow() async {
        guard planner.asking else {
            slow = false
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled, planner.asking else { return }
        slow = true
    }

    private func loadCrop(_ request: TonightCropRequest?) async {
        guard let request else { return }
        await hooks.images.loadCrops([request])
    }

    /// Moves the clock on each new minute while Ask is open (a fixed clock never moves).
    private func tick() async {
        guard hooks.fixedNow == nil else { return }
        while !Task.isCancelled {
            let second = Calendar.current.component(.second, from: Date())
            try? await Task.sleep(for: .seconds(60 - second))
            guard !Task.isCancelled else { return }
            clock = Date()
        }
    }
}
