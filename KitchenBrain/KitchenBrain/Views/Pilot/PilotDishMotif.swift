// PilotDishMotif.swift
// Kitchen Brain, direction "Pilot": what a photo-less dish tile is made of (design-system.md 1.6 and 3.13).
// Package V0a. Code: handoff/pilot/Theme.swift.txt "Dish tiles"; its names and signatures are kept exactly. The 13
// motifs of handoff/pilot/motifs-extra (section 6, "the complete DishMotif") are added with exactly the tint, placement
// and layers that section gives them. All four types are internal value types of Sendable parts, so Swift infers
// Sendable for them (DishArt, which is Sendable, holds them).
//   DishTint        the seven tile grounds and their deep inks
//   MotifPlacement  where the motif sits in its tile
//   MotifLayer      the cream, yolk and deep layer images
//   DishMotif       the 27 motifs (26 drawn foods and the cocotte, a covered pot, for a dish no row matches): tint,
//                   placement, layers, asset names, layer colours, emoji
// The rule that picks a dish's motif and tint (DishArt, `DishMotif.forDish`, `DishMotif.forItem`) is in
// DishMotifRules.swift. The views (DishMedia, DishMediaView, FocalImage, DishTile) are in DishTile.swift.
//
// Everything here except the colours is Foundation-only, so the Linux suite (eng/tests/V0a/run.sh motifs) compiles
// this file with DishMotifRules.swift. The colours sit behind `#if canImport(SwiftUI)` (and UIKit), which the app has.
//
// Adding a motif: a case here, its `tint`, `placement`, `layers` and `pilotEmoji`, its motif-<key>-<layer>
// imagesets, its guard row in DishMotifRules.swift (`DishArt.Rule.allows`), and its row in motif_keywords.json, from
// which DishMotifRules.swift's word tables are generated. The switches have no `default` except `layers`, so the
// compiler lists every place that needs the new case.

import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Tints

/// A tile's ground and the deep ink its motif is printed in (1.6). `.pantry` is never a dish's tint: it is the ground
/// of a kitchen item with no motif (motif-map.md 5 and 6).
enum DishTint: String, CaseIterable {
    case squash, salmon, bean, herb, tomato, grain, pantry

    private var hex: (background: UInt32, deep: UInt32) {
        switch self {
        case .squash: return (0xF2C46B, 0x5A3000)
        case .salmon: return (0xF5AD98, 0x5E2210)
        case .bean: return (0xDDB991, 0x4A1A12)
        case .herb: return (0xB8D69A, 0x1F4A1C)
        case .tomato: return (0xF2A0A6, 0x6E1410)
        case .grain: return (0xE1C688, 0x463A0A)
        case .pantry: return (0xF5F5F5, 0xE2E2E2)
        }
    }

    /// The ground as 0xRRGGBB, for code without SwiftUI (the Linux suite).
    var backgroundHex: UInt32 { hex.background }

    /// The deep ink as 0xRRGGBB.
    var deepHex: UInt32 { hex.deep }
}

#if canImport(SwiftUI) && canImport(UIKit)
extension DishTint {
    /// Tiles are pictures: the same in light and night. Under Yolk the ground is the pale food tint of the same family
    /// (YolkFoodTint), so a photo fades in over Yolk's paper, never over Pilot's rich tint.
    var background: Color {
        KBDesign.isYolk ? yolkTint.field : Color(uiColor: UIColor(pilotHex: hex.background))
    }
    var deep: Color { KBDesign.isYolk ? yolkTint.deep : Color(uiColor: UIColor(pilotHex: hex.deep)) }

    /// The Yolk food tint of the same family.
    var yolkTint: YolkFoodTint {
        switch self {
        case .squash: return .squash
        case .salmon: return .fish
        case .bean: return .legumes
        case .herb: return .greens
        case .tomato: return .tomato
        case .grain: return .grain
        case .pantry: return .pantry
        }
    }
}
#endif

// MARK: - Placement and layers

/// Where a motif sits in its tile: its 200-unit box has side k * min(h, 0.95 w), centred at (x * w, y * h).
struct MotifPlacement: Equatable {
    var x: CGFloat
    var y: CGFloat
    var k: CGFloat

    /// 05c: the motif moves left so the "From your fridge" tag and crop own the right side.
    static let heroWithCrop = MotifPlacement(x: 0.30, y: 0.58, k: 0.92)

    /// The square each layer image is drawn in. The images' 248-unit canvas is the 200 box plus a 24 margin.
    func layerFrame(in size: CGSize) -> CGRect {
        let side = k * min(size.height, 0.95 * size.width) * (248.0 / 200.0)
        return CGRect(x: x * size.width - side / 2, y: y * size.height - side / 2, width: side, height: side)
    }
}

/// Layers bottom to top, as the assets package stacks them.
enum MotifLayer: String, CaseIterable {
    case cream, yolk, deep
}

// MARK: - Motifs

enum DishMotif: String, CaseIterable {
    case beans, chickpeas, rice, tomato, pumpkin, kaddo, shakshuka, bandeja, noodles, dumplings, garlic, mushroom, avocado, lemon
    // motifs-extra: twelve more dishes and the fallback (the cocotte, a covered pot)
    case chicken, steak, fish, shrimp, egg, potato, bread, pancakes, greens, cheese, pasta, corn, cocotte

