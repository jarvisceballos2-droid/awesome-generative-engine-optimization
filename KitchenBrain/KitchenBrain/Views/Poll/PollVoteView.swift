// PollVoteView.swift
// Kitchen Brain, direction "Pilot": 06b, the phone passed round the table, one person at a time (screens spec 5.3).
// Package V5.
//
//     .fullScreenCover(item: $vote) { start in
//         PollVoteView(pollID: start.pollID, voterID: start.voterID, look: start.look) { vote = nil }
//     }
//
// One cover for the whole round: "Pass to <next>" cross-fades the page to the next person in place (150 ms; at once
// with Effects off), and "Pass back to <cook>" or the close button ends it.
//
// Recording (5.3 DECISION): a card or a quick answer is recorded at once, `.passedPhone`, and the newest answer counts.
// The last person still waiting is the exception: `PollStore.record` decides the poll the moment everyone has
// answered, so their choice is held on screen and recorded on "Pass back to <cook>", on close, or when the app goes to
// the background. A quick answer also records its emoji as the vote's reaction. Tapping the answer already chosen
// does nothing (the engine has no take-back, MISMATCH 5.3).
//
// Motion is the components' own (design-system 2.5 and 2.6): the vote card's morph, check, pill, "+1" and emoji
// burst, the quick answer's fill, kick and floating emoji, each with its `.light` haptic, all behind the Effects and
// Reduce Motion gate. The pinned line changes without motion.
//
// The close button reads "Done voting" to VoiceOver (5.3): the bar is V0's `PilotNavBar(.asking)`, whose button says
// "Close", so its accessibility is replaced (`accessibilityRepresentation`) by the same header and a "Done voting"
// button laid out where the bar draws its own.

import Accessibility
import SwiftUI

/// Who holds the phone first, for the 06b cover. Its id stays the same for the whole round, so passing the phone on
/// changes the person inside the cover instead of presenting a new one.
struct PollVoteStart: Identifiable {
    let id = UUID()
    let pollID: UUID
    let voterID: UUID
    let look: PollLook
}

struct PollVoteView: View {
    private let pollID: UUID
    private let look: PollLook
    private let onDone: () -> Void

    @State private var voter: UUID
    @State private var held: PollAnswer? = nil
    @AccessibilityFocusState private var turnLineFocused: Bool
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(PollStore.self) private var injected: PollStore?

    /// `voterID`: the first person to hold the phone. `onDone`: the round is over (the phone is back with the cook,
    /// or the close button); the presenter dismisses the cover.
    init(pollID: UUID, voterID: UUID, look: PollLook, onDone: @escaping () -> Void) {
        self.pollID = pollID
        self.look = look
        self.onDone = onDone
        _voter = State(initialValue: voterID)
    }

    private var store: PollStore { injected ?? PollStore.shared }

    private var poll: DinnerPoll? { store.polls.first { $0.id == pollID } }

