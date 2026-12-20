// PilotButtons.swift
// Kitchen Brain, direction "Pilot": buttons (design-system.md 3.1, 2.3) and every press style (2.4). Package V0b.
//
//     Button("Continue") { ... }.buttonStyle(.pilotKey)
//     Button { scan() } label: { Label { Text("Scan") } icon: { PilotSymbol(.cameraSmall) } }.buttonStyle(.pilotKey(.small))
//     Button("Ask the table") { ... }.buttonStyle(.pilotSecondary)
//     Button("Skip") { ... }.buttonStyle(.pilotQuiet(weight: .regular, tone: .secondary))
//     Button("Save") { ... }.buttonStyle(.pilotKey(loading: isSaving))

import Accessibility
import SwiftUI

// MARK: - 3.1 Button style

struct PilotButtonStyle: ButtonStyle {
    enum Kind { case key, secondary, quiet }
    enum Size { case large, small }
    enum Weight { case semibold, regular }
    enum Tone { case primary, secondary }

    var kind: Kind
    var size: Size = .large
    var weight: Weight = .semibold
    var tone: Tone = .primary
    var isLoading = false
    /// Draws the pressed state without a finger (component gallery and screenshots only).
    var showsPressed = false

    func makeBody(configuration: Configuration) -> some View {
        PilotButtonBody(configuration: configuration, style: self)
    }
}

extension ButtonStyle where Self == PilotButtonStyle {
    /// The black key: `.buttonStyle(.pilotKey)`
    static var pilotKey: PilotButtonStyle { PilotButtonStyle(kind: .key) }
    /// `.pilotKey(.small)`, `.pilotKey(loading: isSaving)`
    static func pilotKey(_ size: PilotButtonStyle.Size = .large, loading: Bool = false) -> PilotButtonStyle {
        PilotButtonStyle(kind: .key, size: size, isLoading: loading)
    }
    static var pilotSecondary: PilotButtonStyle { PilotButtonStyle(kind: .secondary) }
    static func pilotSecondary(loading: Bool) -> PilotButtonStyle { PilotButtonStyle(kind: .secondary, isLoading: loading) }
    /// Text buttons: `.pilotQuiet()`, `.pilotQuiet(.small)`, `.pilotQuiet(weight: .regular, tone: .secondary)` (Skip)
    static func pilotQuiet(_ size: PilotButtonStyle.Size = .large, weight: PilotButtonStyle.Weight = .semibold,
                           tone: PilotButtonStyle.Tone = .primary) -> PilotButtonStyle {
        PilotButtonStyle(kind: .quiet, size: size, weight: weight, tone: tone)
    }
}

/// Lays out a Label's symbol and title with the button's gap. `leadingTrim` takes the small key's 16 pt padding to
/// 12 when it has a symbol (3.1). A plain `Button("Title")` has no Label, so none of this applies to it.
private struct PilotButtonLabelStyle: LabelStyle {
    let gap: CGFloat
    let symbolBox: CGFloat
    var leadingTrim: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: gap) {
            configuration.icon.frame(width: symbolBox, height: symbolBox)
            configuration.title
        }
        .padding(.leading, -leadingTrim)
    }
}

