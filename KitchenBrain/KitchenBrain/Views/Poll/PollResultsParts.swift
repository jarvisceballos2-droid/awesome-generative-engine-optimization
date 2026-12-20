// PollResultsParts.swift
// Kitchen Brain, direction "Pilot": the parts of the cook's poll screen once answers are in, 06 and x2 (screens spec
// 5.5, 5.6, design-system 3.16 and 2.8). Package V5, part b. PollResultsView puts them together:
//
//     PollRowsBlock(poll:stage:look:pick:burst:onTap:onChange:) the option rows, x5, 06 and x2
//     PollFactsBlock(facts:look:canChange:onTap:)               06's "Lucy  Already ate 😋"
//     PollClosedHead(title:action:)                             x2's "Stew it is."
//     PollEatersRow(eaters:look:)                               x2's people eating tonight
//     PollCallFooter(head:meta:restLabel:seatedLabel:closed:enabled:onSeat:)   06's footer, and x2's seated pilot
//
// Every number is a Pilot token; the motion is the components' own (PollResultRow, PlatesLine, PilotSlider,
// EmojiFloat), behind the Effects and Reduce Motion gate.

import SwiftUI

// MARK: - The rows

/// One `PollResultRow` per option, in option order (5.2, 5.5, 5.6). x5: 10 apart, "No votes yet", not tappable.
/// 06: 12 apart, the pick lit (`.pick`); a tap on another row makes it the pick. x2: 10 apart, the winner lifted
/// (`.winner`) and the others at 0.4 (`.dimmed`); a tap on the winner cooks it, on another row makes it the cook's call.
/// The counts and voters are the engine's (`tally().dishVotes`, `PollFlowRules.dishVoters`, the cook left out).
/// While the poll is open, 06's row also offers "Change <name>’s answer" for each of its voters (long press, and a
/// VoiceOver action): the row's pills are drawn inside the row, so this is their way to the 5.4 sheet.
struct PollRowsBlock: View {
    let poll: DinnerPoll
    let stage: PollFlowStage
    let look: PollLook
    /// 06's lit row (`PollResultsRules.shownPick`); x2 lights the winner instead.
    let pick: UUID?
    /// The emoji rising from x2's winner as the poll closes; empty when none.
    let burst: [String]
    let onTap: (PollOption) -> Void
    /// 5.4: change this voter's answer.
    let onChange: (UUID) -> Void

    var body: some View {
        let tally: PollTally = poll.tally()
        VStack(spacing: stage == .results ? PilotSpace.m : PilotSpace.s10) {
            ForEach(poll.options) { option in
                row(option, count: tally.dishVotes[option.id] ?? 0)
            }
        }
    }

    /// The row stays one Button in every stage, so it keeps its place (and its pops and photo growth) from x5 to x2.
    private func row(_ option: PollOption, count: Int) -> some View {
        let emphasis: PollResultRow.Emphasis = emphasis(option)
        let tappable = stage == .results || stage == .closed
        let voterIDs: [UUID] = PollFlowRules.dishVoters(poll, optionID: option.id)
        let changeable: [UUID] = stage == .results && poll.status == .open ? voterIDs : []
        let title: String = DishText.split(option.dish.title).short
        let voters: [PersonRef] = voterIDs.map { look.person($0) }
        let noVotes: String = stage == .waiting ? "No votes yet" : "No votes"
        return Button {
            onTap(option)
        } label: {
            if KBDesign.isYolk {
                YolkPollResultRow(title: title, media: look.media(option), voters: voters, count: count,
                                  emphasis: emphasis, noVotesText: noVotes, placeholder: look.placeholder(option))
            } else {
                PollResultRow(title: title,
                              media: look.media(option),
                              voters: voters,
                              count: count,
                              emphasis: emphasis,
                              noVotesText: noVotes,
                              placeholder: look.placeholder(option))
            }
        }
        .buttonStyle(TintPressStyle(shape: AnyShape(PilotRadius.shape(PilotRadius.card))))
        .allowsHitTesting(tappable)
        .accessibilityRemoveTraits(tappable ? [] : .isButton)
        .accessibilityHint(Text(hint(emphasis)))
        .contextMenu { changeButtons(changeable) }
        .accessibilityActions { changeButtons(changeable) }
        .overlay {
            if emphasis == .winner && !burst.isEmpty {
                PollWinnerBurst(emoji: burst)
            }
        }
    }

    /// "Change Rosa’s answer", one per voter; none when the answers can no longer change.
    private func changeButtons(_ ids: [UUID]) -> some View {
        ForEach(ids, id: \.self) { id in
            Button("Change \(look.name(id))\u{2019}s answer") { onChange(id) }
        }
    }

    private func emphasis(_ option: PollOption) -> PollResultRow.Emphasis {
        switch stage {
        case .results:
            return option.id == pick ? .pick : .none
        case .closed:
            guard let winner = poll.winnerOptionID else { return .none }
            return option.id == winner ? .winner : .dimmed
        case .waiting, .gone:
            return .none
        }
    }

