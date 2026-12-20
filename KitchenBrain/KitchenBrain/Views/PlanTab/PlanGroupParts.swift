// PlanGroupParts.swift
// Kitchen Brain, CEO round, package Plan: two Plan-tab blocks under the week.
// - "Suggestions": dinners members suggested. The admin plans one ("Plan it") or lets it go ("Not this time"); the
//   person who suggested it sees "Waiting for Mom" and can take it back.
// - "For this week's dinners": the planned dishes' ingredients checked against the kitchen first, so nothing already
//   in the fridge or pantry goes on the shopping list ("Already in your kitchen", "Already on your list", "To buy"),
//   with one key that adds only the "To buy" lines to Groceries.

import SwiftUI

// MARK: - Suggestions

struct PlanSuggestionsSection: View {
    let suggestions: [PlanSuggestion]
    let household: Household
    let holderID: UUID?
    let holderIsAdmin: Bool
    let now: Date
    let onPlan: (PlanSuggestion) -> Void
    let onRemove: (PlanSuggestion) -> Void

    var body: some View {
        let adminName = HouseholdHolder.adminName(household)
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(HouseholdText.suggestionsHead, kind: .head)
            VStack(spacing: PilotSpace.s) {
                ForEach(suggestions) { suggestion in
                    row(suggestion, adminName: adminName)
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
        }
    }

    private func row(_ suggestion: PlanSuggestion, adminName: String) -> some View {
        let mine = suggestion.byID == holderID
        let dayWords: String? = suggestion.day.map { HouseholdText.dayWords($0, now: now) }
        return VStack(alignment: .leading, spacing: PilotSpace.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(suggestion.draft.title).pilotText(.label).foregroundStyle(PilotColor.ink)
                Text(HouseholdText.suggestedBy(suggestion.byName, dayWords: dayWords))
                    .pilotText(.meta).foregroundStyle(PilotColor.ink2)
                if !holderIsAdmin && mine {
                    Text(HouseholdText.waitingFor(adminName)).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                }
            }
            if holderIsAdmin {
                HStack(spacing: PilotSpace.s) {
                    Button(HouseholdText.planIt) { onPlan(suggestion) }
                        .buttonStyle(.pilotKey(.small))
                    Button(HouseholdText.notThisTime) { onRemove(suggestion) }
                        .buttonStyle(.pilotQuiet(.small, weight: .regular, tone: .secondary))
                }
            } else if mine {
                Button(HouseholdText.withdraw) { onRemove(suggestion) }
                    .buttonStyle(.pilotQuiet(.small, weight: .regular, tone: .secondary))
                    .padding(.leading, -12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PilotSpace.l)
        .background {
            // Yolk (yolk.css .sugg-card): a white card with the hair ring and --e1. Pilot: the surface card.
            if !KBDesign.isYolk { PilotRadius.shape(PilotRadius.card).fill(PilotColor.surface) }
        }
        .modifier(PlanYolkCardIfYolk())
        .accessibilityElement(children: .contain)
    }
}

/// `.yolkCard()` in Yolk; nothing in Pilot.
private struct PlanYolkCardIfYolk: ViewModifier {
    func body(content: Content) -> some View {
        if KBDesign.isYolk {
            content.yolkCard()
        } else {
            content
        }
    }
}

// MARK: - This week's ingredients

struct PlanWeekNeedsSection: View {
    let needs: WeekNeeds
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(HouseholdText.needsHead, kind: .head)
            VStack(alignment: .leading, spacing: PilotSpace.l) {
                if !needs.toBuy.isEmpty {
                    block(HouseholdText.buyHead, needs.toBuy.joined(separator: ", "), strong: true)
                }
                if !needs.have.isEmpty {
                    block(HouseholdText.haveHead,
                          needs.have.map { HouseholdText.haveLine(ingredient: $0.ingredient, kitchenName: $0.kitchenName) }
                              .joined(separator: ", "),
                          strong: false)
                }
                if !needs.onList.isEmpty {
                    block(HouseholdText.onListHead, needs.onList.joined(separator: ", "), strong: false)
                }
                if needs.toBuy.isEmpty {
                    Text(HouseholdText.allSet).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Button(HouseholdText.addButton(needs.toBuy.count), action: onAdd)
                        .buttonStyle(.pilotSecondary)
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
        }
    }

    private func block(_ title: String, _ text: String, strong: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).pilotText(.label).foregroundStyle(PilotColor.ink).accessibilityAddTraits(.isHeader)
            Text(text)
                .pilotText(.body)
                .foregroundStyle(strong ? PilotColor.ink : PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
