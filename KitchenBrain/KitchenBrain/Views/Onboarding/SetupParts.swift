// SetupParts.swift
// Kitchen Brain, direction "Pilot": the pieces 03, 04 and 09 share, in the first run and in the household editor
// (screens spec 2.2, 2.3, 2.4 and 11.2). Package V4. Built from V0's components and tokens only.
//
//     SetupPage(bar: .flow(step: 1, of: 3, onSkip: skip), key: "Continue", onKey: next) { ... }
//     SetupHeading(title: SetupText.tableTitle, subtitle: SetupText.tableSubtitle)
//     SetupTextField(label: "Something else", placeholder: "Like kiwi or mustard", text: $member.allergies)
//     FoodWarningLines(text: member.allergies)

import SwiftUI

// MARK: - The page

/// One step of the first run, or one page of the household editor: the bar flush with the top of the safe area (the
/// intro lands on the flow bar's oven mark, IntroStage), the scrolling body 12 under it, and the pinned footer with one
/// key. The system navigation bar stays hidden in the editor's NavigationStack.
struct SetupPage<Content: View>: View {
    let bar: PilotNavVariant
    let key: String
    let onKey: () -> Void
    /// Yolk's 04: the key's words as a view ("Next:" and the next person's name tag); `key` is then what VoiceOver
    /// reads. nil: the key shows `key`.
    let keyLabel: AnyView?
    let content: () -> Content

    init(bar: PilotNavVariant, key: String, onKey: @escaping () -> Void, keyLabel: AnyView? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.bar = bar
        self.key = key
        self.onKey = onKey
        self.keyLabel = keyLabel
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) {
            PilotNavBar(bar)
            ScrollView {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, PilotLayout.contentTopUnderBar)
                    .padding(.bottom, PilotSpace.xl)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedFooter {
                if let keyLabel {
                    Button(action: onKey) { keyLabel }
                        .buttonStyle(.pilotKey)
                        .accessibilityLabel(Text(key))
                } else {
                    Button(key, action: onKey).buttonStyle(.pilotKey)
                }
            }
        }
        .background(PilotColor.canvas)
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - The title

/// The display title, a header that VoiceOver lands on first (screens spec 2.2), and the optional ink 2 subtitle 8
/// below it, at the margins.
struct SetupHeading: View {
    let title: String
    var subtitle: String? = nil

    @AccessibilityFocusState private var titleFocused: Bool
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            Text(title)
                .pilotText(.display)
                .foregroundStyle(PilotColor.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            if let subtitle {
                Text(subtitle)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
        .task { @MainActor in
            // VoiceOver puts its cursor on the first element of a new screen (the bar); move it to the title once
            // the screen has settled.
            guard voiceOverOn else { return }
            try? await Task.sleep(nanoseconds: 450_000_000)
            if !Task.isCancelled { titleFocused = true }
        }
    }
}

// MARK: - The field

/// 04's sheets (2.3.1, 2.3.2): a surface field, 52 tall, radius 16, 14 at the sides, body text, an ink 2 placeholder
/// and an ink caret. It grows with Dynamic Type.
struct SetupTextField: View {
    /// What VoiceOver calls the field.
    let label: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(label, text: $text, prompt: Text(placeholder).foregroundStyle(PilotColor.ink2))
            .pilotText(.body)
            .foregroundStyle(PilotColor.ink)
            .tint(PilotColor.ink)
            .submitLabel(.done)
            .padding(.horizontal, PilotSpace.s14)
            .padding(.vertical, PilotSpace.s14)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(KBFieldFace())
    }
}

// MARK: - KB-02

/// KB-02: one ink meta line, 8 under the field, for each term `AllergyText.parse(text).unmatched` lists. The parse runs
/// off the main thread: at once when the sheet opens, then 350 ms after the typing stops.
struct FoodWarningLines: View {
    let text: String

    @State private var unmatched: [String] = []
    @State private var checked = false
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            ForEach(Array(unmatched.enumerated()), id: \.offset) { _, term in
                Text(SetupText.unmatchedWarning(term))
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, unmatched.isEmpty ? 0 : PilotSpace.s)
        .animation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion),
                   value: unmatched)
        .task(id: text) { @MainActor in
            let typed = text
            if typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                checked = true
                if !unmatched.isEmpty { unmatched = [] }
                return
            }
            if checked {
                try? await Task.sleep(nanoseconds: 350_000_000)
                if Task.isCancelled { return }
            }
            let found = await Task.detached(priority: .userInitiated) { AllergyText.parse(typed).unmatched }.value
            if Task.isCancelled { return }
            checked = true
            if found != unmatched { unmatched = found }
        }
    }
}
