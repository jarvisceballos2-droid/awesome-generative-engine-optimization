// PilotKitchenViews.swift
// Kitchen Brain, direction "Pilot": the meter and the kitchen items of screen 07 (design-system.md 3.15).
// Package V0b.
//
//     KitchenItemColumn(name: "Kale", crop: kaleCrop, freshness: .today, useFirst: true)
//     PilotRail(spacing: PilotLayout.fridgeRailGap) { FridgeItem(name: "Eggs", crop: eggsCrop, count: "12") ... }
//     CupboardItem(name: "Chickpeas", motif: .chickpeas, count: "2 cans")
//     PilotMeter(value: 0.62)                       // scan progress: reads "62 percent"
//
// No haptics or sounds here. The meter's width rides `select` with full motion, the 150 ms fade under Reduce Motion
// with Effects on, and changes at once with Effects off (2.9, 2.14).
//
// Every kitchen item's picture is a KitchenItemPicture (motif-map.md 6): its scan crop, drawn by DishMediaView, which
// fills exactly the frame it is given and scales the crop down off the main thread (spec h6); with no crop (typed in,
// or the crop is missing: an empty UIImage), the motif the kitchen-item rule `DishMotif.forItem(named:)` finds for the
// item's name; with no motif, the `.pantry` ground with the item's category glyph. Never `DishMotif.forDish`.

import SwiftUI
import UIKit

// MARK: - 3.15 Freshness in Pilot terms

extension Freshness {
    /// 0.10 + 0.125 per day left, capped at 1; nil hides the meter (3.15). Named pilot* so it cannot clash with the
    /// app's own Freshness.label and isUseFirst.
    var pilotFraction: CGFloat? {
        switch self {
        case .expired: return 0
        case .today: return 0.10
        case let .soon(days), let .fresh(days): return min(1, 0.10 + 0.125 * CGFloat(max(0, days)))
        case .unknown: return nil
        }
    }

    /// Red for today and past its date, amber for 1 to 3 days, ink after that.
    /// Yolk: colour marks only the exception, so today and past its date are yolk and everything else is ink.
    var pilotFill: Color {
        if KBDesign.isYolk {
            switch self {
            case .expired, .today: return YolkPalette.yolk
            case .soon, .fresh, .unknown: return YolkPalette.ink
            }
        }
        switch self {
        case .expired, .today: return PilotColor.red
        case .soon: return PilotColor.soon
        case .fresh, .unknown: return PilotColor.ink
        }
    }

    /// The status line under the meter: strong (600 15/20 ink) when it needs doing now, meta (ink 2) otherwise.
    var pilotStatus: (text: String, strong: Bool)? {
        switch self {
        case .expired: return ("Past its date", true)
        case .today: return ("Use today", true)
        case let .soon(days), let .fresh(days): return (days == 1 ? "1 day left" : "\(days) days left", false)
        case .unknown: return nil
        }
    }
}

// MARK: - 3.15 Meters

/// The 6 pt bar (freshness, scan progress): a surface 2 capsule track and a capsule fill from the leading edge. Its
/// width rides `select` with full motion, the 150 ms fade under Reduce Motion with Effects on (2.14), and changes at
/// once with Effects off. Reads "62 percent".
struct PilotMeter: View {
    let value: CGFloat                // 0 ... 1
    var tint: Color = PilotColor.ink
    /// Yolk only: 5 cuts the bar into five 4 pt-gapped segments (the kitchen's freshness meters). 0 is one bar.
    var segments: Int = 0

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let v = min(1, max(0, value.isFinite ? value : 0))
        GeometryReader { geo in
            if KBDesign.isYolk {
                yolkBar(width: geo.size.width, value: v)
            } else {
                ZStack(alignment: .leading) {
                    Capsule().fill(PilotColor.surface2)
                    Capsule().fill(tint).frame(width: geo.size.width * v)
                }
            }
        }
        .frame(height: 6)
        .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion), value: v)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text("\(Int((v * 100).rounded())) percent"))
    }

    /// Yolk (yolk.css .meter): a hair track and a square fill; a yolk fill (the exception) shows at least one fifth.
    /// Segmented, the bar is masked into `segments` cells with a 4 pt gap after each; plain, its corners are 3.
    @ViewBuilder
    private func yolkBar(width w: CGFloat, value v: CGFloat) -> some View {
        let lit = tint == YolkPalette.yolk
        let fill = lit ? max(v, 0.2) : v
        let bar = ZStack(alignment: .leading) {
            Rectangle().fill(YolkPalette.hair)
            Rectangle().fill(tint).frame(width: w * fill)
        }
        if segments > 1 {
            let cell = w / CGFloat(segments)
            bar.mask {
                HStack(spacing: 0) {
                    ForEach(0..<segments, id: \.self) { _ in
                        Rectangle().frame(width: max(0, cell - 4)).padding(.trailing, min(4, cell))
                    }
                }
                .frame(width: w, alignment: .leading)
            }
        } else {
            bar.clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        }
    }
}

