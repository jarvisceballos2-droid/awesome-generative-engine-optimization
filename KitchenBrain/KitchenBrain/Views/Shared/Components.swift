import Foundation
import SwiftUI

// The components the current screens share, drawn with the Pilot tokens (design-system.md sections 1 to 3) until the
// Pilot screens replace them. Every name, initialiser and modifier keeps its old signature.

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

    /// The category glyph's colour. Pilot draws icons in its greys, never in a category colour (1.1).
    var tint: Color { PilotColor.ink2 }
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

    /// Ink for what needs doing (past its date, today, soon), ink 2 for the rest. Never red: red is never text (1.1).
    var labelColor: Color {
        switch self {
        case .expired, .today, .soon: return PilotColor.ink
        case .fresh, .unknown: return PilotColor.ink2
        }
    }
}

/// The category's glyph in ink 2 on a white rounded square with a hair line, so it reads on the white ground and on
/// surface rows alike. Decorative: the row names the item.
struct CategoryIcon: View {
    let category: FoodCategory
    var size: CGFloat = 36

    var body: some View {
        let shape = PilotRadius.shape(size > 48 ? PilotRadius.small : PilotRadius.thumb)
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(category.tint)
            .frame(width: size, height: size)
            .background(PilotColor.canvas, in: shape)
            .overlay { shape.strokeBorder(PilotColor.hair, lineWidth: PilotLine.hairline) }
            .accessibilityHidden(true)
    }
}

// MARK: - Text

/// A short label line ("Tuesday, December 1"): Pilot's strong meta, Figtree 600 15/20. Pilot sets no capitals, so
/// the text shows as written.
struct SmallCaps: View {
    let text: String
    var color: Color = Theme.inkSecondary

    init(_ text: String, color: Color = Theme.inkSecondary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .pilotText(.metaStrong)
            .foregroundStyle(color)
    }
}

/// Screen header: the label line over the Pilot screen title (600 28/32).
struct ScreenHeader<Trailing: View>: View {
    let eyebrow: String
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                SmallCaps(eyebrow)
                Text(title)
                    .pilotText(.title)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

// MARK: - Photos and people

/// A dish picture filling its frame: its bundled photo (DishPhotos), scaled down to the frame off the
/// main thread and faded in over the dish's tint (spec h6, PERF-08), or else the dish's Pilot tile (3.13: never a
/// grey box, never words). Size and clip it at the call site.
/// Only the title is known here, so the tile is `DishMotif.forDish(title:)` in the motif's own tint (motifs-extra,
/// no style guard): `DishArt.of` with an empty style would rule out every animal motif, and "Chicken soup" would lose
/// its chicken. A view that has the dish should draw `DishTile` with `DishArt.of(draft)` instead.
struct DishPhoto: View {
    let title: String

    var body: some View {
        let motif = DishMotif.forDish(title: title)
        if let name = DishPhotos.asset(for: title), DishPhotos.photoAssets.contains(name) {
            DishPhotoFill(source: .asset(name), placeholder: motif.tint.background)
                .accessibilityHidden(true)
                .accessibilityIgnoresInvertColors()
        } else {
            DishTile(motif, tint: motif.tint, cornerRadius: 0)
        }
    }
}

/// The household as overlapping discs in each person's Pilot colour (1.5) with a person glyph, never initials, and
/// "+N" past two. Hidden from VoiceOver: the names are written beside it (Settings) or its button says what it is.
struct AvatarStack: View {
    let members: [HouseholdMember]

    var body: some View {
        let tints = Self.tints(for: members)
        HStack(spacing: -8) {
            ForEach(Array(members.prefix(2).enumerated()), id: \.element.id) { index, member in
                PersonDisc(tint: tints[member.id] ?? (index == 0 ? .honey : .sage))
            }
            if members.count > 2 {
                Text("+\(members.count - 2)")
                    .font(.pilot(.semibold, fixedSize: 13))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(PilotColor.onInk)
                    .frame(width: 32, height: 32)
                    .background(PilotColor.ink, in: Circle())
                    .overlay { Circle().strokeBorder(PilotColor.canvas, lineWidth: PilotLine.ring) }
            }
        }
        .accessibilityHidden(true)
    }

