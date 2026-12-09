// AskCards.swift
// Kitchen Brain, direction "Pilot": the local pieces of Ask 05b and x6 (screens.md 4.1, 4.2). Package V1.
// Each is made of V0 components and tokens only:
// - `AskSearchRow`: `PilotSearchField`'s geometry and words, with Ask's focus and a frame of its own for the morph;
// - `AskKitchenCard`: the chat card, in `AskTableCard`'s frame with no pills (4.1 DECISION);
// - `AskItemGlyph`: a kitchen item with no motif at card size (motif-map.md 6; DishMedia has no glyph case);
// - `AskMedia.surface`: the plain surface picture a card shows until its answers arrive (4.1 "Counts");
// - `AskRowReveal`: new answers arriving one after another (spec (f6); no V0 piece reveals a list).

import SwiftUI
import UIKit

// MARK: - Search row (4.1, 4.2)

/// Field (surface, 52 tall, radius 16, padding-leading 14, gap 8: the search glyph, the text field, then the camera
/// or the #B5B5B5 clear glyph), gap 4, then Cancel; leading 20, trailing 8: `PilotSearchField`'s geometry and words.
/// Like it, the field is not focused as it appears, and a tap anywhere on it focuses it (4.1 DECISION). Unlike it,
/// the focus belongs to Ask, which drops the keyboard when a card, a row, Scan or Cancel is tapped, and the field has
/// a frame of its own (with the 20 pt margins on both sides, as the pill's) for the open and close morph.
struct AskSearchRow: View {
    @Binding var text: String
    let focus: FocusState<Bool>.Binding
    let morph: Namespace.ID?
    let onCamera: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: PilotSpace.xs) {
            field
                // The pill's frame includes its 20 pt margins (AskPill pads itself), so the field's does too.
                .padding(.horizontal, PilotLayout.margin)
                .modifier(TonightAskMorph(space: morph))
                .padding(.horizontal, -PilotLayout.margin)
            Button(AskText.cancel, action: onCancel)
                .buttonStyle(.pilotQuiet(weight: .regular))
        }
        .padding(.leading, PilotLayout.margin)
        .padding(.trailing, PilotSpace.s)
    }

    private var field: some View {
        HStack(spacing: PilotSpace.s) {
            PilotSymbol(.search).foregroundStyle(PilotColor.ink)
                .allowsHitTesting(false)                       // a tap on the glyph reaches the surface below
            TextField(AskText.fieldLabel, text: $text,
                      prompt: Text(AskText.fieldPrompt).foregroundStyle(PilotColor.ink2))
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .tint(PilotColor.ink)
                .focused(focus)
                .submitLabel(.search)
            trailingButton
        }
        .padding(.leading, PilotSpace.s14)
        .frame(minHeight: 52)
        .background {
            // Under the text field and the button, which keep their own taps; the glyph and the padding land here.
            PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface)
                .onTapGesture { focus.wrappedValue = true }
        }
    }

    @ViewBuilder private var trailingButton: some View {
        if text.isEmpty {
            PilotIconButton(.camera, label: AskText.scanTheFridge, action: onCamera)
        } else {
            PilotIconButton(.clear, label: AskText.clearSearch, color: PilotColor.clearGlyph) { text = "" }
        }
    }
}

// MARK: - The chat card (4.1)

/// "Ask the kitchen / Swaps, storage, what goes with what": surface, radius 16, padding 16 12 16 16, min 96, the
/// trailing chevron in ink 2, as `AskTableCard`, with the title (600 17/22) and a meta line in ink 2 at +2 instead of
/// pills. Pressed: surface 2. No haptic (a press that opens a sheet has none, 2.11).
struct AskKitchenCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PilotSpace.m) {
                VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                    Text(AskText.chatTitle).pilotText(.label).foregroundStyle(PilotColor.ink)
                    Text(AskText.chatDetail).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PilotSymbol(.chevronForward).foregroundStyle(PilotColor.ink2)
            }
            .padding(EdgeInsets(top: PilotSpace.l, leading: PilotSpace.l, bottom: PilotSpace.l, trailing: PilotSpace.m))
            .frame(minHeight: 96)
        }
        .buttonStyle(ShadeOnPressStyle())
        .accessibilityLabel(Text(pilotSentence(AskText.chatTitle) + " " + pilotSentence(AskText.chatDetail)))
        .accessibilityHint(Text(AskText.chatHint))
    }
}

// MARK: - A kitchen item with no motif (motif-map.md 6)

/// The `.pantry` ground (#F5F5F5) with the item's category glyph centred at 24 pt in ink 2, at the 72 pt, radius 12
/// size of a `DishRow` card's media. Laid over that media; it takes no touches and VoiceOver skips it.
struct AskItemGlyph: View {
    let symbol: String

    var body: some View {
        ZStack {
            PilotRadius.shape(PilotRadius.small).fill(DishTint.pantry.background)
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .foregroundStyle(PilotColor.ink2)
        }
        .frame(width: 72, height: 72)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Pictures

@MainActor
enum AskMedia {
    /// A plain picture in the surface colour (#F5F5F5, light only): a card's media and thumbnails until its answers
    /// arrive, and `IngredientCard`'s crop until the crop is decoded (4.1: "with surface media"). The home's kitchen
    /// crops (the 28 pt thumbs, the fridge group) wait on it too (`TonightImages.cropOrPlaceholder`).
    static let surface: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 4, height: 4)
        let fill = UIColor(PilotColor.surface).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            fill.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }()
}

// MARK: - Answers arriving

/// A new answer row's way in (spec (f6), screens.md 4.2). With full motion it fades in 40 ms after the one before it,
/// for the first six (`Effects.staggerDelay`); under Reduce Motion the new rows fade in together and nothing travels;
/// with Effects off they are there at once, with no stagger. A row kept from the last answer does not replay it.
struct AskRowReveal: ViewModifier {
    /// The row's place among the rows that are new in this answer.
    let order: Int
    let effectsOn: Bool
    let reduceMotion: Bool

    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .onAppear(perform: reveal)
    }

    private func reveal() {
        guard !shown else { return }
        let calm = PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)
        let full = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
        withAnimation(full ? calm?.delay(Effects.staggerDelay(index: order)) : calm) {
            shown = true
        }
    }
}