private struct PilotButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let style: PilotButtonStyle

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(Effects.settingKey) private var effectsOn = true

    private var large: Bool { style.size == .large }
    private var pressed: Bool { (configuration.isPressed || style.showsPressed) && isEnabled && !style.isLoading }
    private var full: Bool { PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) }
    /// One line at default sizes; two at accessibility sizes (3.1). A key never shows "...".
    private var lines: Int { typeSize.isAccessibilitySize ? 2 : 1 }

    var body: some View {
        Group {
            switch (style.kind, KBDesign.isYolk) {
            case (.key, false): key
            case (.key, true): yolkKey
            case (.secondary, false): secondary
            case (.secondary, true): yolkSecondary
            case (.quiet, _): quiet
            }
        }
        // Loading is not pressable (3.1). The button's action cannot be blocked from a style, so the touch is.
        .allowsHitTesting(!style.isLoading)
        .onChange(of: style.isLoading) { _, loading in
            if loading { AccessibilityNotification.Announcement(String(localized: "Loading")).post() }
        }
    }

    private func label(_ color: Color, text: PilotTextStyle, gap: CGFloat, box: CGFloat, trim: CGFloat = 0) -> some View {
        configuration.label
            .labelStyle(PilotButtonLabelStyle(gap: gap, symbolBox: box, leadingTrim: trim))
            .pilotText(text)
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .lineLimit(lines)
            .minimumScaleFactor(0.85)
            .opacity(style.isLoading ? 0 : 1)                 // stays in layout, so the width does not jump
            .overlay {
                if style.isLoading { ProgressView().tint(color) }
            }
            .animation(PilotMotion.fade, value: style.isLoading)
            .accessibilityValue(style.isLoading ? Text("Loading") : Text(""))
    }

    // MARK: The black key (2.3): face, 3 pt lip, top highlight; pressed down 2 pt, 0.98, lip 1.

    private var key: some View {
        let shape = PilotRadius.shape(large ? PilotRadius.card : PilotRadius.small)
        let color: Color = isEnabled ? PilotColor.onInk : PilotColor.ink2
        return label(color, text: large ? .label : .tag, gap: large ? 10 : 8, box: large ? 24 : 20, trim: large ? 0 : 4)
            .padding(.horizontal, large ? 20 : 16)
            .frame(maxWidth: large ? .infinity : nil, minHeight: large ? PilotLayout.keyHeight : PilotLayout.smallKeyHeight)
            .background { KeyFace(shape: shape, pressed: pressed, enabled: isEnabled) }
            .contentShape(shape)
            .offset(y: pressed ? 2 : 0)
            .scaleEffect(pressed ? 0.98 : 1)
            // The press is the key's state, not an effect: it travels even with Effects off; only the release calms.
            .animation(keyAnimation, value: pressed)
    }

    private var keyAnimation: Animation {
        if pressed { return PilotMotion.keyDown }
        return full ? PilotMotion.keyUp : PilotMotion.fade
    }

    // MARK: Yolk keys (css/yolk.css .key, .key-primary, .key-secondary)

    /// The Yolk Key: radius 14, a graphite face on a 4 pt black lip (3 pt small), 700 white words; pressed it goes
    /// down 3 pt onto a 1 pt lip. Its lip sits under the 56 (44) pt face, so the key takes 4 (3) pt more below.
    /// Disabled: a flat surface-2 face, no lip, ink-3 words (YolkKeyFace).
    private var yolkKey: some View {
        let shape = PilotRadius.shape(PilotRadius.key)
        let small = !large
        return label(isEnabled ? PilotColor.onInk : YolkKeyFace.disabledWords, text: large ? .label : .tag,
                     gap: large ? 10 : 8, box: large ? 22 : 18, trim: large ? 0 : 4)
            .padding(.horizontal, large ? 20 : 16)
            .frame(maxWidth: large ? .infinity : nil, minHeight: large ? PilotLayout.keyHeight : PilotLayout.smallKeyHeight)
            .offset(y: YolkKeyFace.travel(pressed: pressed, small: small))
            .background { YolkKeyFace(shape: shape, pressed: pressed, small: small, enabled: isEnabled) }
            .padding(.bottom, YolkKeyFace.lip(small: small))
            .contentShape(shape)
            .animation(pressed ? .easeOut(duration: 0.06) : (full ? .easeOut(duration: 0.09) : PilotMotion.fade),
                       value: pressed)
    }

    /// The secondary Yolk Key: a white face, a 1.5 pt #D5D5D8 ring and lip, 700 ink words; the same travel.
    private var yolkSecondary: some View {
        let shape = PilotRadius.shape(PilotRadius.key)
        return label(isEnabled ? PilotColor.ink : YolkKeyFace.disabledWords, text: .label, gap: 10, box: 22)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: PilotLayout.keyHeight)
            .offset(y: YolkKeyFace.travel(pressed: pressed))
            .background { YolkSecondaryFace(shape: shape, pressed: pressed, enabled: isEnabled) }
            .padding(.bottom, YolkKeyFace.lip(small: false))
            .contentShape(shape)
            .animation(pressed ? .easeOut(duration: 0.06) : (full ? .easeOut(duration: 0.09) : PilotMotion.fade),
                       value: pressed)
    }

    // MARK: Secondary: surface, no travel (DECISION 3.1).

    private var secondary: some View {
        let shape = PilotRadius.shape(PilotRadius.card)
        let color: Color = isEnabled ? PilotColor.ink : PilotColor.ink2
        return label(color, text: .label, gap: 10, box: 22)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: PilotLayout.keyHeight)
            .background(PilotSurface(shape: AnyShape(shape), color: pressed ? PilotColor.surface2 : PilotColor.surface))
            .contentShape(shape)
    }

    // MARK: Quiet (text) button: 40% while pressed, in at once, out over 150 ms.

    private var quiet: some View {
        let color: Color = !isEnabled || style.tone == .secondary ? PilotColor.ink2 : PilotColor.ink
        let text: PilotTextStyle = large ? (style.weight == .regular ? .say : .label)
                                         : (style.weight == .regular ? .chip : .tag)
        return configuration.label
            .labelStyle(PilotButtonLabelStyle(gap: 6, symbolBox: large ? 20 : 18))
            .pilotText(text)
            .foregroundStyle(color)
            .lineLimit(lines)
            .padding(.horizontal, 12)
            .frame(minHeight: PilotLayout.minTarget)
            .contentShape(Rectangle())
            .opacity(pressed ? 0.4 : 1)
            .animation(pressed ? nil : .easeOut(duration: 0.15), value: pressed)
    }
}