    /// Each member's colour as PersonTints would give it, read without writing: the Pilot screens store it.
    private static func tints(for members: [HouseholdMember]) -> [UUID: PersonTint] {
        let keys = members.map(\.id.uuidString)
        let map = PersonTints.assign(keys, cook: keys.first, stored: PersonTints.storedMap(.standard))
        var out: [UUID: PersonTint] = [:]
        for member in members {
            out[member.id] = map[member.id.uuidString].flatMap(PersonTint.init(rawValue:))
        }
        return out
    }
}

/// One person in AvatarStack: their tint, a person glyph in their deep colour, a 2 pt white ring.
private struct PersonDisc: View {
    let tint: PersonTint

    var body: some View {
        Image(systemName: "person.fill")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(tint.deep)
            .frame(width: 32, height: 32)
            .background(tint.tint, in: Circle())
            .overlay { Circle().strokeBorder(PilotColor.canvas, lineWidth: PilotLine.ring) }
    }
}

// MARK: - Buttons

/// Full-width key. An ink fill (the default, `.accentPill`, `.darkPill`) is Pilot's black key (2.3): the 3 pt lip,
/// the white top line and the key shadows; pressed it goes down 2 pt to 0.98 on a 1 pt lip (keyDown in; keyUp out, or
/// a 150 ms fade without full motion). A light fill (`.whitePill`, over a photo) is a flat face that shades while
/// pressed. Disabled: surface 2 with an ink 2 label. Figtree 600 17/22, or the small key's 600 15/20 under 50 pt (50 is
/// halfway between the 44 and 56 pt keys). `height` is the least height, so larger text grows the key instead of
/// cutting it; radius 16 (12 under 50 pt).
///
/// Yolk: a dark fill is the Yolk Key itself (PilotButtonStyle's key: radius 14, graphite face on the black lip), small
/// under 50 pt; a light fill stays the flat face over a photo.
struct FilledPillStyle: ButtonStyle {
    var fill: Color = Theme.accent
    var ink: Color = .white
    var height: CGFloat = PilotLayout.keyHeight

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if KBDesign.isYolk && !isLightFill(fill) {
            PilotButtonStyle(kind: .key, size: height >= 50 ? .large : .small).makeBody(configuration: configuration)
        } else {
            PillKeyBody(configuration: configuration, fill: fill, ink: ink, height: height)
        }
    }
}

/// Pilot's secondary button (3.1): surface, ink label 600 17/22, 56 tall, radius 16, surface 2 while pressed, no
/// travel. With a white `ink` (over a photo) the face is white at 16%.
///
/// Yolk: on the ground it is the white secondary key (ring and grey lip); over a photo it keeps the white 16% face.
struct OutlinePillStyle: ButtonStyle {
    var ink: Color = Theme.ink

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if KBDesign.isYolk && !isLightFill(ink) {
            PilotButtonStyle(kind: .secondary).makeBody(configuration: configuration)
        } else {
            PillSecondaryBody(configuration: configuration, ink: ink)
        }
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

/// True for the light fills a key draws flat (white, canvas, surface).
private func isLightFill(_ color: Color) -> Bool {
    color == Color.white || color == PilotColor.canvas || color == PilotColor.onInk || color == PilotColor.surface
}

private struct PillKeyBody: View {
    let configuration: ButtonStyleConfiguration
    let fill: Color
    let ink: Color
    let height: CGFloat

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(Effects.settingKey) private var effectsOn = true

    private var large: Bool { height >= 50 }
    private var pressed: Bool { configuration.isPressed && isEnabled }
    /// The black key travels; a flat light face only shades.
    private var travels: Bool { isEnabled && !isLightFill(fill) }

    var body: some View {
        let shape = PilotRadius.shape(large ? PilotRadius.card : PilotRadius.small)
        configuration.label
            .pilotText(large ? .label : .tag)
            .foregroundStyle(isEnabled ? ink : PilotColor.ink2)
            .multilineTextAlignment(.center)
            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, large ? 20 : 16)
            .frame(maxWidth: .infinity, minHeight: height)
            .background { face(shape) }
            .contentShape(shape)
            .offset(y: travels && pressed ? 2 : 0)
            .scaleEffect(travels && pressed ? 0.98 : 1)
            .animation(animation, value: pressed)
    }

    @ViewBuilder private func face(_ shape: RoundedRectangle) -> some View {
        if !isEnabled {
            shape.fill(PilotColor.surface2)
        } else if isLightFill(fill) {
            shape.fill(fill).overlay {
                if pressed { shape.fill(Color.black.opacity(0.06)) }
            }
        } else {
            PillKeyFace(shape: shape, fill: fill, pressed: pressed)
        }
    }