    private func hint(_ emphasis: PollResultRow.Emphasis) -> String {
        switch stage {
        case .results:
            return emphasis == .pick ? "" : "Double-tap to make it your pick."
        case .closed:
            return emphasis == .winner ? "Double-tap to open the recipe." : "Double-tap to cook this instead."
        case .waiting, .gone:
            return ""
        }
    }
}

/// The table's reactions rising from x2's winner as the poll closes (5.5, design-system 2.8): up to three
/// `EmojiFloat`s from the vote burst's spots (`VoteCardGeometry.emojiSpots`, my row being the row's last line), 60 ms
/// apart, so the last one is gone by 760 ms. Decorative: hidden from VoiceOver, no hit testing.
struct PollWinnerBurst: View {
    let emoji: [String]

    var body: some View {
        GeometryReader { geo in
            let spots = VoteCardGeometry.emojiSpots(width: geo.size.width, selectedHeight: geo.size.height)
            ForEach(0..<min(spots.count, emoji.count), id: \.self) { i in
                EmojiFloat(emoji: emoji[i], dx: spots[i].dx, rotation: spots[i].turn, rise: PilotSpace.l,
                           delay: 0.06 * Double(i))
                    .position(x: spots[i].x + PilotSpace.m, y: spots[i].y + PilotSpace.s14)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - 06's facts

/// Who answered something other than a dish, in voter order, the cook left out: a who pill and "<pilotWords>
/// <pilotEmoji>", 8 apart (5.5, 3.16). While the poll is open a fact opens the 5.4 sheet to change that answer; each
/// keeps a 44 pt hit area around its 28 pt pill and dims while pressed, as the waiting pills do.
struct PollFactsBlock: View {
    let facts: [PollFactEntry]
    let look: PollLook
    let canChange: Bool
    let onTap: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            ForEach(facts, id: \.memberID) { fact in
                factRow(fact)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func factRow(_ fact: PollFactEntry) -> some View {
        let person: PersonRef = look.person(fact.memberID)
        return Button {
            onTap(fact.memberID)
        } label: {
            PollFact(name: person.name, tint: person.tint, text: "\(fact.kind.pilotWords) \(fact.kind.pilotEmoji)")
                .contentShape(Rectangle().inset(by: -PilotSpace.s))
        }
        .buttonStyle(DimOnPressStyle())
        .allowsHitTesting(canChange)
        .accessibilityRemoveTraits(canChange ? [] : .isButton)
        .accessibilityHint(canChange ? Text("Double-tap to change their answer.") : Text(""))
    }
}

// MARK: - x2's lines

/// "Stew it is." (head, 22 below the rows, 5.6). A tap opens the recipe, as the winner row does; its hit area is
/// 44 pt tall around the 28 pt line, so the plates line stays 2 below it.
struct PollClosedHead: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle().inset(by: -PilotSpace.s))
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint(Text("Double-tap to open the recipe."))
    }
}

/// The people eating tonight as who pills, 8 apart, wrapping at large sizes: the cook first, the others in voter
/// order, saved plates last with the plate glyph (5.6, 3.6). One element: "Eating tonight: Elena, Rosa, Mateo and Dad.
/// A plate saved for Dad."
struct PollEatersRow: View {
    let eaters: [PollEater]
    let look: PollLook

    var body: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(eaters, id: \.memberID) { eater in
                pill(eater)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(PollResultsRules.eatersLine(eaters, household: look.household)))
    }

    private func pill(_ eater: PollEater) -> some View {
        let person: PersonRef = look.person(eater.memberID)
        return WhoPill(name: person.name, tint: person.tint, savedPlate: eater.savedPlate)
    }
}

// MARK: - The footer

/// 06's pinned footer (5.5): the head ("I’d cook the stew.", 600 22/28), its meta 2 below in ink 2, then the pilot
/// 14 below ("Close poll, cook the stew", `.success` on the seat). x2 (5.6): the seated pilot alone ("Cooking. Ready
/// at 6:15"). It is one `PilotSlider` in one place across the close, so it seats in place; the words fade out over
/// 150 ms and the footer's height rides the caller's animation (design-system 2.9). The slider never unseats: the
/// poll stays closed (5.6 DECISION), so its binding is the screen's own state.
struct PollCallFooter: View {
    let head: String
    let meta: String
    let restLabel: String
    let seatedLabel: String
    let closed: Bool
    let enabled: Bool
    let onSeat: () -> Void

    var body: some View {
        PinnedFooter(lead: closed ? .control : .headLine) {
            VStack(alignment: .leading, spacing: 0) {
                if !closed {
                    callText
                        .padding(.bottom, PilotSpace.s14)
                        .transition(AnyTransition.opacity.animation(PilotMotion.fade))
                }
                PilotSlider(restLabel, seatedLabel: seatedLabel, isSeated: .constant(closed), seatFeedback: .success,
                            onSeat: onSeat)
                    .disabled(!enabled)
            }
        }
    }

    private var callText: some View {
        VStack(alignment: .leading, spacing: PilotSpace.xxs) {
            Text(head)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !meta.isEmpty {
                Text(meta)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
