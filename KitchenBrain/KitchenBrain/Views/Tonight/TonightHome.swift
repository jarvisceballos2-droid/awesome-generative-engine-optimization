// TonightHome.swift
// Kitchen Brain, direction "Pilot": the Tonight home, 05 (photo hero) and 05c (tile hero with the "From your fridge"
// crop), screens.md 3.1 to 3.9. Package V1. It draws what TonightView works out (`TonightHomeModel`) and hands every
// tap back (`TonightHomeActions`); it owns only the scroll position. Built from V0 components and tokens; the rail's
// "More ideas" card is the one local piece (no V0 component draws an action card in a rail).

import SwiftUI
import UIKit

// MARK: - What the home draws

/// One "Other ideas" card (3.7).
struct TonightRailItem: Identifiable {
    let id: UUID
    let title: String
    let detail: String
    let media: DishMedia
    let tag: String
    /// What a photo fades in over: the dish's tint ground (`DishArt.of(draft).tint.background`).
    var placeholder: Color = PilotColor.surface
}

/// Everything the home draws, worked out by TonightView from the planner, the kitchen and the table.
struct TonightHomeModel {
    enum Phase: Equatable {
        /// No ideas yet, something on its way (3.8 "Loading").
        case loading
        /// Tonight's pick is on screen.
        case ready
        /// Finding is done and nothing fits the table (3.8 "Empty plan").
        case emptyPlan
    }

    /// What sits under the pilot (3.3).
    enum TableRow: Equatable {
        case hidden
        case askTheTable(enabled: Bool)
        case pollRow
    }

    var phase: Phase
    var hero: RecipeDraft?
    /// The hero picture; nil draws the 288 pt surface block (loading, empty plan, a photo still loading).
    var heroMedia: DishMedia?
    /// What a hero photo fades in over: the dish's tint ground (`DishArt.of(hero).tint.background`).
    var heroPlaceholder: Color = PilotColor.surface
    var fromFridge: DishHero.FromFridge?
    var fit: TableFit
    var household: Household
    /// The kitchen rows the hero uses, recipe order (`TonightKitchen.rows`).
    var rows: [PantryItem]
    var kitchenIsEmpty: Bool
    var rail: [TonightRailItem]
    var showsMore: Bool
    var findingMore: Bool
    var tableRow: TableRow
    var writing: Bool
    var aiProblem: String?
    var usingDemo: Bool
    var busyTitle: String
}

/// Every tap the home hands back to TonightView.
struct TonightHomeActions {
    var openAsk: () -> Void
    var scan: () -> Void
    var settings: () -> Void
    var openHero: () -> Void
    /// The pilot seated ("Cook this").
    var seat: () -> Void
    var notTonight: () -> Void
    var who: () -> Void
    var addMissing: () -> Void
    var askTable: () -> Void
    var openPoll: () -> Void
    var pick: (RecipeDraft.ID) -> Void
    var more: () -> Void
    var writeIdeas: () -> Void
}

// MARK: - The home (3.1), now the top of the Recipes tab

