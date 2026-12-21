// WeeknightsSetupView.swift
// Kitchen Brain, direction "Pilot": 09 "How long on a weeknight?" (screens spec 2.4), step 3 of the first run, with no
// still. Package V4.
//
//     WeeknightsSetupView(rules: $household.rules, onSkip: finish, onFinish: finish)
//
// The weeknight time cap (single select) and the cuisines the table loves (multi-select; "Surprise us" is on exactly
// when none is picked). Both are HouseRules fields, saved with the household when the flow ends.

import SwiftUI

struct WeeknightsSetupView: View {
    @Binding var rules: HouseRules
    /// Skip: the setup ends with what is set.
    let onSkip: () -> Void
    /// "Continue": on to "Where do you shop?" (CEO round; it used to end the setup).
    let onFinish: () -> Void

    var body: some View {
        SetupPage(bar: .flow(step: 3, of: FirstRunFlow.stepCount, onSkip: onSkip), key: SetupText.continueKey,
                  onKey: onFinish) {
            VStack(alignment: .leading, spacing: 0) {
                SetupHeading(title: SetupText.weeknightTitle, subtitle: SetupText.weeknightSubtitle)
                timeChips
                    .padding(.top, PilotSpace.xl)
                SectionHeader(SetupText.lovesHead, kind: .head, detail: SetupText.lovesDetail)
                    .padding(.top, PilotSpace.xxl)
                cuisineChips
                    .padding(.top, PilotSpace.m)
            }
        }
    }

    /// Pilot: chips. Yolk (design/c-yolk, kbweb 06-setup-time): one white card per answer, full width, the picked one
    /// on the yolk face with the check.
    @ViewBuilder private var timeChips: some View {
        if KBDesign.isYolk {
            VStack(spacing: PilotSpace.m) {
                ForEach(HouseRules.weeknightChoices, id: \.self) { minutes in
                    YolkChoiceRow(title: SetupText.weeknightChoice(minutes),
                                  isSelected: rules.weeknightMinutes == minutes) {
                        rules.weeknightMinutes = minutes
                    }
                }
            }
            .padding(.horizontal, PilotLayout.margin)
        } else {
            pilotTimeChips
        }
    }

    /// 30, 45, 60 minutes or no cap, in `HouseRules.weeknightChoices` order; no cap ("As long as it takes") by default.
    private var pilotTimeChips: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(HouseRules.weeknightChoices, id: \.self) { minutes in
                PilotChip(SetupText.weeknightChoice(minutes), isOn: rules.weeknightMinutes == minutes) {
                    rules.weeknightMinutes = minutes
                }
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// The six everyday cuisines, plus any the draft already has that are not among them (kept on, never hidden).
    private var shownCuisines: [String] {
        HouseRules.setupCuisineChoices + rules.cuisines.filter { !HouseRules.setupCuisineChoices.contains($0) }
    }

    /// "Surprise us" (on while nothing is picked; tapping it clears the list), then `shownCuisines` in order.
    /// "Surprise us" leads (screens spec 2.4 puts it last): it is the default answer, so it must be in view when the
    /// step opens; last, it sat in the row that runs under the footer on a 393 x 852 phone, a sliver of ink there.
    private var cuisineChips: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            PilotChip(SetupText.surpriseUs, isOn: rules.cuisines.isEmpty) {
                rules.cuisines = []
            }
            ForEach(shownCuisines, id: \.self) { cuisine in
                PilotChip(cuisine, isOn: rules.cuisines.contains(cuisine)) {
                    rules.cuisines = SetupRules.toggling(cuisine, in: rules.cuisines)
                }
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }
}
