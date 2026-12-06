import SwiftUI
import UIKit

// MARK: - Categories and freshness

extension FoodCategory {
    var symbol: String {
        switch self {
        case .produce: return "carrot"
        case .bakery: return "birthday.cake"
        case .dairy: return "drop"
        case .meat: return "fork.knife"
        case .seafood: return "fish"
        case .frozen: return "snowflake"
        case .pantry: return "shippingbox"
        case .spices: return "leaf"
        case .snacks: return "popcorn"
        case .beverages: return "cup.and.saucer"
        case .household: return "house"
        case .other: return "bag"
        }
    }

    var tint: Color {
        switch self {
        case .produce: return Color(hex: 0x4E7D3A)
        case .bakery: return Color(hex: 0xA8752A)
        case .dairy: return Color(hex: 0x3F6E9C)
        case .meat: return Color(hex: 0xB0412F)
        case .seafood: return Color(hex: 0x2F7F80)
        case .frozen: return Color(hex: 0x4C7FAE)
        case .pantry: return Color(hex: 0x7D5F42)
        case .spices: return Color(hex: 0x6B7230)
        case .snacks: return Color(hex: 0xB8692A)
        case .beverages: return Color(hex: 0x72507F)
        case .household, .other: return Theme.inkSecondary
        }
    }
}

extension Freshness {
    /// "Use tomorrow", "Expired", "5 days"; nil when there's no date worth showing.
    var label: String? {
        switch self {
        case .expired: return "Expired"
        case .today: return "Use today"
        case .soon(let days): return days == 1 ? "Use tomorrow" : "Use within \(days) days"
        case .fresh(let days): return days <= 7 ? "\(days) days" : nil
        case .unknown: return nil
        }
    }

    var labelColor: Color {
        switch self {
        case .expired: return Theme.expired
        case .today, .soon: return Theme.accentText
        case .fresh, .unknown: return Theme.inkSecondary
        }
    }
}

struct CategoryIcon: View {
    let category: FoodCategory
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(category.tint)
            .frame(width: size, height: size)
            .background(category.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

// MARK: - Text

/// Small uppercase label ("TUESDAY, DECEMBER 1").
struct SmallCaps: View {
    let text: String
    var color: Color = Theme.inkSecondary

    init(_ text: String, color: Color = Theme.inkSecondary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(color)
    }
}

/// Screen header: small caps line over a bold title.
struct ScreenHeader<Trailing: View>: View {
    let eyebrow: String
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                SmallCaps(eyebrow)
                Text(title)
                    .font(Theme.title())
                    .foregroundStyle(Theme.ink)
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

// MARK: - Photos and people

/// A dish photo, or a warm placeholder when there isn't one. Size and clip it at the call site.
struct DishPhoto: View {
    let title: String

    private static let gradients: [[Color]] = [
        [Color(hex: 0xE9A27C), Color(hex: 0xB9572F)],
        [Color(hex: 0xC9B27A), Color(hex: 0x7F6A33)],
        [Color(hex: 0x9DB88A), Color(hex: 0x4E7342)],
        [Color(hex: 0xD99A8B), Color(hex: 0x9C4B3C)],
    ]

    private var gradient: [Color] {
        let seed = title.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return Self.gradients[seed % Self.gradients.count]
    }

    var body: some View {
        if let name = DishPhotos.asset(for: title), UIImage(named: name) != nil {
            Image(name)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "fork.knife")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Color.white.opacity(0.6))
            }
        }
    }
}

/// Overlapping initials for the household, as in the reference ("D M +8").
struct AvatarStack: View {
    let members: [HouseholdMember]

    var body: some View {
        HStack(spacing: -8) {
            ForEach(Array(members.prefix(2).enumerated()), id: \.element.id) { index, member in
                Text(member.name.first.map { String($0).uppercased() } ?? "?")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 32, height: 32)
                    .background(index == 0 ? Theme.avatarPeach : Theme.avatarSage, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.bg, lineWidth: 2))
            }
            if members.count > 2 {
                Text("+\(members.count - 2)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 32, height: 32)
                    .background(Theme.ink, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.bg, lineWidth: 2))
            }
        }
    }
}

// MARK: - Buttons

/// Full-width pill: orange, black or white.
struct FilledPillStyle: ButtonStyle {
    var fill: Color = Theme.accent
    var ink: Color = .white
    var height: CGFloat = 52
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(fill.opacity(isEnabled ? 1 : 0.4), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct OutlinePillStyle: ButtonStyle {
    var ink: Color = Theme.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .overlay(Capsule().strokeBorder(ink.opacity(0.35), lineWidth: 1.5))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension ButtonStyle where Self == FilledPillStyle {
    static var accentPill: FilledPillStyle { FilledPillStyle() }
    static var darkPill: FilledPillStyle { FilledPillStyle(fill: Theme.ink, ink: .white) }
    static var whitePill: FilledPillStyle { FilledPillStyle(fill: .white, ink: Theme.ink) }
}

extension ButtonStyle where Self == OutlinePillStyle {
    static var outlinePill: OutlinePillStyle { OutlinePillStyle() }
    static var outlinePillLight: OutlinePillStyle { OutlinePillStyle(ink: .white) }
}

/// Frosted round icon button, for use over photos.
struct GlassCircleButton: View {
    let symbol: String
    let label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Round outlined icon button ("shuffle").
struct OutlineCircleButton: View {
    let symbol: String
    let label: String
    var ink: Color = Theme.ink
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(ink)
                .frame(width: 52, height: 52)
                .overlay(Circle().strokeBorder(ink.opacity(0.6), lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Orange filled check, or an empty ring.
struct CheckCircle: View {
    let isOn: Bool
    var size: CGFloat = 24

    var body: some View {
        ZStack {
            Circle()
                .fill(isOn ? Theme.accent : Color.clear)
            Circle()
                .strokeBorder(isOn ? Theme.accent : Theme.inkTertiary, lineWidth: 1.5)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(Color.white)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Capsule filter chip: black when selected, white otherwise.
struct Chip: View {
    let title: String
    var symbol: String? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .foregroundStyle(isSelected ? Color.white : Theme.ink)
            .background(isSelected ? Theme.ink : Theme.card, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Surfaces

extension View {
    /// White rounded card.
    func card(padding: CGFloat = 16, radius: CGFloat = 20) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Warm gray behind a List or Form instead of the system gray.
    func kitchenBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.bg)
    }
}

/// Section header for grouped lists ("Produce").
struct GroupHeader: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
        .textCase(nil)
        .padding(.bottom, 4)
    }
}

/// Centered empty state with an icon, title, message and optional actions.
struct EmptyState<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(Theme.accentText)
                .frame(width: 64, height: 64)
                .background(Theme.accentSoft, in: Circle())
            Text(title)
                .font(Theme.serif(26))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.system(size: 15))
                .foregroundStyle(Theme.inkSecondary)
                .multilineTextAlignment(.center)
            actions
                .padding(.top, 8)
        }
        .padding(28)
        .frame(maxWidth: 380)
    }
}

extension EmptyState where Actions == EmptyView {
    init(symbol: String, title: String, message: String) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}

/// Solid round icon button for headers: white, or black when `filled`.
struct RoundIconButton: View {
    let symbol: String
    let label: String
    var filled = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(filled ? Color.white : Theme.ink)
                .frame(width: 40, height: 40)
                .background(filled ? Theme.ink : Theme.card, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// White capsule search field.
struct SearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.inkTertiary)
            TextField(prompt, text: $text)
                .foregroundStyle(Theme.ink)
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.inkTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Theme.card, in: Capsule())
    }
}
