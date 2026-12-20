// PollHomeCard.swift
// Kitchen Brain, direction "Pilot": Tonight's poll row (screens spec 3.3). Package V5, part b.
//
//     PollHomeCard(onOpen: { poll = PollLaunch(dishes: []) })     // opens PollFlowView(dishes: [], onCook:)
//
// While `PollStore.shared.current` (today's open or decided poll) is not nil, Tonight shows this row in place of
// "Ask the table"; with no poll it draws nothing (EmptyView). A surface card, radius 16, min height 72, padding 12 16,
// full width: "Dinner poll" (600 17/22), at +2 the poll's live status in meta ink 2, and a trailing chevron in ink 2.
// Pressed: surface 2. The status is "2 of 4 have answered" / "Everyone has answered" (the cook left out, as on 06)
// until the cook slides the pilot, then "Stew it is." (DishText.itIs). It reads the store (@Observable), and the
// slide's saved time ("pilot.pollSeatedAt.<id>"), which it watches for, since a slide on a poll the engine already
// decided changes nothing in the store.

import Combine
import SwiftUI

struct PollHomeCard: View {
    private let onOpen: () -> Void

    /// Bumped when UserDefaults changes, so the row reads the slide's saved time again.
    @State private var defaultsChanges = 0
    @Environment(PollStore.self) private var injected: PollStore?

    init(onOpen: @escaping () -> Void) {
        self.onOpen = onOpen
    }

    private var store: PollStore { injected ?? PollStore.shared }

    var body: some View {
        if let poll = store.current {
            card(poll)
                .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
                    .receive(on: RunLoop.main)) { _ in
                    defaultsChanges += 1
                }
        } else {
            EmptyView()
        }
    }

    private func card(_ poll: DinnerPoll) -> some View {
        let line: String = status(poll, refresh: defaultsChanges)
        return Button(action: onOpen) {
            HStack(spacing: PilotSpace.m) {
                if KBDesign.isYolk {
                    YolkDot(size: 12)                       // yolk.css .poll-row-dot: the poll is on
                }
                VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                    Text("Dinner poll")
                        .pilotText(.label)
                        .foregroundStyle(PilotColor.ink)
                    Text(line)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PilotSymbol(.chevronForward)
                    .foregroundStyle(PilotColor.ink2)
            }
            .padding(.vertical, PilotSpace.m)
            .padding(.horizontal, PilotSpace.l)
            .frame(maxWidth: .infinity, minHeight: Self.minHeight, alignment: .leading)
        }
        .buttonStyle(ShadeOnPressStyle())
        .accessibilityLabel(Text("Dinner poll"))
        .accessibilityValue(Text(line))
        .accessibilityHint(Text("Double-tap to open the poll."))
    }

    /// 3.3: the counts until the cook slides the pilot, then the winner. `refresh` only ties the read to the
    /// UserDefaults notifications.
    private func status(_ poll: DinnerPoll, refresh: Int) -> String {
        let seatedAt = UserDefaults.standard.object(forKey: PollFlowRules.seatedKey(poll.id)) as? Date
        let closed = PollResultsRules.shownStage(poll, seatedAt: seatedAt, now: .now) == .closed
        return PollResultsRules.homeLine(poll, closed: closed)
    }

    /// 3.3 DECISION: the row is at least 72 tall.
    private static let minHeight: CGFloat = 72
}