    var body: some View {
        let poll: DinnerPoll? = self.poll
        VStack(spacing: 0) {
            PilotNavBar(.asking(name: look.cookName, tint: look.cookTint, onClose: { close() }))
                .accessibilityRepresentation { askingBarForVoiceOver }
            ZStack {
                if let poll {
                    page(poll)
                        .id(voter)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let poll {
                footer(poll)
            }
        }
        .background(PilotColor.canvas)
        .pilotSheet(showsIndicator: false)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { commitHeld() }
        }
        .task(id: voter) { await focusTurnLine() }
    }

    // MARK: The page

    /// The question, the turn line, the cards 10 apart, "Or just say" and the four quick answers (5.3 layout).
    private func page(_ poll: DinnerPoll) -> some View {
        let shown: PollAnswer? = PollVoteRules.shownAnswer(held: held, poll: poll, voter: voter)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(poll)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotLayout.contentTopUnderBar)
                VStack(spacing: PilotSpace.s10) {
                    ForEach(poll.options) { option in
                        card(option, poll: poll, shown: shown)
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.margin)
                SectionHeader("Or just say", kind: .label)
                    .padding(.top, PilotSpace.s22)
                quickAnswers(shown: shown)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.s10)
            }
            .padding(.bottom, PilotSpace.xl)
        }
    }

    /// The question (title 28/32, a header, its last words held together below the accessibility sizes, as on 06),
    /// then "Your turn, <voter>." 8 below: the still has no name on screen, but the person holding the phone, and
    /// VoiceOver, need to know whose turn it is (DECISION 5.3). Focus moves to it at the start of each turn.
    private func header(_ poll: DinnerPoll) -> some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            Text(PollFlowRules.titleText(poll.question, wrapsFreely: typeSize.isAccessibilitySize))
                .pilotText(.title)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(PollVoteRules.turnLine(look.name(voter)))
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($turnLineFocused)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One option's vote card: the short title, this voter's note, the other voters (the cook left out), and, when it
    /// is the chosen answer, the morph into the one selected card with the burst (design-system 2.5). The hint is
    /// "Double-tap to vote." on every card (5.3: the engine has no take-back, so the card's own hint is replaced).
    private func card(_ option: PollOption, poll: DinnerPoll, shown: PollAnswer?) -> some View {
        let mine: Bool = shown == PollAnswer.dish(option.id)
        let others: [PersonRef] = PollFlowRules.dishVoters(poll, optionID: option.id, excluding: [voter])
            .map { look.person($0) }
        let note: String = PollVoteRules.note(fit: option.fit.fit(for: voter), eating: look.member(voter)?.eating,
                                              meatless: look.isMeatless(option), ingredients: option.dish.ingredients)
        return VoteCard(title: DishText.split(option.dish.title).short, note: note, media: look.media(option),
                        voters: others, me: look.person(voter), isMine: mine, burst: burst(option, poll: poll),
                        placeholder: look.placeholder(option)) {
            choose(PollAnswer.dish(option.id))
        }
        .accessibilityHint(Text("Double-tap to vote."))
    }

    /// 🤤, the dish's own emoji, then the reaction on this voter's vote for it, or 😋 (design-system 2.5).
    private func burst(_ option: PollOption, poll: DinnerPoll) -> [String] {
        let latest: PollVote? = poll.latestVotes[voter]
        let reaction: String? = latest?.answer == PollAnswer.dish(option.id) ? latest?.reaction : nil
        return ["\u{1F924}", look.emoji(option), reaction ?? "\u{1F60B}"]
    }

    /// Not hungry, Already ate, Save me a plate, Anything (`pilotQuickAnswers`), 8 apart, wrapping at large sizes.
    private func quickAnswers(shown: PollAnswer?) -> some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(PollAnswer.Kind.pilotQuickAnswers, id: \.self) { kind in
                QuickAnswerChip(kind, isOn: shown?.kind == kind) {
                    choose(PollAnswer(kind: kind))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The footer

    /// The pinned line, then 10 below the key: "Pass to <next>" while someone else waits, else "Pass back to <cook>".
    /// The key waits until this person has chosen (it is on once the poll is no longer open).
    private func footer(_ poll: DinnerPoll) -> some View {
        let shown: PollAnswer? = PollVoteRules.shownAnswer(held: held, poll: poll, voter: voter)
        let title: String = PollVoteRules.keyTitle(poll: poll, voter: voter, household: look.household,
                                                   cookName: look.cookName)
        return PinnedFooter(lead: .metaLine) {
            VStack(spacing: PilotSpace.s10) {
                Text(footerLine(poll, shown: shown))
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                Button(title) { pass() }
                    .buttonStyle(.pilotKey)
                    .disabled(shown == nil && poll.status == .open)
            }
        }
    }

    private func footerLine(_ poll: DinnerPoll, shown: PollAnswer?) -> String {
        let footer: PollVoteRules.Footer = PollVoteRules.footer(shown: shown, poll: poll, voter: voter)
        return PollVoteRules.footerText(footer, cookName: look.cookName, household: look.household) { kind, asker in
            kind.pilotPinnedLine(asker: asker)
        }
    }

    // MARK: Answers

    /// A tap on a card or a quick answer: record it, hold it (the last person), or nothing (5.3 "Recording"). The new
    /// pinned line is read out.
    private func choose(_ answer: PollAnswer) {
        guard let poll else { return }
        let shown: PollAnswer? = PollVoteRules.shownAnswer(held: held, poll: poll, voter: voter)
        switch PollVoteRules.tap(answer, shown: shown, poll: poll, voter: voter) {
        case let .record(chosen):
            record(chosen)
        case let .hold(chosen):
            held = chosen
        case .ignore:
            return
        }
        announcePinnedLine()
    }

    /// `PollStore.record(_:from:source: .passedPhone, in:)`; a quick answer also leaves its emoji as the reaction. The
    /// deadline reminder is set again with the new count.
    private func record(_ answer: PollAnswer) {
        store.record(answer, from: voter, source: .passedPhone, in: pollID)
        if answer.kind != .dish {
            store.react(answer.kind.pilotEmoji, from: voter, in: pollID)
        }
        PollStarter.refreshReminder(pollID, in: store)
    }

    /// Records the last person's held choice (this decides the poll).
    private func commitHeld() {
        guard let answer = held else { return }
        held = nil
        record(answer)
    }

    private func announcePinnedLine() {
        guard let poll else { return }
        let shown: PollAnswer? = PollVoteRules.shownAnswer(held: held, poll: poll, voter: voter)
        AccessibilityNotification.Announcement(footerLine(poll, shown: shown)).post()
    }

    // MARK: Passing the phone

    /// The key: the next person still waiting gets the phone (the page cross-fades in place), or, with nobody left,
    /// the held choice is recorded and the phone goes back to the cook.
    private func pass() {
        commitHeld()
        guard let poll, poll.status == .open, let next = PollVoteRules.nextVoter(after: voter, in: poll) else {
            onDone()
            return
        }
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            voter = next
            held = nil
        }
    }

    /// The close button ("Done voting" to VoiceOver, `askingBarForVoiceOver`): a held choice is recorded first.
    private func close() {
        commitHeld()
        onDone()
    }

    /// What VoiceOver finds in the bar, never drawn: "<cook> is asking" as a header inside the bar's 96 pt insets, and
    /// the close button as "Done voting", 44 by 44 and 8 from the trailing edge as `PilotNavBar` places it (5.3).
    private var askingBarForVoiceOver: some View {
        ZStack {
            Text("\(look.cookName) is asking")
                .pilotText(.label)
                .lineLimit(1)
                .padding(.horizontal, PilotLayout.navMiddleInset)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Button("Done voting") { close() }
                    .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                    .padding(.trailing, PilotSpace.s)
            }
        }
        .frame(maxWidth: .infinity, minHeight: PilotLayout.navHeight)
    }

    /// VoiceOver focus moves to "Your turn, <name>." once the page is in (after the cover's slide or the cross-fade).
    private func focusTurnLine() async {
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        turnLineFocused = true
    }
}
