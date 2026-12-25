// SousHomeView.swift
// Kitchen Brain: the app's home, "talk to Sous" ("Sous" round, ask 4), and the same conversation as a sheet.
//
//     SousHomeView()                        the first tab: a big greeting, six sample prompts, the input
//     SousChatView(startPrompt: "Help me with Tacos")   Sous over another screen, asking that as it opens
//
// Fresh: Sous's mark, "Hi Elena. What are we cooking?", one line about what she knows, and six prompt tiles, with the
// input pinned at the bottom above the tab bar. Chatting: a one-line header and the conversation, newest at the
// bottom, with dish cards, receipts and follow-up chips. One idea per screen, big targets, plain words.

import SwiftData
import SwiftUI

/// The Sous tab.
struct SousHomeView: View {
    private let session: SousSession

    init() { session = SousSession.shared }

    #if DEBUG
    /// Screenshot shots: a session filled in advance, never the shared one.
    init(session: SousSession) { self.session = session }
    #endif

    var body: some View {
        SousSurface(session: session, mode: .home)
    }
}

/// Sous in a sheet over another screen (a recipe, cooking, a scan's results). The same conversation as the tab.
struct SousChatView: View {
    let startPrompt: String?
    private let session: SousSession

    init(startPrompt: String? = nil) {
        self.startPrompt = startPrompt
        session = SousSession.shared
    }

    #if DEBUG
    init(startPrompt: String? = nil, session: SousSession) {
        self.startPrompt = startPrompt
        self.session = session
    }
    #endif

    var body: some View {
        SousSurface(session: session, mode: .sheet(startPrompt: startPrompt))
            .presentationDetents([.large])
            .pilotSheet()
    }
}

// MARK: - The surface both use

struct SousSurface: View {
    enum Mode: Equatable {
        case home
        case sheet(startPrompt: String?)
    }

    let session: SousSession
    let mode: Mode

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(PilotRouter.self) private var router: PilotRouter?
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @Query(sort: \GroceryItem.addedOn) private var groceries: [GroceryItem]
    @Query(sort: \Recipe.createdOn) private var recipes: [Recipe]
    @AppStorage(Household.storageKey) private var household = Household()

    @FocusState private var typing: Bool
    @State private var sentStart = false
    @State private var sends = 0

    private var isHome: Bool { mode == .home }

    var body: some View {
        @Bindable var session = session
        VStack(spacing: 0) {
            header
            if session.isEmpty && !session.isThinking {
                fresh
            } else {
                conversation
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PilotColor.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SousInputBar(text: $session.draft, isThinking: session.isThinking, focus: $typing,
                         onSend: { sendDraft() }, onStop: { session.stop() })
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .background(PilotColor.canvas)
        }
        .sheet(item: recipeShown) { request in
            RecipeDetailView(draft: request.draft, saved: nil)
        }
        .sensoryFeedback(trigger: sends) { _, _ in Effects.feedback(.primary) }
        .onChange(of: session.answersCompleted) { _, _ in announce() }
        .onChange(of: router?.pendingSousPrompt, initial: true) { _, _ in takePending() }
        .onChange(of: router?.tab) { _, _ in takePending() }
        .task {
            if case .sheet(let prompt) = mode, !sentStart, let prompt {
                sentStart = true
                send(prompt)
            }
        }
    }

    /// The recipe Sous opened, shown by one screen only: the sheet when it is up, else the home tab.
    private var recipeShown: Binding<SousRecipeRequest?> {
        Binding(
            get: { ownsRecipe ? session.openRecipe : nil },
            set: { session.openRecipe = $0 }
        )
    }

    private var ownsRecipe: Bool {
        guard isHome else { return true }
        guard let router else { return true }
        return router.tab == .sous && !router.showsSous
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            SousMark(size: 36)
            Text(SousText.name).pilotText(.head).foregroundStyle(PilotColor.ink)
                .accessibilityLabel(Text(SousText.spokenName))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !session.isEmpty {
                PilotIconButton(.newChat, label: SousText.newChat) {
                    typing = false
                    session.newChat()
                }
            }
            if isHome {
                PilotIconButton(.settings, label: SousText.settings) { router?.showsSettings = true }
            } else {
                PilotIconButton(.close, label: SousText.close) { dismiss() }
            }
        }
        .padding(.leading, PilotLayout.margin)
        .padding(.trailing, 8)
        .frame(minHeight: PilotLayout.navHeight)
    }

    // MARK: Fresh

