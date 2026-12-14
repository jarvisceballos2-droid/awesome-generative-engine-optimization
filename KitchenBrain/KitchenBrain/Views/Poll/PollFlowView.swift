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
//
// CEO round (package Plan): polls open from Recipes and from Plan, so the back button names where it goes back to
// (`backTitle`, "Recipes" by default). Who is using the phone comes from `HouseholdSyncCenter.shared`: the admin gets
// the cook's screen as before; anyone else who still has to answer an open poll goes straight to their own vote (06b),
// and otherwise sees the results without the admin's controls (only the admin closes or cancels a poll).

import SwiftUI

struct PollFlowView: View {
    private let dishes: [RecipeDraft]
    private let onCook: (RecipeDraft) -> Void
    private let onCancel: () -> Void
    private let backTitle: String

    @State private var pollID: UUID? = nil
    @State private var look: PollLook? = nil
    @State private var vote: PollVoteStart? = nil
    @State private var nothingToOpen = false
    /// Who is using the phone, read once when the cover opens.
    @State private var holderID: UUID? = nil
    @AppStorage(Household.storageKey) private var household = Household()
    @Environment(\.dismiss) private var dismiss
    @Environment(PollStore.self) private var injected: PollStore?

    init(dishes: [RecipeDraft], onCook: @escaping (RecipeDraft) -> Void) {
        self.init(dishes: dishes, onCook: onCook, onCancel: {})
    }

    /// `onCancel`: the cook cancelled the poll ("Cancel poll", 5.2); called once, as the cover closes itself.
    init(dishes: [RecipeDraft], onCook: @escaping (RecipeDraft) -> Void, onCancel: @escaping () -> Void) {
        self.init(dishes: dishes, onCook: onCook, onCancel: onCancel, backTitle: RecipesText.tabTitle)
    }

    /// `backTitle`: the tab the cover goes back to ("Recipes", "Plan").
    init(dishes: [RecipeDraft], onCook: @escaping (RecipeDraft) -> Void, onCancel: @escaping () -> Void,
         backTitle: String) {
        self.dishes = dishes
        self.onCook = onCook
        self.onCancel = onCancel
        self.backTitle = backTitle
    }

    /// The person using the phone (the admin when nobody is chosen).
    private var holderIsAdmin: Bool { HouseholdHolder.isAdmin(holderID, in: household) }

    /// Not the admin, the poll is open and this person still has to answer: their own vote.
    private func ownVoter(_ pollID: UUID) -> UUID? {
        guard !holderIsAdmin, let holder = HouseholdHolder.member(holderID, in: household),
              let poll = store.polls.first(where: { $0.id == pollID }), poll.status == .open,
              PollVoteRules.waiting(poll).contains(holder.id) else { return nil }
        return holder.id
    }

    private var store: PollStore { injected ?? PollStore.shared }

    var body: some View {
        let gone: Bool = isGone
        ZStack {
            if let pollID, let look {
                if let voter = ownVoter(pollID) {
                    PollVoteView(pollID: pollID, voterID: voter, look: look) { close() }
                } else {
                    PollResultsView(pollID: pollID, look: look, onPass: { voterID in pass(to: voterID) },
                                    onCook: onCook, onClose: { close() }, backTitle: backTitle,
                                    canDecide: holderIsAdmin, adminName: HouseholdHolder.adminName(household))
                }
            } else if !dishes.isEmpty {
                PollStartView(dishes: dishes, household: household, onStart: { id, made in started(id, look: made) },
                              onClose: { close() }, backTitle: backTitle)
            } else if nothingToOpen {
                noPoll
            } else {
                PilotColor.canvas                           // a moment: today's poll is being opened
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PilotColor.canvas)
        .pilotSheet(showsIndicator: false)
        .onAppear { holderID = HouseholdSyncCenter.shared.currentMemberID }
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
            PilotNavBar(.back(backTitle, middle: "Dinner poll", onBack: { close() }))
            ScrollView {
                PilotEmptyState(title: "No dinner poll right now.",
                                message: "Start one from the Plan tab, or with \u{201C}Ask the table\u{201D} in Recipes.",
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
