// ChatView.swift
// Kitchen Brain, direction "Pilot": "Ask the kitchen" (screens spec 4.3, no still; spec (d8); PERF-09, KB-22, KB-27).
// Package V2.
//
// A `[.large]` sheet over the screen that opened it. It draws `ChatSession.shared`, which keeps the conversation and an
// unsent question when the sheet closes (KB-27) and streams each answer (PERF-09). The only error text is the
// session's `AIFailure` sentence (KB-22).
//
// DECISION (V2): the meta line shows once. With no messages it is the empty state's message (4.3 "States"); with
// messages it sits under the title. It wraps rather than truncate: with a key it is 386 pt at 15 pt, wider than the
// 353 pt column.
// DECISION (V2): no paywall. `Membership.demoAllAccess` makes every gate nil and screens spec 1.9 keeps `PlansView`
// unreachable, so the old `.chat` gate is gone; the session still charges a real answer (a no-op under the flag).

import Accessibility
import SwiftData
import SwiftUI

struct ChatMessage: Identifiable, Equatable {
    enum Role: String {
        case user, assistant
    }

    let id = UUID()
    let role: Role
    /// A `var`, so a streaming answer grows in place (`ChatSession`).
    var text: String
}

struct ChatView: View {
    private let session: ChatSession

    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    /// The shopping list: what the kitchen is missing (CEO round).
    @Query(sort: \GroceryItem.addedOn) private var groceries: [GroceryItem]
    @AppStorage(Household.storageKey) private var household = Household()
    @Environment(\.dismiss) private var dismiss
    /// Counts sends, for Send's haptic.
    @State private var sends = 0

    /// The contract: the shared conversation.
    init() {
        session = ChatSession.shared
    }

    #if DEBUG
    /// Screenshot shots: a session filled in advance (`ChatSession.shot()`), never the shared one.
    init(session: ChatSession) {
        self.session = session
    }
    #endif

    private var meta: String? {
        ChatText.meta(isDemo: session.isDemo, headcount: household.headcountLabel)
    }

    private var canSend: Bool {
        !session.isAnswering && !session.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            ChatTitleRow(meta: session.messages.isEmpty ? nil : meta) { dismiss() }
            if session.messages.isEmpty {
                ChatStarters(meta: meta) { ask($0) }
            } else {
                ChatTranscript(session: session) { retry() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PilotColor.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The footer rides on the keyboard; this is a chat, so it stays while typing (4.3).
            ChatComposer(session: session, canSend: canSend, onSend: { send() }, onStop: { session.stop() })
        }
        .accessibilityAction(.escape) { dismiss() }
        .sensoryFeedback(trigger: sends) { _, _ in Effects.feedback(.primary) }
        .sensoryFeedback(trigger: session.failuresShown) { _, _ in Effects.feedback(.error) }
        .onChange(of: session.answersCompleted) { _, _ in announceAnswer() }
        .onChange(of: session.failure) { _, failure in
            if let failure { AccessibilityNotification.Announcement(failure).post() }
        }
        // 1.9: whether answers are samples is read once as the sheet opens, off the main thread.
        .task { await session.readKeyState() }
        .presentationDetents([.large])
        .pilotSheet()
    }

    // MARK: Actions

    /// What the chat is told about the kitchen: what's there (with brands) and what's missing (used up, on the
    /// shopping list). How the table eats comes from `KitchenMemoryBox` in the chat's system prompt.
    private var inventory: String {
        let addendum = RecipesFinder.promptAddendum(
            usedUp: pantry.filter { $0.quantity <= 0 }.map(\.describedName),
            toBuy: groceries.filter { !$0.isChecked }
                .map { ItemDetails.described(name: $0.name, brand: $0.brand, variety: $0.variety) }
        )
        return RecipesFinder.inventory(pantry.promptInventory, addendum: addendum)
    }

    private func send() {
        guard canSend else { return }
        sends += 1
        session.sendDraft(inventory: inventory, household: household)
    }

    private func ask(_ starter: String) {
        session.send(starter, inventory: inventory, household: household)
    }

    private func retry() {
        session.retry(inventory: inventory, household: household)
    }

    /// A new answer is announced once it is complete, not while it streams (4.3 Accessibility).
    private func announceAnswer() {
        guard let answer = session.messages.last(where: { $0.role == .assistant }) else { return }
        let words = ChatAnswerText.plain(answer.text)
        AccessibilityNotification.Announcement(ChatText.spoken(.assistant, text: words)).post()
    }
}

// MARK: - Title

/// "Ask the kitchen" (head 600 22/28) 24 below the sheet's top, the close button trailing at 8 on its centre line,
/// and the meta line 2 below it in ink 2.
private struct ChatTitleRow: View {
    let meta: String?
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.xxs) {
            Text(ChatText.title)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
                .accessibilityAddTraits(.isHeader)
                // Clear of the close button: its 44 pt plus 8 at the edge, less the 20 pt margin, plus an 8 pt gap.
                .padding(.trailing, PilotLayout.minTarget + PilotSpace.s - PilotLayout.margin + PilotSpace.s)
            if let meta {
                Text(meta)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, PilotSpace.xl)
        .overlay(alignment: .topTrailing) {
            PilotIconButton(.close, label: ChatText.close, action: onClose)
                .padding(.trailing, PilotSpace.s)
                // The button's 44 pt centred on the title's 28 pt line.
                .padding(.top, PilotSpace.xl - (PilotLayout.minTarget - 28) / 2)
        }
    }
}

