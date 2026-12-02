import SwiftUI
import SwiftData

struct ChatMessage: Identifiable, Equatable {
    enum Role: String {
        case user, assistant
    }

    let id = UUID()
    let role: Role
    let text: String
}

/// Free-form questions to Kitchen Brain, answered with the current inventory in mind.
struct ChatView: View {
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]

    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var paywall: PaywallReason?
    @FocusState private var inputFocused: Bool

    private var membership: Membership { .shared }

    private let starters = [
        "What can I make in 20 minutes?",
        "Plan three dinners from what I have",
        "How long does cooked rice keep?",
        "What can I use instead of buttermilk?",
    ]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if messages.isEmpty {
                        intro
                    }
                    ForEach(messages) { message in
                        ChatBubble(message: message)
                            .id(message.id)
                    }
                    if isSending {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Thinking…")
                                .font(.subheadline)
                                .foregroundStyle(Theme.inkSecondary)
                        }
                        .padding(.horizontal, 4)
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in
                if let last = messages.last {
                    withAnimation {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
        .background(Theme.paper)
        .safeAreaInset(edge: .bottom) {
            inputBar
        }
        .navigationTitle("Ask the kitchen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $paywall) { reason in
            PlansView(reason: reason)
        }
        .alert("Kitchen Brain hit a snag", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ask about cooking with what you have.")
                .font(Theme.display(24))
                .foregroundStyle(Theme.ink)
            Text("Kitchen Brain knows what's in your kitchen. Each message uses \(AIFeature.chat.credits) credit.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(starters, id: \.self) { starter in
                    Button {
                        send(starter)
                    } label: {
                        HStack {
                            Text(starter)
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.inkTertiary)
                        }
                        .surfaceCard(padding: 14)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.bottom, 8)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Ask about recipes, storage, swaps…", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($inputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.hairline))
            Button {
                send(draft)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.onBasil)
                    .frame(width: 40, height: 40)
                    .background(Theme.basil, in: Circle())
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
            .opacity(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending ? 0.4 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Theme.paper)
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    @MainActor
    private func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSending else { return }
        if let reason = membership.paywallReason(for: .chat) {
            paywall = reason
            return
        }

        let question = ChatMessage(role: .user, text: trimmed)
        messages.append(question)
        draft = ""
        isSending = true

        let history = messages
        let inventory = pantry.promptInventory
        let household = HouseholdProfile.current()

        Task {
            do {
                let ai = try KitchenAI.make()
                let reply = try await ai.chat(history: history, inventory: inventory, household: household)
                membership.charge(.chat)
                messages.append(ChatMessage(role: .assistant, text: reply))
            } catch {
                // Take the question back out so the conversation still alternates user / assistant.
                messages.removeAll { $0.id == question.id }
                draft = trimmed
                errorMessage = error.localizedDescription
            }
            isSending = false
        }
    }
}

struct ChatBubble: View {
    let message: ChatMessage

    private var isUser: Bool { message.role == .user }

    private var rendered: AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: message.text, options: options)) ?? AttributedString(message.text)
    }

    var body: some View {
        HStack {
            if isUser {
                Spacer(minLength: 48)
            }
            Text(rendered)
                .font(.body)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .foregroundStyle(isUser ? Theme.onBasil : Theme.ink)
                .background(
                    isUser ? Theme.basil : Theme.surface,
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isUser ? Color.clear : Theme.hairline)
                )
            if !isUser {
                Spacer(minLength: 48)
            }
        }
    }
}