    /// Press-in on keyDown; the release springs back on keyUp with full motion, otherwise a 150 ms fade (2.3).
    private var animation: Animation {
        if pressed { return PilotMotion.keyDown }
        return PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) ? PilotMotion.keyUp : PilotMotion.fade
    }
}

/// The black key behind its label (2.3): the far and near key shadows, each on its own copy of the shape; the black
/// lip 3 pt below the face (1 pt pressed); the face with its 18% white top line.
private struct PillKeyFace: View {
    let shape: RoundedRectangle
    let fill: Color
    let pressed: Bool

    var body: some View {
        let far = Self.layer(.keyRest, 1)
        let near = Self.layer(pressed ? .keyPressed : .keyRest, 0)
        ZStack {
            shape.fill(PilotColor.keyLip)
                .shadow(color: Color.black.opacity(pressed ? 0 : far.opacity), radius: pressed ? 0 : far.radius,
                        x: 0, y: pressed ? 0 : far.y)
            shape.fill(PilotColor.keyLip)
                .shadow(color: Color.black.opacity(near.opacity), radius: near.radius, x: 0, y: near.y)
            shape.fill(PilotColor.keyLip)
                .offset(y: pressed ? 1 : 3)
            shape.fill(fill.shadow(.inner(color: PilotColor.keyHighlight, radius: 0, x: 0, y: 1)))
        }
    }

    private static func layer(_ token: PilotShadow, _ index: Int) -> PilotShadowLayer {
        let layers = token.layers
        return layers.indices.contains(index) ? layers[index] : PilotShadowLayer(opacity: 0, radius: 0, y: 0)
    }
}

private struct PillSecondaryBody: View {
    let configuration: ButtonStyleConfiguration
    let ink: Color

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = PilotRadius.shape(PilotRadius.card)
        let pressed = configuration.isPressed && isEnabled
        let overPhoto = isLightFill(ink)
        configuration.label
            .pilotText(.label)
            .foregroundStyle(isEnabled ? ink : (overPhoto ? ink.opacity(0.5) : PilotColor.ink2))
            .multilineTextAlignment(.center)
            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: PilotLayout.keyHeight)
            .background {
                if overPhoto {
                    shape.fill(Color.white.opacity(pressed ? 0.24 : 0.16))
                } else {
                    SharedSurfaceFill(shape: shape, color: pressed ? PilotColor.surface2 : PilotColor.surface)
                }
            }
            .contentShape(shape)
    }
}

/// A white disc over a photo with an ink glyph and the float shadow (Pilot's floating controls); 44 pt to touch.
struct GlassCircleButton: View {
    let symbol: String
    let label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(PilotColor.ink)
                .frame(width: 40, height: 40)
                .background(PilotColor.canvas, in: Circle())
                .pilotShadow(.float, in: Circle())
                .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityLabel(label)
    }
}

/// Round icon button ("shuffle"): a surface disc with an ink glyph, or a white 16% disc when `ink` is white (over a
/// photo). Dims while pressed, like Pilot's icon buttons.
struct OutlineCircleButton: View {
    let symbol: String
    let label: String
    var ink: Color = Theme.ink
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(ink)
                .frame(width: 52, height: 52)
                .background(isLightFill(ink) ? Color.white.opacity(0.16) : PilotColor.surface, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityLabel(label)
    }
}

/// Pilot's check: an ink disc with a white bold check, or an empty ring in the line grey.
struct CheckCircle: View {
    let isOn: Bool
    var size: CGFloat = 24

