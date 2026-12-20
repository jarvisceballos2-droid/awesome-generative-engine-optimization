// YolkComponents.swift
// Kitchen Brain, design Yolk: the shapes Yolk adds to the shared components (css/yolk.css). The Pilot components in
// Views/Pilot branch to these under `KBDesign.isYolk`; a screen can use them directly for its own Yolk layout.
//
//     content.yolkCard()                         // white card: 1 pt hair ring, --e1, radius 20
//     content.yolkSelected(true, cornerRadius: 14) // the pick: yolk face, 1 pt ink ring, 2 pt deep-yolk lip, glow
//     YolkDot()                                  // the 12 pt yolk dot ("Tonight, I'd make", photo tags)
//     YolkMark().frame(width: 32)                // the thinking-egg mark (yolk-mark.svg), in ink
//     YolkKeyFace(shape:, pressed:, enabled:)    // the Yolk Key behind a label: ink face, black lip, highlight
//     YolkDecisionKey(...)                       // the decision ("Cook this"): PilotSlider draws it under Yolk
//
// Rules from the identity: yolk marks only the pick (a fill or the dot, never text); lips only on keys and on what is
// selected; cards are white with a hairline and one soft shadow; words on yolk are always #141414.

import Accessibility
import SwiftUI

// MARK: - Cards and the selected look

extension View {
    /// Yolk's card: canvas, a 1 pt hair ring inside, `--e1` (0 1 2 .05, 0 2 6 .06), radius 20 (PilotRadius.card).
    /// `pressed` shades the face to surface (a card that is a button).
    func yolkCard(cornerRadius r: CGFloat = PilotRadius.card, pressed: Bool = false) -> some View {
        let shape = PilotRadius.shape(r)
        return background {
            shape.fill(pressed ? PilotColor.surface : PilotColor.canvas)
                .overlay { shape.strokeBorder(PilotColor.hair, lineWidth: 1) }
                .pilotShadow(.e1, in: shape)
        }
    }

    /// Yolk's selected treatment (`--sel`): the yolk face, a 1 pt ink ring inside, a 2 pt deep-yolk lip under it and
    /// a soft brown glow. Off: nothing (the caller draws its resting look). Words on it go #141414 (YolkPalette.onYolk).
    func yolkSelected(_ on: Bool, cornerRadius r: CGFloat = PilotRadius.small, ringWidth: CGFloat = 1,
                      lip: CGFloat = 2, lipColor: Color = YolkPalette.yolkDeep) -> some View {
        background {
            if on { YolkSelectedFace(shape: PilotRadius.shape(r), ringWidth: ringWidth, lip: lip, lipColor: lipColor) }
        }
    }
}

/// The selected face drawn on its own (behind a label): glow, lip, yolk face, ink ring.
struct YolkSelectedFace<S: InsettableShape>: View {
    let shape: S
    var ringWidth: CGFloat = 1
    var lip: CGFloat = 2
    var lipColor: Color = YolkPalette.yolkDeep
    var face: Color = YolkPalette.yolk

    var body: some View {
        ZStack {
            shape.fill(lipColor)
                .shadow(color: YolkPalette.selShadow.opacity(0.18), radius: 3, x: 0, y: 3)
                .offset(y: lip)
            shape.fill(face)
            shape.strokeBorder(YolkPalette.onYolk, lineWidth: ringWidth)
        }
    }
}

/// The 12 pt yolk dot with its faint inner rim (rgba(150, 95, 0, 0.3)): "Tonight, I'd make", photo tags, the poll.
struct YolkDot: View {
    var size: CGFloat = 12

