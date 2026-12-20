// KitchenYolk.swift
// Kitchen Brain: the Kitchen tab's own pieces for the Yolk design (kbweb css/yolk.css: .welcome, .confirm-row, .tag-soon,
// .add-plus, .note-card, .past-row, .kitchen-row .art). The Kitchen views branch on `KBDesign.isYolk` and use these;
// under Pilot they keep their Pilot look, so every value here that Pilot also reads resolves to the Pilot number.

import SwiftUI

/// The Kitchen's radii, per design.
enum KitchenShape {
    /// The welcome photo: 26 in Yolk (`.welcome`), the card radius in Pilot.
    static var welcome: CGFloat { KBDesign.isYolk ? PilotRadius.sheet : PilotRadius.card }
    /// A list row's picture: 10 in Yolk (`.kitchen-row .row-art .art`), the thumb radius in Pilot.
    static var rowArt: CGFloat { KBDesign.isYolk ? 10 : PilotRadius.thumb }
    /// Fields: 14 in Yolk (`.field`), the card radius in Pilot (PilotRadius.key is the card radius there).
    static var field: CGFloat { PilotRadius.key }
}

/// A Kitchen sheet's title ("Is this right?", "Which cheese?", the editor's item name): Pilot's head; Yolk's sheet
/// title (`.sheet-title`, 800 28/30), as the web sheets set it.
enum KitchenSheetTitle {
    static var style: PilotTextStyle { KBDesign.isYolk ? .title : .head }
    /// The title's line height, which the close button centres on.
    static var line: CGFloat { KBDesign.isYolk ? 30 : 28 }
}

/// Yolk's tag (`.tag.tag-soon`): the yolk face, radius 8, 700 words in #141414. "Check" after a name (small) and
/// "2 to check" on the confirm row.
struct KitchenYolkTag: View {
    let text: String
    var small: Bool = true

    var body: some View {
        Text(text)
            .pilotText(small ? .tagSmall : .tag)
            .foregroundStyle(YolkPalette.onYolk)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, small ? PilotSpace.s6 : PilotSpace.s)
            .padding(.vertical, small ? PilotSpace.xxs : 3)
            .background(YolkPalette.yolk, in: PilotRadius.shape(8))
    }
}

/// A Yolk card that is a button: white, a 1 pt hair ring, e1; the face shades to surface while pressed.
struct KitchenYolkCardStyle: ButtonStyle {
    var cornerRadius: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        let r = cornerRadius ?? PilotRadius.card
        return configuration.label
            .yolkCard(cornerRadius: r, pressed: configuration.isPressed)
            .contentShape(PilotRadius.shape(r))
    }
}

/// "Is this right?" in Yolk (`.confirm-row`): a white card 52 tall, the label at 16, the yolk tag "6 to check" and a
/// chevron at the end. One button; it opens KitchenConfirmSheet.
struct KitchenYolkConfirmRow: View {
    let title: String
    let value: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PilotSpace.s10) {
                Text(title)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                KitchenYolkTag(text: value, small: false)
                PilotSymbol(.chevronForwardSmall)
                    .foregroundStyle(PilotColor.ink2)
                    .accessibilityHidden(true)
            }
            .padding(.leading, PilotSpace.l)
            .padding(.trailing, PilotSpace.m)
            .padding(.vertical, PilotSpace.s)
            .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(KitchenYolkCardStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(value))
        .accessibilityAddTraits(.isButton)
    }
}

/// The add row's end in Yolk (`.add-plus`): a 32 pt yolk disc with an ink plus. Pilot keeps its ink disc.
struct KitchenAddPlus: View {
    var body: some View {
        let yolk = KBDesign.isYolk
        ZStack {
            Circle().fill(yolk ? YolkPalette.yolk : PilotColor.ink)
            if yolk {
                Circle().strokeBorder(YolkPalette.selShadow.opacity(0.3), lineWidth: 1)
            }
            PilotSymbol(.plus).foregroundStyle(yolk ? YolkPalette.onYolk : PilotColor.onInk)
        }
        .frame(width: 32, height: 32)
        .accessibilityHidden(true)
    }
}

extension View {
    /// A block's ground: Yolk's white card (`.note-card`: hair ring, e1, radius 20), else Pilot's surface block.
    @ViewBuilder func kitchenBlockGround() -> some View {
        if KBDesign.isYolk {
            yolkCard()
        } else {
            background(PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface))
        }
    }
}
