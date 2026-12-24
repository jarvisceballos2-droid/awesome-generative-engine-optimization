// PollParts.swift
// Kitchen Brain, direction "Pilot": what the dinner poll's screens share (screens spec section 5). Package V5.
//
//     @Environment(PollStore.self) private var injected: PollStore?     // a shot's own store; nil: PollStore.shared
//     look = await PollLook.make(options: poll.options, household: household)     // once per poll, in a .task
//     PilotNavBar(.back("Tonight", middle: "Dinner poll", onBack: close)) { PollMoreMenu(poll: poll) { confirming = true } }
//     .pollCancelConfirmation(isPresented: $confirming, pollID: poll.id, store: store)
//     PollQuestionHeader(question: poll.question, line: PollFlowRules.askedLine(createdAt: poll.createdAt, now: now))
//     PollWaitingPills(ids: PollVoteRules.waiting(poll), look: look) { id in answering = PollAnswerTarget(memberID: id) }
//
// Every poll screen reads the store from the environment when one is there (`.environment(store)`), so a DEBUG shot
// can show a poll from its own `PollStore(file:)` without touching Polls.json; otherwise it reads `PollStore.shared`.

import SwiftUI
import UIKit

// MARK: - The look of one poll

/// One option's picture and words, worked out off the main thread: the tile rule (`DishArt.of`), the bundled photo's
/// asset name for an exact cookbook title (`DishPhotos.asset(for:)`, KB-24), the emoji for the vote burst, and whether
/// the dish has no meat (the 06b card notes).
struct PollOptionArt: Sendable {
    let optionID: UUID
    let title: String
    let art: DishArt
    let photo: String?
    let emoji: String
    let meatless: Bool

    static func make(_ options: [PollOption], household: Household) -> [PollOptionArt] {
        options.map { option in
            let art: DishArt = DishArt.of(option.dish)
            let title = option.dish.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return PollOptionArt(optionID: option.id, title: title, art: art, photo: DishPhotos.asset(for: title),
                                 emoji: art.motif.pilotEmoji,
                                 meatless: PollVoteRules.isMeatless(option.dish.facts(for: household)))
        }
    }
}

/// What the poll screens draw for one poll's people and dishes, worked out once: the person colours
/// (`PersonTints.resolve`, screens spec 1.7), each option's picture (its photo, else its tile, 5.2), its emoji and its
/// meat flag. Make it with `make(options:household:)` in a `.task`, never in a body. A shot can build one at once with
/// `PollLook(household:tints:arts:photos:)`.
struct PollLook {
    let household: Household
    let tints: [UUID: PersonTint]
    private let pictures: [UUID: DishMedia]
    /// What each option's photo fades in over: its tint ground (DishMediaView's placeholder).
    private let grounds: [UUID: Color]
    private let emoji: [UUID: String]
    private let meatless: Set<UUID>

    /// `photos`: the loaded bundled photos by asset name. An option whose photo is not in it is drawn as its tile.
    init(household: Household, tints: [UUID: PersonTint], arts: [PollOptionArt], photos: [String: UIImage] = [:]) {
        self.household = household
        self.tints = tints
        var pictures: [UUID: DishMedia] = [:]
        var grounds: [UUID: Color] = [:]
        var emoji: [UUID: String] = [:]
        var meatless = Set<UUID>()
        for art in arts {
            if let name = art.photo, let image = photos[name] {
                pictures[art.optionID] = .photo(image)
                grounds[art.optionID] = art.art.tint.background
            } else {
                pictures[art.optionID] = .dish(art.title, art: art.art)
            }
            emoji[art.optionID] = art.emoji
            if art.meatless { meatless.insert(art.optionID) }
        }
        self.pictures = pictures
        self.grounds = grounds
        self.emoji = emoji
        self.meatless = meatless
    }

    /// The person colours, then the options' art off the main thread, then their photos (loaded off the main thread by
    /// `DishPhotoLoader`; `DishMediaView` scales them to their frame).
    @MainActor
    static func make(options: [PollOption], household: Household) async -> PollLook {
        let tints = PersonTints.resolve(household.members.map(\.id), cook: household.members.first?.id)
        let arts: [PollOptionArt] = await Task.detached(priority: .userInitiated) {
            PollOptionArt.make(options, household: household)
        }.value
        var photos: [String: UIImage] = [:]
        for name in Set(arts.compactMap(\.photo)).sorted() {
            if let image = await DishPhotoLoader.image(named: name) { photos[name] = image }
        }
        return PollLook(household: household, tints: tints, arts: arts, photos: photos)
    }

    /// The cook: the household's admin (CEO round; the first member when nobody is marked admin), who is never asked.
    var cookID: UUID? { household.adminID }

    var cookName: String {
        guard let cookID else { return "The cook" }
        return name(cookID)
    }

    var cookTint: PersonTint {
        cookID.flatMap { tints[$0] } ?? .honey
    }

    /// Their name, the role label for a blank one, "Someone" for a person the household no longer has.
    func name(_ id: UUID) -> String {
        PollVoteRules.name(id, in: household)
    }

    func member(_ id: UUID) -> HouseholdMember? {
        household.members.first { $0.id == id }
    }

