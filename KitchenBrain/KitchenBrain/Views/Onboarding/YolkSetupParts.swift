// YolkSetupParts.swift
// Kitchen Brain, design Yolk: the pieces the Yolk setup steps (03, 04), the household editor and Settings share
// (kbweb css/yolk.css .who-pill sizes, .yk-stages, .yk-person-switch, .key-secondary.key-sm; js/screens/setup.js
// yolkTableStep and yolkDietStep). Only drawn under `KBDesign.isYolk`; Pilot never reaches these.
//
//     YolkNameTag(name: "Sam", tint: tint, size: .large)             // a person in their food colour, white name
//     YolkSegments(items: stages, selected: member.stage, label: { $0.label }) { stage in ... }
//     Button("Add someone") { ... }.buttonStyle(YolkSmallSecondaryStyle())
//     .background(YolkFieldFace())                                    // the surface field, radius 14

import SwiftUI

// MARK: - The name tag

/// A person as Yolk draws them (yolk.css .who-pill): their food colour (PersonTint.tint), a white 700 name, radius 8, a
/// canvas halo and a soft shadow, as if die-cut and laid on the page. `.small` 24 tall (13), `.regular` 32 (15),
/// `.large` 40 (17), `.title` 48 (26, 800, radius 10) for the 04 title. `picked` gives it the yolk face and ink words.
struct YolkNameTag: View {
    enum Size { case small, regular, large, title }

    let name: String
    let tint: PersonTint
    var size: Size = .regular
    var picked: Bool = false
    /// The halo's colour: canvas on the page, white on the key ("Next: Sam" sits on the graphite key).
    var halo: Color = PilotColor.canvas

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Text(name)
            .font(font)
            .tracking(tracking)
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundStyle(picked ? YolkPalette.onYolk : tint.deep)
            .padding(.horizontal, padding)
            .frame(minHeight: height)
            .background {
                if picked {
                    YolkSelectedFace(shape: shape)
                } else {
                    shape.fill(tint.tint)
                        .background {
                            // The die-cut edge: the halo, a little larger than the tag, carries the shadow.
                            RoundedRectangle(cornerRadius: radius + haloWidth, style: .continuous)
                                .fill(halo)
                                .padding(-haloWidth)
                                .shadow(color: YolkPalette.shadowInk.opacity(0.07), radius: 2.5, x: 0, y: 2)
                                .shadow(color: YolkPalette.shadowInk.opacity(size == .small ? 0 : 0.08), radius: 6,
                                        x: 0, y: size == .title ? 10 : 6)
                        }
                }
            }
    }

    private var height: CGFloat {
        switch size {
        case .small: return 24
        case .regular: return 32
        case .large: return 40
        case .title: return 48
        }
    }

    private var radius: CGFloat { size == .title ? 10 : 8 }

    private var padding: CGFloat {
        switch size {
        case .small: return 8
        case .regular, .large: return 12
        case .title: return 16
        }
    }

    private var haloWidth: CGFloat {
        switch size {
        case .small: return 2
        case .regular, .large: return 2.5
        case .title: return 3
        }
    }

    private var font: Font {
        switch size {
        case .small: return .pilot(.bold, size: 13, relativeTo: .footnote)
        case .regular: return .pilot(.bold, size: 15, relativeTo: .subheadline)
        case .large: return .pilot(.bold, size: 17, relativeTo: .headline)
        case .title: return .pilot(.extraBold, size: 26, relativeTo: .title2)
        }
    }

    private var tracking: CGFloat { size == .title ? -0.52 : -0.01 * 15 }
}

// MARK: - Segments

/// Yolk's segmented row on a grey capsule (yolk.css .segments.yk-stages, .yk-person-switch): a surface track, radius
/// 22, 4 inside; each segment 44 tall, 500 words in ink 2; the picked one wears the yolk face (radius 12, ink ring,
/// deep-yolk lip) with #141414 words. `fills` stretches the segments across the width (the person switch); otherwise
/// each hugs its word (the life stages). One radio group for VoiceOver, its label `label`.
struct YolkSegments<Item: Hashable>: View {
    let items: [Item]
    let selected: Item?
    let title: (Item) -> String
    var fills: Bool = false
    var accessibilityLabel: String = ""
    let onPick: (Item) -> Void

