// DietSheets.swift
// Kitchen Brain, direction "Pilot": 04's two sheets (screens spec 2.3.1 and 2.3.2), "<name> doesn't eat" and
// "Allergies". Package V4. DietSetupView presents them with `.presentationDetents` and `.pilotSheet()`:
//
//     DislikesSheet(member: $member, isYou: false)     // [.medium, .large]
//     AllergiesSheet(member: $member)                  // [.large]
//
// Both change the person they are handed (in the household's local copy) as the chips are tapped and the words are
// typed; nothing is saved until the flow or the editor ends (PERF-07). Under each field, one KB-02 line per typed term
// the food list can't match.

import SwiftUI

/// 2.3.1: all seven avoids as chips (pork and beef are the same state as 04's rule chips), then "Something else".
struct DislikesSheet: View {
    @Binding var member: HouseholdMember
    /// The cook, still called "Me": "You don't eat".
    let isYou: Bool

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        DietSheetPage(title: SetupText.doesntEat(member.name, isYou: isYou),
                      note: SetupText.dislikeNote(member.name, isYou: isYou),
                      placeholder: SetupText.dislikePlaceholder,
                      footnote: nil,
                      text: $member.dislikes,
                      onDone: { dismiss() }) {
            ForEach(Avoid.allCases) { avoid in
                PilotChip(avoid.label, isOn: member.avoids.contains(avoid)) { toggle(avoid) }
            }
        }
    }

    private func toggle(_ avoid: Avoid) {
        if member.avoids.contains(avoid) {
            member.avoids.remove(avoid)
        } else {
            member.avoids.insert(avoid)
        }
    }
}

/// 2.3.2: the nine allergens as chips, then "Something else", then the labels footnote.
struct AllergiesSheet: View {
    @Binding var member: HouseholdMember

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        DietSheetPage(title: SetupText.allergies,
                      note: SetupText.allergiesNote,
                      placeholder: SetupText.allergiesPlaceholder,
                      footnote: SetupText.labelsFootnote,
                      text: $member.allergies,
                      onDone: { dismiss() }) {
            ForEach(Allergen.allCases) { allergen in
                PilotChip(allergen.label, isOn: member.neverInclude.contains(allergen)) { toggle(allergen) }
            }
        }
    }

    private func toggle(_ allergen: Allergen) {
        if member.neverInclude.contains(allergen) {
            member.neverInclude.remove(allergen)
        } else {
            member.neverInclude.insert(allergen)
        }
    }
}

/// The page both sheets share: head 600 22/28, the meta note 2 below, the chips 16 below, "Something else" 20 below,
/// the field 8 below with its KB-02 lines, the optional ink 2 footnote 16 below, and Done 24 below. 24 at the top and
/// 20 at the sides; the page scrolls when the type is large or the keyboard is up.
private struct DietSheetPage<Chips: View>: View {
    let title: String
    let note: String
    let placeholder: String
    let footnote: String?
    @Binding var text: String
    let onDone: () -> Void
    @ViewBuilder let chips: () -> Chips

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .pilotText(.head)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(note)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .padding(.top, PilotSpace.xxs)
                PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                    chips()
                }
                .padding(.top, PilotSpace.l)
                field
                    .padding(.top, PilotSpace.margin)
                if let footnote {
                    Text(footnote)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .padding(.top, PilotSpace.l)
                }
                Button(SetupText.doneKey, action: onDone)
                    .buttonStyle(.pilotKey)
                    .padding(.top, PilotSpace.xl)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, PilotSpace.xl)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(PilotColor.canvas)
        .onDisappear { tidy() }
    }

    /// "Something else" (the field carries the same words for VoiceOver), the field, then one warning per term the
    /// food list can't match.
    private var field: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(SetupText.somethingElse)
                .pilotText(.label)
                .foregroundStyle(PilotColor.ink)
                .accessibilityHidden(true)
            SetupTextField(label: SetupText.somethingElse, placeholder: placeholder, text: $text)
                .padding(.top, PilotSpace.s)
            FoodWarningLines(text: text)
        }
    }

    /// Spaces and line ends at either end of the typed words go when the sheet closes.
    private func tidy() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != text { text = trimmed }
    }
}
