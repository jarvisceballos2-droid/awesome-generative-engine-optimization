// PilotSearch.swift
// Kitchen Brain, direction "Pilot": the ask pill on the home hero and the search field (design-system.md 3.11).
// Package V0b.
//
//     AskPill(prompt: "What\u{2019}s for dinner?", onTap: openAsk, onCamera: scan)
//     PilotSearchField(text: $query, prompt: "Try \u{201C}chicken, 30 min\u{201D}", onCamera: scan, onCancel: close)
//
// Neither makes a sound or a haptic (2.11: presses and navigation have none). Both are at least 52 pt tall and their
// buttons are 44 pt.

import SwiftUI

// MARK: - 3.11 Ask pill

/// 05: floats over the hero, 52 tall, radius 16, canvas with the `.float` shadow. It stays put while the hero
/// scrolls under it (2.9). One Button "Search recipes" (hint: the prompt); the camera is its own Button.
struct AskPill: View {
    var prompt: String = "What\u{2019}s for dinner?"
    let onTap: () -> Void
    let onCamera: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                PilotSymbol(.search)
                Text(prompt)
                    .pilotText(.body)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: PilotLayout.minTarget)        // the camera button sits here
            }
            .foregroundStyle(PilotColor.ink)
            .padding(.leading, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(PilotRadius.shape(PilotRadius.card)),
                                       rest: PilotColor.canvas, pressed: PilotColor.surface, outlined: false))
        .accessibilityLabel(Text("Search recipes"))
        .accessibilityHint(Text(prompt))
        .overlay(alignment: .trailing) {
            PilotIconButton(.camera, label: "Scan the fridge", action: onCamera)
        }
        .pilotShadow(.float, in: PilotRadius.shape(PilotRadius.card))
        .padding(.horizontal, PilotLayout.margin)
    }
}

// MARK: - 3.11 Search field

/// 05b and x6: the field (surface, 52 tall, radius 16), then Cancel. No focus ring, the caret is ink. Empty: a camera
/// button; with text: the #B5B5B5 clear glyph.
/// DECISION (screens.md 4.1): the field is not focused when it appears, so the keyboard does not cover the cards under
/// it. A tap anywhere on the field focuses it: on the words, and on the glyph or the padding around them.
struct PilotSearchField: View {
    @Binding var text: String
    var prompt: String = "Try \u{201C}chicken, 30 min\u{201D}"
    var onCamera: () -> Void
    var onCancel: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            HStack(spacing: 8) {
                PilotSymbol(.search).foregroundStyle(PilotColor.ink)
                    .allowsHitTesting(false)                       // a tap on the glyph reaches the field below
                TextField("Search recipes", text: $text, prompt: Text(prompt).foregroundStyle(PilotColor.ink2))
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .tint(PilotColor.ink)
                    .focused($focused)
                    .submitLabel(.search)
                trailingButton
            }
            .padding(.leading, 14)
            .frame(minHeight: 52)
            .background {
                // Under the text field and the button, which keep their own taps; the glyph and the padding land here.
                PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface)
                    .onTapGesture { focused = true }
            }
            Button("Cancel", action: onCancel).buttonStyle(.pilotQuiet(weight: .regular))
        }
        .padding(.leading, PilotLayout.margin)
        .padding(.trailing, 8)
    }

    @ViewBuilder private var trailingButton: some View {
        if text.isEmpty {
            PilotIconButton(.camera, label: "Scan the fridge", action: onCamera)
        } else {
            PilotIconButton(.clear, label: "Clear search", color: PilotColor.clearGlyph) { text = "" }
        }
    }
}
