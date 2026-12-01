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
    @FocusState private var inputFocused: Bool

    private let starters = [
        "What can I make in 20 minutes?",
        "Plan three dinners from what I have",
        "How long does cooked rice keep in the fridge?",
        "What can I use instead of buttermilk?",
    ]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if messages.isEmpty {
                        starterSuggestions
                    }
                    ForEach(messages) { message in
                        ChatBubble(message: message)
                            .id(message.id)
                    }
                    if isSending {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Thinking…")
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 4)
                    }
                }
                .padding()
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
        .safeAreaInset(edge: .bottom) {
            inputBar
        }
        .navigationTitle("Ask Kitchen Brain")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Kitchen Brain hit a snag", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var starterSuggestions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ask anything about cooking with what you have.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ForEach(starters, id: \.self) { starter in
                Button {
                    send(starter)
                } label: {
                    Text(starter)
                        .font(.subheadline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color(.secondarySystemBackground), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 8)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask about recipes, storage, swaps…", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($inputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button {
                send(draft)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 32))
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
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
                Spacer(minLength: 40)
            }
            Text(rendered)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .foregroundStyle(isUser ? Color.white : Color.primary)
                .background(
                    isUser ? Color.accentColor : Color(.secondarySystemBackground),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
            if !isUser {
                Spacer(minLength: 40)
            }
        }
    }
}