/// The key behind its label: the shadows (each layer on its own copy of the shape, interpolating between .keyRest and
/// .keyPressed as the prototype does), the black lip, then the ink face with its 18% white top line (2.3).
/// Disabled: surface 2, no lip, line or shadow.
private struct KeyFace: View {
    let shape: RoundedRectangle
    let pressed: Bool
    let enabled: Bool

    var body: some View {
        if enabled {
            ZStack {
                // Far shadow: y 10 -> 0, blur 18 -> 0, alpha 0.10 -> 0. Near shadow: .keyRest -> .keyPressed.
                shape.fill(PilotColor.keyLip).pilotShadowLayer(.keyRest, 1, amount: pressed ? 0 : 1)
                shape.fill(PilotColor.keyLip).pilotShadowLayer(pressed ? .keyPressed : .keyRest, 0)
                shape.fill(PilotColor.keyLip).offset(y: pressed ? 1 : 3)
                shape.fill(PilotColor.ink.shadow(.inner(color: PilotColor.keyHighlight, radius: 0, x: 0, y: 1)))
            }
        } else {
            shape.fill(PilotColor.surface2)
        }
    }
}

// MARK: - Icon and back buttons

/// 44 pt icon button (05 camera, 06b close, the search field's clear glyph in #B5B5B5). The label is required.
struct PilotIconButton: View {
    let icon: PilotIcon
    let label: String
    var color: Color = PilotColor.ink
    let action: () -> Void

    init(_ icon: PilotIcon, label: String, color: Color = PilotColor.ink, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.color = color
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            PilotSymbol(icon)
                .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .foregroundStyle(color)
        .accessibilityLabel(Text(label))
    }
}

/// "< Tonight": chevron, 2 pt, the previous title in 400 17/22. Reads "Back, Tonight".
struct PilotBackButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 2) {
                PilotSymbol(.back)
                Text(title).pilotText(.say).lineLimit(1)
            }
            .frame(minHeight: PilotLayout.minTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .foregroundStyle(PilotColor.ink)
        .accessibilityLabel(Text("Back"))
        .accessibilityValue(Text(title))
    }
}

// MARK: - Press styles (2.4)