/// The page scrolls with the hero; the ask pill is pinned over it at 8 below the status bar (y 67).
struct TonightHome: View {
    let model: TonightHomeModel
    let images: TonightImages
    let actions: TonightHomeActions
    @Binding var cooking: Bool
    /// A new value puts a fresh pilot at rest, with no animation (after the recipe closes).
    let pilotID: Int
    /// Ask is open over the home: the pill has grown into Ask's field, so it is not drawn here (4.1).
    var asking: Bool = false
    /// The pill-to-field morph's namespace (`TonightAskMorph`); nil with Effects off or Reduce Motion.
    var askSpace: Namespace.ID? = nil
    /// The Recipes tab's sections under the ideas: the cookbook search and "For you" (`RecipesLibrarySections`).
    /// nil draws the home as it was (screenshots, previews).
    var library: AnyView? = nil

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Effects.settingKey) private var effectsOn = true

    private static let topID = "tonight.top"
    private static let libraryID = "tonight.library"

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .top) {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 0) {
                        heroBlock.id(Self.topID)
                        if model.usingDemo { demoLine }
                        dishText
                        pilotAndTable
                        if library != nil { cookbookEntry(proxy) }
                        railBlock(proxy)
                        writeBlock
                        if let library { library.id(Self.libraryID) }
                        footnote
                    }
                    .padding(.bottom, PilotSpace.xl)
                }
                .ignoresSafeArea(edges: .top)
                // The pill's gear opens Settings (3.1, spec 14.3).
                if !asking {
                    AskPill(onTap: actions.openAsk, onCamera: actions.scan, onSettings: actions.settings)
                        .modifier(TonightAskMorph(space: askSpace))
                        .padding(.top, PilotLayout.askPillTop)
                        .accessibilitySortPriority(1)
                }
            }
        }
        .background(PilotColor.canvas)
    }

    // MARK: The cookbook, near the top

    /// "Search 1,509 recipes" just under tonight's pick, drawn like the cookbook's own field; a tap scrolls down to it.
    private func cookbookEntry(_ proxy: ScrollViewProxy) -> some View {
        Button {
            withAnimation(PilotMotion.gated(.snappy(duration: 0.3), effectsOn: effectsOn, reduceMotion: reduceMotion)) {
                proxy.scrollTo(Self.libraryID, anchor: .top)
            }
        } label: {
            HStack(spacing: 8) {
                PilotSymbol(.search).foregroundStyle(PilotColor.ink)
                Text(RecipesText.searchPrompt)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(PilotRadius.shape(PilotRadius.card))))
        .accessibilityLabel(Text(RecipesText.searchLabel))
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, PilotSpace.xl)
    }

    // MARK: Motion

    /// The hero and its words cross-fade (150 ms) with Effects on, and swap at once with Effects off (3.8).
    private var heroMotion: Animation? {
        PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    /// Changes when the picture changes: another dish, or the photo arriving over the surface block.
    private var heroKey: String {
        let id = model.hero?.id.uuidString ?? "none"
        return model.heroMedia == nil ? id + ".block" : id
    }

    // MARK: Hero (3.1, 3.6)

    private var heroBlock: some View {
        ZStack {
            if model.phase == .ready, let hero = model.hero, let media = model.heroMedia {
                DishHero(media: media, time: TonightText.timeTag(hero), fromFridge: model.fromFridge,
                         placeholder: model.heroPlaceholder)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: actions.openHero)
                    .id(hero.id)
                    .transition(.opacity)
            } else {
                PilotColor.surface
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: PilotLayout.heroHeight)
        .clipped()
        .animation(heroMotion, value: heroKey)
    }

    // MARK: Demo line (3.1, KB-01)

    private var demoLine: some View {
        HStack(alignment: .center, spacing: PilotSpace.s) {
            Text(TonightText.demoLine)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(TonightText.openSettings, action: actions.settings)
                .buttonStyle(.pilotQuiet(.small))
                .padding(.trailing, -PilotSpace.m)
        }
        .frame(minHeight: PilotLayout.minTarget)
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, PilotSpace.l)
    }

    // MARK: The dish's words and facts (3.1, 3.2)

    private var textTop: CGFloat { model.usingDemo ? PilotSpace.m : PilotSpace.l }

    @ViewBuilder private var dishText: some View {
        switch model.phase {
        case .emptyPlan:
            PilotEmptyState(title: TonightText.emptyPlanTitle, message: TonightText.emptyPlanMessage,
                            primary: PilotEmptyState<EmptyView>.Action(TonightText.openSettings, action: actions.settings))
        case .loading:
            VStack(alignment: .leading, spacing: 0) {
                leadInRow(showsNotTonight: false)
                Text(model.busyTitle)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
                    .padding(.top, PilotSpace.xs)
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, textTop)
        case .ready:
            if let hero = model.hero {
                ZStack(alignment: .topLeading) {
                    dishGroup(hero)
                        .id(hero.id)
                        .transition(.opacity)
                }
                .animation(heroMotion, value: hero.id)
                .padding(.top, textTop)
            }
        }
    }

    private func dishGroup(_ hero: RecipeDraft) -> some View {
        let line = TonightText.line(under: hero)
        return VStack(alignment: .leading, spacing: 0) {
            leadInRow(showsNotTonight: true)
            Text(DishText.split(hero.title).short)
                .pilotText(.title)
                .foregroundStyle(PilotColor.ink)
                .lineLimit(typeSize.isAccessibilitySize ? 4 : 3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, PilotSpace.xs)
                .accessibilityLabel(Text(TonightText.titleLabel(hero)))
                .accessibilityAddTraits(.isHeader)
            if !line.isEmpty {
                // 3.1: up to 3 lines, then a tail ellipsis. A cookbook summary often takes all three (05c's line is
                // shorter copy); VoiceOver reads the whole line and the recipe shows it in full.
                Text(line)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.s)
            }
            TonightFacts(hero: hero, fit: model.fit, household: model.household, rows: model.rows,
                         kitchenIsEmpty: model.kitchenIsEmpty, images: images,
                         onWho: actions.who, onAdd: actions.addMissing, onScan: actions.scan, onSettings: actions.settings)
                .padding(.top, PilotSpace.l)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
    }

    /// "Tonight, I'd make" in body ink 2, and "Not tonight" pulled 12 toward the edge like SectionHeader's trailing
    /// button. The row keeps the body line's height; the button keeps its 44 pt target.
    private func leadInRow(showsNotTonight: Bool) -> some View {
        HStack(alignment: .center, spacing: PilotSpace.s) {
            Text(TonightText.leadIn)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink2)
            Spacer(minLength: PilotSpace.s)
            if showsNotTonight {
                Button(TonightText.notTonight, action: actions.notTonight)
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.trailing, -PilotSpace.m)
                    .padding(.vertical, -TonightRows.overhang(for: .body, typeSize: typeSize))
            }
        }
    }

    // MARK: Pilot, then Ask the table or the poll row (3.1, 3.3)

    @ViewBuilder private var pilotAndTable: some View {
        let showsPilot = model.phase != .emptyPlan
        if showsPilot || model.tableRow != .hidden {
            VStack(spacing: PilotSpace.m) {
                if showsPilot {
                    PilotSlider(TonightText.cookThis, seatedLabel: TonightText.cooking, isSeated: $cooking,
                                seatFeedback: .primary, onSeat: actions.seat)
                        .id(pilotID)
                        .disabled(model.phase != .ready)
                }
                tableRow
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, showsPilot ? PilotSpace.l : PilotSpace.xl)
        }
    }

    @ViewBuilder private var tableRow: some View {
        switch model.tableRow {
        case .hidden:
            EmptyView()
        case let .askTheTable(enabled):
            Button(TonightText.askTheTable, action: actions.askTable)
                .buttonStyle(.pilotSecondary)
                .disabled(!enabled)
        case .pollRow:
            PollHomeCard(onOpen: actions.openPoll)
        }
    }

    // MARK: Other ideas (3.1, 3.6, 3.7)

    @ViewBuilder private func railBlock(_ proxy: ScrollViewProxy) -> some View {
        if model.phase == .ready && (!model.rail.isEmpty || model.showsMore) {
            VStack(alignment: .leading, spacing: PilotSpace.m) {
                SectionHeader(TonightText.otherIdeas)
                PilotRail {
                    ForEach(model.rail) { item in
                        DishCard(title: item.title, detail: item.detail, media: item.media, tag: item.tag,
                                 placeholder: item.placeholder) {
                            pick(item.id, proxy)
                        }
                    }
                    if model.showsMore {
                        TonightMoreCard(finding: model.findingMore, action: actions.more)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(TonightText.otherIdeas))
            }
            .padding(.top, PilotSpace.xxl)
        }
    }

    /// A rail card makes that dish tonight's pick (3.6 DECISION); the page goes back to the top, where it cross-fades in.
    private func pick(_ id: RecipeDraft.ID, _ proxy: ScrollViewProxy) {
        actions.pick(id)
        withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            proxy.scrollTo(Self.topID, anchor: .top)
        }
    }

    // MARK: Write ideas and the AI line (3.4, 3.6, spec (d7))

    private var writeBlock: some View {
        let overhang = TonightRows.overhang(for: .tag, typeSize: typeSize)
        return VStack(alignment: .leading, spacing: 0) {
            Button(action: actions.writeIdeas) {
                HStack(spacing: PilotSpace.s) {
                    Text(model.writing ? TonightText.writingIdeas : TonightText.writeIdeas)
                    if model.writing {
                        ProgressView()
                            .controlSize(.small)
                            .tint(PilotColor.ink)
                    }
                }
            }
            .buttonStyle(.pilotQuiet(.small))
            .disabled(model.writing)
            .padding(.leading, -PilotSpace.m)
            // With no AI line, the footnote's +32 is measured from these words (3.1), so the 44 pt target's overhang
            // below them does not count (it keeps its full height).
            .padding(.bottom, (model.aiProblem ?? "").isEmpty ? -overhang : 0)
            if let problem = model.aiProblem, !problem.isEmpty {
                // As the planner wrote it: always an AIFailure sentence or one of the spec's (KB-22). Ink, never red.
                Text(problem)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
        // The button's words sit 24 below the rail; its 44 pt target reaches into that gap.
        .padding(.top, PilotSpace.xl - overhang)
    }

    // MARK: Footnote (3.1, spec (f2))

    private var footnote: some View {
        Text(TableText.footnote(model.household))
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.xxl)
    }
}

