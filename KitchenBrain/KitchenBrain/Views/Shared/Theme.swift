import SwiftUI
import UIKit

/// Kitchen Brain's look: warm paper neutrals, a deep basil brand color,
/// tomato and amber for urgency, and serif display type.
enum Theme {
    static let paper = Color(uiColor: UIPalette.paper)
    static let surface = Color(uiColor: UIPalette.surface)
    static let ink = Color(uiColor: UIPalette.ink)
    static let inkSecondary = Color(uiColor: UIPalette.inkSecondary)
    static let inkTertiary = Color(uiColor: UIPalette.inkTertiary)
    static let hairline = Color(uiColor: UIPalette.hairline)
    static let basil = Color(uiColor: UIPalette.basil)
    static let basilSoft = Color(uiColor: UIPalette.basilSoft)
    static let onBasil = Color(uiColor: UIPalette.onBasil)
    static let tomato = Color(uiColor: UIPalette.tomato)
    static let amber = Color(uiColor: UIPalette.amber)

    static let cornerRadius: CGFloat = 16

    /// Serif display type for titles and recipe names.
    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

/// UIKit versions of the palette, with light and dark variants.
enum UIPalette {
    static let paper = dynamic(light: 0xF6F3EE, dark: 0x131210)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x1D1B18)
    static let ink = dynamic(light: 0x1C1B19, dark: 0xF1EDE6)
    static let inkSecondary = dynamic(light: 0x6B665E, dark: 0xA39D93)
    static let inkTertiary = dynamic(light: 0xA29C92, dark: 0x6E6960)
    static let hairline = dynamic(light: 0xE5DFD5, dark: 0x2C2925)
    static let basil = dynamic(light: 0x1F5D45, dark: 0x6BBF97)
    static let basilSoft = dynamic(light: 0xE3EEE7, dark: 0x1D3A2E)
    static let onBasil = dynamic(light: 0xFFFFFF, dark: 0x0E2219)
    static let tomato = dynamic(light: 0xC8462E, dark: 0xF07A5F)
    static let amber = dynamic(light: 0xB7791F, dark: 0xE7B15A)

    static func dynamic(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        }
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

/// Global UIKit appearance: serif navigation titles in ink.
enum Appearance {
    static func apply() {
        let navigationBar = UINavigationBar.appearance()
        navigationBar.largeTitleTextAttributes = [
            .font: serif(34, weight: .bold),
            .foregroundColor: UIPalette.ink,
        ]
        navigationBar.titleTextAttributes = [
            .font: serif(17, weight: .semibold),
            .foregroundColor: UIPalette.ink,
        ]
    }

    private static func serif(_ size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }
}
