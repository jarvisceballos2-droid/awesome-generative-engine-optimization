// PollResultsView.swift
// Kitchen Brain, direction "Pilot": the cook's poll screen, x5, 06 and x2 (screens spec 5.2, 5.5, 5.6). Package V5.
//
//     PollResultsView(pollID: poll.id, look: look, onPass: { voterID in ... }, onCook: onCook, onClose: { dismiss() })
//
// PollFlowView shows it for the poll it holds, whatever its stage; the flow itself closes when the poll is gone
// (cancelled, cooked or not today, `PollFlowRules.stage`), and presents 06b over it on `onPass(voterID)`.
//
// One screen in three stages (`PollResultsRules.shownStage`), so the nav bar, the More menu, the toast, the 5.4 answer
// sheet and the cancel confirmation stay put as answers come in:
// - x5 (nobody but the cook has answered): the rows, "Waiting on" and "Pass to <name>" (PollWaitingView.swift).
// - 06 (answers are in, the cook has not slid the pilot): the rows with the pick lit, the facts, the plates, who is
//   still waiting with "Pass to <name>" on that line (5.3 Entry), and "I’d cook the stew." over "Close poll, cook the
//   stew". A tap on another row moves the pick; while the poll is open, a waiting pill, a fact, or a row's "Change
//   <name>’s answer" (long press) opens 5.4. Once the engine has decided the poll at its deadline nobody can answer,
//   so "Waiting on" goes and the plates are no longer "so far".
// - x2 (slid, or the cook's call): the winner lifted, "Stew it is.", the filled plates, who is eating and who is not,
//   and the seated pilot. A tap on the winner (or the head) calls `onCook(poll.winnerDish)`; another row is the
//   cook's call and the poll stays closed.
//
// The slide (5.5): the cook's call when the pick was moved, else `PollStore.close` while the poll is open, else
// nothing (the engine decided); then "pilot.pollSeatedAt.<id>" is saved, and the close beat runs in place
// (design-system 2.8): the winner lifts, the others dim, the plates fill one by one with a `.light` each, the photo
// grows, and with Effects on and no Reduce Motion the table's reactions rise (`Celebration.pollDecided`). The pilot
// plays the `.success` haptic and the seat sound itself. Effects off: a plain state change; Reduce Motion: fades.
//
// CEO round (package Plan): `canDecide` is false when the person using the phone is not the household's admin. Then
// the footer only says "Only Mom can close the poll.", the More menu has no "Cancel poll", and rows do not move the
// pick or make the cook's call; the winner still opens the recipe once the admin has closed the poll.

import SwiftUI

struct PollResultsView: View {
    private let pollID: UUID
    private let look: PollLook
    private let onPass: (UUID) -> Void
    private let onCook: (RecipeDraft) -> Void
    private let onClose: () -> Void
    private let backTitle: String
    /// Only the admin closes, cancels or overrides a poll.
    private let canDecide: Bool
    private let adminName: String

