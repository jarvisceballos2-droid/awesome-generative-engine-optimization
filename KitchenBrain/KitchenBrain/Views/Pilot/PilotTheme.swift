// PilotTheme.swift
// Kitchen Brain, direction "Pilot": design tokens for SwiftUI. iOS 17, Swift 5 language mode, no packages.
// Spec: handoff/pilot/design-system.md (section numbers in the comments); code: handoff/pilot/Theme.swift.txt.
// The sketch's names and signatures are kept exactly; it is split across Views/Pilot/:
//   PilotTheme.swift            colour, person colours (`tint`, `deep`, `mid`), space, layout, radii, lines, shadows,
//                               the ring modifiers and `pilotRoot()`
//   PilotPersonTints.swift      PersonTint and PersonTints (Foundation-only)
//   PilotType.swift             PilotTextStyle, PilotTextModifier and `.pilotText(_:)`
//   PilotMotion.swift           PilotMotion (and PilotEffectsDefaults.applyAtLaunch)
//   PilotEffectsDefaults.swift  PilotEffectsDefaults (Foundation-only)
//   PilotSound.swift            PilotSound
//   PilotIcons.swift            PilotIcon and PilotSymbol
// DishTint, MotifPlacement, MotifLayer and DishMotif are in PilotDishMotif.swift.
//
// Uses, and does not redefine: PilotFont and Font.pilot (PilotFonts.swift); Color(brandHex:) and the oven
// shapes (PilotBrandShapes.swift).

import SwiftUI
import UIKit

// MARK: - Colour (1.1, 1.2, 1.4)

