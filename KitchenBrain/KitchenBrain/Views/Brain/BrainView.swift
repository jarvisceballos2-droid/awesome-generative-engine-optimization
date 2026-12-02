import SwiftUI
import SwiftData

/// The Cook tab: recipe ideas from what's in the kitchen, photo scanning, and chat.
struct BrainView: View {
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]

    @State private var hasKey = APIKeyStore.hasKey
    @State private var mealType: MealType = .forNow
    @State private var preferences = ""
    @State private var prioritizeExpiring = true
    @State private var ideas: [RecipeDraft] = []
    @State private var isThinking = false
    @State private var errorMessage: String?
    @State private var selectedIdea: RecipeDraft?
    @State private var showingScanner = false
    @State private var showingChat = false
    @State private var paywall: PaywallReason?

    private var membership: Membership { .shared }

    private var expiring: [PantryItem] {
        pantry
            .filter { $0.freshness.needsAttention }
            .sorted { ($0.daysUntilExpiry ?? Int.max) < ($1.daysUntilExpiry ?? Int.max) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if !hasKey {
                        connectCard
                    }

                    useItUp
                    planner

                    if !ideas.isEmpty {
                        SectionLabel(title: "Ideas for you", detail: "\(ideas.count)")
                            .padding(.top, 6)
                        ForEach(ideas) { idea in
                            Button {
                                selectedIdea = idea
                            } label: {
                                RecipeCard(draft: idea)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    SectionLabel(title: "More from Kitchen Brain")
                        .padding(.top, 6)
                    tools
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(Theme.paper)
            .scrollDismissesKeyboard(.interactively)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showingChat) {
                ChatView()
            }
            .sheet(item: $selectedIdea) { idea in
                NavigationStack {
                    RecipeDetailView(draft: idea, saved: nil)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { selectedIdea = nil }
                            }
                        }
                }
            }
            .sheet(isPresented: $showingScanner) {
                ScanGroceriesView()
            }
            .sheet(item: $paywall) { reason in
                PlansView(reason: reason)
            }
            .alert("Kitchen Brain hit a snag", isPresented: errorIsPresented) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear {
                hasKey = APIKeyStore.hasKey
            }
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.inkSecondary)
                Text(mealType.headline)
                    .font(Theme.display(32))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button {
                paywall = .browse
            } label: {
                CreditPill(remaining: membership.creditsRemaining)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 16)
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("AI isn't connected yet", systemImage: "key")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Add an Anthropic API key in Settings to turn on recipe ideas, scanning and chat.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
            NavigationLink {
                SettingsView()
            } label: {
                Text("Open Settings")
            }
            .buttonStyle(.secondary)
        }
        .surfaceCard()
    }

    private var useItUp: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "Use it up", detail: expiring.isEmpty ? nil : "\(expiring.count)")
            if expiring.isEmpty {
                Text(pantry.isEmpty
                     ? "Add what's in your kitchen and Kitchen Brain will plan around it."
                     : "Nothing is about to go bad.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(expiring.prefix(8))) { item in
                            ExpiringChip(item: item)
                        }
                    }
                }
            }
        }
        .surfaceCard()
    }

    private var planner: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionLabel(title: "Plan a meal")

            HStack(spacing: 6) {
                ForEach(MealType.allCases) { meal in
                    let isSelected = meal == mealType
                    Button {
                        mealType = meal
                    } label: {
                        Text(meal.label)
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .foregroundStyle(isSelected ? Theme.paper : Theme.ink)
                            .background(isSelected ? Theme.ink : Theme.paper, in: Capsule())
                            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : Theme.hairline))
                    }
                    .buttonStyle(.plain)
                }
            }

            TextField("Anything specific? Quick, spicy, kid-friendly…", text: $preferences, axis: .vertical)
                .lineLimit(1...3)
                .font(.subheadline)
                .padding(12)
                .background(Theme.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))

            Toggle(isOn: $prioritizeExpiring) {
                Text("Use expiring items first")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
            }
            .tint(Theme.basil)

            Button(action: suggest) {
                HStack(spacing: 8) {
                    if isThinking {
                        ProgressView()
                            .tint(Theme.onBasil)
                        Text("Planning…")
                    } else {
                        Text("Suggest recipes")
                        Text("· \(AIFeature.recipeIdeas.credits) credits")
                            .fontWeight(.regular)
                            .opacity(0.75)
                    }
                }
            }
            .buttonStyle(.primary)
            .disabled(isThinking || pantry.isEmpty)
        }
        .surfaceCard()
    }

    private var tools: some View {
        HStack(alignment: .top, spacing: 12) {
            ToolTile(
                symbol: AIFeature.photoScan.symbol,
                title: "Scan groceries",
                subtitle: "Receipt, haul or fridge photo",
                isLocked: !membership.plan.includes(.photoScan),
                action: openScanner
            )
            ToolTile(
                symbol: AIFeature.chat.symbol,
                title: "Ask the kitchen",
                subtitle: "Swaps, storage, meal plans",
                isLocked: !membership.plan.includes(.chat),
                action: openChat
            )
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    // MARK: Actions

    @MainActor
    private func suggest() {
        if let reason = membership.paywallReason(for: .recipeIdeas) {
            paywall = reason
            return
        }
        let inventory = pantry.promptInventory
        let household = HouseholdProfile.current()
        let request = RecipeRequest(
            mealType: mealType,
            preferences: preferences,
            prioritizeExpiring: prioritizeExpiring,
            count: membership.plan.recipesPerAsk
        )
        isThinking = true
        Task {
            do {
                let ai = try KitchenAI.make()
                let recipes = try await ai.suggestRecipes(inventory: inventory, household: household, request: request)
                membership.charge(.recipeIdeas)
                withAnimation {
                    ideas = recipes
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isThinking = false
        }
    }

    private func openScanner() {
        if let reason = membership.paywallReason(for: .photoScan) {
            paywall = reason
        } else {
            showingScanner = true
        }
    }

    private func openChat() {
        if let reason = membership.paywallReason(for: .chat) {
            paywall = reason
        } else {
            showingChat = true
        }
    }
}

// MARK: - Pieces

struct ExpiringChip: View {
    let item: PantryItem

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(item.freshness.color)
                .frame(width: 7, height: 7)
            Text(item.name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.ink)
            if let badge = item.freshness.badgeText {
                Text(badge)
                    .font(.caption)
                    .foregroundStyle(item.freshness.color)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(item.freshness.color.opacity(0.1), in: Capsule())
    }
}

struct ToolTile: View {
    let symbol: String
    let title: String
    let subtitle: String
    let isLocked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    Image(systemName: symbol)
                        .font(.title3)
                        .foregroundStyle(Theme.basil)
                        .frame(width: 40, height: 40)
                        .background(Theme.basilSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Spacer()
                    if isLocked {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.inkTertiary)
                    }
                }
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .surfaceCard(padding: 14)
        }
        .buttonStyle(.plain)
    }
}

struct RecipeCard: View {
    let draft: RecipeDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Label("\(draft.minutes) min", systemImage: "clock")
                Label("Serves \(draft.servings)", systemImage: "person.2")
                Text(draft.difficulty.capitalized)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.inkSecondary)

            Text(draft.title)
                .font(Theme.display(21))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)

            Text(draft.summary)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
                .lineLimit(2)

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)

            if draft.missingIngredients.isEmpty {
                Label("You have everything", systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.basil)
            } else {
                Label(
                    "Missing \(draft.missingIngredients.count): \(draft.missingIngredients.map(\.name).joined(separator: ", "))",
                    systemImage: "cart"
                )
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.tomato)
                .lineLimit(1)
            }

            if !draft.usesExpiring.isEmpty {
                Text("Uses up \(draft.usesExpiring.joined(separator: ", "))")
                    .font(.footnote)
                    .foregroundStyle(Theme.amber)
                    .lineLimit(2)
            }
        }
        .surfaceCard(padding: 18)
    }
}