    var body: some View {
        // Yolk's check (`.sel-check`): an ink disc with a yolk tick; off, the same line ring.
        let tick = KBDesign.isYolk ? YolkPalette.yolk : PilotColor.onInk
        ZStack {
            Circle()
                .fill(isOn ? PilotColor.ink : Color.clear)
            Circle()
                .strokeBorder(isOn ? PilotColor.ink : PilotColor.line, lineWidth: 1.5)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(tick)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Pilot's toggle chip (3.3): 44 tall capsule, surface with 400 15/20 ink; on, ink with 600 15/20 white and a leading
/// check. Shades while pressed (surface 2, or #2E2E2E when on). A `symbol` leads the title while the chip is off.
/// Plays the selection haptic when it turns on (Effects on).
struct Chip: View {
    let title: String
    var symbol: String? = nil
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Effects.settingKey) private var effectsOn = true

    var body: some View {
        Group {
            if KBDesign.isYolk {
                yolkChip
            } else {
                pilotChip
            }
        }
        .opacity(isEnabled ? 1 : 0.4)
        .animation(PilotMotion.gated(.easeOut(duration: 0.1), effectsOn: effectsOn, reduceMotion: reduceMotion),
                   value: isSelected)
        .sensoryFeedback(trigger: isSelected) { _, now in now ? Effects.feedback(.selection) : nil }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var pilotChip: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                leading
                Text(title)
                    .pilotText(isSelected ? .tag : .chip)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: PilotLayout.minTarget)
            .foregroundStyle(isSelected ? PilotColor.onInk : PilotColor.ink)
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Capsule()),
                                       rest: isSelected ? PilotColor.ink : PilotColor.surface,
                                       pressed: isSelected ? PilotColor.trail : PilotColor.surface2,
                                       outlined: !isSelected))
    }

    /// Yolk's chip (`.chip`): white, radius 14, hair ring and e1; on, the yolk face with the ink ring and deep-yolk
    /// lip, 500 words in #141414 and no check (the face says it).
    private var yolkChip: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol, !isSelected {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 16, height: 16)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .pilotText(.chip)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: PilotLayout.minTarget)
            .foregroundStyle(isSelected ? YolkPalette.onYolk : PilotColor.ink)
        }
        .buttonStyle(YolkChipStyle(on: isSelected))
    }

    @ViewBuilder private var leading: some View {
        if isSelected {
            PilotSymbol(.check)
        } else if let symbol {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Surfaces

extension View {
    /// Pilot surface card: #F5F5F5, corners of 16 (a smaller radius is kept), the hair border under Increase Contrast.
    /// Yolk: the white card (hair ring, e1, radius 20).
    @ViewBuilder func card(padding: CGFloat = 16, radius: CGFloat = 20) -> some View {
        if KBDesign.isYolk {
            self
                .padding(padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .yolkCard(cornerRadius: min(radius, PilotRadius.card))
        } else {
            self
                .padding(padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { SharedSurfaceFill(shape: PilotRadius.shape(min(radius, PilotRadius.card)), color: Theme.card) }
        }
    }

    /// The white Pilot ground behind a List or Form instead of the system gray.
    func kitchenBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.bg)
    }
}

/// A filled rounded rectangle with the 1 pt hair border Increase Contrast adds to surface fills (1.4).
private struct SharedSurfaceFill: View {
    let shape: RoundedRectangle
    let color: Color
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        shape.fill(color)
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(PilotColor.hair, lineWidth: PilotLine.hairline)
                }
            }
    }
}

/// Section header for grouped lists ("Produce"): Pilot's section head, 600 22/28 ink, with a meta count.
struct GroupHeader: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
            Spacer(minLength: 8)
            if let detail {
                Text(detail)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
            }
        }
        .textCase(nil)
        .padding(.bottom, 4)
    }
}

/// Pilot's empty state (3.23), at the margin: the symbol on a surface slot, the head (600 22/28), one or two
/// sentences in ink 2 (400 17/24), then the actions 24 below.
struct EmptyState<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(PilotColor.ink)
                .frame(width: 56, height: 56)
                .background(PilotColor.surface, in: PilotRadius.shape(PilotRadius.small))
                .accessibilityHidden(true)
            Text(title)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 20)
            Text(message)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            actions
                .padding(.top, 24)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
    }
}

extension EmptyState where Actions == EmptyView {
    init(symbol: String, title: String, message: String) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}

/// Round icon button for headers: a surface disc with an ink glyph, or an ink disc with a white glyph when `filled`.
/// 44 pt to touch; dims while pressed.
struct RoundIconButton: View {
    let symbol: String
    let label: String
    var filled = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(filled ? PilotColor.onInk : PilotColor.ink)
                .frame(width: 40, height: 40)
                .background(filled ? PilotColor.ink : PilotColor.surface, in: Circle())
                .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityLabel(label)
    }
}

/// Pilot's search field (3.11): surface, 52 tall, radius 16; the magnifying glass, then the field in 400 17/24 ink
/// with its prompt in ink 2; with text, the #B5B5B5 clear button.
struct SearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            PilotSymbol(.search)
                .foregroundStyle(PilotColor.ink)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(PilotColor.ink2))
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .tint(PilotColor.ink)
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    PilotSymbol(.clear)
                        .foregroundStyle(PilotColor.clearGlyph)
                        .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(DimOnPressStyle())
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 0)
        .frame(minHeight: 52)
        // Radius 16; Yolk's fields are 14 (PilotRadius.key).
        .background { SharedSurfaceFill(shape: PilotRadius.shape(PilotRadius.key), color: PilotColor.surface) }
    }
}
