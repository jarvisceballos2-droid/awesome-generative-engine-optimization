// SettingsView.swift
// Kitchen Brain, direction "Pilot": Settings (screens spec 11.1, spec (d7) except the member editor), package V6.
//
// Presented as a sheet: `.sheet(isPresented:) { SettingsView() }` (ContentView while `router.showsSettings` is true;
// Scan presents it itself over its cover). It brings its own `[.large]` detent, `.pilotSheet()` and a NavigationStack
// whose system bar is hidden (1.3); "Check my kitchen brain" (11.4) is pushed inside it.
//
// Sections, top to bottom: At the table (opens V4's HouseholdEditorView), House rules (with "On repeat & spice
// night"), Shopping (CEO round), Delivery (the Instacart key), AI (provider, key, and the Photos and Chat models),
// Sounds and effects, Your data, About. Pilot is the only look, so there is no Design section. Every row writes as it changes, so "Done" or a swipe down saves nothing extra. The plan section and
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
    /// Whether Delivery shows a saved Instacart key (DEBUG shots); nil reads the Keychain in `.task`.
    private let shotDeliveryKey: Bool?

    @Environment(\.dismiss) private var dismiss
    @State private var toast: PilotToastItem?
    @State private var showsCheck = false
    @State private var showsCredits = false
    /// Keys, models and Delivery's key live folded under "Advanced"; most families never open it.
    @State private var showsAdvanced = false

    init() {
        startKeys = nil
        startAt = nil
        shotDeliveryKey = nil
    }

    #if DEBUG
    /// Screenshot shots: the AI block shows `shotKeys` and reads nothing from the Keychain; `startAt` opens the sheet
    /// scrolled to the AI block or to the end, without animation.
    init(shotKeys: SettingsKeyState, startAt: SettingsScrollStart? = nil, deliveryKey: Bool = false) {
        startKeys = shotKeys
        self.startAt = startAt
        shotDeliveryKey = deliveryKey
        _showsAdvanced = State(initialValue: startAt.map { $0 != .end } ?? false)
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
                        if KitchenServer.isOn { SettingsTesterSection().padding(.top, 32) }
                        SettingsShoppingSection().padding(.top, 32)
                        SettingsRemindersSection().padding(.top, 32)
                        SettingsDataSection(toast: $toast).padding(.top, 32)
                        SettingsAboutSection(openCheck: { showsCheck = true }, openCredits: { showsCredits = true })
                            .padding(.top, 32)
                            .id(SettingsScrollStart.end)
                        advancedHeader.padding(.top, 32)
                        if showsAdvanced {
                            deliverySection
                                .padding(.top, 24)
                                .id(SettingsScrollStart.delivery)
                            SettingsAISection(toast: $toast, startKeys: startKeys)
                                .padding(.top, 32)
                                .id(SettingsScrollStart.ai)
                        }
                    }
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
                .background(PilotColor.canvas.ignoresSafeArea())
                .pilotToast($toast)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $showsCheck) { KitchenCheckView() }
                .navigationDestination(isPresented: $showsCredits) { PhotoCreditsView() }
                .onAppear { scrollToStart(proxy) }
            }
        }
        .presentationDetents([.large])
        .pilotSheet()
    }

    /// "Advanced", then one row that unfolds the Delivery key and the AI keys and models under it.
    private var advancedHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(SettingsText.advancedHead, kind: SettingsLook.head, detail: SettingsText.advancedDetail)
            PilotValueRow(title: SettingsText.advancedRow,
                          value: showsAdvanced ? SettingsText.advancedHide : SettingsText.advancedShow) {
                withAnimation(.easeInOut(duration: 0.2)) { showsAdvanced.toggle() }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, 12)
            .accessibilityAddTraits(.isButton)
        }
    }

    /// Delivery, with the shot's key state in DEBUG shots.
    @ViewBuilder private var deliverySection: some View {
        #if DEBUG
        if let shotDeliveryKey {
            SettingsDeliverySection(toast: $toast, shotHasKey: shotDeliveryKey)
        } else {
            SettingsDeliverySection(toast: $toast)
        }
        #else
        SettingsDeliverySection(toast: $toast)
        #endif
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

    /// DEBUG shots only (`startAt` is nil otherwise): Delivery's or the AI block's head at the top, or About at the
    /// bottom.
    private func scrollToStart(_ proxy: ScrollViewProxy) {
        guard let start = startAt else { return }
        let anchor: UnitPoint = start == .end ? .bottom : .top
        proxy.scrollTo(start, anchor: anchor)
    }
}

/// Where Settings starts scrolled in a DEBUG shot; also the ids of the places it scrolls to.
enum SettingsScrollStart: Hashable {
    case delivery, ai, aiModels, end
}