// MARK: - The rail's last card (3.6)

/// "More ideas": a DishCard-sized surface (164 x 124, radius 16) with the large plus, its label at +8 in 600 17/22.
/// While more are found it shows a spinner and "Finding more…" and cannot be pressed. Squeezes like a DishCard; with
/// Effects off it shades to surface 2 instead.
struct TonightMoreCard: View {
    let finding: Bool
    let action: () -> Void

    var body: some View {
        let label = finding ? TonightText.findingMore : TonightText.moreIdeas
        Button(action: action) {
            TonightMoreCardBody(finding: finding, label: label)
        }
        .buttonStyle(SqueezeOnPressStyle())
        .disabled(finding)
        .accessibilityLabel(Text(label))
    }
}

private struct TonightMoreCardBody: View {
    let finding: Bool
    let label: String
    @Environment(\.pilotPressed) private var pressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Effects.settingKey) private var effectsOn = true

    var body: some View {
        let full = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)),
                             color: pressed && !full ? PilotColor.surface2 : PilotColor.surface)
                if finding {
                    ProgressView().tint(PilotColor.ink)
                } else {
                    PilotSymbol(.plusLarge).foregroundStyle(PilotColor.ink)
                }
            }
            .frame(width: 164, height: 124)
            Text(label)
                .pilotText(.label)
                .foregroundStyle(PilotColor.ink)
                .lineLimit(2)
                .padding(.top, PilotSpace.s)
        }
        .frame(width: 164, alignment: .leading)
        .contentShape(Rectangle())
    }
}