/// Hidden from VoiceOver: the status line under it says the same in words. Nothing at all for `.unknown`.
struct FreshnessMeter: View {
    let freshness: Freshness

    var body: some View {
        if let f = freshness.pilotFraction {
            PilotMeter(value: f, tint: freshness.pilotFill, segments: KBDesign.isYolk ? 5 : 0).accessibilityHidden(true)
        }
    }
}

// MARK: - 3.15 Kitchen items

/// 07 "Use the kale today." columns (three, gap 12): the crop full width x 96, radius 16, lit when it is the one to
/// use first; the name at +8, the meter at +8, the status at +4. Reads "Kale. Use today. Use first."
/// The picture takes the column's width whatever the crop's shape (ItemCropper keeps each item's own proportions), so
/// a wide salmon crop never pushes the row past the margins.
struct KitchenItemColumn: View {
    let name: String
    let media: DishMedia
    let freshness: Freshness
    var useFirst: Bool = false

    /// `.photo` for a scan crop, `.tile` for a drawn item (screens spec 6.1).
    init(name: String, media: DishMedia, freshness: Freshness, useFirst: Bool = false) {
        self.name = name
        self.media = media
        self.freshness = freshness
        self.useFirst = useFirst
    }

    /// A crop; an empty UIImage (no photo) shows the item's art (KitchenItemPicture).
    init(name: String, crop: UIImage, freshness: Freshness, useFirst: Bool = false) {
        self.init(name: name, media: .photo(crop), freshness: freshness, useFirst: useFirst)
    }

    /// The crop: the photo; an empty UIImage for a tile.
    var crop: UIImage {
        if case let .photo(image, _) = media { return image }
        return UIImage()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            KitchenItemMedia(name: name, media: media, cornerRadius: PilotRadius.card)
                .frame(maxWidth: .infinity)
                .frame(height: 96)
                .pilotLit(useFirst)
            Text(name).pilotText(.label).lineLimit(2).padding(.top, 8)
            FreshnessMeter(freshness: freshness).padding(.top, 8)
            if let s = freshness.pilotStatus {
                Text(s.text).pilotText(s.strong ? .metaStrong : .meta)
                    .foregroundStyle(s.strong ? PilotColor.ink : PilotColor.ink2)
                    .padding(.top, 4)
            }
        }
        .foregroundStyle(PilotColor.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spokenLabel))
    }

    private var spokenLabel: String {
        [name, freshness.pilotStatus?.text, useFirst ? "Use first" : nil]
            .compactMap { $0 }
            .map(pilotSentence)
            .joined(separator: " ")
    }
}

/// 07 "Also in the fridge": an 80 x 64 crop (radius 12), an optional small count tag at leading 4, bottom 4, and the
/// name 6 below in 400 15/18, one line, which may run 8 pt past each side of the crop. Reads "Eggs, 12".
/// With no crop (an empty UIImage) the same 80 x 64 frame shows the item's art (motif-map.md 6).
struct FridgeItem: View {
    let name: String
    let media: DishMedia
    var count: String? = nil

    /// `.photo` for a scan crop, `.tile` for a drawn item (screens spec 6.1).
    init(name: String, media: DishMedia, count: String? = nil) {
        self.name = name
        self.media = media
        self.count = count
    }

    /// A crop; an empty UIImage (no photo) shows the item's art (KitchenItemPicture).
    init(name: String, crop: UIImage, count: String? = nil) {
        self.init(name: name, media: .photo(crop), count: count)
    }

    /// The crop: the photo; an empty UIImage for a tile.
    var crop: UIImage {
        if case let .photo(image, _) = media { return image }
        return UIImage()
    }

