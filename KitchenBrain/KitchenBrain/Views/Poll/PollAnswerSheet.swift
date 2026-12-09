// PollAnswerSheet.swift
// Kitchen Brain, direction "Pilot": 5.4 "Answer from a text", the sheet the cook taps a texted answer into. Package V5.
//
//     .sheet(item: $answering) { target in
//         PollAnswerSheet(pollID: poll.id, memberID: target.memberID, look: look) { line in toast = PilotToastItem(text: line) }
//     }
//
// A waiting pill on x5 or 06 opens it, and on 06 a fact or pill of someone who already answered (to change it). One
// tap records the answer as `.cookEntered`, closes the sheet and hands back the toast "<name>'s answer is in." There is
// no Save button. The last answer decides the poll (`PollStore.record`); here that is expected, the cook is deciding.

import SwiftUI

struct PollAnswerSheet: View {
    private let pollID: UUID
    private let memberID: UUID
    private let look: PollLook
    private let onAnswered: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(PollStore.self) private var injected: PollStore?

    /// `onAnswered` gets the toast line once an answer was recorded; the presenter shows it over the poll screen.
    init(pollID: UUID, memberID: UUID, look: PollLook, onAnswered: @escaping (String) -> Void) {
        self.pollID = pollID
        self.memberID = memberID
        self.look = look
        self.onAnswered = onAnswered
    }

    private var store: PollStore { injected ?? PollStore.shared }

    var body: some View {
        let poll: DinnerPoll? = store.polls.first { $0.id == pollID }
        let current: PollAnswer? = poll?.latestVotes[memberID]?.answer
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader("What did \(look.name(memberID)) say?", kind: .head,
                              detail: "From a text. It counts like a vote.")
                if let poll {
                    dishes(poll, current: current)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.top, PilotSpace.l)
                    quickAnswers(current: current)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.top, PilotSpace.l)
                }
            }
            .padding(.top, PilotSpace.xl)
            .padding(.bottom, PilotSpace.xl)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .pilotSheet()
    }

    /// One card per option, numbered as the invite numbers them (`PollMessages.invite`: 1 to 3), 8 apart.
    private func dishes(_ poll: DinnerPoll, current: PollAnswer?) -> some View {
        VStack(spacing: PilotSpace.s) {
            ForEach(Array(poll.options.enumerated()), id: \.element.id) { index, option in
                ChoiceCard(DishText.split(option.dish.title).short, detail: "Reply \u{201C}\(index + 1)\u{201D}",
                           isSelected: current == PollAnswer.dish(option.id)) {
                    answer(.dish(option.id), current: current)
                }
            }
        }
    }

    /// The four quick answers (design-system 3.10), in their two-row order.
    private func quickAnswers(current: PollAnswer?) -> some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(PollAnswer.Kind.pilotQuickAnswers, id: \.self) { kind in
                QuickAnswerChip(kind, isOn: current?.kind == kind) {
                    answer(PollAnswer(kind: kind), current: current)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Records the answer while the poll is open, then closes. The same answer again only closes.
    private func answer(_ answer: PollAnswer, current: PollAnswer?) {
        let wasOpen = store.polls.first { $0.id == pollID }?.status == .open
        if wasOpen && answer != current {
            store.record(answer, from: memberID, source: .cookEntered, in: pollID)
            PollStarter.refreshReminder(pollID, in: store)
            onAnswered("\(look.name(memberID))\u{2019}s answer is in.")
        }
        dismiss()
    }
}
