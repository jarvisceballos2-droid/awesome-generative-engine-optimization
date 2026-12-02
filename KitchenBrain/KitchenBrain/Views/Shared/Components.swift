import SwiftUI

// MARK: - Category visuals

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
        case .produce: return Color(uiColor: UIPalette.dynamic(light: 0x4E7D3A, dark: 0x8CC273))
        case .bakery: return Color(uiColor: UIPalette.dynamic(light: 0xA8752A, dark: 0xE0AE63))
        case .dairy: return Color(uiColor: UIPalette.dynamic(light: 0x3F6E9C, dark: 0x8DB6DE))
        case .meat: return Color(uiColor: UIPalette.dynamic(light: 0xA8402F, dark: 0xE88A78))
        case .seafood: return Color(uiColor: UIPalette.dynamic(light: 0x2F7F80, dark: 0x79C6C4))
        case .frozen: return Color(uiColor: UIPalette.dynamic(light: 0x4C7FAE, dark: 0x9CC3E6))
        case .pantry: return Color(uiColor: UIPalette.dynamic(light: 0x7D5F42, dark: 0xC9A684))
        case .spices: return Color(uiColor: UIPalette.dynamic(light: 0x6B7230, dark: 0xB9C170))
        case .snacks: return Color(uiColor: UIPalette.dynamic(light: 0xB8692A, dark: 0xEBA66B))
        case .beverages: return Color(uiColor: UIPalette.dynamic(light: 0x72507F, dark: 0xBE9CCB))
        case .household: return Color(uiColor: UIPalette.dynamic(light: 0x5F6A75, dark: 0xA7B1BB))
        case .other: return Theme.inkSecondary
        }
    }
}

struct CategoryBadge: View {
    let category: FoodCategory
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(category.tint)
            .frame(width: size, height: size)
            .background(category.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

// MARK: - Labels and tags

/// Small uppercase section heading with an optional count or note on the right.
struct SectionLabel: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(Theme.inkSecondary)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.inkTertiary)
            }
        }
        .textCase(nil)
    }
}

/// A colored dot plus "2 days" / "Expired". Shows nothing when there is no date worth showing.
struct FreshnessTag: View {
    let freshness: Freshness

    var body: some View {
        if let text = freshness.badgeText {
            HStack(spacing: 5) {
                Circle()
                    .fill(freshness.color)
                    .frame(width: 6, height: 6)
                Text(text)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(freshness.needsAttention ? freshness.color : Theme.inkSecondary)
            }
        }
    }
}

/// Remaining AI credits, shown in the Cook header.
struct CreditPill: View {
    let remaining: Int

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "bolt.fill")
                .font(.caption2)
                .foregroundStyle(remaining > 0 ? Theme.basil : Theme.tomato)
            Text("\(remaining)")
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
            Text(remaining == 1 ? "credit" : "credits")
                .foregroundStyle(Theme.inkSecondary)
        }
        .font(.footnote)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline))
    }
}

// MARK: - Controls

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onBasil)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Theme.basil.opacity(isEnabled ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

/// Capsule filter chip: ink when selected, outlined otherwise.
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
                        .font(.caption.weight(.semibold))
                }
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Theme.paper : Theme.ink)
            .background(isSelected ? Theme.ink : Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : Theme.hairline))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Surfaces

struct SurfaceCard: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .strokeBorder(Theme.hairline)
            )
    }
}

extension View {
    func surfaceCard(padding: CGFloat = 16) -> some View {
        modifier(SurfaceCard(padding: padding))
    }

    /// Paper background behind a List or Form instead of the system gray.
    func paperBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.paper)
    }
}

/// Centered empty state with an icon, serif title, message and optional actions.
struct EmptyState<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 28))
                .foregroundStyle(Theme.basil)
                .frame(width: 68, height: 68)
                .background(Theme.basilSoft, in: Circle())
            Text(title)
                .font(Theme.display(22))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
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