    var body: some View {
        VStack(spacing: 6) {
            KitchenItemMedia(name: name, media: media, cornerRadius: PilotRadius.small)
                .frame(width: 80, height: 64)
                .overlay(alignment: .bottomLeading) { if let count { PhotoTag(count, size: .small).padding(4) } }
            // 88 wide, not 96: tiles sit about 11 apart, so two long names 96 wide would run into each other. A long
            // name ("Raspberry jam") shrinks, to 0.8 at most, before it is cut, as 07 shows every name in full.
            Text(name).pilotText(.caption).foregroundStyle(PilotColor.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 88)
        }
        .frame(width: 80)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(count.map { "\(name), \($0)" } ?? name))
    }
}

/// 07 cupboard: an 80 x 80 tile (radius 12) in the motif's own tint, the small count tag, the name as for the fridge
/// item. Reads "Chickpeas, 2 cans".
/// DECISION (motif-map.md section 6, which replaces design-system 3.15's `forDish(title:)` on `.pantry`): the tile is
/// the caller's `motif`, else the one `DishMotif.forItem(named:)` finds for the name ("Canned tomatoes": tomato), else
/// the plain `.pantry` ground with the item's category glyph (24 pt, ink 2), so "Pickles" never draws a food it is not.
struct CupboardItem: View {
    let name: String
    var motif: DishMotif? = nil
    var count: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            KitchenItemPicture(name: name, motif: motif, cornerRadius: PilotRadius.small)
                .frame(width: 80, height: 80)
                .overlay(alignment: .bottomLeading) { if let count { PhotoTag(count, size: .small).padding(4) } }
            // 88 wide, not 96: tiles sit about 11 apart, so two long names 96 wide would run into each other. A long
            // name ("Raspberry jam") shrinks, to 0.8 at most, before it is cut, as 07 shows every name in full.
            Text(name).pilotText(.caption).foregroundStyle(PilotColor.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 88)
        }
        .frame(width: 80)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(count.map { "\(name), \($0)" } ?? name))
    }
}

// MARK: - Kitchen item pictures (motif-map.md 6)

/// What a kitchen item's picture shows: its scan crop when it has one; else the caller's motif, else the drawn food
/// the kitchen-item rule finds in its name (`DishMotif.forItem(named:)`: pass 1 then pass 2, no guard, no fallback);
/// else `.glyph`, the `.pantry` ground with the item's category glyph. Never `DishMotif.forDish`: its fallback always
/// draws something, so "Pickles" or "Olive oil" would show a food they are not. Foundation only (the Linux suite).
enum KitchenItemArt: Equatable {
    case crop
    case motif(DishMotif)
    case glyph

    static func choose(cropSize: CGSize?, motif: DishMotif?, name: String) -> KitchenItemArt {
        if let size = cropSize, hasPixels(size) { return .crop }
        if let found = motif ?? DishMotif.forItem(named: name) { return .motif(found) }
        return .glyph
    }

    /// A crop counts only when it has pixels: an empty `UIImage()` (a typed-in item, a crop that failed) is no crop.
    static func hasPixels(_ size: CGSize) -> Bool {
        size.width.isFinite && size.height.isFinite && size.width >= 1 && size.height >= 1
    }
}

/// A kitchen item's picture (KitchenItemArt), filling exactly the frame it is offered, whatever the crop's shape. The
/// crop goes through DishMediaView, which clips it to the corners and scales it down off the main thread (spec h6);
/// the motif is a DishTile in the motif's own tint. Hidden from VoiceOver: the item's own label says what it is.
struct KitchenItemPicture: View {
    let name: String
    var crop: UIImage? = nil
    var motif: DishMotif? = nil
    var cornerRadius: CGFloat = PilotRadius.small

    var body: some View {
        switch KitchenItemArt.choose(cropSize: crop?.size, motif: motif, name: name) {
        case .crop:
            if let crop {
                DishMediaView(.photo(crop, focus: UnitPoint(x: 0.5, y: 0.5)), cornerRadius: cornerRadius)
            }
        case let .motif(found):
            DishTile(found, cornerRadius: cornerRadius)
        case .glyph:
            KitchenGlyphTile(symbol: CategoryGuesser.guess(name).symbol, cornerRadius: cornerRadius)
        }
    }
}

/// The media of a use-first column or a fridge item (screens spec 6.1): a photo with pixels and a tile go through
/// DishMediaView as given; a photo with no pixels (an empty UIImage) is no photo, so the item's art shows instead
/// (KitchenItemPicture: its motif, else its category glyph).
private struct KitchenItemMedia: View {
    let name: String
    let media: DishMedia
    let cornerRadius: CGFloat

