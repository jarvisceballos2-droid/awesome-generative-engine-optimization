// RecipeDetailView.swift
// Kitchen Brain, direction "Pilot": the recipe (08), screens spec 8.1. Package V3a.
// `RecipeDetailView(draft:saved:)` keeps its init; `onCooked` is an added parameter with a default. Presented with
// `.fullScreenCover`; it holds cooking mode (CookingModeView.swift) and "We cooked this" (CookedSheet.swift).
// Built from the V0 components and tokens; the shared parts are in RecipeDetailParts.swift, the words in
// RecipeScreenText.swift (Foundation only, tested on Linux).
//
// DECISION (8.1, the 05 still): the status bar is light over a photo hero and dark over a tile, as Scan does it (7):
// everything inside is drawn light, and the cover's preferred scheme only picks the status bar. It turns dark once the
// bar is solid and while a sheet or cover is up (and 450 ms after it goes), so nothing presented from here is dark.

import Combine
import SwiftData
import SwiftUI
import UIKit

/// The whole dish: what it needs, who it fits, how to make it.
struct RecipeDetailView: View {
    let draft: RecipeDraft
    let saved: Recipe?
    /// Where the recipe was opened shows the "We cooked this" toast (8.3 step 6). When set, the recipe closes once
    /// cooking is done and hands its toast here; when nil, the recipe stays open and shows the toast itself.
    let onCooked: ((PilotToastItem) -> Void)?

