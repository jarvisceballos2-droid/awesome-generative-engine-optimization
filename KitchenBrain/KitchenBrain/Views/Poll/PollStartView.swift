// PollStartView.swift
// Kitchen Brain, direction "Pilot": starting a dinner poll (screens spec 5.1, "no screen of its own"). Package V5.
//
//     PollStartView(dishes: tonightIdeas, household: household, onStart: { pollID, look in ... }, onClose: { dismiss() })
//
// The poll starts as soon as the cover opens, with no step of its own, and the cover goes on to x5. The options are
// the engine's: each dish becomes a `PollOption` (fit, the soonest-expiring kitchen row it uses, missing non-staples,
// days since it was cooked) and `PollPlanner.options` picks at most 3 for `PollPlanner.defaultVoters` (everyone but
// babies, the cook first; 5.1 step 2). The question is `DinnerPoll.defaultQuestion` and the poll stays open
// `DinnerPoll.defaultMinutesOpen`; `PollStore.start` schedules the deadline's `PollReminder`. The cook's own answer,
// "Anything", is recorded at once (5, "Who votes"). Building the options runs off the main thread; the kitchen rows
// (SwiftData) and the meal history are read on it first. Until the poll is in, the cover shows its bar on the canvas.
//
// Who is asked is not chosen here (the spec wins over the brief's editable voters): the cook enters an answer for
// anyone who is not at the table from the poll screen (5.4, "Already ate", "Not hungry").
//
// This view stays on screen only when there is no poll to start (5.1 step 4, DECISION): nobody to ask but the cook,
// or fewer than two dinners that fit. Both say why, with "Close".

import SwiftData
import SwiftUI

struct PollStartView: View {
    /// Why no poll starts.
    private enum Blocked: Equatable {
        case nobodyToAsk, notEnoughDinners
    }

    private let dishes: [RecipeDraft]
    private let household: Household
    private let onStart: (UUID, PollLook) -> Void
    private let onClose: () -> Void
    /// The back button's words: the tab the cover goes back to.
    private let backTitle: String

    @State private var blocked: Blocked? = nil
    @State private var starting = false
    @Environment(\.modelContext) private var context
    @Environment(PollStore.self) private var injected: PollStore?

    /// `onStart(pollID, look)`: the poll is started, with its look (person colours, pictures) for the poll screens.
    /// `onClose`: back to Tonight, nothing started.
    init(dishes: [RecipeDraft], household: Household, onStart: @escaping (UUID, PollLook) -> Void,
         onClose: @escaping () -> Void, backTitle: String = RecipesText.tabTitle) {
        self.dishes = dishes
        self.household = household
        self.onStart = onStart
        self.onClose = onClose
        self.backTitle = backTitle
    }

    private var store: PollStore { injected ?? PollStore.shared }

    var body: some View {
        VStack(spacing: 0) {
            PilotNavBar(.back(backTitle, middle: "Dinner poll", onBack: onClose))
            switch blocked {
            case .nobodyToAsk:
                notPossible(title: "Nobody to ask yet.",
                            message: "Add the people you cook for in Plan \u{2192} Manage members, then start a poll.")
            case .notEnoughDinners:
                notPossible(title: "Not enough dinners for a poll.",
                            message: "Fewer than two of tonight\u{2019}s ideas fit everyone. Pick one yourself, or try again after a scan.")
            case nil:
                Spacer(minLength: 0)                        // a moment: the poll is starting
            }
        }
        .background(PilotColor.canvas)
        .task { await start() }
    }

    private func notPossible(title: String, message: String) -> some View {
        ScrollView {
            PilotEmptyState(title: title, message: message,
                            primary: PilotEmptyState<EmptyView>.Action("Close", action: onClose))
        }
    }

    // MARK: Starting

    /// 5.1: the default voters and the engine's options, then `PollStarter.start` (the poll, its reminder, the cook's
    /// "Anything"), and the reminder set again so its count has the cook's answer, as it will after every later answer.
    /// Nothing starts once the cover is on its way out (the task is cancelled).
    private func start() async {
        guard !starting, blocked == nil else { return }
        starting = true
        let voterIDs: [UUID] = PollStarter.voterIDs(household, asked: PollStarter.defaultAsked(household))
        // CEO round: the household's admin runs the poll (the first member when nobody is marked admin).
        guard let cook = household.admin, Set(voterIDs).count >= 2 else {
            blocked = .nobodyToAsk
            return
        }
        let kitchen: [PollKitchenRow] = kitchenRows()
        let days: [String: Int] = daysSinceCooked()
        let dishes: [RecipeDraft] = self.dishes
        let household: Household = self.household
        let options: [PollOption] = await Task.detached(priority: .userInitiated) {
            PollStarter.options(PollStarter.candidates(dishes, household: household, kitchen: kitchen,
                                                       daysSinceCooked: days),
                                voterIDs: voterIDs)
        }.value
        guard PollStarter.canStart(options: options, voterIDs: voterIDs) else {
            blocked = .notEnoughDinners
            return
        }
        let look: PollLook = await PollLook.make(options: options, household: household)
        guard !Task.isCancelled else {
            starting = false
            return
        }
        let poll: DinnerPoll = PollStarter.start(options: options, voterIDs: voterIDs, cookID: cook.id, in: store)
        PollStarter.refreshReminder(poll.id, in: store)
        onStart(poll.id, look)
    }

    private func kitchenRows() -> [PollKitchenRow] {
        let items: [PantryItem] = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
        return items.map { PollKitchenRow(name: $0.name, daysUntilExpiry: $0.daysUntilExpiry) }
    }

    private func daysSinceCooked() -> [String: Int] {
        var days: [String: Int] = [:]
        for dish in dishes {
            if let count = MealHistory.shared.daysSinceCooked(dish.title) { days[dish.title] = count }
        }
        return days
    }
}