    private var fresh: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(SousText.greeting(name: household.admin?.name))
                    .pilotText(.display)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
                Text(SousText.intro(others: others))
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                if !household.members.isEmpty {
                    SousHouseholdLine(members: household.members, spiceDay: household.rules.spiceDayName)
                        .padding(.top, 14)
                }
                Text(SousText.tryThese)
                    .pilotText(.metaStrong)
                    .foregroundStyle(PilotColor.ink2)
                    .padding(.top, 24)
                SousPromptGrid(prompts: prompts) { send($0) }
                    .padding(.top, 12)
                if KitchenServer.takesNotes { TellUsButton().padding(.top, 20) }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// Everyone at the table but the cook, by name, for Sous's intro.
    private var others: [String] {
        let cook = household.admin?.id
        return household.members.filter { $0.id != cook }.map(\.name)
    }

    private var prompts: [SousText.Prompt] {
        let kids = household.members.contains { [.kid, .toddler].contains($0.stage) }
        return SousText.prompts(spiceDay: household.rules.spiceDayName, hasKids: kids)
    }

    // MARK: Conversation

    private var conversation: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(session.messages) { message in
                        if message.isUser {
                            SousUserBubble(text: message.text)
                        } else {
                            SousAnswer(message: message, session: session) { openDish($0) }
                        }
                    }
                    if session.isThinking {
                        SousThinking()
                    }
                    if let failure = session.failure {
                        PilotInlineError(message: failure, retryTitle: SousText.tryAgain) { retry() }
                            .padding(.horizontal, -PilotLayout.margin)
                    }
                    let follow = session.currentSuggestions
                    if !follow.isEmpty {
                        SousSuggestions(suggestions: follow) { send($0) }
                    }
                    Color.clear.frame(height: 1).id(Self.bottom)
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .onAppear { reader.scrollTo(Self.bottom, anchor: .bottom) }
            .onChange(of: session.messages.count) { _, _ in scrollDown(reader) }
            .onChange(of: session.isThinking) { _, _ in scrollDown(reader) }
            .onChange(of: typing) { _, now in if now { scrollDown(reader) } }
        }
    }

    private static let bottom = "sous-bottom"

    private func scrollDown(_ reader: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.25)) { reader.scrollTo(Self.bottom, anchor: .bottom) }
    }

    // MARK: Actions

    private func sendDraft() {
        guard !session.isThinking else { return }
        sends += 1
        session.sendDraft(in: world, snapshot: snapshot)
    }

    private func send(_ text: String) {
        guard !session.isThinking else { return }
        sends += 1
        session.send(text, in: world, snapshot: snapshot)
    }

    private func retry() {
        session.retry(in: world, snapshot: snapshot)
    }

    /// A question from another screen (`router.askSous`), taken once while the Sous tab is showing.
    private func takePending() {
        guard isHome, let router, router.tab == .sous, let prompt = router.pendingSousPrompt else { return }
        router.pendingSousPrompt = nil
        send(prompt)
    }

    private func openDish(_ title: String) {
        guard let draft = SousActions.shared.draft(for: title, in: world), !draft.ingredients.isEmpty else {
            send("How do I make \(title)?")
            return
        }
        session.openRecipe = SousRecipeRequest(draft: draft)
    }

    private func announce() {
        guard let answer = session.messages.last, !answer.isUser else { return }
        AccessibilityNotification.Announcement(SousText.spoken(isUser: false, text: answer.text)).post()
    }

    // MARK: What Sous reads and acts on

    private var world: SousWorld {
        var close: (@MainActor () -> Void)? = nil
        if !isHome {
            let dismissSheet = dismiss
            close = { dismissSheet() }
        }
        return SousWorld(household: household, context: context, groceries: groceries, recipes: recipes,
                         pantryNames: pantry.map(\.name), router: router, now: .now, inSheet: !isHome,
                         closeSheet: close)
    }

    private var snapshot: SousSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: today) ?? today
        let plan = recipes
            .compactMap { recipe -> (Date, String)? in
                guard let day = recipe.plannedFor, day >= today, day < weekEnd else { return nil }
                return (day, recipe.title)
            }
            .sorted { $0.0 < $1.0 }
            .map { SousContext.planLine(day: $0.0, title: $0.1) }
        let list = groceries.filter { !$0.isChecked }.map { item -> String in
            let detail = item.detailText.trimmingCharacters(in: .whitespacesAndNewlines)
            return detail.isEmpty ? item.name : "\(item.name) (\(detail))"
        }
        return SousSnapshot(household: household, inventory: pantry.promptInventory, pantryNames: pantry.map(\.name),
                            planLines: plan, listLines: list, now: .now)
    }
}
