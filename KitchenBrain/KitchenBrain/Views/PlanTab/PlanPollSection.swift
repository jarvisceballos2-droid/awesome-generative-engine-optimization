// PlanPollSection.swift
// Kitchen Brain, CEO round, package Plan: "Dinner polls" on the Plan tab. While today's poll is on, its row
// (PollHomeCard: "2 of 4 have answered", then the winner) opens it; otherwise the admin can start one from the
// dinners planned this week, the suggestions and the saved recipes (two or three of them), and everyone else is told
// who starts polls and that a suggestion can go to a vote. The last few polls are listed under "Recent".
//
// The poll itself is the existing flow (PollFlowView): everyone votes on this phone, and only the admin can close it.

import SwiftUI
import UIKit

/// A dish that can go into a poll.
struct PlanPollCandidate: Identifiable, Hashable {
    let draft: RecipeDraft
    /// "Planned for Thursday", "Lucy suggested it", "Italian".
    let detail: String

    var id: String { draft.title.lowercased() }
}

struct PlanPollSection: View {
    let household: Household
    let holderIsAdmin: Bool
    let onStart: () -> Void
    let onOpen: () -> Void

    @Environment(PollStore.self) private var injected: PollStore?

    private var store: PollStore { injected ?? PollStore.shared }

    var body: some View {
        let current: DinnerPoll? = store.current
        let recent: [DinnerPoll] = Array(store.polls.filter { $0.id != current?.id }.prefix(3))
        let adminName = HouseholdHolder.adminName(household)
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(HouseholdText.pollsHead, kind: .head)
            Group {
                if current != nil {
                    PollHomeCard(onOpen: onOpen)
                } else if holderIsAdmin && KBDesign.isYolk {
                    PlanYolkStartPollCard(detail: PollPlanner.defaultVoters(household).count < 2
                                          ? HouseholdText.nobodyToAsk : HouseholdText.startPollDetail(adminName),
                                          action: onStart)
                        .disabled(PollPlanner.defaultVoters(household).count < 2)
                } else if holderIsAdmin {
                    VStack(alignment: .leading, spacing: PilotSpace.s) {
                        Button(HouseholdText.startPoll, action: onStart)
                            .buttonStyle(.pilotSecondary)
                            .disabled(PollPlanner.defaultVoters(household).count < 2)
                        Text(PollPlanner.defaultVoters(household).count < 2
                             ? HouseholdText.nobodyToAsk : HouseholdText.startPollDetail(adminName))
                            .pilotText(.meta)
                            .foregroundStyle(PilotColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text(HouseholdText.onlyAdminPolls(adminName))
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: PilotSpace.xs) {
                    Text(HouseholdText.recentPolls).pilotText(.label).foregroundStyle(PilotColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(recent) { poll in
                        Text(HouseholdText.pastPollLine(poll))
                            .pilotText(.meta)
                            .foregroundStyle(PilotColor.ink2)
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.l)
            }
        }
    }
}

/// Yolk's "Start a dinner poll" (32-plan-mid, yolk.css .start-poll): a white card (hair ring, --e1, radius 20), the
/// list glyph on a 44 pt yolk disc, the title 700 over its line in ink 2, and a chevron. Pressed: surface. Disabled
/// (nobody to ask): 40%.
private struct PlanYolkStartPollCard: View {
    let detail: String
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: PilotSpace.l) {
                Circle()
                    .fill(YolkPalette.yolk)
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: "checklist")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(YolkPalette.onYolk)
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                    Text(HouseholdText.startPoll).pilotText(.label).foregroundStyle(PilotColor.ink)
                    Text(detail)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PilotSymbol(.chevronForwardSmall).foregroundStyle(PilotColor.ink2)
            }
            .padding(.vertical, PilotSpace.l)
            .padding(.leading, PilotSpace.l)
            .padding(.trailing, PilotSpace.margin)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        }
        .buttonStyle(ShadeOnPressStyle())
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityElement(children: .combine)
    }
}

/// One dinner in Yolk's "Put to a vote" (33-poll-picker): a white card (hair ring, --e1, radius 20), the dish 56 pt
/// (radius 10: its photo when the cookbook has one, else its tile), the title 700 over the line in ink 2. Picked: the
/// yolk face, ink ring and lip (`.yolkSelected`) and the ink check. The photo loads off the main thread.
private struct PlanYolkPollPickRow: View {
    let draft: RecipeDraft
    let detail: String
    let isSelected: Bool
    let action: () -> Void