extension UIColor {
    /// sRGB from 0xRRGGBB. Named so it cannot clash with `Color(hex:)` (app) or `Color(brandHex:)` (assets).
    convenience init(pilotHex hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

/// One colour token: light, night, and their Increase Contrast versions. Night is built and checked but not shown
/// this release: the app root and every sheet keep `.preferredColorScheme(.light)` (DECISION 1.2).
struct PilotSwatch {
    var light: UInt32
    var night: UInt32
    var lightHighContrast: UInt32? = nil
    var nightHighContrast: UInt32? = nil
    var lightAlpha: CGFloat = 1
    var nightAlpha: CGFloat = 1

    var uiColor: UIColor {
        let s = self
        return UIColor { traits in
            let isNight = traits.userInterfaceStyle == .dark
            let isHigh = traits.accessibilityContrast == .high
            let hex: UInt32 = isNight ? (isHigh ? (s.nightHighContrast ?? s.night) : s.night)
                                      : (isHigh ? (s.lightHighContrast ?? s.light) : s.light)
            return UIColor(pilotHex: hex, alpha: isNight ? s.nightAlpha : s.lightAlpha)
        }
    }

    var color: Color { Color(uiColor: uiColor) }
}

/// The colour tokens. Each resolves per design when it is read (KBDesign.current), so the screens get Yolk's colours
/// with no change: Pilot's values are in PilotPalette, Yolk's in YolkPalette (css/yolk.css, hex for hex).
enum PilotColor {
    // Grounds
    static var canvas: Color { KBDesign.isYolk ? YolkPalette.canvas : PilotPalette.canvas }
    static var surface: Color { KBDesign.isYolk ? YolkPalette.surface : PilotPalette.surface }
    static var surface2: Color { KBDesign.isYolk ? YolkPalette.surface2 : PilotPalette.surface2 }
    /// The selected card's face: Pilot white under its ink ring; Yolk the yolk (with the ink ring and the lip).
    static var selectedFill: Color { KBDesign.isYolk ? YolkPalette.yolk : PilotPalette.selectedFill }

    // Lines
    static var hair: Color { KBDesign.isYolk ? YolkPalette.hair : PilotPalette.hair }
    static var line: Color { KBDesign.isYolk ? YolkPalette.line : PilotPalette.line }

    // Words
    static var ink: Color { KBDesign.isYolk ? YolkPalette.ink : PilotPalette.ink }
    static var ink2: Color { KBDesign.isYolk ? YolkPalette.ink2 : PilotPalette.ink2 }
    /// Third text colour (Yolk's inactive tab, hints). Pilot has none: ink 2.
    static var ink3: Color { KBDesign.isYolk ? YolkPalette.ink3 : PilotPalette.ink2 }
    /// Words and glyphs on ink (key label, chip on, check). Night: the key turns over, so this is dark.
    static var onInk: Color { KBDesign.isYolk ? YolkPalette.onInk : PilotPalette.onInk }

    // The one lit thing, and the amber. Never text. Yolk keeps one warm red for spoilage only (its pick is the yolk).
    static var red: Color { KBDesign.isYolk ? YolkPalette.lit : PilotPalette.red }
    static var soon: Color { KBDesign.isYolk ? YolkPalette.yolkDeep : PilotPalette.soon }

    // Key and pilot
    /// The primary key's face: Pilot ink; Yolk a graphite #2B2B2B over its black lip.
    static var keyFace: Color { KBDesign.isYolk ? YolkPalette.keyFace : PilotPalette.ink }
    static var keyLip: Color { KBDesign.isYolk ? YolkPalette.keyLip : PilotPalette.keyLip }
    static var keyHighlight: Color { KBDesign.isYolk ? YolkPalette.keyHighlight : PilotPalette.keyHighlight }
    static var pilotHighlight: Color { PilotPalette.pilotHighlight }
    static var pilotShade: Color { PilotPalette.pilotShade }
    static var trail: Color { KBDesign.isYolk ? YolkPalette.keyPressed : PilotPalette.trail }
    static var tickOff: Color { PilotPalette.tickOff }
    static var tickOn: Color { onInk }

    // Small fixed colours
    static var clearGlyph: Color { KBDesign.isYolk ? YolkPalette.clearGlyph : PilotPalette.clearGlyph }
    static var plateRim: Color { PilotPalette.plateRim }
    static var plateRing: Color { PilotPalette.plateRing }
    /// Motif inks (Pilot's linocut tiles): the same in both designs, they are pictures.
    static var cream: Color { PilotPalette.cream }
    static var yolk: Color { PilotPalette.yolk }
    static var window: Color { PilotPalette.window }
    static var photoScrim: Color { PilotPalette.photoScrim }

    // Tab bar (1.13, 3.17)
    static var tabBar: Color { KBDesign.isYolk ? YolkPalette.canvas : PilotPalette.tabBar }
    static var tabBarLine: Color { KBDesign.isYolk ? YolkPalette.tabBarLine : PilotPalette.tabBarLine }
}

/// Pilot's colours (design-system.md 1.1, 1.2, 1.4), built once.
enum PilotPalette {
    // Grounds
    static let canvas = PilotSwatch(light: 0xFFFFFF, night: 0x000000).color
    static let surface = PilotSwatch(light: 0xF5F5F5, night: 0x1C1C1C).color
    static let surface2 = PilotSwatch(light: 0xEBEBEB, night: 0x2A2A2A).color
    static let selectedFill = PilotSwatch(light: 0xFFFFFF, night: 0x2A2A2A).color

    // Lines
    static let hair = PilotSwatch(light: 0xE6E6E6, night: 0x333333, lightHighContrast: 0xC7C7C7, nightHighContrast: 0x545454).color
    static let line = PilotSwatch(light: 0x949494, night: 0x7A7A7A, lightHighContrast: 0x6B6B6B, nightHighContrast: 0x9A9A9A).color

    // Words
    static let ink = PilotSwatch(light: 0x161616, night: 0xF2F2F2).color
    static let ink2 = PilotSwatch(light: 0x6B6B6B, night: 0xA3A3A3, lightHighContrast: 0x4A4A4A, nightHighContrast: 0xC4C4C4).color
    static let onInk = PilotSwatch(light: 0xFFFFFF, night: 0x161616).color

    // The one lit thing, and the amber. Never text.
    static let red = PilotSwatch(light: 0xE4002B, night: 0xFF2D48).color
    static let soon = PilotSwatch(light: 0xE3A21A, night: 0xE3A21A).color

    // Key and pilot
    static let keyLip = PilotSwatch(light: 0x000000, night: 0xA3A3A3).color
    static let keyHighlight = PilotSwatch(light: 0xFFFFFF, night: 0xFFFFFF, lightAlpha: 0.18, nightAlpha: 0.60).color
    static let pilotHighlight = PilotSwatch(light: 0xFFFFFF, night: 0xFFFFFF, lightAlpha: 0.14, nightAlpha: 0.60).color
    static let pilotShade = PilotSwatch(light: 0x000000, night: 0x000000, lightAlpha: 0.35, nightAlpha: 0.20).color
    static let trail = PilotSwatch(light: 0x2E2E2E, night: 0xDCDCDC).color
    static let tickOff = PilotSwatch(light: 0xFFFFFF, night: 0x161616, lightAlpha: 0.34, nightAlpha: 0.34).color

    // Small fixed colours
    static let clearGlyph = PilotSwatch(light: 0xB5B5B5, night: 0x636366, lightHighContrast: 0x6B6B6B, nightHighContrast: 0xA3A3A3).color
    static let plateRim = Color(uiColor: UIColor(pilotHex: 0xB8B8B8))
    static let plateRing = Color(uiColor: UIColor(pilotHex: 0xD0D0D0))
    static let cream = Color(uiColor: UIColor(pilotHex: 0xFFF6E6))
    static let yolk = Color(uiColor: UIColor(pilotHex: 0xF2C46B))
    static let window = Color(uiColor: UIColor(pilotHex: 0xFFE7A6))
    static let photoScrim = Color.black.opacity(0.25)

    // Tab bar (1.13, 3.17)
    static let tabBar = PilotSwatch(light: 0xFAFAFA, night: 0x161616).color
    static let tabBarLine = Color(uiColor: UIColor { t in
        let high = t.accessibilityContrast == .high
        return t.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: high ? 0.20 : 0.12)
            : UIColor(white: 0, alpha: high ? 0.16 : 0.08)
    })
}

/// Yolk's colours, from css/yolk.css (the approved web app) hex for hex. White and editorial; the yolk marks only the
/// pick (a fill, the dot, never text). Night values are yolk.css's careful extrapolation (the app shows light only).
/// Components use these directly where Yolk has a colour Pilot has no token for (the yolk, its deep lip, the people).
enum YolkPalette {
    static let canvas = PilotSwatch(light: 0xFFFFFF, night: 0x141414).color
    /// Mist: fields, resting segments.
    static let surface = PilotSwatch(light: 0xF4F4F5, night: 0x1F1F21).color
    static let surface2 = PilotSwatch(light: 0xE9E9EB, night: 0x2A2A2D).color
    /// Line: hairlines and the 1 pt card ring.
    static let hair = PilotSwatch(light: 0xE4E4E6, night: 0x2E2E31).color
    static let line = PilotSwatch(light: 0xB9B9BE, night: 0x5A5A5F).color
    static let ink = PilotSwatch(light: 0x141414, night: 0xF4F4F5).color
    static let ink2 = PilotSwatch(light: 0x5C5C5C, night: 0xA8A8AD).color
    static let ink3 = PilotSwatch(light: 0x767676, night: 0x8C8C91).color
    static let onInk = PilotSwatch(light: 0xFFFFFF, night: 0x141414).color
    /// The pick: a selected chip, segment or card's face, the dot. Never text.
    static let yolk = Color(uiColor: UIColor(pilotHex: 0xFFC533))
    /// The yolk under a finger (a selected chip being pressed): a touch deeper.
    static let yolkPressed = Color(uiColor: UIColor(pilotHex: 0xF2B622))
    /// The 2 pt lip under anything selected; also "soon".
    static let yolkDeep = Color(uiColor: UIColor(pilotHex: 0xD99A00))
    /// Words on the yolk (always this dark ink, in both schemes).
    static let onYolk = Color(uiColor: UIColor(pilotHex: 0x141414))
    /// The detail line on a yolk card.
    static let onYolkDetail = Color(uiColor: UIColor(pilotHex: 0x3D2E00))
    /// The faint yolk wash (a lit poll row).
    static let yolkWash = PilotSwatch(light: 0xFFF6DC, night: 0x2A2410).color
    /// The soft shadow under a selected thing: rgba(150, 95, 0, 0.18).
    static let selShadow = Color(uiColor: UIColor(pilotHex: 0x965F00))
    /// "Use today" and past dates: one warm red, for spoilage only.
    static let lit = PilotSwatch(light: 0xC8361B, night: 0xFF6B4A).color
    static let keyFace = PilotSwatch(light: 0x2B2B2B, night: 0xF4F4F5).color
    static let keyPressed = PilotSwatch(light: 0x262626, night: 0xDADADD).color
    static let keyLip = PilotSwatch(light: 0x000000, night: 0x8C8C91).color
    static let keyHighlight = PilotSwatch(light: 0xFFFFFF, night: 0xFFFFFF, lightAlpha: 0.16, nightAlpha: 0.16).color
    /// The secondary key's ring and lip.
    static let secondaryLip = PilotSwatch(light: 0xD5D5D8, night: 0x3A3A3E).color
    static let secondaryLipPressed = PilotSwatch(light: 0xD0D0D3, night: 0x3A3A3E).color
    static let clearGlyph = PilotSwatch(light: 0xB5B5B8, night: 0x5A5A5F).color
    static let scrim = Color(uiColor: UIColor(red: 20 / 255, green: 20 / 255, blue: 20 / 255, alpha: 0.36))
    static let tabBarLine = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.10)
                                      : UIColor(red: 20 / 255, green: 20 / 255, blue: 20 / 255, alpha: 0.08)
    })
    /// The ink every Yolk shadow is cast in: #141414 (rgba(20, 20, 20, a) in yolk.css).
    static let shadowInk = Color(uiColor: UIColor(pilotHex: 0x141414))
}