    var body: some View {
        switch media {
        case let .photo(image, _) where !KitchenItemArt.hasPixels(image.size):
            KitchenItemPicture(name: name, crop: nil, cornerRadius: cornerRadius)
        case .photo, .tile:
            DishMediaView(media, cornerRadius: cornerRadius)
        }
    }
}

/// The `.pantry` ground (#F5F5F5) with a category glyph centred, 24 pt in ink 2: a kitchen item with no motif.
private struct KitchenGlyphTile: View {
    let symbol: String
    let cornerRadius: CGFloat

    var body: some View {
        ZStack {
            PilotRadius.shape(cornerRadius).fill(DishTint.pantry.background)
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(PilotColor.ink2)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Segment bar (CEO round: Kitchen's Fridge · Freezer · Pantry)

/// One row of equal segments on a surface capsule, 48 tall: the selected one is an ink capsule with white words, as a
/// chip that is on. Each segment can carry a count after its title ("Fridge 12"). One selection haptic a change; the
/// ink capsule slides with full motion, fades under Reduce Motion, and jumps with Effects off.
///
///     PilotSegmentBar(segments: places.map { .init(value: $0, title: $0.title, count: n[$0], spoken: "...") },
///                     selection: $place)
struct PilotSegmentBar<Value: Hashable>: View {
    struct Segment: Identifiable {
        let value: Value
        let title: String
        var count: Int? = nil
        /// VoiceOver's label, like "Fridge, 12 things".
        var spoken: String? = nil
        var id: Value { value }
    }

    let segments: [Segment]
    @Binding var selection: Value

    @Namespace private var space
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: PilotSpace.xs) {
            ForEach(segments) { segment in
                button(segment)
            }
        }
        .padding(PilotSpace.xs)
        .background(trackShape.fill(PilotColor.surface))
        .sensoryFeedback(trigger: selection) { _, _ in Effects.feedback(.selection) }
        .accessibilityElement(children: .contain)
    }

    private var yolk: Bool { KBDesign.isYolk }
    /// Pilot: capsules. Yolk: a radius-14 track and radius-11 segments (yolk.css .segments, .seg).
    private var trackShape: AnyShape { yolk ? AnyShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) : AnyShape(Capsule()) }
    private var segmentShape: AnyShape { yolk ? AnyShape(RoundedRectangle(cornerRadius: 11, style: .continuous)) : AnyShape(Capsule()) }

    private func button(_ segment: Segment) -> some View {
        let on = segment.value == selection
        return Button {
            withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
                selection = segment.value
            }
        } label: {
            HStack(spacing: PilotSpace.s6) {
                Text(segment.title)
                    .pilotText(on && !yolk ? .tag : .chip)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let count = segment.count {
                    Text("\(count)")
                        .pilotText(.meta)
                        .monospacedDigit()
                        .foregroundStyle(on ? (yolk ? YolkPalette.onYolk : PilotColor.onInk.opacity(0.72)) : PilotColor.ink2)
                }
            }
            .foregroundStyle(on ? (yolk ? YolkPalette.onYolk : PilotColor.onInk) : PilotColor.ink)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background {
                if on {
                    if yolk {
                        YolkSelectedFace(shape: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .matchedGeometryEffect(id: "pilotSegment", in: space)
                    } else {
                        Capsule()
                            .fill(PilotColor.ink)
                            .matchedGeometryEffect(id: "pilotSegment", in: space)
                    }
                }
            }
            .contentShape(segmentShape)
        }
        .buttonStyle(PilotStillPressStyle())
        .accessibilityLabel(Text(segment.spoken ?? segment.title))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Freshness words (CEO round: Kitchen's list rows)

/// A list row's freshness at its trailing edge: a 6 pt dot in the meter's colour, then the status words ("Use today",
/// "3 days left"), strong when it needs doing now. Nothing for an item with no date. The row reads the words itself,
/// so this is hidden from VoiceOver.
struct FreshnessWords: View {
    let freshness: Freshness

    var body: some View {
        if let status = freshness.pilotStatus {
            HStack(spacing: PilotSpace.s6) {
                Circle()
                    .fill(freshness.pilotFill)
                    .frame(width: 6, height: 6)
                Text(status.text)
                    .pilotText(status.strong ? .metaStrong : .meta)
                    .foregroundStyle(status.strong ? PilotColor.ink : PilotColor.ink2)
                    .lineLimit(1)
            }
            .accessibilityHidden(true)
        }
    }
}
