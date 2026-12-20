// PilotPeople.swift
// Kitchen Brain, direction "Pilot": people on screen, in their colours (design-system.md 3.4, 3.5, 3.6, 1.5).
// Package V0b. PersonRef is in PilotShared.swift; the colours come from `PersonTints.resolve(_:cook:)`, once per screen.
//
//     PersonCard(name: m.name, detail: detail, tint: tints[m.id] ?? .honey) { edit(m) }
//     PersonCard(name: "Dad", question: "How old is Dad?", tint: t) { PilotFlowLayout { ... PilotChip(..., onTint: true) ... } }
//     PersonPill(name: m.name, tint: tints[m.id] ?? .honey, isSelected: m.id == selectedID, ringNamespace: ring) { ... }
//     WhoPill(name: "Rosa", tint: t)
//     WhoPill(name: "Dad", tint: t, savedPlate: true)

import SwiftUI

// MARK: - 3.4 Person card (03)

/// Half the grid width at rest: min height 92, padding 16, radius 16, the person's tint. The name in head, the detail
/// at +4 in meta, both in the tint's deep colour, a chevron at top 20, trailing 12. Pressed: a black 6% wash.
/// Asking (03 Dad): full width, the detail is the question, no chevron, and the chips (onTint) sit 12 below it.
struct PersonCard<Asking: View>: View {
    let name: String
    let detail: String
    let tint: PersonTint
    let isAsking: Bool
    let action: (() -> Void)?
    let asking: Asking

    /// Resting card (a button): reads "Elena, You, the cook", hint "Edit".
    init(name: String, detail: String, tint: PersonTint, action: @escaping () -> Void) where Asking == EmptyView {
        self.name = name
        self.detail = detail
        self.tint = tint
        self.isAsking = false
        self.action = action
        self.asking = EmptyView()
    }

    /// Asking card (03 Dad): a container, not a button; its chips are the buttons.
    init(name: String, question: String, tint: PersonTint, @ViewBuilder chips: () -> Asking) {
        self.name = name
        self.detail = question
        self.tint = tint
        self.isAsking = true
        self.action = nil
        self.asking = chips()
    }

    var body: some View {
        if let action, !isAsking {
            Button(action: action) { card }
                .buttonStyle(TintPressStyle())
                .accessibilityHint(Text("Edit"))
        } else {
            card
                .accessibilityElement(children: .contain)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name)
                .pilotText(.head)
                .accessibilityAddTraits(isAsking ? .isHeader : [])
            Text(detail)
                .pilotText(.meta)
                .opacity(KBDesign.isYolk ? 0.88 : 1)                // Yolk: white words on the food, the detail softer
                .padding(.top, 4)
            if isAsking {
                asking.padding(.top, 12)
            }
        }
        .foregroundStyle(tint.deep)
        .frame(maxWidth: .infinity, minHeight: isAsking ? nil : 92 - 32, alignment: .topLeading)
        .padding(16)
        .padding(.trailing, isAsking ? 0 : 16)                   // the chevron's column: text never runs under it
        .overlay(alignment: .topTrailing) {
            if !isAsking {
                PilotSymbol(.chevronForward)
                    .foregroundStyle(tint.deep)
                    .padding(.top, 20)
                    .padding(.trailing, 12)
            }
        }
        .background(PilotRadius.shape(PilotRadius.card).fill(tint.tint))
        .background {
            if KBDesign.isYolk { Color.clear.pilotShadow(.e1, in: PilotRadius.shape(PilotRadius.card), fill: tint.tint) }
        }
    }
}

// MARK: - 3.5 Person pill (04)

/// 44 tall, capsule, padding 0 14, the tint, 600 15/20 in the deep colour. Selected: a 2 pt ink ring outside, nothing
/// else. With `ringNamespace`, the ring moves between pills when the caller changes the selection inside
/// `withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn:reduceMotion:))` (2.9).
struct PersonPill: View {
    let name: String
    let tint: PersonTint
    let isSelected: Bool
    var ringNamespace: Namespace.ID? = nil
    let action: () -> Void

    /// Yolk: a radius-8 tag in the person's food colour, white words; selected, it takes the yolk face, the ink ring and
    /// the lip, with ink words (yolk.css .who-pill.lg, .sel).
    private var shape: AnyShape {
        KBDesign.isYolk ? AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous)) : AnyShape(Capsule())
    }

    var body: some View {
        Button(action: action) {
            Text(name)
                .pilotText(.tag)
                .lineLimit(1)
                .foregroundStyle(KBDesign.isYolk && isSelected ? YolkPalette.onYolk : tint.deep)
                .padding(.horizontal, 14)
                .frame(minHeight: PilotLayout.minTarget)
                .background {
                    if KBDesign.isYolk && isSelected {
                        yolkFace
                    } else {
                        shape.fill(tint.tint)
                    }
                }
                .overlay { if !KBDesign.isYolk { ring } }
        }
        .buttonStyle(TintPressStyle(shape: shape))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(trigger: isSelected) { _, new in new ? Effects.feedback(.selection) : nil }
    }

    @ViewBuilder private var yolkFace: some View {
        let face = YolkSelectedFace(shape: RoundedRectangle(cornerRadius: 8, style: .continuous))
        if let ns = ringNamespace {
            face.matchedGeometryEffect(id: "pilot.personRing", in: ns)
        } else {
            face
        }
    }

    @ViewBuilder private var ring: some View {
        if isSelected {
            let stroke = Capsule().stroke(PilotColor.ink, lineWidth: PilotLine.ring).padding(-1).allowsHitTesting(false)
            if let ns = ringNamespace {
                stroke.matchedGeometryEffect(id: "pilot.personRing", in: ns)
            } else {
                stroke
            }
        }
    }
}

// MARK: - 3.6 Who pill

/// The 28 pt name tag (votes, facts, Ask the table). Never its own accessibility element: its row says the names.
struct WhoPill: View {
    let name: String
    let tint: PersonTint
    /// Closed poll (states.html x2): 75% opacity, 1.14 from its centre, a trailing plate glyph.
    var savedPlate: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            Text(name).pilotText(.tag).lineLimit(1)
            if savedPlate { PlateGlyph() }
        }
        .foregroundStyle(tint.deep)
        .padding(.horizontal, 10)
        .frame(minHeight: KBDesign.isYolk ? 32 : 28)
        .background {
            if KBDesign.isYolk {
                // yolk.css .who-pill: 32 tall, radius 8, the food colour inside a 2.5 pt canvas halo.
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.tint)
                    .overlay {
                        RoundedRectangle(cornerRadius: 9.25, style: .continuous)
                            .stroke(PilotColor.canvas, lineWidth: 2.5).padding(-1.25)
                    }
            } else {
                Capsule().fill(tint.tint)
            }
        }
        .scaleEffect(savedPlate ? 1.14 : 1)
        .opacity(savedPlate ? 0.75 : 1)
        .accessibilityHidden(true)
    }
}

/// The small plate on a saved-plate pill, in the foreground colour: rim r 8.2 (stroke 1.6) and inner r 4.6 (stroke
/// 1.4) in a 20 box, drawn at `size` (16).
private struct PlateGlyph: View {
    var size: CGFloat = 16

    var body: some View {
        let k = size / 20
        ZStack {
            Circle().stroke(lineWidth: 1.6 * k).frame(width: 16.4 * k, height: 16.4 * k)
            Circle().stroke(lineWidth: 1.4 * k).frame(width: 9.2 * k, height: 9.2 * k)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