// MARK: - People (1.5)

extension PersonTint {
    /// Card and pill fill (night: the deep colour). Yolk: the person's food colour.
    var tint: Color { KBDesign.isYolk ? PersonTint.yolkFoods[rawValue] : PersonTint.tintColors[rawValue] }
    /// Words and glyphs on the tint (night: the tint colour). Yolk: white, a white name on the food colour.
    var deep: Color { KBDesign.isYolk ? Color.white : PersonTint.deepColors[rawValue] }
    /// The 10 pt dot and the 24 x 3 rule. Yolk: the food colour.
    var mid: Color { KBDesign.isYolk ? PersonTint.yolkFoods[rawValue] : PersonTint.midColors[rawValue] }

    /// Yolk's food colour as 0xRRGGBB (css/yolk.css .tint-0 to .tint-7): Ink, Beet, Blueberry, Plum, Basil, Cinnamon,
    /// Sea lettuce, Olive. The cook (index 0) wears Ink; in the dark Ink lifts to a graphite so it still reads.
    var yolkFoodHex: UInt32 { PersonTint.yolkFoodHexes[rawValue] }
    var yolkFoodName: String { ["Ink", "Beet", "Blueberry", "Plum", "Basil", "Cinnamon", "Sea lettuce", "Olive"][rawValue] }