    /// When the cook slid the pilot ("pilot.pollSeatedAt.<id>"); nil until then.
    @State private var seatedAt: Date?
    /// 06: the cook's own pick, a tap on a row; nil: the engine's (5.5 DECISION). Nothing is recorded until the slide.
    @State private var pickedID: UUID? = nil
    /// True for a moment at the close, so the plate marks are drawn empty before they fill (PlateMark pops only then).
    @State private var platesHeld = false
    /// The emoji rising from the winner at the close; empty otherwise.
    @State private var burst: [String] = []
    /// One `.selection` per tap that moves the pick or the winner.
    @State private var rowTaps = 0
    @State private var answering: PollAnswerTarget? = nil
    @State private var confirmingCancel = false
    @State private var toast: PilotToastItem? = nil
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PollStore.self) private var injected: PollStore?

    /// `onPass(voterID)`: hand the phone to that voter (06b). `onCook(dish)`: the cook closed the poll and tapped to
    /// cook (x2). `onClose`: back to Tonight; the poll stays as it is.
    init(pollID: UUID, look: PollLook, onPass: @escaping (UUID) -> Void, onCook: @escaping (RecipeDraft) -> Void,
         onClose: @escaping () -> Void, backTitle: String = RecipesText.tabTitle, canDecide: Bool = true,
         adminName: String = "") {
        self.pollID = pollID
        self.look = look
        self.onPass = onPass
        self.onCook = onCook
        self.onClose = onClose
        self.backTitle = backTitle
        self.canDecide = canDecide
        self.adminName = adminName.isEmpty ? look.cookName : adminName
        _seatedAt = State(initialValue: UserDefaults.standard.object(forKey: PollFlowRules.seatedKey(pollID)) as? Date)
    }

    private var store: PollStore { injected ?? PollStore.shared }

    /// `select` with full motion, the 150 ms fade under Reduce Motion, nil (at once) with Effects off.
    private var motion: Animation? {
        PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    var body: some View {
        let poll: DinnerPoll? = store.polls.first { $0.id == pollID }
        let stage: PollFlowStage = poll.map { PollResultsRules.shownStage($0, seatedAt: seatedAt, now: .now) } ?? .gone
        VStack(spacing: 0) {
            PilotNavBar(.back(backTitle, middle: "Dinner poll", onBack: onClose)) {
                if let poll {
                    PollMoreMenu(poll: poll, dinnerText: dinnerText(poll, stage: stage), canCancel: canDecide) {
                        confirmingCancel = true
                    }
                }
            }
            ScrollView {
                if let poll {
                    content(poll, stage: stage)
                }
            }
        }
        .pilotToast($toast)                                 // 12 above the footer (3.21)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let poll {
                footer(poll, stage: stage)
            }
        }
        .background(PilotColor.canvas)
        .sensoryFeedback(trigger: rowTaps) { _, _ in Effects.feedback(.selection) }
        .pollCancelConfirmation(isPresented: $confirmingCancel, pollID: pollID, store: store)
        .sheet(item: $answering) { target in
            PollAnswerSheet(pollID: pollID, memberID: target.memberID, look: look) { line in
                toast = PilotToastItem(text: line)
            }
        }
    }

    // MARK: Content

    /// Top to bottom (5.2, 5.5, 5.6): the title and its line, the rows 20 below; 06 adds the facts (+16), the plates
    /// (+12) and who is still waiting (+12); x2 adds "Stew it is." (+22), the plates (+2), who is eating (+14) and
    /// who is not (+10). The plates line keeps one place in the tree, so its marks fill in place at the close.
    private func content(_ poll: DinnerPoll, stage: PollFlowStage) -> some View {
        let closed = stage == .closed
        let waitingIDs: [UUID] = PollVoteRules.waiting(poll)
        let facts: [PollFactEntry] = stage == .results ? PollResultsRules.facts(poll) : []
        let passOn06: ((UUID) -> Void)? = stage == .results ? onPass : nil     // x5 passes from its footer key
        // Yolk (37-poll-closed, yolk-05-poll, 34-poll-open): x2's verdict, plates and eaters lead the screen, 06's
        // plates ride the footer with the verdict, and x5's "Waiting on" sits in the footer over its key.
        let yolk: Bool = KBDesign.isYolk
        return VStack(alignment: .leading, spacing: 0) {
            header(poll, stage: stage)
            PollRowsBlock(poll: poll, stage: stage, look: look, pick: PollResultsRules.shownPick(poll, picked: pickedID),
                          burst: burst, onTap: { option in tapRow(option) }, onChange: { id in answer(id) })
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.margin)
            if !facts.isEmpty {
                PollFactsBlock(facts: facts, look: look, canChange: poll.status == .open) { id in answer(id) }
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, yolk ? PilotSpace.m : PilotSpace.l)
            }
            if closed && !yolk, let winner = poll.winner {
                PollClosedHead(title: DishText.itIs(winner.dish.title)) { cook() }
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.s22)
            }
            if stage != .waiting && !yolk {
                plates(poll, closed: closed)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, closed ? PilotSpace.xxs : (facts.isEmpty ? PilotSpace.l : PilotSpace.m))
            }
            if closed && !yolk {
                PollEatersRow(eaters: PollResultsRules.eaters(poll), look: look)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.s14)
            }
            if closed, let line = PollResultsRules.notEatingLine(poll, household: look.household, emoji: { $0.pilotEmoji }) {
                notEating(line)
                    .padding(.top, yolk ? PilotSpace.s10 : 0)
            }
            if !closed && poll.status == .open && !waitingIDs.isEmpty && !(yolk && stage == .waiting) {
                PollWaitingOnSection(ids: waitingIDs, look: look, onTap: { id in answer(id) }, onPass: passOn06)
                    .padding(.top, stage == .waiting ? PilotSpace.s22 : PilotSpace.m)
            }
        }
        .padding(.bottom, PilotSpace.xl)
    }

    /// The question (title 28/32) and its line 8 below: "You asked at 5:28 PM." (x5), "… Everyone has answered." (06),
    /// "Closed at 5:40 PM." (x2). It ticks once a minute for "You asked just now.".
    private func header(_ poll: DinnerPoll, stage: PollFlowStage) -> some View {
        TimelineView(.periodic(from: poll.createdAt, by: 60)) { context in
            let line: String = PollResultsRules.headerLine(poll, stage: stage, seatedAt: seatedAt, now: context.date)
            if KBDesign.isYolk {
                if stage == .closed, let winner = poll.winner {
                    yolkClosedHeader(poll, winner: winner, line: line)
                } else {
                    // 06 (c-yolk 06-poll) opens on the question: once everyone has answered, the asker line gives
                    // way so every row, Lucy's and Dad's included, sits above the verdict footer.
                    VStack(alignment: .leading, spacing: PilotSpace.m) {
                        if stage != .results {
                            YolkPollAskedLine(name: look.cookName, tint: look.cookTint)
                        }
                        PollQuestionHeader(question: poll.question, line: line)
                    }
                }
            } else {
                PollQuestionHeader(question: poll.question, line: line)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, KBDesign.isYolk ? PilotSpace.l : PilotLayout.contentTopUnderBar)
    }

    /// Yolk's x2 head (37-poll-closed): "Closed at 6:55 PM." in ink 2, "Chicken karahi it is." (display, a tap opens
    /// the recipe), the plates as words, then who is eating as pills, 16 above the rows.
    private func yolkClosedHeader(_ poll: DinnerPoll, winner: PollOption, line: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(line)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
            Button { cook() } label: {
                Text(DishText.itIs(winner.dish.title))
                    .pilotText(.display)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(DimOnPressStyle())
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint(Text("Double-tap to open the recipe."))
            .padding(.top, PilotSpace.m)
            Text(PollResultsRules.platesText(poll, household: look.household, closed: true))
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, PilotSpace.s)
            PollEatersRow(eaters: PollResultsRules.eaters(poll), look: look)
                .padding(.leading, 1.25)
                .padding(.top, PilotSpace.l)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 06: "4 plates, 1 of them saved for Dad." in meta ink 2, words only (the 06 still). x2: "4 plates, 1 saved for
    /// Dad." in body ink with a mark per plate (none past 8), filled with the winner's picture (2.8).
    private func plates(_ poll: DinnerPoll, closed: Bool) -> some View {
        let marks: Int = closed ? PollResultsRules.plateMarks(poll.tally().plates) : 0
        return PlatesLine(text: PollResultsRules.platesText(poll, household: look.household, closed: closed),
                          total: marks,
                          filled: platesHeld ? 0 : marks,
                          media: poll.winner.map { look.media($0) },
                          style: closed ? .closed : .open,
                          placeholder: poll.winner.map { look.placeholder($0) } ?? PilotColor.surface)
    }

    /// x2: "Lucy already ate 😋", one line each, meta ink 2, 10 below the pills.
    private func notEating(_ line: String) -> some View {
        Text(line)
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.s10)
    }

    // MARK: Footer

    @ViewBuilder private func footer(_ poll: DinnerPoll, stage: PollFlowStage) -> some View {
        if stage == .waiting && KBDesign.isYolk {
            YolkPollPassFooter(poll: poll, look: look, onTap: { id in answer(id) }, onPass: onPass)
        } else if stage == .waiting {
            PollPassFooter(poll: poll, look: look, onPass: onPass)
        } else if !canDecide && stage != .closed {
            PinnedFooter(lead: .metaLine) {
                Text(HouseholdText.onlyAdminCloses(adminName))
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
        } else {
            callFooter(poll, closed: stage == .closed)
        }
    }

    /// 06: the pick's head and reason over "Close poll, cook the stew". x2: the seated "Cooking. Ready at 6:15",
    /// counted from the slide; before the slide, from the current minute.
    private func callFooter(_ poll: DinnerPoll, closed: Bool) -> some View {
        let shown: UUID? = closed ? poll.winnerOptionID : PollResultsRules.shownPick(poll, picked: pickedID)
        let option: PollOption? = poll.options.first { $0.id == shown }
        let moved: Bool = !closed && PollResultsRules.isMoved(poll, picked: pickedID)
        let head: String = option.map { PollResultsRules.footerHead($0, moved: moved) } ?? ""
        let meta: String = option.map {
            PollResultsRules.footerMeta(PollResultsRules.enginePick(poll), option: $0, moved: moved, household: look.household)
        } ?? ""
        let rest: String = option.map { DishText.closeLabel($0.dish.title) } ?? "Close poll"
        return TimelineView(.everyMinute) { context in
            let seated: String = PollResultsRules.seatedLabel(poll, shown: shown, seatedAt: seatedAt, now: context.date)
            if KBDesign.isYolk {
                YolkPollCallFooter(head: head, meta: meta,
                                   platesText: PollResultsRules.platesText(poll, household: look.household, closed: false,
                                                                          short: true),
                                   plates: PollResultsRules.plateMarks(poll.tally().plates),
                                   saved: PollResultsRules.laterVoters(poll).count,
                                   restLabel: rest, seatedLabel: seated, closed: closed, enabled: option != nil,
                                   onSeat: { seat() },
                                   onOpenRecipe: closed && poll.winner != nil ? { cook() } : nil)
            } else {
                PollCallFooter(head: head, meta: meta, restLabel: rest, seatedLabel: seated,
                               closed: closed, enabled: option != nil) { seat() }
            }
        }
    }

    /// x2's More menu adds "Send the dinner by text" (5.6).
    private func dinnerText(_ poll: DinnerPoll, stage: PollFlowStage) -> String? {
        guard stage == .closed, poll.winner != nil else { return nil }
        return PollResultsRules.dinnerText(poll, household: look.household, seatedAt: seatedAt, now: .now)
    }

    // MARK: Actions

    /// The slide (5.5): the engine's call or the cook's, the seat saved, then the close beat (design-system 2.8).
    private func seat() {
        guard canDecide, let poll = store.polls.first(where: { $0.id == pollID }) else { return }
        let now = Date()
        let action: PollCloseAction = PollResultsRules.closeAction(poll, picked: pickedID)
        let celebrate = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
            && Celebration.pollDecided.shouldCelebrate(now: now)
        withAnimation(motion) {
            switch action {
            case let .cooksCall(optionID):
                store.cooksCall(optionID, in: pollID, at: now)
            case .close:
                store.close(pollID, at: now)
            case .none:
                break
            }
            seatedAt = now
            pickedID = nil
            platesHeld = true
        }
        UserDefaults.standard.set(now, forKey: PollFlowRules.seatedKey(pollID))
        let decided: DinnerPoll = store.polls.first { $0.id == pollID } ?? poll
        let emoji: [String] = celebrate
            ? PollResultsRules.burst(decided, fallback: decided.winner.map { look.emoji($0) } ?? "").filter { !$0.isEmpty }
            : []
        Task { @MainActor in
            // The marks are in place (empty) before they fill, so each pops on its beat with its .light (PlatesLine).
            try? await Task.sleep(for: .milliseconds(32))
            platesHeld = false
            guard celebrate else { return }
            burst = emoji
            try? await Task.sleep(for: .milliseconds(728))
            burst = []
            Celebration.pollDecided.markCelebrated(now: now)
        }
    }

    /// 06: another row becomes the pick (`.selection`). x2: the winner opens the recipe; another row is the cook's call.
    private func tapRow(_ option: PollOption) {
        guard let poll = store.polls.first(where: { $0.id == pollID }) else { return }
        let stage = PollResultsRules.shownStage(poll, seatedAt: seatedAt, now: .now)
        guard canDecide || (stage == .closed && option.id == poll.winnerOptionID) else { return }
        switch stage {
        case .results:
            guard option.id != PollResultsRules.shownPick(poll, picked: pickedID) else { return }
            let engine: UUID? = PollResultsRules.enginePick(poll)?.optionID
            rowTaps += 1
            withAnimation(motion) { pickedID = option.id == engine ? nil : option.id }
        case .closed:
            if option.id == poll.winnerOptionID {
                cook()
            } else {
                rowTaps += 1
                withAnimation(motion) { store.cooksCall(option.id, in: pollID, at: .now) }
            }
        case .waiting, .gone:
            break
        }
    }

    /// The winner, sized for the plates (`winnerDish`); the presenter closes the cover and opens the recipe.
    private func cook() {
        guard let dish = store.polls.first(where: { $0.id == pollID })?.winnerDish else { return }
        onCook(dish)
    }

    /// The 5.4 sheet for this person.
    private func answer(_ memberID: UUID) {
        answering = PollAnswerTarget(memberID: memberID)
    }
}
