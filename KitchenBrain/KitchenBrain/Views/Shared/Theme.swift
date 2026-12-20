import SwiftUI
import UIKit

/// The look the current screens share, now pointing at the Pilot tokens (Views/Pilot/PilotTheme.swift,
/// design-system.md 1.1 and 1.8): a white ground, #F5F5F5 cards, ink where the tomato accent was, and Figtree instead
/// of the system and serif fonts. Every name is kept so the screens compile unchanged until the Pilot screens
/// replace them.
enum Theme {
    /// Screen ground: Pilot canvas, white.
    static var bg: Color { PilotColor.canvas }
    /// Cards, chips, round buttons and fields: Pilot surface, #F5F5F5.
    static var card: Color { PilotColor.surface }
    static var ink: Color { PilotColor.ink }
    static var inkSecondary: Color { PilotColor.ink2 }
    /// Pilot has no third text colour; ink 2 keeps the old tertiary text readable (4.89:1 on surface).
    static var inkTertiary: Color { PilotColor.ink2 }
    static var line: Color { PilotColor.hair }

    /// Fill for keys and checks (white on it): ink, as Pilot's black key.
    static var accent: Color { PilotColor.ink }
    /// Emphasised small text: ink. Pilot never sets text in a colour.
    static var accentText: Color { PilotColor.ink }
    /// Soft fills on cards (icon circles, the budget ring's track): surface 2, #EBEBEB.
    static var accentSoft: Color { PilotColor.surface2 }
    /// The over-budget ring: Pilot red, the one lit colour. Never text (Freshness.labelColor no longer uses it).
    static var expired: Color { PilotColor.red }

    static var avatarPeach: Color { PersonTint.honey.tint }
    static var avatarSage: Color { PersonTint.sage.tint }

    /// Screen titles ("Tonight"): Figtree 600, as Pilot's display and title styles. Scales with Dynamic Type.
    static func title(_ size: CGFloat = 34) -> Font {
        .pilot(KBDesign.isYolk ? .extraBold : .semibold, size: size, relativeTo: textStyle(forSize: size))
    }

    /// Dish names and other titles that were serif: Figtree 600 (700 when asked for bold or heavier, 400 when asked
    /// for light or thinner), as Pilot's card and dish titles. Scales with Dynamic Type.
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .pilot(face(for: weight), size: size, relativeTo: textStyle(forSize: size))
    }

    private static func face(for weight: Font.Weight) -> PilotFont.Face {
        if weight == .bold || weight == .heavy || weight == .black { return .bold }
        if weight == .light || weight == .thin || weight == .ultraLight { return .regular }
        return .semibold
    }

    /// The Dynamic Type style whose default size is nearest below `size`, so a title scales like its system peer.
    private static func textStyle(forSize size: CGFloat) -> Font.TextStyle {
        switch size {
        case 34...: return .largeTitle
        case 28..<34: return .title
        case 22..<28: return .title2
        case 20..<22: return .title3
        case 17..<20: return .body
        case 16..<17: return .callout
        case 15..<16: return .subheadline
        case 13..<15: return .footnote
        case 12..<13: return .caption
        default: return .caption2
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Food photos bundled with the cookbook (DishPhotoTable). Recipes without one get their Pilot dish tile (DishPhoto, DishTile).
enum DishPhotos {
    /// Every bundled photo's asset name. DishPhoto checks this set instead of asking UIImage(named:) in its body (spec h6).
    static let photoAssets: Set<String> = Set(DishPhotoTable.table.values)

    /// Photos are matched by exact cookbook title (case aside), never by a near match: the za'atar chicken photo on
    /// chicken tikka would show the wrong food (KB-24).
    static func asset(for title: String) -> String? {
        DishPhotoTable.table[title.lowercased()]
    }
}
