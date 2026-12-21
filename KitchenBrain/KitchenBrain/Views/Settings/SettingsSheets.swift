// SettingsSheets.swift
// Kitchen Brain, direction "Pilot": two of the three small sheets Settings → House rules opens (screens spec 11.1),
// package V6. The time chips and the cuisine chips of 09 (2.4) are private to setup, so these rebuild them from Pilot
// components with the same words. Weekly budget opens the Groceries budget sheet itself (`GroceryBudgetSheet`, 10).
//
// Each sheet edits its own copy and hands it back once, when it closes ("Done", a swipe down or "Save"), so the
// household is written once, not on every tap (PERF-07: Tonight replans when the household changes).

import SwiftUI

/// "How long on a weeknight?": the four time chips of 09, single select. `.medium`.
struct SettingsWeeknightSheet: View {
    private let onClose: (Int?) -> Void
    @State private var minutes: Int?
    @Environment(\.dismiss) private var dismiss

    init(minutes: Int?, onClose: @escaping (Int?) -> Void) {
        self.onClose = onClose
        _minutes = State(initialValue: minutes)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(SettingsText.weeknightHead, kind: .head, detail: SettingsText.weeknightDetail) {
                    Button(SettingsText.done) { dismiss() }.buttonStyle(.pilotQuiet())
                }
                choices
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, 20)
            }
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .onDisappear { onClose(minutes) }
        .presentationDetents(KBDesign.isYolk ? [.large] : [.medium])
        .pilotSheet()
    }
}

extension SettingsWeeknightSheet {
    /// Pilot: the four chips. Yolk: the four full-width choice cards of its 09 (kbweb 06-setup-time).
    @ViewBuilder fileprivate var choices: some View {
        if KBDesign.isYolk {
            VStack(spacing: PilotSpace.m) {
                ForEach(HouseRules.weeknightChoices, id: \.self) { choice in
                    YolkChoiceRow(title: SettingsText.weeknightLabel(choice), isSelected: minutes == choice) {
                        minutes = choice
                    }
                }
            }
        } else {
            PilotFlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(HouseRules.weeknightChoices, id: \.self) { choice in
                    PilotChip(SettingsText.weeknightLabel(choice), isOn: minutes == choice) { minutes = choice }
                }
            }
        }
    }
}

/// "What does your table love?": the cuisine chips of 09, multi-select, then "Surprise us" (on exactly when none is
/// picked; tapping it clears the picks). `.large`.
struct SettingsCuisineSheet: View {
    private let onClose: ([String]) -> Void
    @State private var picked: [String]
    @Environment(\.dismiss) private var dismiss

    init(cuisines: [String], onClose: @escaping ([String]) -> Void) {
        self.onClose = onClose
        _picked = State(initialValue: cuisines)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(SettingsText.cuisineHead, kind: .head, detail: SettingsText.cuisineDetail) {
                    Button(SettingsText.done) { dismiss() }.buttonStyle(.pilotQuiet())
                }
                PilotFlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(HouseRules.cuisineChoices, id: \.self) { label in
                        PilotChip(label, isOn: picked.contains(label)) { toggle(label) }
                    }
                    PilotChip(SettingsText.surpriseUs, isOn: picked.isEmpty) { picked = [] }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 20)
            }
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .onDisappear { onClose(picked) }
        .presentationDetents([.large])
        .pilotSheet()
    }

    /// Adds or removes one label, keeping the picks in the chips' order (labels from older builds stay at the end).
    private func toggle(_ label: String) {
        var chosen = Set(picked)
        if chosen.contains(label) {
            chosen.remove(label)
        } else {
            chosen.insert(label)
        }
        let known = HouseRules.cuisineChoices.filter { chosen.contains($0) }
        let older = picked.filter { chosen.contains($0) && !HouseRules.cuisineChoices.contains($0) }
        picked = known + older
    }
}

/// "On repeat & spice night" (Sous round): the setup step's own screen, `RotationSetupView` in its Settings mode, on
/// a copy of the rules that is handed back once, when the sheet closes, so the plan is not redone on every tap.
struct SettingsRotationSheet: View {
    private let onClose: (HouseRules) -> Void
    @State private var rules: HouseRules

    init(rules: HouseRules, onClose: @escaping (HouseRules) -> Void) {
        self.onClose = onClose
        _rules = State(initialValue: rules)
    }

    var body: some View {
        RotationSetupView(rules: $rules, mode: .settings)
            .background(PilotColor.canvas.ignoresSafeArea())
            .onDisappear { onClose(rules) }
            .presentationDetents([.large])
            .pilotSheet()
    }
}