    // Built once, indexed by rawValue (0..<8), so a person's colour is the same value on every redraw.
    private static let tintColors: [Color] = PersonTint.allCases.map { PilotSwatch(light: $0.hex.tint, night: $0.hex.deep).color }
    private static let deepColors: [Color] = PersonTint.allCases.map { PilotSwatch(light: $0.hex.deep, night: $0.hex.tint).color }
    private static let midColors: [Color] = PersonTint.allCases.map { Color(uiColor: UIColor(pilotHex: $0.hex.mid)) }
    private static let yolkFoodHexes: [UInt32] = [0x141414, 0x9E2550, 0x3F4588, 0x6E3A7A, 0x356B3A, 0x8A4B1E, 0x1F5E6B, 0x5E6118]
    private static let yolkFoods: [Color] = yolkFoodHexes.enumerated().map { i, hex in
        PilotSwatch(light: hex, night: i == 0 ? 0x3A3A3F : hex).color
    }
}

// MARK: - Space, layout, radii, lines (1.9 - 1.11)

enum PilotSpace {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s6: CGFloat = 6
    static let s: CGFloat = 8
    static let s10: CGFloat = 10
    static let m: CGFloat = 12
    static let s14: CGFloat = 14
    static let l: CGFloat = 16
    static let margin: CGFloat = 20
    static let s22: CGFloat = 22
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum PilotLayout {
    static let margin: CGFloat = 20
    static let navHeight: CGFloat = 44
    static let navMiddleInset: CGFloat = 96
    static let contentTopUnderBar: CGFloat = 12
    static let rootTitleTop: CGFloat = 8
    static let rootContentTop: CGFloat = 8
    static let emptyContentTop: CGFloat = 20
    static let heroHeight: CGFloat = 288           // DECISION 1.9: the same on every phone width
    static let askPillTop: CGFloat = 8
    static let photoScrimHeight: CGFloat = 100
    static let gridGap: CGFloat = 12
    static let railGap: CGFloat = 12
    static let fridgeRailGap: CGFloat = 10.75
    static let cupboardGap: CGFloat = 11
    static let tabBarHeight: CGFloat = 49          // plus the bottom safe area
    static let minTarget: CGFloat = 44
    static let keyHeight: CGFloat = 56
    static let smallKeyHeight: CGFloat = 44
    static let pilotHeight: CGFloat = 56
    static let knob: CGFloat = 44
    static let knobInset: CGFloat = 6
    /// The pilot knob's travel for a pill of `width` (297 on a 353 pt pill).
    static func pilotTravel(width: CGFloat) -> CGFloat { max(0, width - 56) }
}

/// Corner radii. Yolk's are css/yolk.css's (--r-*): tags 6 and 8, thumbs 8, small 14, card 20, sheet 26.
enum PilotRadius {
    static let hairline: CGFloat = 1
    static let bar: CGFloat = 2
    static let meter: CGFloat = 3
    static let tagSmall: CGFloat = 6
    static let tag: CGFloat = 8
    static let thumbSmall: CGFloat = 8
    static var thumb: CGFloat { KBDesign.isYolk ? 8 : 10 }
    static var small: CGFloat { KBDesign.isYolk ? 14 : 12 }
    static var card: CGFloat { KBDesign.isYolk ? 20 : 16 }
    static var sheet: CGFloat { KBDesign.isYolk ? 26 : 24 }
    /// Yolk's keys (primary, secondary, small) and fields: 14. Pilot's large key is a card (16), its small key 12.
    static var key: CGFloat { KBDesign.isYolk ? 14 : card }

