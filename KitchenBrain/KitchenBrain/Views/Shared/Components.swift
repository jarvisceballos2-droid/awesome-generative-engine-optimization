import SwiftUI

// MARK: - Food colors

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
        case .produce, .spices: return Theme.herb
        case .dairy, .frozen, .seafood: return Theme.sky
        case .meat: return Theme.coral
        case .bakery, .snacks: return Theme.butter
        case .pantry, .beverages: return Theme.plum
        case .household, .other: return Theme.textSecondary
        }
    }
}

extension Freshness {
    /// Tile color for food that needs eating soon; nil means the plain surface.
    var tileFill: Color? {
        switch self {
        case .expired: return Theme.coral
        case .today: return Theme.butter
        case .soon: return Theme.herb
        case .fresh, .unknown: return nil
        }
    }

    var tileInk: Color {
        switch self {
        case .expired: return Theme.onCoral
        case .today: return Theme.onButter
        case .soon: return Theme.onHerb
        case .fresh, .unknown: return Theme.text
        }
    }

    var tileBadge: String? {
        switch self {
        case .expired: return "Expired"
        case .today: return "Today"
        case .soon(let days): return days == 1 ? "Tomorrow" : "\(days) days"
        case .fresh(let days): return days <= 7 ? "\(days) days" : nil
        case .unknown: return nil
        }
    }
}

// MARK: - Tiles and badges

/// The colored fridge tile from the draft: amount big, name small, urgency on top.
struct FoodTile: View {
    let name: String
    let amount: String
    let badge: String?
    let fill: Color
    let ink: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let badge {
                Text(badge)
                    .font(Brand.font(12, .semibold))
            }
            Spacer(minLength: 4)
            Text(amount)
                .font(Brand.font(24, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(name)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .opacity(0.85)
        }
        .foregroundStyle(ink)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 96)
        .background(fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

extension FoodTile {
    init(item: PantryItem) {
        let freshness = item.freshness
        self.init(
            name: item.name,
            amount: Quantity.format(item.quantity, unit: item.unit),
            badge: freshness.tileBadge,
            fill: freshness.tileFill ?? Theme.surface,
            ink: freshness.tileInk
        )
    }
}

struct CategoryBadge: View {
    let category: FoodCategory
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(category.tint)
            .frame(width: size, height: size)
            .background(category.tint.opacity(0.16), in: Circle())
    }
}

/// Colored dot plus "2 days" / "Expired". Nothing when there is no date worth showing.
struct FreshnessTag: View {
    let freshness: Freshness

    var body: some View {
        if let text = freshness.tileBadge {
            HStack(spacing: 6) {
                Circle()
                    .fill(freshness.tileFill ?? Theme.textTertiary)
                    .frame(width: 8, height: 8)
                Text(text)
                    .font(Brand.font(13, .semibold))
                    .foregroundStyle(freshness.tileFill ?? Theme.textSecondary)
            }
        }
    }
}

/// Big screen title from the draft ("Tonight"), with an optional note on the right.
struct ScreenTitle<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            Text(title)
                .font(Brand.font(46, .heavy))
                .tracking(-1.6)
                .foregroundStyle(Theme.text)
            Spacer(minLength: 8)
            trailing
        }
    }
}

/// Section heading: "Your fridge" with "20 things" on the right.
struct SectionTitle: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(Brand.font(20, .heavy))
                .tracking(-0.4)
                .foregroundStyle(Theme.text)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

// MARK: - Buttons

/// Rounded pill button. Coral with dark ink by default.
struct PillButtonStyle: ButtonStyle {
    var fill: Color = Theme.coral
    var ink: Color = Theme.onCoral
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Brand.font(17, .semibold))
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(fill.opacity(isEnabled ? 1 : 0.4), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Outlined pill, for the second choice next to a filled one.
struct OutlinePillButtonStyle: ButtonStyle {
    var ink: Color = Theme.text

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Brand.font(17, .semibold))
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .overlay(Capsule().strokeBorder(ink, lineWidth: 2))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }

    static func pill(fill: Color, ink: Color) -> PillButtonStyle {
        PillButtonStyle(fill: fill, ink: ink)
    }
}

extension ButtonStyle where Self == OutlinePillButtonStyle {
    static var outlinePill: OutlinePillButtonStyle { OutlinePillButtonStyle() }
}

/// Round outlined icon button (the shuffle button in the draft).
struct CircleIconButton: View {
    let symbol: String
    let label: String
    var ink: Color = Theme.text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(ink)
                .frame(width: 50, height: 50)
                .overlay(Circle().strokeBorder(ink, lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Capsule chip: cream when selected, dark surface otherwise.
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
                    .font(Brand.font(14, .semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .foregroundStyle(isSelected ? Theme.bg : Theme.tabInactive)
            .background(isSelected ? Theme.text : Theme.surface, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Surfaces

extension View {
    /// Dark rounded card.
    func surfaceCard(padding: CGFloat = 16, radius: CGFloat = 22) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Clears the system background behind a List or Form so the kitchen color shows.
    func kitchenBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.bg)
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
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Theme.onButter)
                .frame(width: 64, height: 64)
                .background(Theme.butter, in: Circle())
            Text(title)
                .font(Brand.font(24, .heavy))
                .tracking(-0.5)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)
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