    init(draft: RecipeDraft, saved: Recipe?, onCooked: ((PilotToastItem) -> Void)? = nil) {
        self.draft = draft
        self.saved = saved
        self.onCooked = onCooked
        let servings = RecipeScreenText.clampedServings(draft.servings)
        _servings = State(initialValue: servings)
        _model = State(initialValue: RecipeModel.unrefreshed(draft))
        _shown = State(initialValue: draft.scaled(toServings: servings))
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(PilotRouter.self) private var router: PilotRouter?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @AppStorage(Household.storageKey) private var household = Household()

    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @Query(sort: \GroceryItem.addedOn) private var groceries: [GroceryItem]
    /// Oldest first, so the saved copy found by title is always the same one.
    @Query(sort: \Recipe.createdOn) private var recipes: [Recipe]

    /// The dish with fresh kitchen marks, its fit and the facts' rows (KB-08, KB-12).
    @State private var model: RecipeModel
    @State private var servings: Int
    /// `model.current` at `servings` (KB-19, KB-23): what the page lists, shares, adds and cooks.
    @State private var shown: RecipeDraft
    /// The cookbook's own count (`m`), for the servings line; nil for an AI dish.
    @State private var serves: Int? = nil
    @State private var heroPhoto: UIImage? = nil
    @State private var photoTried = false
    /// Kitchen crops by `RecipeCropWant.key`.
    @State private var crops: [String: UIImage] = [:]
    @State private var barSolid = false
    /// The status bar's height, read from where the hero sits as the page opens.
    @State private var safeTop: CGFloat = 0
    @State private var showsDays = false
    /// Sous over the recipe (a sheet), asked about this dish.
    @State private var showsSous = false
    @State private var cover: RecipeCover? = nil
    /// False while a sheet or cover is up and for 450 ms after it goes: the status bar stays dark meanwhile.
    @State private var presentationSettled = true
    /// The dish as it was when "Start cooking" was tapped.
    @State private var cookingDish: RecipeDraft? = nil
    /// Handed up by cooking mode once "We cooked this" is done.
    @State private var finishedToast: PilotToastItem? = nil
    @State private var toast: PilotToastItem? = nil
    /// Who is using the phone (`HouseholdSyncCenter.shared.currentMemberID`), read when the recipe appears. Only the
    /// household admin changes the plan; anyone else's day goes to the admin as a suggestion.
    @State private var holderID: UUID? = nil

    private static let space = NamedCoordinateSpace.named("recipe.page")
    private static let whoAnchor = "recipe.who"

    var body: some View {
        presentingPage
            .modifier(RecipeRootStyle(lightStatusBar: showsLightStatusBar))
    }

    /// The page with its toast, footer, loads and the scan's listener.
    private var livePage: some View {
        let key = refreshKey
        return page
            .pilotToast($toast)
            .safeAreaInset(edge: .bottom) { footer }
            .onChange(of: key, initial: true) { _, newKey in refresh(newKey) }
            .onReceive(NotificationCenter.default.publisher(for: ScanEvents.didAdd).receive(on: RunLoop.main)) { note in
                scanAdded(note)
            }
            .onAppear { holderID = HouseholdSyncCenter.shared.currentMemberID }
            .task(id: photoName) { await loadPhoto() }
            .task(id: draft.title) { await loadServes() }
            .task(id: cropWants) { await loadCrops() }
    }

    /// The sheet and covers the recipe presents, and the status bar settling after them.
    private var presentingPage: some View {
        livePage
            .onChange(of: isPresenting) { _, now in
                if now { presentationSettled = false }
            }
            .task(id: isPresenting) { await settlePresentation() }
            .sheet(isPresented: $showsDays) { daySheet }
            .sheet(isPresented: $showsSous) { SousChatView(startPrompt: RecipeScreenText.askSousPrompt(draft.title)) }
            // Sous, opened over this recipe, is going somewhere else (the camera, a tab): step out of her way.
            .onChange(of: router?.closeSheetsToken) { _, _ in
                showsSous = false
                dismiss()
            }
            .fullScreenCover(item: $cover, onDismiss: coverClosed) { which in coverView(which) }
            .sensoryFeedback(trigger: servings) { _, _ in Effects.feedback(.selection) }
    }

    // MARK: - Page

    private var page: some View {
        ZStack(alignment: .top) {
            ScrollViewReader { proxy in
                ScrollView {
                    content(proxy: proxy)
                }
                .ignoresSafeArea(edges: .top)
            }
            topBar
        }
        .coordinateSpace(Self.space)
        .background(PilotColor.canvas.ignoresSafeArea())
    }

    private func content(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heroArea
            titleBlock
                .padding(.top, PilotSpace.l)
            RecipeFactsBlock(dish: shown, fit: model.fit, household: household, thumbs: model.thumbs, crops: crops,
                             kitchenIsEmpty: model.kitchenIsEmpty, toAdd: model.toAdd,
                             onWho: { showWho(proxy) }, onAdd: addMissing, onScan: { cover = .scan })
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.l)
            servingsBlock
                .padding(.top, PilotSpace.xl)
            ingredientsBlock
                .padding(.top, PilotSpace.xl)
            whoBlock
            methodBlock
            tipBlock
            sourceBlock
            PilotValueRow(title: RecipeScreenText.thisWeek,
                          value: RecipeScreenText.weekValue(planned: savedCopy?.plannedFor, now: Date())) {
                showsDays = true
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.xl)
            PilotValueRow(title: RecipeScreenText.askSous, value: RecipeScreenText.askSousValue) {
                showsSous = true
            }
            .padding(.horizontal, PilotLayout.margin)
        }
        .padding(.bottom, PilotSpace.xl)
    }

    // MARK: Hero (3.6)

    /// The photo for an exact title in the bundled set, else the dish's tile; a surface block while the photo loads.
    /// An AI dish carries "New" under the top buttons (DECISION 8.1).
    private var heroArea: some View {
        ZStack(alignment: .topLeading) {
            heroPicture
            if draft.origin == .ai {
                PhotoTag(RecipeScreenText.newTag)
                    .padding(.leading, PilotLayout.margin)
                    .padding(.top, safeTop + PilotLayout.navHeight + PilotSpace.s)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: PilotLayout.heroHeight)
        .clipShape(heroShape)                               // Yolk: the photo's bottom corners round to 26
        .background { heroTracker }
        .animation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion),
                   value: heroMedia == nil)
    }

    /// yolk.css .recipe .dish-hero: radius 0 0 26 26. Pilot: square.
    private var heroShape: UnevenRoundedRectangle {
        let r: CGFloat = KBDesign.isYolk ? PilotRadius.sheet : 0
        return UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: r, bottomTrailingRadius: r,
                                      topTrailingRadius: 0, style: .continuous)
    }

    @ViewBuilder private var heroPicture: some View {
        if let media = heroMedia {
            DishHero(media: media, time: RecipeScreenText.heroTime(model.current),
                     fromFridge: heroPhoto == nil && photoTried ? fromFridge : nil, placeholder: model.art.tint.background)
                .transition(.opacity)
        } else {
            PilotColor.surface
                .frame(maxWidth: .infinity)
                .frame(height: PilotLayout.heroHeight)
                .accessibilityHidden(true)
                .transition(.opacity)
        }
    }

    /// The dish's bundled photo, else its photo from the web table, else a photo of that kind of food.
    private var photoName: String? {
        DishPhotos.asset(for: draft.title) ?? WebPhotos.asset(for: draft.title) ?? model.art.motif.photoName
    }

    private var heroMedia: DishMedia? {
        if let heroPhoto { return .photo(heroPhoto, focus: UnitPoint(x: 0.5, y: 0.58)) }
        if let photoName, !photoTried, WebPhotos.photo(named: photoName) == nil { return nil }
        return .dish(draft.title, art: model.art)
    }

    /// The fridge group rides on a tile hero only: the dish's kitchen row with a photo, the expiring one first.
    private var fromFridge: DishHero.FromFridge? {
        guard let row = model.fridge, let file = row.photoFileName, !file.isEmpty,
              let crop = crops[RecipeCropWant.fridge(file).key] else { return nil }
        return DishHero.FromFridge(crop: crop, ingredient: RecipeScreenText.sentenceName(row.name))
    }

    /// Reads where the hero is: once it has scrolled under the top buttons, the bar turns solid canvas with ink.
    private var heroTracker: some View {
        GeometryReader { geometry in
            let frame = geometry.frame(in: Self.space)
            let covered = frame.maxY <= PilotLayout.navHeight
            Color.clear
                .onAppear {
                    safeTop = max(0, -frame.minY)
                    barSolid = covered
                }
                .onChange(of: covered) { _, now in
                    withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
                        barSolid = now
                    }
                }
        }
    }

    // MARK: Status bar (8.1)

    /// A sheet or cover is up over the recipe.
    private var isPresenting: Bool { showsDays || showsSous || cover != nil }

    /// Light over a photo while the top bar is clear; dark over a tile or the loading block, once the bar is solid,
    /// and while a sheet or cover is up or has just gone.
    private var showsLightStatusBar: Bool {
        heroPhoto != nil && !barSolid && !isPresenting && presentationSettled
    }

    /// A sheet or cover keeps the status bar dark until 450 ms after it goes, so it is never redrawn dark on its way
    /// out (the delay Scan uses, 7). `presentationSettled` turns false as the presentation starts (`onChange`).
    private func settlePresentation() async {
        guard !isPresenting, !presentationSettled else { return }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled, !isPresenting else { return }
        presentationSettled = true
    }

    // MARK: Top buttons

    /// Back leading 8; share (a `ShareLink`) and more (a `Menu`) trailing 8, ink glyphs. Over a photo each sits on a
    /// 36 pt canvas disc with the tag shadow, as 05 floats its white Ask pill and the time tag on the photo (DECISION,
    /// screenshot round: the white glyphs of 8.1 were lost on light photos); a dish with a photo moves its buttons in
    /// to 16, so the discs' outer edges sit on the 20 pt margin. Bare over a tile and once the bar is solid; the
    /// glyphs never move while the page is up.
    private var topBar: some View {
        let onPhoto = heroPhoto != nil && !barSolid
        let inset = photoName != nil
            ? PilotLayout.margin - (PilotLayout.minTarget - RecipeBarGlyph.disc) / 2
            : PilotSpace.s
        let share = RecipeScreenText.shareText(shown)
        return HStack(spacing: 0) {
            Button { dismiss() } label: {
                RecipeBarGlyph(icon: .back, onPhoto: onPhoto)
            }
            .buttonStyle(DimOnPressStyle())
            .accessibilityLabel(Text(RecipeScreenText.back))
            Spacer(minLength: 0)
            ShareLink(item: share) {
                RecipeBarGlyph(icon: .share, onPhoto: onPhoto)
            }
            .buttonStyle(DimOnPressStyle())
            .accessibilityLabel(Text(RecipeScreenText.shareRecipe))
            Menu {
                Button(isSaved ? RecipeScreenText.removeFromSaved : RecipeScreenText.saveRecipe, action: toggleSaved)
                Button(RecipeScreenText.sheetHead) { showsDays = true }
                ShareLink(RecipeScreenText.shareRecipe, item: share)
            } label: {
                RecipeBarGlyph(icon: .more, onPhoto: onPhoto)
            }
            .menuStyle(.button)
            .buttonStyle(DimOnPressStyle())
            .accessibilityLabel(Text(RecipeScreenText.more))
        }
        .padding(.horizontal, inset)
        .frame(height: PilotLayout.navHeight)
        .animation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion),
                   value: heroPhoto != nil)
        .background {
            if barSolid {
                PilotColor.canvas
                    .ignoresSafeArea(edges: .top)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(PilotColor.hair).frame(height: PilotLine.hairline)
                    }
                    .transition(.opacity)
            }
        }
    }

    // MARK: Title

    /// The short title (title 28/32, up to 3 lines), the gloss in body ink 2 at +4, the summary in body ink at +8.
    private var titleBlock: some View {
        let parts = DishText.split(draft.title)
        let summary = draft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 0) {
            Text(parts.short)
                .pilotText(KBDesign.isYolk ? .display : .title)     // Yolk: .recipe-title 800 34/36
                .foregroundStyle(PilotColor.ink)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Text("\(parts.short), \(RecipeScreenText.heroTime(model.current))"))
                .accessibilityAddTraits(.isHeader)
            if let gloss = parts.gloss, !gloss.isEmpty {
                Text(gloss)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.xs)
            }
            if !summary.isEmpty {
                Text(summary)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.s)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
    }

    // MARK: Servings (KB-19)

    private var servingsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            servingsHeader
            servingsNote
        }
    }

    /// `SectionHeader("Servings", kind: .label)` with minus, the number (600 17/22 tabular, 32 wide) and plus: `.minus`
    /// pairs with `.plusLarge` (design-system 4). The 44 pt buttons hang over the label's line, so the row stays one
    /// label tall and its line or button sits 4 under it (8.1). One adjustable element for VoiceOver.
    private var servingsHeader: some View {
        let atLeast = servings <= RecipeScreenText.servingsRange.lowerBound
        let atMost = servings >= RecipeScreenText.servingsRange.upperBound
        return SectionHeader(RecipeScreenText.servingsHead, kind: .label) {
            HStack(spacing: 0) {
                PilotIconButton(.minus, label: RecipeScreenText.fewerServings,
                                color: atLeast ? PilotColor.ink2 : PilotColor.ink) {
                    setServings(servings - 1)
                }
                .disabled(atLeast)
                Text("\(servings)")
                    .monospacedDigit()
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .frame(width: 32)
                PilotIconButton(.plusLarge, label: RecipeScreenText.moreServings,
                                color: atMost ? PilotColor.ink2 : PilotColor.ink) {
                    setServings(servings + 1)
                }
                .disabled(atMost)
            }
            .background {
                // Yolk (yolk.css .serv-ctl): the stepper sits on a surface field, radius 14.
                if KBDesign.isYolk { PilotRadius.shape(PilotRadius.small).fill(PilotColor.surface) }
            }
            // SectionHeader pulls its trailing view 12 past the margin for a quiet button's padding; the Yolk field
            // is visible, so it ends flush with the margin instead.
            .padding(.trailing, KBDesign.isYolk ? 12 : 0)
            .padding(.vertical, -overhang(.label))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(RecipeScreenText.servingsHead))
        .accessibilityValue(Text("\(servings)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                setServings(servings + 1)
            case .decrement:
                setServings(servings - 1)
            @unknown default:
                break
            }
        }
    }

    /// "Scaled for 5 (recipe serves 4)" in meta ink 2 at +4, or the quiet small "Make it for 5" in its place.
    @ViewBuilder private var servingsNote: some View {
        switch RecipeScreenText.servingsNote(servings: servings, serves: serves, plates: household.plates) {
        case .none:
            EmptyView()
        case .line(let text):
            Text(text)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.xs)
        case .makeItFor(let plates):
            Button(RecipeScreenText.makeItForLabel(plates)) { setServings(plates) }
                .buttonStyle(.pilotQuiet(.small))
                .padding(.vertical, -overhang(.tag))
                .padding(.leading, PilotLayout.margin - PilotSpace.m)
                .padding(.top, PilotSpace.xs)
        }
    }

    // MARK: Ingredients

    private var ingredientsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(RecipeScreenText.ingredientsHead)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(shown.ingredients) { ingredient in
                    RecipeIngredientRow(ingredient: ingredient, onList: model.onList.contains(ingredient.id)) {
                        addOne(ingredient)
                    }
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.xs)
            if let label = RecipeScreenText.addMissingLabel(toAdd: model.toAdd) {
                Button(label, action: addMissing)
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.vertical, -overhang(.tag))
                    .padding(.leading, PilotLayout.margin - PilotSpace.m)
                    .padding(.top, PilotSpace.m)
            }
        }
    }

    // MARK: Who can eat it (3.5)

    @ViewBuilder private var whoBlock: some View {
        if !model.fit.members.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(RecipeScreenText.whoHead)
                    .id(Self.whoAnchor)
                VStack(alignment: .leading, spacing: PilotSpace.s) {
                    ForEach(model.fit.members) { member in
                        PollFact(name: TableText.names([member.memberID], in: household),
                                 tint: model.tints[member.memberID] ?? .honey,
                                 text: RecipeScreenText.fitWords(member))
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.m)
                Text(TableText.footnote(household))
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.m)
            }
            .padding(.top, PilotSpace.xl)
        }
    }

    // MARK: Method and tip

    @ViewBuilder private var methodBlock: some View {
        let steps = RecipeScreenText.cookSteps(draft.steps)
        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(RecipeScreenText.methodHead)
                VStack(alignment: .leading, spacing: PilotSpace.l) {
                    ForEach(steps.indices, id: \.self) { index in
                        RecipeMethodStep(number: index + 1, text: steps[index])
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.m)
            }
            .padding(.top, PilotSpace.xl)
        }
    }

    @ViewBuilder private var tipBlock: some View {
        let tip = draft.tip.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tip.isEmpty {
            VStack(alignment: .leading, spacing: PilotSpace.xs) {
                Text(RecipeScreenText.tipHead)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(tip)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.l)
        }
    }

    /// Where the recipe and its picture come from: the photographer by name, linked to the photo's own page.
    private var sourceBlock: some View {
        VStack(alignment: .leading, spacing: PilotSpace.xs) {
            Text(draft.origin == .ai ? RecipeScreenText.recipeByAI : RecipeScreenText.recipeByApp)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
            if let photoName, WebPhotos.photo(named: photoName) == nil {
                Text(RecipeScreenText.pictureByAI)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
            } else if let credit = WebPhotos.credit(title: draft.title, motif: model.art.motif.rawValue) {
                if let page = credit.page {
                    Link(destination: page) {
                        Text(credit.text)
                            .pilotText(.meta)
                            .underline()
                            .foregroundStyle(PilotColor.ink2)
                            .multilineTextAlignment(.leading)
                    }
                } else {
                    Text(credit.text).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, PilotSpace.xl)
    }

    // MARK: Footer, sheets and covers

    private var footer: some View {
        PinnedFooter {
            Button(RecipeScreenText.startCooking, action: startCooking)
                .buttonStyle(.pilotKey)
        }
    }

    private var daySheet: some View {
        RecipeDaySheet(title: DishText.split(draft.title).short, planned: savedCopy?.plannedFor,
                       onChoose: { day in holderIsAdmin ? plan(day) : suggest(day) }, onUnplan: { unplan() },
                       suggestTo: holderIsAdmin ? nil : HouseholdHolder.adminName(household))
    }

    @ViewBuilder private func coverView(_ which: RecipeCover) -> some View {
        switch which {
        case .cooking:
            CookingModeView(dish: cookingDish ?? shown) { done in
                finishedToast = done
            }
        case .scan:
            ScanGroceriesView()
        }
    }

    // MARK: - Reading the kitchen

    /// What the page reads from the kitchen, the list and the household; the model is rebuilt when it changes.
    private var refreshKey: RecipeRefreshKey {
        RecipeRefreshKey(
            pantry: pantry.map { item in
                RecipePantryEntry(item: RecipeKitchenItem(name: item.name, category: item.category,
                                                          photoFileName: item.photoFileName),
                                  useFirst: item.freshness.isUseFirst, daysLeft: item.daysUntilExpiry)
            },
            list: groceries.filter { !$0.isChecked }.map(\.name),
            household: household
        )
    }

    private func refresh(_ key: RecipeRefreshKey) {
        let next = RecipeModel.make(draft: draft, key: key)
        model = next
        shown = next.current.scaled(toServings: servings)
    }

    /// The 28 pt thumbs at 84 px, and the fridge crop at 192 px while the hero is not a photo.
    private var cropWants: [RecipeCropWant] {
        var wants: [RecipeCropWant] = model.thumbs.prefix(3)
            .compactMap { $0.photoFileName }
            .filter { !$0.isEmpty }
            .map { RecipeCropWant.thumb($0) }
        if heroPhoto == nil, let file = model.fridge?.photoFileName, !file.isEmpty {
            wants.append(RecipeCropWant.fridge(file))
        }
        return wants
    }

    private func loadCrops() async {
        for want in cropWants where crops[want.key] == nil {
            guard !Task.isCancelled else { return }
            if let image = await RecipeCropLoader.load(want) {
                crops[want.key] = image
            }
        }
    }

    private func loadPhoto() async {
        guard let name = photoName else {
            photoTried = true
            return
        }
        let image = await DishPhotoLoader.image(named: name)
        heroPhoto = image
        photoTried = true
    }

    /// `m`: the cookbook's own count, for every dish but an AI one (an AI dish shows no line).
    private func loadServes() async {
        guard draft.origin != .ai else {
            serves = nil
            return
        }
        let index = await RecipeLibrary.ready()
        serves = index.recipe(titled: draft.title)?.serves
    }

    private func overhang(_ style: PilotTextStyle) -> CGFloat {
        max(0, (PilotLayout.minTarget - style.lineHeight * style.scale(at: typeSize)) / 2)
    }

    // MARK: - Actions

    private func setServings(_ value: Int) {
        let next = RecipeScreenText.clampedServings(value)
        guard next != servings else { return }
        servings = next
        shown = model.current.scaled(toServings: next)
    }

    private func showWho(_ proxy: ScrollViewProxy) {
        withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            proxy.scrollTo(Self.whoAnchor, anchor: UnitPoint(x: 0.5, y: 0.15))
        }
    }

    private func startCooking() {
        cookingDish = shown
        cover = .cooking
    }

    /// The cover closed: after "We cooked this", the toast goes where the recipe was opened (and the recipe closes),
    /// or shows here when nobody asked for it.
    private func coverClosed() {
        cookingDish = nil
        guard let done = finishedToast else { return }
        finishedToast = nil
        if let onCooked {
            onCooked(done)
            dismiss()
        } else {
            toast = done
        }
    }

    /// "Scan the fridge" in the facts: the scan closes once it has added something, and its toast shows here, on the
    /// screen below (7.4 step 6). The marks refresh on their own through the pantry query.
    private func scanAdded(_ note: Notification) {
        let count = ScanEvents.count(in: note)
        guard count > 0 else { return }
        toast = PilotToastItem(text: ScanText.addedToast(count))
    }

    /// Every missing ingredient that is not on the list yet (spec (d9)). No haptic.
    private func addMissing() {
        let names = model.toAdd
        let added = KitchenStore.addMissing(shown, in: context)
        let name: String? = added == 1 && names.count == 1 ? names.first : nil
        toast = PilotToastItem(text: RecipeScreenText.addedToast(added: added, name: name))
    }

    /// One row's "Add": that ingredient, with its amount at these servings.
    private func addOne(_ ingredient: RecipeIngredient) {
        let name = ingredient.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        context.insert(GroceryItem(name: name, category: ingredient.foodCategory,
                                   note: ingredient.amount.trimmingCharacters(in: .whitespacesAndNewlines)))
        try? context.save()
        toast = PilotToastItem(text: RecipeScreenText.addedToast(added: 1, name: name))
    }

    // MARK: Saving and planning

    /// `saved` while it still exists, else the saved recipe with this title.
    private var savedCopy: Recipe? {
        if let saved, recipes.contains(where: { $0 === saved }) { return saved }
        let wanted = draft.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return recipes.first { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == wanted }
    }

    private var isSaved: Bool { savedCopy?.isFavorite == true }

    /// Save inserts (or marks) the recipe as a favourite; remove clears it and deletes a recipe with no plan
    /// (DECISION 8.1).
    private func toggleSaved() {
        if let copy = savedCopy, copy.isFavorite {
            copy.isFavorite = false
            if copy.plannedFor == nil {
                context.delete(copy)
            }
            try? context.save()
            toast = PilotToastItem(text: RecipeScreenText.removedToast)
            return
        }
        if let copy = savedCopy {
            copy.isFavorite = true
        } else {
            let recipe = Recipe(draft: model.current)
            recipe.isFavorite = true
            context.insert(recipe)
        }
        try? context.save()
        toast = PilotToastItem(text: RecipeScreenText.savedToast)
    }

    private var holderIsAdmin: Bool { HouseholdHolder.isAdmin(holderID, in: household) }

    /// Not the admin: the dish goes to the admin as a suggestion for that day (as Plan does), and the plan is left
    /// as it is.
    private func suggest(_ day: Date) {
        guard let holder = HouseholdHolder.member(holderID, in: household) else { return }
        PlanSuggestionStore.shared.add(PlanSuggestion(draft: model.current, fromSaved: savedCopy != nil,
                                                      byID: holder.id, byName: holder.name,
                                                      day: Calendar.current.startOfDay(for: day)))
        toast = PilotToastItem(text: HouseholdText.suggestedToast(HouseholdHolder.adminName(household)))
    }

    /// One dinner a day: the day's other plan comes off (deleted when it is not saved). A full week celebrates once
    /// (spec (f6), as Plan does). Only the household admin plans.
    private func plan(_ day: Date) {
        guard holderIsAdmin else { return suggest(day) }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        let recipe: Recipe
        if let copy = savedCopy {
            recipe = copy
        } else {
            recipe = Recipe(draft: model.current)
            context.insert(recipe)
        }
        var plannedDays: [Date] = [start]
        for other in recipes where other !== recipe {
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
        if Celebration.isWeekFullyPlanned(plannedDays), Celebration.weekPlanned.shouldCelebrate() {
            Effects.play(.success)
            toast = PilotToastItem(text: RecipeScreenText.weekPlannedToast)
            Celebration.weekPlanned.markCelebrated()
        } else {
            toast = PilotToastItem(text: RecipeScreenText.plannedToast(start, now: Date()))
        }
    }

    /// "Take it off the plan": a recipe that is neither saved nor planned is deleted (as Plan does, 9.1).
    private func unplan() {
        guard holderIsAdmin, let copy = savedCopy, copy.plannedFor != nil else { return }
        copy.plannedFor = nil
        if !copy.isFavorite {
            context.delete(copy)
        }
        try? context.save()
        toast = PilotToastItem(text: RecipeScreenText.unplannedToast(title: draft.title))
    }
}

// MARK: - Model

/// The covers the recipe presents.
private enum RecipeCover: String, Identifiable {
    case cooking, scan

    var id: String { rawValue }
}

/// A kitchen row as the refresh reads it.
private struct RecipePantryEntry: Equatable {
    var item: RecipeKitchenItem
    var useFirst: Bool
    var daysLeft: Int?
}

/// Everything the recipe's model is made from.
private struct RecipeRefreshKey: Equatable {
    var pantry: [RecipePantryEntry]
    var list: [String]
    var household: Household
}

/// The recipe as the kitchen, the list and the household make it now.
private struct RecipeModel {
    /// `draft.refreshed(kitchen:expiring:household:)`.
    var current: RecipeDraft
    var fit: TableFit
    var tints: [UUID: PersonTint]
    /// Missing ingredients the list does not have yet, recipe order.
    var toAdd: [String]
    /// Missing ingredients the list already has.
    var onList: Set<UUID>
    /// The kitchen rows behind the in-kitchen ingredients, recipe order.
    var thumbs: [RecipeKitchenItem]
    /// The row whose crop rides on a tile hero.
    var fridge: RecipeKitchenItem?
    var kitchenIsEmpty: Bool
    var art: DishArt

    /// Before the first refresh: the dish as it came, nobody's fit yet.
    static func unrefreshed(_ draft: RecipeDraft) -> RecipeModel {
        RecipeModel(current: draft, fit: TableFit(members: []), tints: [:], toAdd: [], onList: [], thumbs: [],
                    fridge: nil, kitchenIsEmpty: false, art: DishArt.of(draft))
    }

    static func make(draft: RecipeDraft, key: RecipeRefreshKey) -> RecipeModel {
        let names = key.pantry.map(\.item.name)
        let terms = names.map { PantryTerm($0) }
        let expiring = key.pantry
            .filter(\.useFirst)
            .sorted { ($0.daysLeft ?? Int.max) < ($1.daysLeft ?? Int.max) }
            .map { PantryTerm($0.item.name) }
        let current = draft.refreshed(kitchen: terms, expiring: expiring, household: key.household)
        let fit = FitEngine.table(key.household, dish: current.facts(for: key.household))
        let toAdd = GroceryMerge.missing(current.ingredients, kitchen: terms, list: key.list).map(\.name)
        var onList = Set<UUID>()
        for ingredient in current.ingredients where !ingredient.inPantry && !ingredient.isStaple {
            if GroceryMerge.missing([ingredient], kitchen: [], list: key.list).isEmpty {
                onList.insert(ingredient.id)
            }
        }
        let rows = RecipeScreenText.kitchenRows(for: current, kitchen: names)
        let hasPhoto = key.pantry.map { !($0.item.photoFileName ?? "").isEmpty }
        let fridgeRow = RecipeScreenText.fridgeRow(for: current, rows: rows, names: names, hasPhoto: hasPhoto)
        let ids = key.household.members.map(\.id)
        return RecipeModel(
            current: current,
            fit: fit,
            tints: PersonTints.resolve(ids, cook: ids.first),
            toAdd: toAdd,
            onList: onList,
            thumbs: rows.map { key.pantry[$0].item },
            fridge: fridgeRow.map { key.pantry[$0].item },
            kitchenIsEmpty: key.pantry.isEmpty,
            art: DishArt.of(draft)
        )
    }
}

// MARK: - Parts

/// `pilotRoot()` for the recipe's cover, with the status bar chosen per hero (8.1). Everything inside is drawn light,
/// with text clamped at accessibility 3 and the ink tint, as `pilotRoot()` does; the preferred scheme only picks the
/// status bar: light (the `.dark` scheme) over a photo, dark otherwise. Scan's cover does the same
/// (ScanGroceriesView.swift).
private struct RecipeRootStyle: ViewModifier {
    let lightStatusBar: Bool

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, .light)
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            .tint(PilotColor.ink)
            .preferredColorScheme(lightStatusBar ? .dark : .light)
    }
}

