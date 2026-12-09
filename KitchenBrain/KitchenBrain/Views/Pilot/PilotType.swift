// PilotType.swift
// Kitchen Brain, direction "Pilot": the Figtree text styles (design-system.md 1.8), from handoff/pilot/Theme.swift.txt.
// Builds on PilotFont, PilotFont.Face and Font.pilot from PilotFonts.swift.

import SwiftUI
import UIKit

// MARK: - Type (1.8)

/// Figtree styles. Sizes are Apple's defaults for each `relativeTo` style, so Dynamic Type and the system-font
/// fallback (PilotFont not registered) keep the same layout.
enum PilotTextStyle: CaseIterable {
    case display, title, head, label, body, meta, metaStrong, tag, chip, tagSmall, caption, count, say, tab, tabOn

    var face: PilotFont.Face {
        switch self {
        case .body, .meta, .chip, .caption, .say: return .regular
        case .tab: return .medium
        default: return .semibold
        }
    }

    var size: CGFloat {
        switch self {
        case .display: return 34
        case .title, .count: return 28
        case .head: return 22
        case .label, .body, .say: return 17
        case .meta, .metaStrong, .tag, .chip, .caption: return 15
        case .tagSmall: return 13
        case .tab, .tabOn: return 11
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .display: return 40
        case .title, .count: return 32
        case .head: return 28
        case .label, .say: return 22
        case .body: return 24
        case .meta, .metaStrong, .tag, .chip: return 20
        case .caption: return 18
        case .tagSmall: return 16
        case .tab, .tabOn: return 13
        }
    }

    var tracking: CGFloat {
        switch self {
        case .display: return -0.6
        case .title: return -0.4
        case .head: return -0.2
        default: return 0
        }
    }

    /// nil: a fixed size (tab labels; they get the large content viewer instead).
    var relativeTo: Font.TextStyle? {
        switch self {
        case .display: return .largeTitle
        case .title, .count: return .title
        case .head: return .title2
        case .label: return .headline
        case .body, .say: return .body
        case .meta, .metaStrong, .tag, .chip, .caption: return .subheadline
        case .tagSmall: return .footnote
        case .tab, .tabOn: return nil
        }
    }

    /// Off for every style, `.count` included: its one use is the poll's vote number, alone at the row's right edge,
    /// and 06 and x2 set Figtree's proportional digits there. Figtree's tabular "1" has a foot and sits centred in a
    /// digit-wide box, so it read as a different "1" one step in from the edge (screenshot round).
    var usesTabularDigits: Bool { false }

    /// Figtree's natural line is 1.2 x size (ascender 950, descender 250, gap 0). The CSS line height is kept with
    /// lineSpacing between lines and half the difference above and below one line. lineSpacing cannot go negative,
    /// so wrapped display and title lines sit 0.8 and 1.6 pt looser than the CSS (accepted, DECISION 1.8).
    var lineSpacing: CGFloat { max(0, lineHeight - size * 1.2) }
    var verticalPadding: CGFloat { (lineHeight - size * 1.2) / 2 }

    func font(legibilityWeight: LegibilityWeight?) -> Font {
        let f = face.resolved(for: legibilityWeight)   // Bold Text: 400 -> 600, 500/600 -> 700
        var font: Font
        if let style = relativeTo {
            font = .pilot(f, size: size, relativeTo: style)
        } else {
            font = .pilot(f, fixedSize: size)
        }
        if usesTabularDigits { font = font.monospacedDigit() }
        return font
    }

    /// How much Dynamic Type scales this style right now (1 at the default size). The factor for each text style and
    /// size is worked out once with UIFontMetrics and then read from a small cache, because every Pilot text view
    /// asks for it on every redraw.
    func scale(at typeSize: DynamicTypeSize) -> CGFloat {
        guard let style = relativeTo else { return 1 }
        let textStyle = style.pilotUIKitStyle
        return PilotTypeScaleCache.shared.value(for: textStyle, at: typeSize) {
            let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
            return UIFontMetrics(forTextStyle: textStyle).scaledValue(for: 1, compatibleWith: traits)
        }
    }
}

private extension Font.TextStyle {
    var pilotUIKitStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle: return .largeTitle
        case .title: return .title1
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .callout: return .callout
        case .footnote: return .footnote
        case .caption: return .caption1
        case .caption2: return .caption2
        default: return .body
        }
    }
}

/// Dynamic Type factors by (UIKit text style, size). Fixed for the life of the process; safe from any thread.
private final class PilotTypeScaleCache: @unchecked Sendable {
    static let shared = PilotTypeScaleCache()

    private struct Key: Hashable {
        let style: String
        let size: DynamicTypeSize
    }

    private let lock = NSLock()
    private var values: [Key: CGFloat] = [:]

    func value(for style: UIFont.TextStyle, at size: DynamicTypeSize, compute: () -> CGFloat) -> CGFloat {
        let key = Key(style: style.rawValue, size: size)
        lock.lock()
        let cached = values[key]
        lock.unlock()
        if let cached { return cached }
        let value = compute()
        lock.lock()
        values[key] = value
        lock.unlock()
        return value
    }
}

struct PilotTextModifier: ViewModifier {
    let style: PilotTextStyle
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        let k = style.scale(at: dynamicTypeSize)
        content
            .font(style.font(legibilityWeight: legibilityWeight))
            .tracking(style.tracking * k)
            .lineSpacing(style.lineSpacing * k)
            .padding(.vertical, style.verticalPadding * k)
    }
}

extension View {
    /// `Text("Who's at the table?").pilotText(.display)`
    func pilotText(_ style: PilotTextStyle) -> some View { modifier(PilotTextModifier(style: style)) }
}
