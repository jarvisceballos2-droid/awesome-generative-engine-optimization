// PilotKitchenViews.swift
// Kitchen Brain, direction "Pilot": the meter and the kitchen items of screen 07 (design-system.md 3.15).
// Package V0b.
//
//     KitchenItemColumn(name: "Kale", crop: kaleCrop, freshness: .today, useFirst: true)
//     PilotRail(spacing: PilotLayout.fridgeRailGap) { FridgeItem(name: "Eggs", crop: eggsCrop, count: "12") ... }
//     CupboardItem(name: "Chickpeas", motif: .chickpeas, count: "2 cans")
//     PilotMeter(value: 0.62)                       // scan progress: reads "62 percent"
//
// No haptics or sounds here. The meter's width rides `select` with full motion and changes at once otherwise (2.9).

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
    var pilotFill: Color {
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
/// width rides `select` with full motion. Reads "62 percent".
struct PilotMeter: View {
    let value: CGFloat                // 0 ... 1
    var tint: Color = PilotColor.ink

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let v = min(1, max(0, value))
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(PilotColor.surface2)
                Capsule().fill(tint).frame(width: geo.size.width * v)
            }
        }
        .frame(height: 6)
        .animation(PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) ? PilotMotion.select : nil, value: v)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text("\(Int((v * 100).rounded())) percent"))
    }
}

/// Hidden from VoiceOver: the status line under it says the same in words. Nothing at all for `.unknown`.
struct FreshnessMeter: View {
    let freshness: Freshness

    var body: some View {
        if let f = freshness.pilotFraction {
            PilotMeter(value: f, tint: freshness.pilotFill).accessibilityHidden(true)
        }
    }
}

// MARK: - 3.15 Kitchen items

/// 07 "Use the kale today." columns (three, gap 12): the crop full width x 96, radius 16, lit when it is the one to
/// use first; the name at +8, the meter at +8, the status at +4. Reads "Kale. Use today. Use first."
struct KitchenItemColumn: View {
    let name: String
    let crop: UIImage
    let freshness: Freshness
    var useFirst: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(uiImage: crop).resizable().scaledToFill()
                .frame(maxWidth: .infinity).frame(height: 96)
                .clipShape(PilotRadius.shape(PilotRadius.card))
                .pilotLit(useFirst)
                .accessibilityIgnoresInvertColors()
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
struct FridgeItem: View {
    let name: String
    let crop: UIImage
    var count: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            Image(uiImage: crop).resizable().scaledToFill()
                .frame(width: 80, height: 64)
                .clipShape(PilotRadius.shape(PilotRadius.small))
                .overlay(alignment: .bottomLeading) { if let count { PhotoTag(count, size: .small).padding(4) } }
                .accessibilityIgnoresInvertColors()
            Text(name).pilotText(.caption).foregroundStyle(PilotColor.ink).lineLimit(1).frame(width: 96)
        }
        .frame(width: 80)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(count.map { "\(name), \($0)" } ?? name))
    }
}

/// 07 cupboard: an 80 x 80 tile (radius 12) in the motif's own tint, the small count tag, the name as for the fridge
/// item. Reads "Chickpeas, 2 cans".
/// DECISION (motif-map.md section 6, which replaces design-system 3.15's `forDish(title:)` on `.pantry`): with no
/// motif the tile is the plain `.pantry` ground with the item's category glyph (24 pt, ink 2), so "Pickles" never
/// draws chickpeas. Callers pass the item's motif when the kitchen-item rule finds one.
struct CupboardItem: View {
    let name: String
    var motif: DishMotif? = nil
    var count: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            tile
                .frame(width: 80, height: 80)
                .overlay(alignment: .bottomLeading) { if let count { PhotoTag(count, size: .small).padding(4) } }
            Text(name).pilotText(.caption).foregroundStyle(PilotColor.ink).lineLimit(1).frame(width: 96)
        }
        .frame(width: 80)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(count.map { "\(name), \($0)" } ?? name))
    }

    @ViewBuilder private var tile: some View {
        if let motif {
            DishTile(motif, cornerRadius: PilotRadius.small)
        } else {
            CupboardGlyphTile(symbol: CategoryGuesser.guess(name).symbol)
        }
    }
}

/// The `.pantry` ground with a category glyph: the tile of a kitchen item that has no motif (motif-map.md 6).
private struct CupboardGlyphTile: View {
    let symbol: String

    var body: some View {
        ZStack {
            PilotRadius.shape(PilotRadius.small).fill(DishTint.pantry.background)
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(PilotColor.ink2)
        }
        .accessibilityHidden(true)
    }
}
