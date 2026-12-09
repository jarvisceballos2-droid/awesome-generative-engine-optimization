// SettingsSheets.swift
// Kitchen Brain, direction "Pilot": the three small sheets Settings → House rules opens (screens spec 11.1), package V6.
// The time chips and the cuisine chips of 09 (2.4) and the Groceries budget sheet (10) belong to other packages and are
// private there, so these rebuild them from Pilot components with the same words.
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
                PilotFlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(HouseRules.weeknightChoices, id: \.self) { choice in
                        PilotChip(SettingsText.weeknightLabel(choice), isOn: minutes == choice) { minutes = choice }
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 20)
            }
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .onDisappear { onClose(minutes) }
        .presentationDetents([.medium])
        .pilotSheet()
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

/// "Weekly budget": the Groceries budget sheet's words (10). "Save" is enabled for a whole-dollar amount in
/// `SettingsText.budgetRange`; a swipe down keeps the old budget. `.medium`, so large text still fits.
struct SettingsBudgetSheet: View {
    private let onSave: (Double) -> Void
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(budget: Double, onSave: @escaping (Double) -> Void) {
        self.onSave = onSave
        _text = State(initialValue: SettingsText.budgetDraft(budget))
    }

    private var value: Double? { SettingsText.budgetValue(from: text) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(SettingsText.weeklyBudget, kind: .head, detail: SettingsText.budgetSheetDetail)
                SettingsFieldBox {
                    TextField(SettingsText.budgetField, text: $text,
                              prompt: Text(SettingsText.budgetField).foregroundStyle(PilotColor.ink2))
                        .keyboardType(.numberPad)
                        .focused($focused)
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 20)
                Button(SettingsText.save) { save() }
                    .buttonStyle(.pilotKey)
                    .disabled(value == nil)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, 16)
            }
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(PilotColor.canvas.ignoresSafeArea())
        .onAppear { focused = true }
        .presentationDetents([.medium])
        .pilotSheet()
    }

    private func save() {
        guard let value else { return }
        onSave(value)
        dismiss()
    }
}
