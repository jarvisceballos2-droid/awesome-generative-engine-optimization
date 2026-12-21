// ScanResults.swift
// Kitchen Brain, direction "Pilot": found items (screens spec 7.4, spec (h5) step 8, (f7), (h6), KB-13). Package V2.
//
// At 300: the head, the meta, the crop rail and the key "Add <n> to Kitchen". Opened up (the spec's `.large`): the
// mode choice and one row per item. The sample fridge opens up straight away, with its banner first. The boxes on
// the photo are here too (ScanPhotoBoxes).
//
// CEO round (package SCAN): this is the confirm step. Every answer opens up straight away; each row shows the brand
// and type, and items the AI was unsure of say "Check this" until the cook opens them. "Add something it missed"
// adds a row. The photos' advice ("Turn on a light next time") sits above the list.

import SwiftUI
import UIKit

// MARK: - The found panel

/// 7.4. `height` is the panel's height inside the safe area; a drag on its top or the grabber moves it between
/// `compact` and `large`.
struct ScanResultsPanel: View {
    let session: ScanSession
    let metrics: ScanMetrics
    let onAdd: () -> Void
    /// "Sous" round: add, then ask Sous what to make from it; nil hides the button (no router, or the sample).
    var onAddAndAsk: (() -> Void)? = nil

    @GestureState private var drag: CGFloat = 0
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var restHeight: CGFloat { session.showsAllItems ? metrics.largeInside : metrics.compactInside }
    private var height: CGFloat {
        min(metrics.largeInside, max(metrics.compactInside, restHeight - drag))
    }
    private var motion: Animation? {
        PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }
    /// Opened up, or at the largest type sizes (where the compact panel cannot hold its head and rail).
    private var listScrolls: Bool { session.showsAllItems || metrics.isCompactTooSmall }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                ScanFoundList(session: session)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDisabled(!listScrolls)
            // At rest the whole panel can be dragged up; while the list scrolls, only the grabber strip resizes it.
            .simultaneousGesture(dragToResize, including: listScrolls ? .subviews : .all)
            PinnedFooter {
                VStack(spacing: PilotSpace.xs) {
                    Button(ScanText.addKey(session.includedCount), action: onAdd)
                        .buttonStyle(.pilotKey(loading: session.isSaving))
                        .disabled(session.includedCount == 0)
                    if let onAddAndAsk, !session.isSample {
                        Button(ScanText.askSous, action: onAddAndAsk)
                            .buttonStyle(.pilotQuiet())
                            .disabled(session.includedCount == 0 || session.isSaving)
                    }
                }
            }
        }
        .frame(height: height)
        .background(alignment: .top) { ScanPanelBackground() }
        .overlay(alignment: .top) {
            ScanGrabber(isOpen: session.showsAllItems, toggle: { toggle() })
                .gesture(dragToResize)
        }
        .animation(motion, value: session.showsAllItems)
        .accessibilityAction(named: Text(session.showsAllItems ? ScanText.showFewer : ScanText.showAll)) { toggle() }
    }

    /// Up opens, down closes. Only a mostly vertical drag counts, so the crop rail still scrolls sideways.
    private var dragToResize: some Gesture {
        DragGesture(minimumDistance: PilotSpace.s)
            .updating($drag) { value, state, _ in
                guard ScanResultsPanel.isVertical(value.translation) else { return }
                state = value.translation.height
            }
            .onEnded { value in
                guard ScanResultsPanel.isVertical(value.translation) else { return }
                let moved = value.predictedEndTranslation.height
                guard abs(moved) >= PilotSpace.xl else { return }
                let open = moved < 0
                guard open != session.showsAllItems else { return }
                withAnimation(motion) { session.showsAllItems = open }
            }
    }

    nonisolated private static func isVertical(_ translation: CGSize) -> Bool {
        abs(translation.height) > abs(translation.width)
    }

    private func toggle() {
        withAnimation(motion) { session.showsAllItems.toggle() }
    }
}

private extension ScanMetrics {
    /// At the largest type the compact panel cannot hold its head and rail, so it scrolls.
    var isCompactTooSmall: Bool { compact > Self.compactHeight }
}

/// The system sheet's drag indicator, for the found panel's two heights (7.4 `[.height(300), .large]`): 36 x 5,
/// 5 from the top, in a strip the panel's width and 44 tall (design-system: targets at least 44). The strip lies over
/// the list's 24 pt top padding and the top of the head, which take no taps. A tap toggles; VoiceOver reads "Show all
/// items".
private struct ScanGrabber: View {
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Capsule()
                .fill(PilotColor.clearGlyph)
                .frame(width: 36, height: 5)
                .padding(.top, 5)
                .frame(maxWidth: .infinity, minHeight: PilotLayout.minTarget, alignment: .top)
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityLabel(Text(isOpen ? ScanText.showFewer : ScanText.showAll))
    }
}

