import SwiftUI
import UIKit
import CoreText

/// "The Pantry" look from the Mise design directions: a warm near-black kitchen,
/// coral for tonight's dinner, and food colors that say how soon things need eating.
enum Theme {
    // Surfaces
    static let bg = Color(hex: 0x141312)
    static let surface = Color(hex: 0x262422)
    static let surfaceHigh = Color(hex: 0x312E2B)
    static let line = Color(hex: 0x3B3733)

    // Text
    static let text = Color(hex: 0xF2EFE9)
    static let textSecondary = Color(hex: 0xA9A49B)
    static let textTertiary = Color(hex: 0x8C877E)
    static let tabInactive = Color(hex: 0xCFCAC1)

    // Food colors, each with the ink that reads on it
    static let coral = Color(hex: 0xFF6B4A)
    static let onCoral = Color(hex: 0x1A0F0B)
    static let onCoralSoft = Color(hex: 0xFFE9E2)
    static let butter = Color(hex: 0xFFD166)
    static let onButter = Color(hex: 0x231A04)
    static let herb = Color(hex: 0x7BD389)
    static let onHerb = Color(hex: 0x0B2410)
    static let sky = Color(hex: 0x6EC1FF)
    static let onSky = Color(hex: 0x04203A)
    static let plum = Color(hex: 0xC3A6FF)
    static let onPlum = Color(hex: 0x1E1234)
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

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Bricolage Grotesque, bundled under the SIL Open Font License (Fonts/BricolageGrotesque-OFL.txt).
enum Brand {
    enum Weight {
        case regular, semibold, heavy
    }

    static func font(_ size: CGFloat, _ weight: Weight = .heavy) -> Font {
        .custom(postScriptName(weight), size: size)
    }

    static func uiFont(_ size: CGFloat, _ weight: Weight) -> UIFont {
        if let font = UIFont(name: postScriptName(weight), size: size) {
            return font
        }
        switch weight {
        case .regular: return .systemFont(ofSize: size, weight: .regular)
        case .semibold: return .systemFont(ofSize: size, weight: .semibold)
        case .heavy: return .systemFont(ofSize: size, weight: .heavy)
        }
    }

    static func postScriptName(_ weight: Weight) -> String {
        switch weight {
        case .regular: return "BricolageGrotesque96ptExtraBold-Regular"
        case .semibold: return "BricolageGrotesque96ptExtraBold-SemiBold"
        case .heavy: return "BricolageGrotesque96ptExtraBold-ExtraBold"
        }
    }

    /// Registers the bundled .ttf files for this process, so no Info.plist entry is needed.
    static func registerFonts() {
        var urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        urls += Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

/// Navigation bar titles in the brand font, for the screens that show a bar.
enum Appearance {
    static func apply() {
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [
            .font: Brand.uiFont(34, .heavy),
            .foregroundColor: UIColor(hex: 0xF2EFE9),
        ]
        bar.titleTextAttributes = [
            .font: Brand.uiFont(17, .semibold),
            .foregroundColor: UIColor(hex: 0xF2EFE9),
        ]
    }
}
