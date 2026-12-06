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

/// "Ask the kitchen": free-form questions answered with the fridge and household in mind.
struct ChatView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @AppStorage(Household.storageKey) private var household = Household()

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

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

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
                                .tint(Theme.ink)
                            Text("Thinking…")
                                .font(.system(size: 15))
                                .foregroundStyle(Theme.inkSecondary)
                        }
                        .padding(.horizontal, 4)
                    }
                }
                .padding(16)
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
        .background(Theme.bg)
        .safeAreaInset(edge: .bottom) {
            inputBar
        }
        .navigationTitle("Ask the kitchen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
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
            Text("Ask anything\nabout tonight.")
                .font(Theme.serif(34))
                .foregroundStyle(Theme.ink)
            Text("Kitchen Brain knows what's in your fridge and who's eating (\(household.headcountLabel)).")
                .font(.system(size: 15))
                .foregroundStyle(Theme.inkSecondary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(starters, id: \.self) { starter in
                    Button {
                        send(starter)
                    } label: {
                        HStack {
                            Text(starter)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Theme.ink)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Theme.accentText)
                        }
                        .card(padding: 16, radius: 18)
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
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            Button {
                send(draft)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 46, height: 46)
                    .background(Theme.accent, in: Circle())
            }
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.4)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Theme.bg)
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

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
        let household = self.household

        Task {
            do {
                let ai = KitchenAI.make()
                let reply = try await ai.chat(history: history, inventory: inventory, household: household)
                if !ai.isDemo {
                    membership.charge(.chat)
                }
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
                .font(.system(size: 16))
                .textSelection(.enabled)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .foregroundStyle(isUser ? Color.white : Theme.ink)
                .background(
                    isUser ? Theme.ink : Theme.card,
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )
            if !isUser {
                Spacer(minLength: 48)
            }
        }
    }
}
