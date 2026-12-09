// ShotsV5.swift
// Kitchen Brain, direction "Pilot": package V5's screenshot shots (wave-2 plan, "Screenshot shots"; screens spec 14.2).
// DEBUG only. The integrator makes ShotHarness.view(for:) try `shotV5` first.
//
//     "vote"          06b-vote.png: Mateo holds the phone and has voted Bandeja paisa; Rosa voted the stew and Elena,
//                     the cook, said anything; Lucy and Dad are still waiting ("Pass to Lucy")
//     "poll"          06-poll.png: everyone has answered and it is a tie (Rosa the stew, Mateo the bandeja, Lucy already
//                     ate, Dad wants a plate saved); the poll is open and the engine picks the stew
//     "poll-closed"   x2-poll-closed.png: the same poll after the slide: decided by the engine (the stew), seated now
//     "poll-waiting"  x5-poll-waiting.png: asked just now; only the cook's answer is in ("Pass to Rosa")
//     "answer"        06c-answer (no still): 5.4's sheet for Lucy over 06, in 06b's state (Lucy and Dad still waiting)
//
// Each poll is made in memory from ShotData.dishes(3) and Household.sample with the engine's own `DinnerPoll.record`,
// so nothing decides it early and no reminder is scheduled, and it is shown from its own PollStore on a file in the
// temporary folder (`.environment(store)`), never Polls.json. No network, AI, permission prompt or sound: nothing is
// recorded, started or played on screen. The shots show settled states: 06b without its "+1" and emoji burst (they
// last under a second), x2 after its close beat. The seat ("pilot.pollSeatedAt.<id>") is set for x2 only, under a
// poll id of its own.

#if DEBUG
import Foundation
import SwiftData
import SwiftUI

extension ShotHarness {
    @MainActor static func shotV5(_ name: String) -> AnyView? {
        guard let moment = V5ShotMoment(rawValue: name) else { return nil }
        ShotData.useSampleHousehold()
        let household = Household.sample
        let made = v5Made(moment, household: household)
        return AnyView(
            V5ShotScreen(moment: moment, poll: made.poll, household: household, store: made.store)
                .environment(made.store)
                .pilotRoot()
                .modelContainer(ShotData.container())
        )
    }

    /// The shot's poll and its store, made once per launch (a body may ask again).
    @MainActor private static func v5Made(_ moment: V5ShotMoment,
                                          household: Household) -> (poll: DinnerPoll, store: PollStore) {
        if let made = V5ShotCache.made[moment] { return made }
        let now = Date()
        let poll = v5Poll(moment, household: household, now: now)
        if moment == .pollClosed {
            UserDefaults.standard.set(now, forKey: PollFlowRules.seatedKey(poll.id))
        } else {
            UserDefaults.standard.removeObject(forKey: PollFlowRules.seatedKey(poll.id))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kb-shot-v5-\(moment.rawValue).json")
        let file = JSONFile<[DinnerPoll]>(url: url)
        try? file.save([poll])
        let made = (poll: poll, store: PollStore(file: file))
        V5ShotCache.made[moment] = made
        return made
    }

    /// The cook first, then everyone asked (all four at the sample table), the three mockup dishes in their order
    /// (PollStarter.candidates, not the planner, so the order is the stills'), and the stills' answers a minute apart.
    @MainActor private static func v5Poll(_ moment: V5ShotMoment, household: Household, now: Date) -> DinnerPoll {
        let options: [PollOption] = PollStarter.candidates(ShotData.dishes(3), household: household, kitchen: [],
                                                           daysSinceCooked: [:])
        let voters: [UUID] = PollStarter.voterIDs(household, asked: PollStarter.defaultAsked(household))
        let cook: UUID = household.members.first?.id ?? UUID()
        let asked: Date = max(Calendar.current.startOfDay(for: now),
                              now.addingTimeInterval(-60 * Double(moment.minutesOpen)))
        var poll = DinnerPoll(id: moment.pollID, cookID: cook, voterIDs: voters, options: options, createdAt: asked)
        poll.record(PollAnswer(kind: .anything), from: cook, source: .cookEntered, at: asked)

        let member: (String) -> UUID? = { name in household.members.first(where: { $0.name == name })?.id }
        let at: (Int) -> Date = { minute in min(asked.addingTimeInterval(60 * Double(minute)), now) }
        if moment.hasVotes, let rosa = member("Rosa"), let mateo = member("Mateo"), options.count >= 3 {
            poll.record(.dish(options[0].id), from: rosa, source: .passedPhone, at: at(1))
            poll.record(.dish(options[2].id), from: mateo, source: .passedPhone, at: at(2))
        }
        if moment.everyoneAnswered, let lucy = member("Lucy"), let dad = member("Dad") {
            for (id, kind, minute) in [(lucy, PollAnswer.Kind.alreadyAte, 3), (dad, PollAnswer.Kind.later, 4)] {
                poll.record(PollAnswer(kind: kind), from: id, source: .passedPhone, at: at(minute))
                poll.react(kind.pilotEmoji, from: id)       // a quick answer keeps its emoji (PollVoteView)
            }
        }
        if moment == .pollClosed {
            poll.decide(at: now)                            // the tie goes to the stew: everyone can eat it as is
        }
        return poll
    }
}

/// The shots this file answers.
private enum V5ShotMoment: String {
    case vote
    case poll
    case pollClosed = "poll-closed"
    case pollWaiting = "poll-waiting"
    case answer

