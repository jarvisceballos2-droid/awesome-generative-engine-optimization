import SwiftUI
import UIKit

/// The Kitchen Brain look, from the reference design: warm light gray background, white cards,
/// one tomato-orange accent, serif titles for food, and big food photos.
enum Theme {
    static let bg = Color(hex: 0xF3F1EE)
    static let card = Color.white
    static let ink = Color(hex: 0x1C1B1A)
    static let inkSecondary = Color(hex: 0x6F6A64)
    static let inkTertiary = Color(hex: 0xA39E97)
    static let line = Color(hex: 0xECE8E3)

    /// Fill for buttons and checks (white text on it).
    static let accent = Color(hex: 0xDC4A22)
    /// Orange for small text, darker so it stays readable on white.
    static let accentText = Color(hex: 0xC4401C)
    static let accentSoft = Color(hex: 0xFCE8E0)
    static let expired = Color(hex: 0xB3261E)

    static let avatarPeach = Color(hex: 0xF6E0CC)
    static let avatarSage = Color(hex: 0xDCE9DA)

    /// Screen titles ("Tonight").
    static func title(_ size: CGFloat = 34) -> Font {
        .system(size: size, weight: .bold)
    }

    /// Serif for dish names, like a cookbook.
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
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

/// Food photos bundled for the demo. Recipes without a matching photo get a warm placeholder.
enum DishPhotos {
    static func asset(for title: String) -> String? {
        let name = title.lowercased()
        if name.contains("yogurt") || name.contains("frittata") || name.contains("quesadilla") || name.contains("taco") {
            return nil
        }
        if name.contains("chicken") {
            return "dish-zaatar-chicken"
        }
        if ["stew", "chickpea", "chili", "curry", "soup", "shakshuka", "lentil"].contains(where: { name.contains($0) }) {
            return "dish-chickpea-stew"
        }
        if ["beef", "broccoli", "stir", "fried rice"].contains(where: { name.contains($0) }) {
            return "dish-beef-broccoli"
        }
        if ["bowl", "salad", "falafel", "grain"].contains(where: { name.contains($0) }) {
            return "dish-grain-bowl"
        }
        return nil
    }
}