/// The panel's scrolling content.
private struct ScanFoundList: View {
    let session: ScanSession

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if session.isSample {
                ScanSampleBanner()
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.bottom, PilotSpace.l)
            }
            ScanPanelHead(head: ScanText.foundHead(session.items.count),
                          meta: ScanText.confirmMeta(toCheck: session.toCheckCount))
                .padding(.horizontal, PilotLayout.margin)
            if let coaching = session.coaching {
                ScanCoachingNote(text: coaching)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.m)
            }
            // The crops start 16 under the meta; the rail is 2 taller on each side for the touch.
            ScanCropRail(session: session)
                .padding(.top, PilotSpace.l - ScanCropRail.overhang)
                .padding(.bottom, -ScanCropRail.overhang)
            if session.showsAllItems {
                // DECISION (V2): the sample has no mode choice. It only adds names the kitchen does not have yet
                // (ScanSampleRule), so both chips would do the same; its rows take the choice's place, 20 under the
                // crops.
                if !session.isSample {
                    ScanModeChoice(session: session)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.top, PilotSpace.margin)
                }
                ScanItemList(session: session)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, session.isSample ? PilotSpace.margin : PilotSpace.l)
                Button {
                    session.addMissed()
                } label: {
                    Label {
                        Text(ScanText.addMissed)
                    } icon: {
                        PilotSymbol(.plus)
                    }
                }
                .buttonStyle(.pilotQuiet())
                .padding(.horizontal, PilotLayout.margin - ScanMetrics.quietInset)
                .padding(.top, PilotSpace.s)
            }
        }
        .padding(.top, PilotSpace.xl)
        .padding(.bottom, PilotSpace.l)
    }
}

/// The photos' (or a video's) advice after the scan (the AI's tip, or "too dark"): meta in ink on the surface with a light glyph,
/// like the sample banner.
private struct ScanCoachingNote: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s) {
            Image(systemName: "lightbulb")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(PilotColor.ink2)
                .accessibilityHidden(true)
            Text(text)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, PilotSpace.s10)
        .padding(.horizontal, PilotSpace.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PilotRadius.shape(PilotRadius.small).fill(PilotColor.surface))
        .accessibilityElement(children: .combine)
    }
}

/// "Check this": a small amber dot and the words, under a row the AI was unsure of.
struct ScanCheckFlag: View {
    var body: some View {
        HStack(spacing: PilotSpace.xs) {
            Circle()
                .fill(PilotColor.soon)
                .frame(width: 6, height: 6)
            Text(ScanText.checkThis)
                .pilotText(.tagSmall)
                .foregroundStyle(PilotColor.ink)
        }
        .accessibilityHidden(true)
    }
}

/// "Sample items, not from your photo." (KB-01): meta in ink on the surface, radius 12, padding 10 12.
private struct ScanSampleBanner: View {
    var body: some View {
        Text(ScanText.sampleBanner)
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, PilotSpace.s10)
            .padding(.horizontal, PilotSpace.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PilotRadius.shape(PilotRadius.small).fill(PilotColor.surface))
    }
}

// MARK: - The crop rail

/// One 40 pt crop per included item, radius 10, 8 apart, in a single line. A tap leaves the item out.
private struct ScanCropRail: View {
    let session: ScanSession

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PilotRail(spacing: PilotSpace.s) {
            ForEach(session.items.filter(\.include)) { item in
                Button {
                    withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
                        session.toggle(item.id)
                    }
                } label: {
                    // 40 pt crops 8 apart, in a 44 pt tall rail; the touch reaches 2 pt past each side, so the
                    // target is 44 x 44.
                    ScanItemMedia(name: item.name, category: item.foodCategory, crop: session.crops[item.id])
                        .frame(width: ScanItemMedia.railSide, height: ScanItemMedia.railSide)
                        .frame(height: PilotLayout.minTarget)
                        .contentShape(Rectangle().inset(by: -ScanCropRail.overhang))
                }
                .buttonStyle(DimOnPressStyle())
                .accessibilityLabel(Text(item.name))
                .accessibilityHint(Text(ScanText.leaveOutHint))
            }
        }
        .frame(height: PilotLayout.minTarget)
    }

    /// How far the 44 pt target reaches past a 40 pt crop on each side.
    static let overhang: CGFloat = (PilotLayout.minTarget - ScanItemMedia.railSide) / 2
}

// MARK: - The mode choice (KB-13)