    /// The motif's own tint. A matched dish always has it; a dish that falls back to the cocotte takes its tint from
    /// the dish instead (motif-map.md 3.7, `DishArt.of`), and `forDish` keeps the cocotte's own squash.
    var tint: DishTint {
        switch self {
        case .beans, .bandeja, .garlic, .bread: return .bean
        case .chickpeas, .rice, .noodles, .egg, .potato: return .grain
        case .tomato, .shakshuka, .steak, .pasta: return .tomato
        case .pumpkin, .kaddo, .lemon, .pancakes, .cheese, .cocotte: return .squash
        case .dumplings, .mushroom, .avocado, .fish, .greens, .corn: return .herb
        case .chicken, .shrimp: return .salmon
        }
    }

    var placement: MotifPlacement {
        switch self {
        case .beans: return MotifPlacement(x: 0.66, y: 0.66, k: 1.05)
        case .chickpeas: return MotifPlacement(x: 0.70, y: 0.66, k: 0.95)
        case .rice: return MotifPlacement(x: 0.70, y: 0.64, k: 0.95)
        case .tomato: return MotifPlacement(x: 0.74, y: 0.68, k: 0.95)
        case .pumpkin: return MotifPlacement(x: 0.76, y: 0.74, k: 1.00)
        case .kaddo: return MotifPlacement(x: 0.68, y: 0.56, k: 1.00)
        case .shakshuka: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .bandeja: return MotifPlacement(x: 0.66, y: 0.64, k: 1.00)
        case .noodles: return MotifPlacement(x: 0.70, y: 0.64, k: 0.95)
        case .dumplings: return MotifPlacement(x: 0.68, y: 0.64, k: 1.00)
        case .garlic: return MotifPlacement(x: 0.72, y: 0.66, k: 0.95)
        case .mushroom: return MotifPlacement(x: 0.70, y: 0.66, k: 0.95)
        case .avocado: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .lemon: return MotifPlacement(x: 0.74, y: 0.70, k: 1.00)
        case .chicken: return MotifPlacement(x: 0.70, y: 0.62, k: 1.00)
        case .steak: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .fish: return MotifPlacement(x: 0.64, y: 0.64, k: 1.00)
        case .shrimp: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .egg: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .potato: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .bread: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .pancakes: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .greens: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .cheese: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .pasta: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .corn: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        case .cocotte: return MotifPlacement(x: 0.70, y: 0.66, k: 1.00)
        }
    }

    /// The layer images this motif has (assets package: motif-<key>-<layer>).
    var layers: [MotifLayer] {
        switch self {
        case .tomato, .pumpkin, .cocotte: return [.deep]
        case .shakshuka, .bandeja, .egg: return [.cream, .yolk, .deep]
        default: return [.cream, .deep]
        }
    }

    func assetName(_ layer: MotifLayer) -> String { "motif-\(rawValue)-\(layer.rawValue)" }

    /// One emoji per motif, for the vote burst on 06b (screens part 3: `o.dish.pilotEmoji`). Pumpkin and kaddo share
    /// the pumpkin, and steak and bandeja the cut of meat; chickpeas take the pea pod (there is no chickpea emoji),
    /// greens the broccoli its drawing shows, and the cocotte the pot of food.
    var pilotEmoji: String {
        switch self {
        case .tomato: return "\u{1F345}"     // tomato
        case .garlic: return "\u{1F9C4}"     // garlic
        case .rice: return "\u{1F35A}"       // cooked rice
        case .beans: return "\u{1FAD8}"      // beans
        case .noodles: return "\u{1F35C}"    // steaming bowl
        case .lemon: return "\u{1F34B}"      // lemon
        case .chickpeas: return "\u{1FADB}"  // pea pod
        case .mushroom: return "\u{1F344}"   // mushroom
        case .dumplings: return "\u{1F95F}"  // dumpling
        case .pumpkin, .kaddo: return "\u{1F383}" // jack-o-lantern
        case .avocado: return "\u{1F951}"    // avocado
        case .shakshuka: return "\u{1F373}"  // cooking (egg in a pan)
        case .bandeja, .steak: return "\u{1F969}" // cut of meat
        case .chicken: return "\u{1F357}"    // poultry leg
        case .fish: return "\u{1F41F}"       // fish
        case .shrimp: return "\u{1F990}"     // shrimp
        case .egg: return "\u{1F95A}"        // egg
        case .potato: return "\u{1F954}"     // potato
        case .bread: return "\u{1F35E}"      // bread
        case .pancakes: return "\u{1F95E}"   // pancakes
        case .greens: return "\u{1F966}"     // broccoli
        case .cheese: return "\u{1F9C0}"     // cheese wedge
        case .pasta: return "\u{1F35D}"      // spaghetti
        case .corn: return "\u{1F33D}"       // ear of corn
        case .cocotte: return "\u{1F372}"    // pot of food
        }
    }
}

#if canImport(SwiftUI)
extension DishMotif {
    func color(for layer: MotifLayer, tint: DishTint) -> Color {
        switch layer {
        case .cream: return PilotColor.cream
        case .yolk: return PilotColor.yolk
        case .deep: return tint.deep
        }
    }
}
#endif