/// A top-bar glyph, drawn as `PilotIconButton` draws its own: 44 x 44, the symbol centred, ink. Over a photo it sits on
/// a 36 pt canvas disc with the tag shadow (`PhotoTag`'s ground), so it reads on light and dark photos alike.
private struct RecipeBarGlyph: View {
    /// The disc's side: 36, the 44 pt target less 8.
    static let disc: CGFloat = PilotLayout.minTarget - PilotSpace.s

    let icon: PilotIcon
    let onPhoto: Bool

    var body: some View {
        PilotSymbol(icon)
            .foregroundStyle(PilotColor.ink)
            .frame(width: Self.disc, height: Self.disc)
            .background {
                if KBDesign.isYolk {
                    // yolk.css .round-btn: a white radius-14 key with --e2 over the photo.
                    PilotRadius.shape(PilotRadius.small)
                        .fill(Color.clear)
                        .pilotShadow(.e2, in: PilotRadius.shape(PilotRadius.small))
                        .frame(width: PilotLayout.minTarget, height: 40)
                        .opacity(onPhoto ? 1 : 0)
                } else {
                    Circle()
                        .fill(Color.clear)
                        .pilotShadow(.tag, in: Circle())
                        .opacity(onPhoto ? 1 : 0)
                }
            }
            .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
            .contentShape(Rectangle())
    }
}

/// A method step: its number in 600 17/22 ink 2 in a 28 pt column, then the text in body ink, on one baseline.
private struct RecipeMethodStep: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: KBDesign.isYolk ? .top : .firstTextBaseline, spacing: 0) {
            if KBDesign.isYolk {
                // yolk.css .step-n: the number in ink 800 on a 26 pt yolk disc, beside the text's first line.
                Text("\(number)")
                    .monospacedDigit()
                    .font(.pilot(.extraBold, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(YolkPalette.onYolk)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(YolkPalette.yolk))
                    .frame(width: 38, alignment: .leading)
            } else {
                Text("\(number)")
                    .monospacedDigit()
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink2)
                    .frame(width: 28, alignment: .leading)
            }
            Text(text)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
