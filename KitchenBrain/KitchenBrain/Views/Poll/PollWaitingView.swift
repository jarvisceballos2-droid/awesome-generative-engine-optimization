// PollWaitingView.swift
// Kitchen Brain, direction "Pilot": the parts of x5, the poll while nobody but the cook has answered (screens spec
// 5.2). Package V5.
//
//     PollWaitingOnSection(ids: PollVoteRules.waiting(poll), look: look,
//                          onTap: { id in answering = PollAnswerTarget(memberID: id) }, onPass: nil)   // x5
//     .safeAreaInset(edge: .bottom) { PollPassFooter(poll: poll, look: look, onPass: onPass) }
//
// PollResultsView draws x5, 06 and x2 as one screen, so the nav bar, the toast, the 5.4 answer sheet and the cancel
// confirmation stay put when the first answer turns x5 into 06 (part a's own x5 screen lost the sheet's toast there).
// "Waiting on" is x5's and 06's, only while the poll is open (once the engine has decided it, at its deadline, nobody
// can answer). The phone is passed from x5's footer key, and on 06, whose footer is the slider, from "Pass to <name>"
// on the "Waiting on" line (5.3 Entry: "Pass to <name>" on x5, 06 or 06b).

import SwiftUI

/// "Waiting on" (600 17/22) and the waiting people as pills 2 below it, whose 44 pt hit areas make the spec's 10
/// (5.2). A pill opens the 5.4 answer sheet for that person. The section adds its own margins.
///
/// `onPass` (06): "Pass to <first waiting>" as a small quiet button on the label's line, ending at the margin; it
/// presents 06b for that person. Its 44 pt hit area stands out above and below the label's line instead of making the
/// line taller, so the pills stay where x5 has them. nil (x5, whose footer key passes the phone): the label alone.
struct PollWaitingOnSection: View {
    let ids: [UUID]
    let look: PollLook
    let onTap: (UUID) -> Void
    var onPass: ((UUID) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            PollWaitingPills(ids: ids, look: look, onTap: onTap)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.xxs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var header: some View {
        if let onPass, let first = ids.first {
            SectionHeader("Waiting on", kind: .label) {
                Button("Pass to \(look.name(first))") { onPass(first) }
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.vertical, -overhang)
            }
        } else {
            SectionHeader("Waiting on", kind: .label)
        }
    }

    /// Half of what the quiet button's 44 pt target is taller than the label's line (22 pt at the default size); 0
    /// once the line is 44 or more.
    private var overhang: CGFloat {
        let line: CGFloat = PilotTextStyle.label.lineHeight * PilotTextStyle.label.scale(at: typeSize)
        return max(0, (PilotLayout.minTarget - line) / 2)
    }
}

/// x5's pinned footer: "Everyone votes on this phone, or answers your text." centred in meta ink 2, then
/// "Pass to <first waiting>" 10 below while the poll is open (5.2). The key presents 06b for that person.
struct PollPassFooter: View {
    let poll: DinnerPoll
    let look: PollLook
    let onPass: (UUID) -> Void

    var body: some View {
        PinnedFooter(lead: .metaLine) {
            VStack(spacing: PilotSpace.s10) {
                Text("Everyone votes on this phone, or answers your text.")
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                if poll.status == .open, let first = PollVoteRules.firstVoter(poll) {
                    Button("Pass to \(look.name(first))") { onPass(first) }
                        .buttonStyle(.pilotKey)
                }
            }
        }
    }
}