    var body: some View {
        Circle()
            .fill(YolkPalette.yolk)
            .overlay { Circle().strokeBorder(YolkPalette.selShadow.opacity(0.3), lineWidth: 1) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - The tick

/// Yolk's include tick for a list row (yolk.css .tick): a 24 pt rounded square (radius 8). Off: a 1.5 pt line-grey
/// ring. On: the yolk with a 1.5 pt ink ring and an ink check. (`SelectionCheck` is the selected card's mark.)
struct YolkTick: View {
    let isOn: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            if isOn {
                shape.fill(YolkPalette.yolk)
                shape.strokeBorder(YolkPalette.onYolk, lineWidth: 1.5)
                PilotSymbol(.check).foregroundStyle(YolkPalette.onYolk)
            } else {
                shape.strokeBorder(PilotColor.line, lineWidth: 1.5)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

// MARK: - The mark

/// Yolk's mark (kbweb img/yolk-mark.svg, design/c-yolk/mark.svg): the thinking egg, its yolk cut out, and two trailing
/// dots, in a 804 x 720 box. Fills its frame keeping the aspect (use a width; 32 x 29 in the bars). `yolk` fills the
/// cut-out with the yolk, as the app icon does.
struct YolkMark: View {
    var color: Color = PilotColor.ink
    var yolk: Bool = false

    static let aspect: CGFloat = 804.0 / 720.0

    var body: some View {
        Canvas { context, size in
            let k = min(size.width / 804, size.height / 720)
            var c = context
            c.translateBy(x: (size.width - 804 * k) / 2, y: (size.height - 720 * k) / 2)
            c.scaleBy(x: k, y: k)
            if yolk { c.fill(Self.yolkPath, with: .color(YolkPalette.yolk)) }
            c.fill(Self.egg, with: .color(color), style: FillStyle(eoFill: true))
            c.fill(Self.dots, with: .color(color))
        }
        .aspectRatio(Self.aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private static let egg: Path = YolkPathText.path("M274.6 193.4C267.4 145.9 284.6 98 320.5 66C356.4 34 405.9 22.4 452.3 35C484.5 43.8 518.9 39.6 548.1 23.4C613.7 -12.9 695.3 -2.3 749.4 49.6C803.5 101.6 817.4 182.7 783.8 249.7C771.2 274.8 767.2 303.4 772.5 331C782 380.8 764.7 432 727 465.9C689.2 499.8 636.5 511.5 588 496.8C555.7 487 520.8 490.3 491 506.1C424.4 541.4 342.6 528.9 289.5 475.3C236.5 421.8 224.7 339.9 260.6 273.6C273.9 249.1 278.8 220.9 274.6 193.4ZM461 205C461 278.5 520.5 338 594 338C667.5 338 727 278.5 727 205C727 131.5 667.5 72 594 72C520.5 72 461 131.5 461 205Z")
    private static let dots: Path = YolkPathText.path("M281.4 545.9C281.4 595.6 241.1 635.9 191.4 635.9C141.7 635.9 101.4 595.6 101.4 545.9C101.4 496.2 141.7 455.9 191.4 455.9C241.1 455.9 281.4 496.2 281.4 545.9ZM121.6 658.8C121.6 691.9 94.7 718.8 61.6 718.8C28.5 718.8 1.6 691.9 1.6 658.8C1.6 625.7 28.5 598.8 61.6 598.8C94.7 598.8 121.6 625.7 121.6 658.8Z")
    private static let yolkPath = Path(ellipseIn: CGRect(x: 461, y: 72, width: 266, height: 266))
}

/// Absolute M, L, C, Z path text (as YolkStickerData writes it) into a Path.
enum YolkPathText {
    static func path(_ d: String) -> Path {
        YolkStickerCache.parse("F000000 " + d).first?.path ?? Path()
    }
}

// MARK: - The Yolk Key

/// The Yolk Key behind its label (css/yolk.css .key-primary): a graphite face (#2B2B2B) with a 16% white top line on a
/// 4 pt black lip (3 pt small), shadows 0 6 8 .16 and 0 14 24 .12. Pressed: down 3 pt onto a 1 pt lip, face #262626,
/// an inner shade. The label sits on the face: offset it by `YolkKeyFace.travel(pressed:)` with the face.
/// Disabled: a flat surface-2 face with no lip and no shadow (the caller sets ink-3 words), like the web's waiting
/// key ("Pick one above"); the lip's space stays, so nothing moves when it turns on.
struct YolkKeyFace: View {
    let shape: RoundedRectangle
    let pressed: Bool
    var small: Bool = false
    var enabled: Bool = true

    /// The words on a disabled key.
    static var disabledWords: Color { PilotColor.ink3 }

    static func lip(small: Bool) -> CGFloat { small ? 3 : 4 }
    /// How far the face goes down when pressed.
    static func travel(pressed: Bool, small: Bool = false) -> CGFloat { pressed ? lip(small: small) - 1 : 0 }

    /// The face's fill. At rest it carries only the top highlight: a second inner shadow in a clear colour made
    /// the whole face draw clear on the simulator (a white key with white words).
    private static func face(pressed: Bool) -> AnyShapeStyle {
        if pressed {
            return AnyShapeStyle(YolkPalette.keyPressed
                .shadow(.inner(color: PilotColor.keyHighlight.opacity(0.5), radius: 0, x: 0, y: 1))
                .shadow(.inner(color: Color.black.opacity(0.35), radius: 2, x: 0, y: 2)))
        }
        return AnyShapeStyle(PilotColor.keyFace.shadow(.inner(color: PilotColor.keyHighlight, radius: 0, x: 0, y: 1)))
    }

    var body: some View {
        let lip = Self.lip(small: small)
        if !enabled {
            shape.fill(PilotColor.surface2)
        } else {
        ZStack {
            // Far shadow and near shadow, cast by the lip (it is the key's lowest edge).
            shape.fill(PilotColor.keyLip).offset(y: lip)
                .pilotShadowLayer(.keyRest, 1, amount: pressed ? 0 : (small ? 0.6 : 1))
            shape.fill(PilotColor.keyLip).offset(y: pressed ? 1 : lip)
                .pilotShadowLayer(pressed ? .keyPressed : .keyRest, 0, amount: small && !pressed ? 0.8 : 1)
            shape.fill(Self.face(pressed: pressed))
                .offset(y: Self.travel(pressed: pressed, small: small))
        }
        }
    }
}

/// The secondary key (css/yolk.css .key-secondary): a white face, a 1.5 pt #D5D5D8 ring and a 4 pt #D5D5D8 lip
/// (3 pt small), soft shadows 0 6 10 .06 and 0 12 22 .05. Pressed: down 3 pt onto a 1 pt lip, a faint inner shade.
/// Disabled: flat, the hair ring only, no lip.
struct YolkSecondaryFace: View {
    let shape: RoundedRectangle
    let pressed: Bool
    var small: Bool = false
    var enabled: Bool = true

    var body: some View {
        let lip = YolkKeyFace.lip(small: small)
        let travel = YolkKeyFace.travel(pressed: pressed, small: small)
        if !enabled {
            shape.fill(PilotColor.canvas).overlay { shape.strokeBorder(PilotColor.hair, lineWidth: 1.5) }
        } else {
        ZStack {
            shape.fill(YolkPalette.secondaryLip).offset(y: pressed ? 1 : lip)
                .shadow(color: YolkPalette.shadowInk.opacity(pressed ? 0 : 0.05), radius: 11, x: 0, y: 12)
                .shadow(color: YolkPalette.shadowInk.opacity(pressed ? 0 : 0.06), radius: 5, x: 0, y: 6)
            shape.fill(pressed
                       ? AnyShapeStyle(PilotColor.canvas.shadow(.inner(color: YolkPalette.shadowInk.opacity(0.08),
                                                                      radius: 1.5, x: 0, y: 2)))
                       : AnyShapeStyle(PilotColor.canvas))
                .overlay { shape.strokeBorder(pressed ? YolkPalette.secondaryLipPressed : YolkPalette.secondaryLip,
                                              lineWidth: 1.5) }
                .offset(y: travel)
        }
        }
    }
}

// MARK: - The decision key (PilotSlider under Yolk)

/// The Yolk Key for the decision ("Cook this", "Close poll, cook the stew"): no knob and no drag, a key you press,
/// the yolk dot before the word. A tap seats it: the key goes down and stays down (the dot squashes), the label turns
/// to the seated words, the seat haptic and sound play and `onSeat` runs. A seated key with `onUnseat` pops back up on
/// a second tap. VoiceOver, Voice Control and Switch Control activate it the same way (and hear the seated words).
struct YolkDecisionKey: View {
    let restLabel: String
    let seatedLabel: String
    @Binding var isSeated: Bool
    var seatFeedback: Haptic = .primary
    var onSeat: () -> Void = {}
    var onUnseat: (() -> Void)? = nil
    /// Draws without taking taps (the gallery, screenshots).
    var still: Bool = false

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button { activate(announce: false) } label: {
            Text(isSeated ? seatedLabel : restLabel)
        }
        .buttonStyle(YolkDecisionKeyStyle(isSeated: isSeated, canUnseat: onUnseat != nil))
        .allowsHitTesting(!still)
        .accessibilityLabel(Text(isSeated ? seatedLabel : restLabel))
        .accessibilityAddTraits(isSeated ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(isSeated ? (onUnseat == nil ? Text("") : Text("Double-tap to undo.")) : Text("Double-tap to start."))
        .accessibilityAction { activate(announce: true) }
    }

    private func activate(announce: Bool) {
        guard isEnabled else { return }
        if isSeated {
            guard let onUnseat else { return }
            isSeated = false
            onUnseat()
        } else {
            isSeated = true
            Effects.play(seatFeedback)
            PilotSound.shared.play(.seat)
            if announce { AccessibilityNotification.Announcement(seatedLabel).post() }
            onSeat()
        }
    }
}

/// The decision key's look: the Yolk Key, 56 tall, the yolk dot 12 before the 700 label; down while pressed and while
/// seated (css/yolk.css .pilot-slider, .is-seated: the dot squashes to 1.22 x 0.78, the words centre).
struct YolkDecisionKeyStyle: ButtonStyle {
    let isSeated: Bool
    var canUnseat: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        YolkDecisionKeyBody(configuration: configuration, isSeated: isSeated, canUnseat: canUnseat)
    }

    private struct YolkDecisionKeyBody: View {
        let configuration: ButtonStyleConfiguration
        let isSeated: Bool
        let canUnseat: Bool
        @Environment(\.isEnabled) private var isEnabled
        @AppStorage(Effects.settingKey) private var effectsOn = true
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.dynamicTypeSize) private var typeSize

        private var down: Bool {
            isSeated || (configuration.isPressed && isEnabled && !(isSeated && !canUnseat))
        }

        var body: some View {
            let shape = PilotRadius.shape(PilotRadius.key)
            let full = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
            HStack(spacing: 12) {
                Circle()
                    .fill(YolkPalette.yolk.shadow(.inner(color: YolkPalette.selShadow.opacity(0.35), radius: 0, x: 0, y: -1.5)))
                    .frame(width: 16, height: 16)
                    .scaleEffect(x: down ? 1.22 : 1, y: down ? 0.78 : 1)
                    .opacity(isEnabled ? 1 : 0.5)
                    .accessibilityHidden(true)
                configuration.label
                    .pilotText(.label)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(isEnabled ? PilotColor.onInk : YolkKeyFace.disabledWords)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: PilotLayout.keyHeight)
            .offset(y: YolkKeyFace.travel(pressed: down))
            .background { YolkKeyFace(shape: shape, pressed: down, enabled: isEnabled) }
            .padding(.bottom, YolkKeyFace.lip(small: false))
            .contentShape(shape)
            .animation(full ? .easeOut(duration: 0.09) : nil, value: down)
        }
    }
}

// MARK: - The header mark

/// The brand mark at the leading edge of the flow and asking bars: the thinking egg (32 x 29, yolk lit) in Yolk, the
/// oven (28 wide) in Pilot. Decorative.
struct KBHeaderMark: View {
    var body: some View {
        if KBDesign.isYolk {
            YolkMark(yolk: true).frame(width: 32, height: 32 / YolkMark.aspect)
        } else {
            OvenMark().frame(width: 28)
        }
    }
}