// MARK: - The conversation

/// Messages 16 apart at the margin, kept at the bottom as answers grow (`.defaultScrollAnchor(.bottom)`). A new message
/// fades in (at once with Effects off); a question scrolls the list to its end.
private struct ChatTranscript: View {
    let session: ChatSession
    let onRetry: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let endID = "chat.end"

    private var fade: Animation? {
        PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: PilotSpace.l) {
                        ForEach(session.messages) { message in
                            ChatMessageRow(message: message)
                                .transition(.opacity)
                        }
                        if session.isThinking {
                            ChatThinkingLine()
                                .transition(.opacity)
                        }
                        if let failure = session.failure {
                            ChatFailureLine(text: failure, onRetry: onRetry)
                                .transition(.opacity)
                        }
                    }
                    Color.clear
                        .frame(height: 1)
                        .id(Self.endID)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.l)
                .padding(.bottom, PilotSpace.m)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .animation(fade, value: session.messages.count)
            .animation(fade, value: session.isThinking)
            .animation(fade, value: session.failure)
            .onChange(of: session.messages.count) { _, _ in
                withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
                    proxy.scrollTo(Self.endID, anchor: .bottom)
                }
            }
        }
    }
}

/// One element for VoiceOver: "You: …" or "Kitchen Brain: …".
private struct ChatMessageRow: View {
    let message: ChatMessage

    var body: some View {
        Group {
            switch message.role {
            case .user:
                ChatQuestionBubble(text: message.text)
            case .assistant:
                ChatAnswerText(text: message.text)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(ChatText.spoken(message.role, text: spokenText)))
    }

    private var spokenText: String {
        switch message.role {
        case .user: return message.text
        case .assistant: return ChatAnswerText.plain(message.text)
        }
    }
}

/// The cook's question: trailing, ink fill, white body 17/24, radius 16, padding 10 14, at most 280 wide.
private struct ChatQuestionBubble: View {
    let text: String

    private static let maxWidth: CGFloat = 280