    /// Every rounded rectangle is continuous (DECISION 1.10).
    static func shape(_ r: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: r, style: .continuous) }
}

enum PilotLine {
    static let hairline: CGFloat = 1
    static let ring: CGFloat = 2
    static let dash: CGFloat = 1.5
    static let dashPattern: [CGFloat] = [4, 3]
    static let plateRim: CGFloat = 1.5
    static let plateRing: CGFloat = 1
}

// MARK: - Shadows (1.12)

struct PilotShadowLayer: Hashable {
    var opacity: Double
    var radius: CGFloat
    var y: CGFloat
    /// The colour the layer is cast in (0xRRGGBB) at `opacity`: black for Pilot; Yolk casts in its ink #141414 and the
    /// selected lip's glow in a deep yolk-brown #965F00.
    var hex: UInt32 = 0x000000

    var color: Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255).opacity(opacity)
    }
}

/// CSS blur b becomes radius b / 2. Layers are drawn on separate copies of the shape (see `pilotShadow`).
/// Every token resolves per design: Yolk's come from css/yolk.css (--e1, --e2, --e3, the key and the selected glow).
enum PilotShadow {
    case raised, float, keyRest, keyPressed, selected, winner, knob, knobGrabbed, tag, lifted, crop, pillPop, toast
    /// The quick answer at rest under a lift (CSS `0 2 4 0`): nothing shows; a lift to `.lifted` grows from it.
    case chipRest
    /// Yolk's elevations (Pilot: e1 = raised, e2 = float, e3 = toast).
    case e1, e2, e3