    /// A fixed id per shot, so the seat saved for x2 never shows on another shot.
    var pollID: UUID {
        let number: Int
        switch self {
        case .vote: number = 1
        case .poll: number = 2
        case .pollClosed: number = 3
        case .pollWaiting: number = 4
        case .answer: number = 5
        }
        return UUID(uuidString: "5B0750A5-0000-4000-8000-00000000000\(number)") ?? UUID()
    }

    /// Minutes since the cook asked: 06b at 5:31 and 06 and x2 at 5:40 for a poll asked at 5:28; x5 "just now".
    var minutesOpen: Int {
        switch self {
        case .vote, .answer: return 3
        case .poll, .pollClosed: return 12
        case .pollWaiting: return 0
        }
    }

    /// Rosa and Mateo have voted.
    var hasVotes: Bool { self != .pollWaiting }

    /// Lucy and Dad have answered too.
    var everyoneAnswered: Bool { self == .poll || self == .pollClosed }
}

/// What this launch has made.
@MainActor private enum V5ShotCache {
    static var made: [V5ShotMoment: (poll: DinnerPoll, store: PollStore)] = [:]
}

/// The look worked out the way the app works it out (`PollLook.make`, photos included), then the screen; "answer"
/// then opens 5.4's sheet for Lucy over 06.
private struct V5ShotScreen: View {
    let moment: V5ShotMoment
    let poll: DinnerPoll
    let household: Household
    let store: PollStore

    @State private var look: PollLook? = nil
    @State private var answering = false

    var body: some View {
        ZStack {
            if let look {
                screen(look)
            } else {
                PilotColor.canvas
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PilotColor.canvas)
        .task { await prepare() }
        .sheet(isPresented: $answering) {
            if let look, let lucy = member("Lucy") {
                PollAnswerSheet(pollID: poll.id, memberID: lucy, look: look) { _ in }
                    .environment(store)
            }
        }
    }

    @ViewBuilder private func screen(_ look: PollLook) -> some View {
        if moment == .vote, let mateo = member("Mateo") {
            PollVoteView(pollID: poll.id, voterID: mateo, look: look, onDone: {})
        } else {
            PollResultsView(pollID: poll.id, look: look, onPass: { _ in }, onCook: { _ in }, onClose: {})
        }
    }

    private func member(_ name: String) -> UUID? {
        household.members.first(where: { $0.name == name })?.id
    }

    private func prepare() async {
        guard look == nil else { return }
        look = await PollLook.make(options: poll.options, household: household)
        answering = moment == .answer
    }
}
#endif