    @State private var photo: UIImage? = nil
    @State private var appeared = false
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let art: DishArt = DishArt.of(draft)
        let full: Bool = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
        let shape = PilotRadius.shape(PilotRadius.card)
        Button(action: action) {
            HStack(spacing: PilotSpace.l) {
                DishMediaView(photo.map { DishMedia.photo($0) } ?? .tile(art.motif, tint: art.tint), cornerRadius: 10,
                              placeholder: art.tint.background)
                    .frame(width: 56, height: 56)
                    .clipShape(PilotRadius.shape(10))
                VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                    Text(draft.title)
                        .pilotText(.label)
                        .foregroundStyle(isSelected ? YolkPalette.onYolk : PilotColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .pilotText(.meta)
                        .foregroundStyle(isSelected ? YolkPalette.onYolkDetail : PilotColor.ink2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    SelectionCheck()
                        .pilotPopIn(PilotMotion.checkPop, delay: 0.04, play: full && appeared)
                        .transition(.pilotPop(full: full, effectsOn: effectsOn))
                }
            }
            .padding(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 16))
            .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
            .background {
                if isSelected {
                    YolkSelectedFace(shape: shape)
                } else {
                    shape.fill(PilotColor.canvas)
                        .overlay { shape.strokeBorder(PilotColor.hair, lineWidth: 1) }
                        .pilotShadow(.e1, in: shape)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(TintPressStyle(shape: AnyShape(shape)))
        .opacity(isEnabled ? 1 : 0.4)
        .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion), value: isSelected)
        .onAppear { appeared = true }
        .task(id: draft.title) { await loadPhoto() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(trigger: isSelected) { _, new in new ? Effects.feedback(.selection) : nil }
    }

    private func loadPhoto() async {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name = DishPhotos.asset(for: title) else { return }
        let image = await DishPhotoLoader.image(named: name)
        guard !Task.isCancelled else { return }
        photo = image
    }
}

/// "Put to a vote": choice cards for the planned, suggested and saved dinners; two or three can be picked.
struct PlanPollPickSheet: View {
    let planned: [PlanPollCandidate]
    let suggested: [PlanPollCandidate]
    let saved: [PlanPollCandidate]
    let onStart: ([RecipeDraft]) -> Void

    @State private var picked: [String] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let all = planned + suggested + saved
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if KBDesign.isYolk {
                        yolkHead
                    } else {
                        SectionHeader(HouseholdText.pickHead, kind: .head, detail: HouseholdText.pickDetail) {
                            Button(HouseholdText.cancel) { dismiss() }.buttonStyle(.pilotQuiet())
                        }
                    }
                    if all.isEmpty {
                        Text(HouseholdText.pickEmpty)
                            .pilotText(.body)
                            .foregroundStyle(PilotColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, PilotLayout.margin)
                            .padding(.top, PilotSpace.l)
                    }
                    group(HouseholdText.pickPlanned, planned)
                    group(HouseholdText.pickSuggested, suggested)
                    group(HouseholdText.pickSaved, saved)
                }
                .padding(.top, 24)
                .padding(.bottom, 24)
            }
            if !all.isEmpty {
                PinnedFooter {
                    Button(HouseholdText.pickButton(picked.count)) { start(all) }
                        .buttonStyle(.pilotKey)
                        .disabled(picked.count < 2)
                }
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .presentationDetents([.large])
        .pilotSheet()
    }

    @ViewBuilder private func group(_ title: String, _ items: [PlanPollCandidate]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: PilotSpace.s) {
                Text(title).pilotText(.label).foregroundStyle(PilotColor.ink).accessibilityAddTraits(.isHeader)
                ForEach(items) { item in
                    Group {
                        if KBDesign.isYolk {
                            PlanYolkPollPickRow(draft: item.draft, detail: item.detail,
                                                isSelected: picked.contains(item.id)) {
                                toggle(item.id)
                            }
                        } else {
                            ChoiceCard(item.draft.title, detail: item.detail, isSelected: picked.contains(item.id)) {
                                toggle(item.id)
                            }
                        }
                    }
                    .disabled(!picked.contains(item.id) && picked.count >= HouseholdText.pickMax)
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, 20)
        }
    }

    /// Yolk (33-poll-picker): "Put to a vote" (title 800) with the close button at its end, "Pick two or three
    /// dinners." 6 below in ink 2.
    private var yolkHead: some View {
        HStack(alignment: .top, spacing: PilotSpace.s) {
            VStack(alignment: .leading, spacing: PilotSpace.s6) {
                Text(HouseholdText.pickHead)
                    .pilotText(.title)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(HouseholdText.pickDetail)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PilotIconButton(.close, label: HouseholdText.cancel) { dismiss() }
                .padding(.trailing, -PilotSpace.m)
                .padding(.top, -PilotSpace.s6)
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    private func toggle(_ id: String) {
        if let index = picked.firstIndex(of: id) {
            picked.remove(at: index)
        } else if picked.count < HouseholdText.pickMax {
            picked.append(id)
        }
    }

    private func start(_ all: [PlanPollCandidate]) {
        var drafts: [RecipeDraft] = []
        for id in picked {
            if let item = all.first(where: { $0.id == id }) { drafts.append(item.draft) }
        }
        guard drafts.count >= 2 else { return }
        onStart(drafts)
        dismiss()
    }
}