    var layers: [PilotShadowLayer] {
        KBDesign.isYolk ? yolkLayers : pilotLayers
    }

    private var pilotLayers: [PilotShadowLayer] {
        switch self {
        case .raised, .e1: return [.init(opacity: 0.18, radius: 1, y: 1), .init(opacity: 0.10, radius: 6, y: 4)]
        case .float, .toast, .e2, .e3: return [.init(opacity: 0.06, radius: 2, y: 2), .init(opacity: 0.14, radius: 16, y: 12)]
        case .keyRest: return [.init(opacity: 0.14, radius: 1.5, y: 4), .init(opacity: 0.10, radius: 9, y: 10)]
        case .keyPressed: return [.init(opacity: 0.18, radius: 1, y: 1)]
        case .selected: return [.init(opacity: 0.12, radius: 12, y: 10)]
        case .winner: return [.init(opacity: 0.14, radius: 14, y: 12)]
        case .knob: return [.init(opacity: 0.28, radius: 3, y: 2)]
        case .knobGrabbed: return [.init(opacity: 0.32, radius: 4, y: 3)]
        case .tag: return [.init(opacity: 0.12, radius: 1, y: 1)]
        case .lifted: return [.init(opacity: 0.14, radius: 7, y: 6)]
        case .crop: return [.init(opacity: 0.16, radius: 8, y: 6)]
        case .pillPop: return [.init(opacity: 0.12, radius: 5, y: 4)]
        case .chipRest: return [.init(opacity: 0, radius: 2, y: 2)]
        }
    }

    /// css/yolk.css: --e1 0 1 2 .05, 0 2 6 .06; --e2 0 1 2 .06, 0 6 14 .08, 0 16 32 .08; --e3 0 2 6 .10, 0 18 40 .18;
    /// the key 0 6 8 .16, 0 14 24 .12 (pressed 0 2 4 .16); the selected glow 0 3 6 rgba(150, 95, 0, .18).
    private var yolkLayers: [PilotShadowLayer] {
        let ink: UInt32 = 0x141414
        let e1: [PilotShadowLayer] = [.init(opacity: 0.05, radius: 1, y: 1, hex: ink), .init(opacity: 0.06, radius: 3, y: 2, hex: ink)]
        let e2: [PilotShadowLayer] = [.init(opacity: 0.06, radius: 1, y: 1, hex: ink), .init(opacity: 0.08, radius: 7, y: 6, hex: ink),
                                      .init(opacity: 0.08, radius: 16, y: 16, hex: ink)]
        let e3: [PilotShadowLayer] = [.init(opacity: 0.10, radius: 3, y: 2, hex: ink), .init(opacity: 0.18, radius: 20, y: 18, hex: ink)]
        switch self {
        case .raised, .tag, .e1: return e1
        case .float, .winner, .lifted, .crop, .pillPop, .e2: return e2
        case .toast, .e3: return e3
        case .keyRest: return [.init(opacity: 0.16, radius: 4, y: 6, hex: ink), .init(opacity: 0.12, radius: 12, y: 14, hex: ink)]
        case .keyPressed: return [.init(opacity: 0.16, radius: 2, y: 2, hex: ink)]
        case .selected: return [.init(opacity: 0.18, radius: 3, y: 3, hex: 0x965F00)]
        case .knob: return [.init(opacity: 0.28, radius: 3, y: 2)]
        case .knobGrabbed: return [.init(opacity: 0.32, radius: 4, y: 3)]
        case .chipRest: return [.init(opacity: 0, radius: 2, y: 2)]
        }
    }