    @Namespace private var face
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                segment(item)
            }
        }
        .padding(4)
        .background(Capsule().fill(PilotColor.surface))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(accessibilityLabel))
    }

    private func segment(_ item: Item) -> some View {
        let on = item == selected
        return Button {
            guard !on else { return }
            withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
                onPick(item)
            }
        } label: {
            Text(title(item))
                .pilotText(.chip)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(on ? YolkPalette.onYolk : PilotColor.ink2)
                .padding(.horizontal, fills ? 12 : 8)
                .frame(maxWidth: fills ? .infinity : nil, minHeight: PilotLayout.minTarget)
                .frame(minWidth: fills ? nil : 46)
                .background {
                    if on {
                        YolkSelectedFace(shape: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .matchedGeometryEffect(id: "yolk.segment", in: face)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .sensoryFeedback(trigger: on) { _, new in new ? Effects.feedback(.selection) : nil }
    }
}

// MARK: - The small secondary key

/// css/yolk.css .key-secondary.key-sm: a white face hugging its 700 words, 44 tall, 20 at the sides, the 1.5 pt
/// #D5D5D8 ring and its 3 pt lip; it goes down onto the lip while pressed. "Add someone".
struct YolkSmallSecondaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SmallSecondaryFace(configuration: configuration)
    }

    private struct SmallSecondaryFace: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = PilotRadius.shape(PilotRadius.key)
            let pressed = configuration.isPressed && isEnabled
            configuration.label
                .pilotText(.label)
                .foregroundStyle(PilotColor.ink)
                .lineLimit(1)
                .padding(.horizontal, 20)
                .frame(minHeight: 48)
                .offset(y: YolkKeyFace.travel(pressed: pressed, small: true))
                .background { YolkSecondaryFace(shape: shape, pressed: pressed, small: true) }
                .padding(.bottom, YolkKeyFace.lip(small: true))
                .opacity(isEnabled ? 1 : 0.35)
                .contentShape(shape)
                .animation(.easeOut(duration: pressed ? 0.06 : 0.09), value: pressed)
        }
    }
}

// MARK: - Fields

/// Every text field's ground: surface, radius 14 in Yolk (yolk.css .field), 16 (the card radius) in Pilot.
struct KBFieldFace: View {
    var color: Color = PilotColor.surface

    var body: some View {
        PilotSurface(shape: AnyShape(PilotRadius.shape(KBFieldFace.radius)), color: color)
    }

    static var radius: CGFloat { KBDesign.isYolk ? PilotRadius.small : PilotRadius.card }
}

/// Yolk's field on white (yolk.css .yk-skip-field): canvas, a hair ring and --e1, radius 14.
struct YolkWhiteFieldFace: View {
    var body: some View {
        Color.clear.yolkCard(cornerRadius: PilotRadius.small)
    }
}

// MARK: - The choice row

/// A single-select answer as a full-width card (kbweb .choice-card, title only): white, a hair ring and --e1, radius
/// 20, 56 tall at least, the 700 title at 16 inside; picked, the yolk face, ink ring and lip with the ink check
/// trailing. One button; VoiceOver hears "selected" on the picked one.
struct YolkChoiceRow: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: PilotSpace.m) {
                Text(title)
                    .pilotText(.label)
                    .foregroundStyle(isSelected ? YolkPalette.onYolk : PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    SelectionCheck().transition(.opacity)
                }
            }
            .padding(.horizontal, PilotSpace.l)
            .padding(.vertical, PilotSpace.m)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        }
        .buttonStyle(YolkChoiceRowStyle(isSelected: isSelected))
        .padding(.bottom, isSelected ? 2 : 0)
        .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion),
                   value: isSelected)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .sensoryFeedback(trigger: isSelected) { _, new in new ? Effects.feedback(.selection) : nil }
    }
}

private struct YolkChoiceRowStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = PilotRadius.shape(PilotRadius.card)
        return configuration.label
            .background {
                if isSelected {
                    YolkSelectedFace(shape: shape)
                } else {
                    Color.clear.yolkCard(pressed: configuration.isPressed)
                }
            }
            .contentShape(shape)
    }
}