    var body: some View {
        Text(verbatim: text)
            .pilotText(.body)
            .foregroundStyle(PilotColor.onInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, PilotSpace.s10)
            .padding(.horizontal, PilotSpace.s14)
            .background(PilotRadius.shape(PilotRadius.card).fill(PilotColor.ink))
            .frame(maxWidth: Self.maxWidth, alignment: .trailing)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// An answer: leading, no bubble, body 17/24 in ink, the full width, selectable. Inline Markdown (bold, italics,
/// code) is drawn; anything else stays as written.
private struct ChatAnswerText: View {
    let text: String

    var body: some View {
        Text(Self.rendered(text))
            .pilotText(.body)
            .foregroundStyle(PilotColor.ink)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func rendered(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    /// The words as drawn, without Markdown marks, for VoiceOver.
    static func plain(_ text: String) -> String {
        String(rendered(text).characters)
    }
}

/// "Thinking…" in meta ink 2, until the first words.
private struct ChatThinkingLine: View {
    var body: some View {
        Text(ChatText.thinking)
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink2)
    }
}

/// The failure sentence in meta ink under the last message, then a quiet small "Try again" (its words at the margin).
private struct ChatFailureLine: View {
    let text: String
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button(ChatText.tryAgain, action: onRetry)
                .buttonStyle(.pilotQuiet(.small))
                .padding(.leading, -PilotSpace.m)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Empty

/// "Ask anything about tonight." with the meta line as its message, then the four starters. Chips in the flow layout
/// up to xLarge type; from xxLarge full-width rows that wrap, so no starter is cut off: a chip keeps to one line, and
/// at xxLarge "What can I use instead of buttermilk?" is 348 pt with its padding, wider than a 375 pt phone's 335.
private struct ChatStarters: View {
    let meta: String?
    let onAsk: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // A space keeps the message's line until the Keychain has been read (a moment).
                PilotEmptyState(title: ChatText.emptyTitle, message: meta ?? " ")
                starters
                    .padding(.top, PilotSpace.xl)
                    .padding(.horizontal, PilotLayout.margin)
            }
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder private var starters: some View {
        if typeSize >= .xxLarge {
            VStack(alignment: .leading, spacing: PilotSpace.s) {
                ForEach(ChatText.starters, id: \.self) { starter in
                    ChatStarterRow(title: starter) { onAsk(starter) }
                }
            }
        } else {
            PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                ForEach(ChatText.starters, id: \.self) { starter in
                    PilotChip(starter) { onAsk(starter) }
                }
            }
        }
    }
}

/// A starter from xxLarge type: the chip's surface and words, wrapping, at least 44 tall. Plays the chip's selection
/// haptic.
private struct ChatStarterRow: View {
    let title: String
    let action: () -> Void

    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Text(title)
                .pilotText(.chip)
                .foregroundStyle(PilotColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PilotSpace.l)
                .padding(.vertical, PilotSpace.s10)
                .frame(maxWidth: .infinity, minHeight: PilotLayout.minTarget, alignment: .leading)
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(PilotRadius.shape(PilotRadius.card))))
        .sensoryFeedback(trigger: taps) { _, _ in Effects.feedback(.selection) }
    }
}

// MARK: - Composer

/// The pinned footer: the field (surface, radius 16, at least 52 tall, padding 14 16, body 17/24, up to 5 lines),
/// then 8 after it the small key "Send", or a quiet small "Stop" in its place while an answer comes in.
private struct ChatComposer: View {
    @Bindable var session: ChatSession
    let canSend: Bool
    let onSend: () -> Void
    let onStop: () -> Void

    var body: some View {
        PinnedFooter {
            HStack(alignment: .bottom, spacing: PilotSpace.s) {
                ChatField(text: $session.draft)
                Group {
                    if session.isAnswering {
                        Button(ChatText.stop, action: onStop)
                            .buttonStyle(.pilotQuiet(.small))
                    } else {
                        Button(ChatText.send, action: onSend)
                            .buttonStyle(.pilotKey(.small))
                            .disabled(!canSend)
                    }
                }
                // Centred on a one-line field (52 against 44); at the bottom of a taller one.
                .padding(.bottom, (ChatField.minHeight - PilotLayout.smallKeyHeight) / 2)
            }
        }
    }
}

/// The placeholder is "Ask about recipes, storage, swaps…" where it fits on its line, else "Ask about recipes,
/// storage…" (never cut off with an ellipsis of its own); `ChatPromptFit` measures it in the field's text width.
private struct ChatField: View {
    @Binding var text: String

    @State private var fitsFullPrompt = true

    static let minHeight: CGFloat = 52

    var body: some View {
        TextField(ChatText.placeholder, text: $text,
                  prompt: Text(fitsFullPrompt ? ChatText.placeholder : ChatText.shortPlaceholder)
                      .foregroundStyle(PilotColor.ink2),
                  axis: .vertical)
            .lineLimit(1...5)
            .pilotText(.body)
            .background(alignment: .leading) { ChatPromptFit(fits: $fitsFullPrompt) }
            .foregroundStyle(PilotColor.ink)
            .tint(PilotColor.ink)
            .textInputAutocapitalization(.sentences)
            .padding(.vertical, PilotSpace.s14)
            .padding(.horizontal, PilotSpace.l)
            .frame(maxWidth: .infinity, minHeight: Self.minHeight, alignment: .leading)
            .background(PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface))
    }
}

/// Unseen: whether the full placeholder fits on one line in the width it is given (the field's text width) at the
/// field's type size. The child that fits appears and says so through `fits`; a new width or type size picks again.
private struct ChatPromptFit: View {
    @Binding var fits: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(ChatText.placeholder)
                .lineLimit(1)
                .fixedSize()
                .onAppear { fits = true }
            Color.clear
                .frame(width: 0, height: 0)
                .onAppear { fits = false }
        }
        .pilotText(.body)
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