/// "Add to what's there" / "Replace amounts", with what each does in ink 2 at +6.
private struct ScanModeChoice: View {
    let session: ScanSession

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PilotSpace.s) { chips }
                VStack(alignment: .leading, spacing: PilotSpace.s) { chips }
            }
            Text(session.mode == .replace ? ScanText.replaceModeMeta : ScanText.addModeMeta)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var chips: some View {
        PilotChip(ScanText.addMode, isOn: session.mode == .add) { session.mode = .add }
        PilotChip(ScanText.replaceMode, isOn: session.mode == .replace) { session.mode = .replace }
    }
}

// MARK: - The rows

private struct ScanItemList: View {
    let session: ScanSession

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LazyVStack(alignment: .leading, spacing: PilotSpace.s) {
            ForEach(session.items) { item in
                ScanItemRow(
                    item: item,
                    crop: session.crops[item.id],
                    needsCheck: session.needsCheck(item),
                    onEdit: { session.edit(item.id) },
                    onToggle: {
                        withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn,
                                                        reduceMotion: reduceMotion)) {
                            session.toggle(item.id)
                        }
                    }
                )
            }
        }
    }
}

/// 64 tall: media 44 (the crop, else the item tile), the name (600 17/22) and the detail line in ink 2; the trailing
/// check in a 44 pt button. A tap on the name opens the small editor (KB-13).
private struct ScanItemRow: View {
    let item: ScannedItem
    let crop: UIImage?
    /// CEO round: the AI was unsure and the cook has not looked yet.
    var needsCheck = false
    let onEdit: () -> Void
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: PilotSpace.s) {
            Button(action: onEdit) {
                HStack(spacing: PilotSpace.m) {
                    ScanItemMedia(name: item.name, category: item.foodCategory, crop: crop)
                        .frame(width: ScanItemMedia.rowSide, height: ScanItemMedia.rowSide)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.name)
                            .pilotText(.label)
                            .foregroundStyle(item.include ? PilotColor.ink : PilotColor.ink2)
                            .lineLimit(2)
                        // CEO round: the brand and type ("Tillamook · Medium cheddar") when there is one; the
                        // editor still offers to add them.
                        if !item.brandLine.isEmpty {
                            Text(item.brandLine)
                                .pilotText(.meta)
                                .foregroundStyle(PilotColor.ink)
                                .lineLimit(2)
                        }
                        // Wraps only after a dot, so "Dairy & Eggs" never splits.
                        Text(ScanText.lineBreakingBetweenParts(item.detailLine))
                            .pilotText(.meta)
                            .foregroundStyle(PilotColor.ink2)
                            .lineLimit(2)
                        if needsCheck {
                            ScanCheckFlag()
                                .padding(.top, PilotSpace.xs)
                        }
                    }
                    .padding(.vertical, PilotSpace.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: ScanItemRow.height)
                .contentShape(Rectangle())
            }
            .buttonStyle(DimOnPressStyle())
            .accessibilityLabel(Text(spokenLabel))
            .accessibilityHint(Text(needsCheck ? ScanText.checkHint : ScanText.editHint))

            Button(action: onToggle) {
                ScanIncludeMark(isOn: item.include)
                    .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(DimOnPressStyle())
            .accessibilityLabel(Text(item.name))
            .accessibilityValue(Text(item.include ? ScanText.included : ScanText.leftOut))
            .accessibilityAddTraits(item.include ? .isSelected : [])
        }
    }

    static let height: CGFloat = 64

    /// "Hot sauce. Check this. 1 bottle. Keeps for months. Pantry Staples." with the brand and type when known.
    private var spokenLabel: String {
        let detail = [item.brandLine, needsCheck ? ScanText.checkThis : "", item.detailLine]
            .filter { !$0.isEmpty }
            .joined(separator: " \u{00B7} ")
        return ScanText.spoken(name: item.name, detail: detail)
    }
}

/// The row's check: `SelectionCheck` when in; when left out, the same 24 pt circle as a 2 pt ring in the line grey.
/// Yolk: the list tick (`YolkTick`), a yolk rounded square with an ink ring and check.
struct ScanIncludeMark: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            if KBDesign.isYolk {
                YolkTick(isOn: isOn)
            } else if isOn {
                SelectionCheck().transition(.opacity)
            } else {
                Circle()
                    .strokeBorder(PilotColor.line, lineWidth: PilotLine.ring)
                    .frame(width: 24, height: 24)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Item media

/// An item's crop, else its tile (motif-map.md section 6). The crop arrives from scale 0.7 and opacity 0 on
/// `photoGrow` (design-system 2.9); a fade under Reduce Motion; at once with Effects off.
struct ScanItemMedia: View {
    let name: String
    let category: FoodCategory
    let crop: UIImage?

    static let railSide: CGFloat = 40
    static let rowSide: CGFloat = 44

    private var arrival: AnyTransition {
        reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.7).combined(with: AnyTransition.opacity)
    }

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The tile and the crop both take exactly the frame the caller gives (40, 44 or 52): the crop fills that square
        // and is clipped to it. (In a ZStack the filled crop set the stack's size, so wide crops spilled over their
        // neighbours in the rail.)
        Color.clear
            .overlay { ScanItemTile(name: name, category: category) }
            .overlay {
                if let crop {
                    Image(uiImage: crop)
                        .resizable()
                        .scaledToFill()
                        .transition(arrival)
                        .accessibilityIgnoresInvertColors()
                }
            }
            .clipShape(PilotRadius.shape(PilotRadius.thumb))
            .animation(PilotMotion.gated(PilotMotion.photoGrow, effectsOn: effectsOn, reduceMotion: reduceMotion),
                       value: crop != nil)
            .accessibilityHidden(true)
    }
}