/// Quiet press: 40% while down, back in 150 ms (text, icon and back buttons).
struct DimOnPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.4 : 1)
            .animation(configuration.isPressed ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Shades while pressed; nothing moves (plain chips, rows, cards that only shade, 2.4). Draws the fill itself.
struct ShadeOnPressStyle: ButtonStyle {
    var shape: AnyShape = AnyShape(PilotRadius.shape(PilotRadius.card))
    var rest: Color = PilotColor.surface
    var pressed: Color = PilotColor.surface2
    /// The Increase Contrast hair border (1.4): on for surface fills, off for canvas and ink fills.
    var outlined: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if KBDesign.isYolk && outlined && rest == PilotColor.surface {
                    // Yolk: a surface card is a white card with a 1 pt hair ring and --e1 (css/yolk.css .card);
                    // pressed, its face shades to surface.
                    shape.fill(configuration.isPressed ? PilotColor.surface : PilotColor.canvas)
                        .overlay { shape.stroke(PilotColor.hair, lineWidth: 1).padding(0.5) }
                        .pilotShadow(.e1, in: shape)
                } else {
                    PilotSurface(shape: shape, color: configuration.isPressed ? pressed : rest, outlined: outlined)
                }
            }
            .contentShape(shape)
    }
}

/// Squeezes to 0.98 while pressed with full motion (dish and vote cards). Otherwise nothing moves and the component
/// shades itself from `\.pilotPressed` (vote card: surface 2; dish card: a black 6% wash on its media), 2.4.
struct SqueezeOnPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { SqueezeBody(configuration: configuration) }

    private struct SqueezeBody: View {
        let configuration: ButtonStyleConfiguration
        @AppStorage(Effects.settingKey) private var effectsOn = true
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let full = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
            let squeeze: CGFloat = full && configuration.isPressed ? 0.98 : 1
            let motion: Animation? = full ? (configuration.isPressed ? PilotMotion.press : PilotMotion.release) : nil
            configuration.label
                .environment(\.pilotPressed, configuration.isPressed)
                .scaleEffect(squeeze)
                .animation(motion, value: configuration.isPressed)
        }
    }
}

/// Passes the press into `\.pilotPressed` and draws nothing: the component shades its own parts (ingredient card).
struct PilotPressReaderStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.pilotPressed, configuration.isPressed)
    }
}

/// No pressed look at all (tab bar items, 3.17).
struct PilotStillPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// Quick answers lift while pressed: up 2 pt, 1.02, the .lifted shadow (full motion), pressed on `press` and released
/// on `release`. Otherwise they shade: a black 4% wash, so #F5F5F5 becomes #EBEBEB (2.4). For capsule labels.
struct LiftOnPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { LiftBody(configuration: configuration) }

    private struct LiftBody: View {
        let configuration: ButtonStyleConfiguration
        @AppStorage(Effects.settingKey) private var effectsOn = true
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let full = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
            let lift: Double = full && configuration.isPressed ? 1 : 0
            let motion: Animation? = full ? (configuration.isPressed ? PilotMotion.press : PilotMotion.release) : nil
            configuration.label
                .background {
                    // The shadow is cast by an opaque capsule under the label's own fill, so only its spill shows.
                    Capsule().fill(PilotColor.canvas).pilotShadowLayer(.lifted, amount: lift)
                }
                .overlay {
                    if !full && configuration.isPressed {
                        Capsule().fill(Color.black.opacity(0.04)).allowsHitTesting(false)
                    }
                }
                .scaleEffect(1 + 0.02 * CGFloat(lift))
                .offset(y: -2 * CGFloat(lift))
                .animation(motion, value: configuration.isPressed)
        }
    }
}

/// A black 6% wash while pressed: tinted things have no surface 2 (DECISION 3.4). Person cards and pills.
struct TintPressStyle: ButtonStyle {
    var shape: AnyShape = AnyShape(PilotRadius.shape(PilotRadius.card))

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                if configuration.isPressed { shape.fill(Color.black.opacity(0.06)).allowsHitTesting(false) }
            }
            .contentShape(shape)
    }
}