    func person(_ id: UUID) -> PersonRef {
        PersonRef(id: id, name: name(id), tint: tints[id] ?? .honey)
    }

    func media(_ option: PollOption) -> DishMedia {
        if let known = pictures[option.id] { return known }
        let art: DishArt = DishArt.of(option.dish)            // an option the look was not made for (memoized)
        return .dish(option.dish.title, art: art)
    }

    /// The ground the option's photo fades in over (its tint); surface for a tile, which ignores it.
    func placeholder(_ option: PollOption) -> Color {
        grounds[option.id] ?? PilotColor.surface
    }

    func emoji(_ option: PollOption) -> String {
        emoji[option.id] ?? option.dish.pilotEmoji
    }

    func isMeatless(_ option: PollOption) -> Bool {
        meatless.contains(option.id)
    }
}

// MARK: - Shared pieces of x5, 06 and x2

/// Whose answer the 5.4 sheet takes (a waiting pill on x5 or 06, or a fact on 06).
struct PollAnswerTarget: Identifiable, Equatable {
    let memberID: UUID
    var id: UUID { memberID }
}

/// The trailing "More" menu of x5, 06 and x2 (5.2): "Send the question by text" (`PollMessages.invite`), then
/// "Cancel poll". x2 passes `dinnerText` (`PollMessages.result`) for "Send the dinner by text" (5.6).
/// It looks and presses like `PilotIconButton(.more, label: "More")`, which cannot hold a menu.
struct PollMoreMenu: View {
    let poll: DinnerPoll
    var dinnerText: String? = nil
    /// CEO round: false when the person using the phone is not the admin (only the admin cancels a poll).
    var canCancel: Bool = true
    let onCancel: () -> Void

    var body: some View {
        Menu {
            if let dinnerText {
                ShareLink(item: dinnerText) { Text("Send the dinner by text") }
            }
            ShareLink(item: PollMessages.invite(poll)) { Text("Send the question by text") }
            if canCancel {
                Button("Cancel poll", role: .destructive, action: onCancel)
            }
        } label: {
            PilotSymbol(.more)
                .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(DimOnPressStyle())
        .foregroundStyle(PilotColor.ink)
        .accessibilityLabel(Text("More"))
    }
}

extension View {
    /// "Cancel the poll?" (5.2). "Cancel poll" cancels it in `store`; the flow then closes itself (5.7).
    @MainActor
    func pollCancelConfirmation(isPresented: Binding<Bool>, pollID: UUID, store: PollStore) -> some View {
        confirmationDialog("Cancel the poll?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Cancel poll", role: .destructive) { store.cancel(pollID) }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("Votes so far are dropped.")
        }
    }
}

/// The poll's title (title 28/32, a header; Yolk: display 34/36) and its meta line 8 below in ink 2 (5.2, 5.5). The engine's question shows
/// as the stills set it, "What do you guys want to eat?" (`PollFlowRules.screenQuestion`). Its last words are held
/// together (`PollFlowRules.titleText`: "want to eat?"; a run as long as "want to eat tonight?" is 252 pt at the
/// default size and 306 pt at xxxLarge, inside the 353 pt column); at the accessibility sizes it wraps freely.
struct PollQuestionHeader: View {
    let question: String
    let line: String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let asked: String = PollFlowRules.screenQuestion(question)
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            Text(PollFlowRules.titleText(asked, wrapsFreely: typeSize.isAccessibilitySize))
                .pilotText(KBDesign.isYolk ? .display : .title)      // Yolk: .poll-title 800 34/36
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(line)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Waiting on" (5.2): the people as who pills in a `PilotFlowLayout`, 8 apart. Each is a Button whose hit area is
/// 44 pt tall (8 above and below the 28 pt pill), so the caller puts the pills 2 below their label for the spec's 10,
/// and the rows sit 16 apart. Pressed: the quiet 40% dim (`TintPressStyle` would shrink the hit area to the pill).
struct PollWaitingPills: View {
    let ids: [UUID]
    let look: PollLook
    let onTap: (UUID) -> Void

    var body: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: 0) {
            ForEach(ids, id: \.self) { id in
                pill(look.person(id))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pill(_ person: PersonRef) -> some View {
        Button {
            onTap(person.id)
        } label: {
            WhoPill(name: person.name, tint: person.tint)
                .padding(.vertical, PilotSpace.s)
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityLabel(Text(person.name))
        .accessibilityHint(Text("Double-tap to enter their answer."))
    }
}

// MARK: - The deadline reminder

extension PollStarter {
    /// Schedules the poll's deadline reminder again (`PollReminder`, E4), so its "<n> of <m> have answered." counts the
    /// answers so far. `PollStore.start` scheduled it with none. Nothing for a poll that is no longer open; and, as
    /// `PollStore.start` does, the reminder is taken back when the poll stopped being open while it was set up.
    @MainActor
    static func refreshReminder(_ pollID: UUID, in store: PollStore) {
        guard let poll = store.polls.first(where: { $0.id == pollID }), poll.status == .open else { return }
        Task { @MainActor in
            _ = await PollReminder.schedule(for: poll)
            if store.polls.first(where: { $0.id == pollID })?.status != .open {
                PollReminder.cancel(pollID: pollID)
            }
        }
    }
}