/// The item tile of motif-map.md section 6: `DishTile(motif)` when the kitchen-item rule finds one, else the
/// `.pantry` ground with the item's category glyph (24 pt, ink 2). Kitchen can use it for rows with no crop.
struct ScanItemTile: View {
    let name: String
    let category: FoodCategory
    var cornerRadius: CGFloat = PilotRadius.thumb

    var body: some View {
        if let motif = DishMotif.forItem(named: name) {
            DishTile(motif, cornerRadius: cornerRadius)
        } else {
            ZStack {
                PilotRadius.shape(cornerRadius).fill(DishTint.pantry.background)
                Image(systemName: category.symbol)
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(PilotColor.ink2)
            }
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Boxes on the photo

/// 7.4: a 2 pt white rounded rectangle (radius 16) around each included item that has a `cropRect`, up to 8, with
/// its `PhotoTag(name)`. Every box is drawn first and every tag over all of them, so no box line crosses a tag; each
/// tag sits 8 below its box where that covers no other box, else just inside its box's top edge, above it, beside
/// it or inside its bottom edge (`ScanGeometry.tagFrames`). Hidden from VoiceOver: the list says the same. `frame`
/// is the photo's frame; `visibleBottom` is where the panel starts and `visibleTop` where the status bar ends, in the
/// same coordinates; tags keep off `keepClear` (the close button).
struct ScanPhotoBoxes: View {
    let items: [ScannedItem]
    let imageSize: CGSize
    let frame: CGSize
    let visibleBottom: CGFloat
    var visibleTop: CGFloat = 0
    var keepClear: [CGRect] = []

    var body: some View {
        let drawn = boxes
        ZStack(alignment: .topLeading) {
            ForEach(drawn) { box in
                PilotRadius.shape(PilotRadius.card)
                    .strokeBorder(PilotColor.onInk, lineWidth: PilotLine.ring)
                    .frame(width: box.rect.width, height: box.rect.height)
                    .position(x: box.rect.midX, y: box.rect.midY)
            }
            ScanTagLayout(boxes: drawn.map(\.rect), visibleTop: visibleTop, visibleBottom: visibleBottom,
                          keepClear: keepClear) {
                ForEach(drawn) { box in
                    PhotoTag(box.name)
                }
            }
        }
        .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Box: Identifiable {
        let id: UUID
        let name: String
        let rect: CGRect
    }

    private var boxes: [Box] {
        let visible = CGRect(x: 0, y: 0, width: frame.width, height: min(frame.height, visibleBottom))
        let drawn = items.compactMap { item -> Box? in
            guard item.include, let unit = item.cropRect else { return nil }
            let rect = ScanGeometry.boxRect(unit: unit, imageSize: imageSize, in: frame)
            guard ScanGeometry.visiblePart(of: rect, in: visible) != nil else { return nil }
            return Box(id: item.id, name: item.name, rect: rect)
        }
        return Array(drawn.prefix(ScanTiming.boxLimit))
    }
}

/// Places one tag per box (the subviews, in the order of `boxes`) at its own size where `ScanGeometry.tagFrames`
/// puts it: 8 inside the sides, between `visibleTop` and 8 above `visibleBottom`, off `keepClear`.
private struct ScanTagLayout: Layout {
    let boxes: [CGRect]
    let visibleTop: CGFloat
    let visibleBottom: CGFloat
    let keepClear: [CGRect]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let inset = PilotSpace.s
        let bottom = min(visibleBottom, bounds.height) - inset
        let area = CGRect(x: inset, y: visibleTop, width: max(0, bounds.width - 2 * inset),
                          height: max(0, bottom - visibleTop))
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let frames = ScanGeometry.tagFrames(boxes: boxes, sizes: sizes, area: area, keepClear: keepClear, gap: inset)
        for (index, tag) in subviews.enumerated() where index < frames.count {
            let spot = frames[index]
            tag.place(at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY), anchor: .topLeading,
                      proposal: ProposedViewSize(width: spot.width, height: spot.height))
        }
    }
}
