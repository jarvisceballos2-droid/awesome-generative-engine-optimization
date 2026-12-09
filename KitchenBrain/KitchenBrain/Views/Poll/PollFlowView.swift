// PollFlowView.swift
// Kitchen Brain, direction "Pilot": the dinner poll's cover (screens spec 5, 1.3). Package V5.
//
//     .fullScreenCover(item: $poll) { launch in
//         PollFlowView(dishes: launch.dishes, onCook: { dish in cookAfterPoll = dish; poll = nil },
//                      onCancel: { toast = PilotToastItem(text: PollFlowRules.cancelledToast) })
//     }
//
// The contract: `dishes` not empty starts a new poll on them at once, with no step of its own (5.1: the engine picks
// the options, at most 3, for the default voters, PollStartView); empty opens `PollStore.shared.current`, today's
// poll (06b for a voter, the cook's screen otherwise). When the cook closes the poll and taps to cook, `onCook(dish)`;
// the presenter dismisses this cover and opens `RecipeDetailView(draft: dish, saved: nil)`. Callers pass
// `dishes: []` while a poll is current (one at a time, 5.1).
//
// The cover holds one poll. The cook's screen is PollResultsView (x5, 06, x2); "Pass to <name>" presents 06b
// (PollVoteView) as a second cover over it, for the whole round. The cover closes itself when the poll is gone:
// cancelled, cooked, or no longer today's (5.7). Person colours and pictures are worked out once per poll (PollLook).
// "Cancel poll" (5.2) also calls `onCancel` as the cover goes, so the presenter can show the toast "Poll cancelled."
// (`PollFlowRules.cancelledToast`) on Tonight; `init(dishes:onCook:)` leaves it out.

import SwiftUI

struct PollFlowView: View {
    private let dishes: [RecipeDraft]
    private let onCook: (RecipeDraft) -> Void
    private let onCancel: () -> Void

    @State private var pollID: UUID? = nil
    @State private var look: PollLook? = nil
    @State private var vote: PollVoteStart? = nil
    @State private var nothingToOpen = false
    @AppStorage(Household.storageKey) private var household = Household()
    @Environment(\.dismiss) private var dismiss
    @Environment(PollStore.self) private var injected: PollStore?

    init(dishes: [RecipeDraft], onCook: @escaping (RecipeDraft) -> Void) {
        self.init(dishes: dishes, onCook: onCook, onCancel: {})
    }

    /// `onCancel`: the cook cancelled the poll ("Cancel poll", 5.2); called once, as the cover closes itself.
    init(dishes: [RecipeDraft], onCook: @escaping (RecipeDraft) -> Void, onCancel: @escaping () -> Void) {
        self.dishes = dishes
        self.onCook = onCook
        self.onCancel = onCancel
    }

    private var store: PollStore { injected ?? PollStore.shared }

    var body: some View {
        let gone: Bool = isGone
        ZStack {
            if let pollID, let look {
                PollResultsView(pollID: pollID, look: look, onPass: { voterID in pass(to: voterID) },
                                onCook: onCook, onClose: { close() })
            } else if !dishes.isEmpty {
                PollStartView(dishes: dishes, household: household, onStart: { id, made in started(id, look: made) },
                              onClose: { close() })
            } else if nothingToOpen {
                noPoll
            } else {
                PilotColor.canvas                           // a moment: today's poll is being opened
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PilotColor.canvas)
        .pilotSheet(showsIndicator: false)
        .task { await openToday() }
        .onChange(of: gone) { _, isGone in
            guard isGone else { return }
            if heldPollCancelled { onCancel() }
            close()
        }
        .fullScreenCover(item: $vote) { start in
            PollVoteView(pollID: start.pollID, voterID: start.voterID, look: start.look) { vote = nil }
        }
    }

    /// Opened on a poll that is no longer there (it ended at midnight, or was closed meanwhile).
    private var noPoll: some View {
        VStack(spacing: 0) {
            PilotNavBar(.back("Tonight", middle: "Dinner poll", onBack: { close() }))
            ScrollView {
                PilotEmptyState(title: "No dinner poll right now.",
                                message: "Start one with \u{201C}Ask the table\u{201D} on Tonight.",
                                primary: PilotEmptyState<EmptyView>.Action("Close", action: { close() }))
            }
        }
    }

    /// True once the poll this cover holds is cancelled, cooked or not today's (5.7).
    private var isGone: Bool {
        guard let pollID else { return false }
        let poll: DinnerPoll? = store.polls.first { $0.id == pollID }
        return PollFlowRules.stage(poll, seatedAt: nil, now: .now) == .gone
    }

    /// True when the poll this cover holds was cancelled (the cook's "Cancel poll"; nothing else cancels a poll that
    /// has options).
    private var heldPollCancelled: Bool {
        guard let pollID else { return false }
        return store.polls.first { $0.id == pollID }?.status == .cancelled
    }

    // MARK: Actions

    /// `dishes` empty: today's poll, with its look.
    private func openToday() async {
        guard pollID == nil, dishes.isEmpty else { return }
        guard let poll = store.current else {
            nothingToOpen = true
            return
        }
        let made: PollLook = await PollLook.make(options: poll.options, household: household)
        look = made
        pollID = poll.id
    }

    private func started(_ id: UUID, look made: PollLook) {
        look = made
        pollID = id
    }

    /// "Pass to <name>": 06b over the cook's screen, for the whole round.
    private func pass(to voterID: UUID) {
        guard let pollID, let look else { return }
        vote = PollVoteStart(pollID: pollID, voterID: voterID, look: look)
    }

    private func close() {
        vote = nil
        dismiss()
    }
}