    /// Every shadow is drawn in the same number of slots, the missing ones clear, so a change from one shadow to
    /// another (key rest to pressed, knob to grabbed) animates each layer like the prototype's CSS instead of
    /// cross-fading two different stacks.
    fileprivate static let slotCount = 2

    fileprivate func slot(_ index: Int) -> PilotShadowLayer {
        let all = layers
        return index < all.count ? all[index] : PilotShadowLayer(opacity: 0, radius: 0, y: 0)
    }
}

extension View {
    /// Puts `shadow` behind the view, each layer on its own copy of `shape`, so stacked layers never shadow each other.
    func pilotShadow<S: Shape>(_ shadow: PilotShadow, in shape: S, fill: Color = PilotColor.canvas) -> some View {
        let used = shadow.layers.count
        let slots = max(PilotShadow.slotCount, used)
        return background {
            ZStack {
                ForEach(0..<slots, id: \.self) { index in
                    PilotShadowSlot(shape: shape, fill: fill, layer: shadow.slot(index), isUsed: index < used)
                }
            }
        }
    }

    /// A 2 pt ink ring outside a shape of corner radius r (1.11).
    func pilotRing(_ on: Bool, cornerRadius r: CGFloat, color: Color = PilotColor.ink) -> some View {
        overlay {
            if on {
                PilotRadius.shape(r + 1).stroke(color, lineWidth: PilotLine.ring).padding(-1).allowsHitTesting(false)
            }
        }
    }

    /// The lit ring: 2 pt canvas, then 2 pt red, both outside the shape (1.11, 3.7).
    func pilotLit(_ on: Bool, cornerRadius r: CGFloat = PilotRadius.card) -> some View {
        overlay {
            if on {
                if KBDesign.isYolk {
                    // Yolk's "use first": a 3 pt canvas gap, then a 1 pt ink ring with the yolk-deep lip under it.
                    ZStack {
                        PilotRadius.shape(r + 1.5).stroke(PilotColor.canvas, lineWidth: 3).padding(-1.5)
                        PilotRadius.shape(r + 4).stroke(YolkPalette.yolkDeep, lineWidth: 1).padding(-4).offset(y: 2)
                        PilotRadius.shape(r + 4).stroke(YolkPalette.ink, lineWidth: 1).padding(-4)
                    }
                    .allowsHitTesting(false)
                } else {
                    ZStack {
                        PilotRadius.shape(r + 1).stroke(PilotColor.canvas, lineWidth: PilotLine.ring).padding(-1)
                        PilotRadius.shape(r + 3).stroke(PilotColor.red, lineWidth: PilotLine.ring).padding(-3)
                    }
                    .allowsHitTesting(false)
                }
            }
        }
    }
}

/// One shadow layer: a filled copy of the shape casting it. A slot the shadow does not use is hidden, so a one-layer
/// shadow draws one copy, as the sketch did, and fades its second layer in or out when the shadow changes.
private struct PilotShadowSlot<S: Shape>: View {
    let shape: S
    let fill: Color
    let layer: PilotShadowLayer
    let isUsed: Bool

    var body: some View {
        shape
            .fill(fill)
            .shadow(color: layer.color, radius: layer.radius, x: 0, y: layer.y)
            .opacity(isUsed ? 1 : 0)
    }
}

// MARK: - App root

extension View {
    /// The app root and every sheet or cover root: light only this release (DECISION 1.2), text clamped at
    /// accessibility 3 (DECISION 1.8), ink tint.
    func pilotRoot() -> some View {
        self
            .preferredColorScheme(.light)
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            .tint(PilotColor.ink)
    }
}
