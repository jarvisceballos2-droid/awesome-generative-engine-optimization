// SettingsView.swift
// Kitchen Brain, direction "Pilot": Settings (screens spec 11.1, spec (d7) except the member editor), package V6.
//
// Presented as a sheet: `.sheet(isPresented:) { SettingsView() }` (ContentView while `router.showsSettings` is true;
// Scan presents it itself over its cover). It brings its own `[.large]` detent, `.pilotSheet()` and a NavigationStack
// whose system bar is hidden (1.3); "Check my kitchen brain" (11.4) is pushed inside it.
//
// Sections, top to bottom: At the table (opens V4's HouseholdEditorView), House rules, AI, Reminders and effects,
// Your data, About. Every row writes as it changes, so "Done" or a swipe down saves nothing extra. The plan section and
// the plans button are gone (KB-20): PlansView is reachable only through the paywall gates, which return early while
// `Membership.demoAllAccess` is true.

import SwiftUI

struct SettingsView: View {
    /// The AI block's starting key state (DEBUG shots); nil reads the Keychain in `.task`.
    private let startKeys: SettingsKeyState?

    @Environment(\.dismiss) private var dismiss
    @State private var toast: PilotToastItem?
    @State private var showsCheck = false

    init() {
        startKeys = nil
    }

    #if DEBUG
    /// Screenshot shots: the AI block shows `shotKeys` and reads nothing from the Keychain.
    init(shotKeys: SettingsKeyState) {
        startKeys = shotKeys
    }
    #endif

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(SettingsText.title, kind: .head) {
                        Button(SettingsText.done) { dismiss() }.buttonStyle(.pilotQuiet())
                    }
                    .padding(.top, 24)
                    SettingsTableSection().padding(.top, 24)
                    SettingsHouseSection().padding(.top, 32)
                    SettingsAISection(toast: $toast, startKeys: startKeys).padding(.top, 32)
                    SettingsRemindersSection().padding(.top, 32)
                    SettingsDataSection(toast: $toast).padding(.top, 32)
                    SettingsAboutSection { showsCheck = true }.padding(.top, 32)
                }
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(PilotColor.canvas.ignoresSafeArea())
            .pilotToast($toast)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showsCheck) { KitchenCheckView() }
        }
        .presentationDetents([.large])
        .pilotSheet()
    }
}
