// SettingsView.swift
// Kitchen Brain, direction "Pilot": Settings (screens spec 11.1, spec (d7) except the member editor), package V6.
//
// Presented as a sheet: `.sheet(isPresented:) { SettingsView() }` (ContentView while `router.showsSettings` is true;
// Scan presents it itself over its cover). It brings its own `[.large]` detent, `.pilotSheet()` and a NavigationStack
// whose system bar is hidden (1.3); "Check my kitchen brain" (11.4) is pushed inside it.
//
// Sections, top to bottom: At the table (opens V4's HouseholdEditorView), House rules, Shopping (CEO round), Design
// (Yolk or Pilot, switches live), AI, Reminders and effects,
// Your data, About. Every row writes as it changes, so "Done" or a swipe down saves nothing extra. The plan section and
// the plans button are gone (KB-20): PlansView is reachable only through the paywall gates, which return early while
// `Membership.demoAllAccess` is true.
//
// Type steps down three sizes: the screen title "Settings" (600 28/32, design-system 1.8 "screen titles", the size of
// the check screen's title), section heads (600 22/28, "section heads"), then row titles (600 17/22). Sections are 32
// apart, and a section's list starts 12 under its head, with a hair line along the top of every row.

import SwiftUI

struct SettingsView: View {
    /// The AI block's starting key state (DEBUG shots); nil reads the Keychain in `.task`.
    private let startKeys: SettingsKeyState?
    /// Where the scroll starts (DEBUG shots of the lower sections); nil is the top.
    private let startAt: SettingsScrollStart?

    @Environment(\.dismiss) private var dismiss
    @State private var toast: PilotToastItem?
    @State private var showsCheck = false

    init() {
        startKeys = nil
        startAt = nil
    }

    #if DEBUG
    /// Screenshot shots: the AI block shows `shotKeys` and reads nothing from the Keychain; `startAt` opens the sheet
    /// scrolled to the AI block or to the end, without animation.
    init(shotKeys: SettingsKeyState, startAt: SettingsScrollStart? = nil) {
        startKeys = shotKeys
        self.startAt = startAt
    }
    #endif

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        titleRow.padding(.top, 24)
                        SettingsTableSection().padding(.top, 24)
                        SettingsHouseSection().padding(.top, 32)
                        SettingsShoppingSection().padding(.top, 32)
                        SettingsDesignSection()
                            .padding(.top, 32)
                            .id(SettingsScrollStart.design)
                        SettingsAISection(toast: $toast, startKeys: startKeys)
                            .padding(.top, 32)
                            .id(SettingsScrollStart.ai)
                        SettingsRemindersSection().padding(.top, 32)
                        SettingsDataSection(toast: $toast).padding(.top, 32)
                        SettingsAboutSection { showsCheck = true }
                            .padding(.top, 32)
                            .id(SettingsScrollStart.end)
                    }
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
                .background(PilotColor.canvas.ignoresSafeArea())
                .pilotToast($toast)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $showsCheck) { KitchenCheckView() }
                .onAppear { scrollToStart(proxy) }
            }
        }
        .presentationDetents([.large])
        .pilotSheet()
    }

    /// "Settings" in the screen-title style, then the quiet "Done" on its centre line, pulled 12 so the word ends at
    /// the margin (as SectionHeader places a trailing quiet button). The row is 44 tall, the button's target.
    private var titleRow: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(SettingsText.title)
                .pilotText(.title)
                .foregroundStyle(PilotColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)            // the largest text sizes shrink the one word instead of cutting it
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button(SettingsText.done) { dismiss() }
                .buttonStyle(.pilotQuiet())
                .padding(.trailing, -12)
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// DEBUG shots only (`startAt` is nil otherwise): the AI block's head 32 under the top, or About at the bottom.
    private func scrollToStart(_ proxy: ScrollViewProxy) {
        guard let start = startAt else { return }
        let anchor: UnitPoint = start == .end ? .bottom : .top
        proxy.scrollTo(start, anchor: anchor)
    }
}

/// Where Settings starts scrolled in a DEBUG shot; also the ids of the two places it scrolls to.
enum SettingsScrollStart: Hashable {
    case design, ai, end
}
