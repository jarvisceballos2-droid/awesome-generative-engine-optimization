import SwiftUI
import SwiftData

/// The AI hub: recipe ideas from what's in the kitchen, photo scanning, and chat.
struct BrainView: View {
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @Query private var groceries: [GroceryItem]

    @State private var hasKey = APIKeyStore.hasKey
    @State private var mealType: MealType = .dinner
    @State private var preferences = ""
    @State private var prioritizeExpiring = true
    @State private var ideas: [RecipeDraft] = []
    @State private var isThinking = false
    @State private var errorMessage: String?
    @State private var selectedIdea: RecipeDraft?
    @State private var showingScanner = false

    private var expiringCount: Int { pantry.filter { $0.freshness.needsAttention }.count }
    private var toBuyCount: Int { groceries.filter { !$0.isChecked }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    stats

                    if !hasKey {
                        connectCard
                    }

                    cookCard

                    if !ideas.isEmpty {
                        Text("Ideas for you")
                            .font(.title3.bold())
                        ForEach(ideas) { idea in
                            Button {
                                selectedIdea = idea
                            } label: {
                                RecipeCard(draft: idea)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    toolsCard
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Kitchen Brain")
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

    private var stats: some View {
        HStack(spacing: 12) {
            StatTile(value: pantry.count, label: "in kitchen", symbol: "refrigerator", tint: .teal)
            StatTile(value: expiringCount, label: "use soon", symbol: "clock", tint: expiringCount > 0 ? .orange : .secondary)
            StatTile(value: toBuyCount, label: "to buy", symbol: "cart", tint: .green)
        }
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Connect Claude", systemImage: "key.fill")
                .font(.headline)
            Text("Kitchen Brain uses Claude to plan meals and read your photos. Add your Anthropic API key to turn it on.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            NavigationLink {
                SettingsView()
            } label: {
                Text("Open Settings")
                    .fontWeight(.semibold)
            }
        }
        .card()
    }

    private var cookCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("What should I cook?", systemImage: "fork.knife")
                .font(.title3.bold())

            Picker("Meal", selection: $mealType) {
                ForEach(MealType.allCases) { meal in
                    Text(meal.label).tag(meal)
                }
            }
            .pickerStyle(.segmented)

            TextField("Anything specific? Quick, spicy, kid-friendly…", text: $preferences, axis: .vertical)
                .textFieldStyle(.roundedBorder)

            Toggle("Use up what's expiring first", isOn: $prioritizeExpiring)

            Button(action: getIdeas) {
                HStack {
                    if isThinking {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "sparkles")
                    }
                    Text(isThinking ? "Thinking…" : "Get recipe ideas")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isThinking || pantry.isEmpty)

            if pantry.isEmpty {
                Text("Add a few things to your kitchen first, or load the sample kitchen in Settings.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private var toolsCard: some View {
        VStack(spacing: 0) {
            Button {
                showingScanner = true
            } label: {
                ToolRow(
                    symbol: "camera.viewfinder",
                    title: "Scan groceries",
                    subtitle: "Snap a receipt, haul or fridge to fill your kitchen"
                )
            }

            Divider()
                .padding(.leading, 52)

            NavigationLink {
                ChatView()
            } label: {
                ToolRow(
                    symbol: "bubble.left.and.text.bubble.right",
                    title: "Ask Kitchen Brain",
                    subtitle: "Substitutions, storage, meal plans"
                )
            }
        }
        .buttonStyle(.plain)
        .card()
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    // MARK: Actions

    @MainActor
    private func getIdeas() {
        let inventory = pantry.promptInventory
        let household = HouseholdProfile.current()
        let request = RecipeRequest(mealType: mealType, preferences: preferences, prioritizeExpiring: prioritizeExpiring)
        isThinking = true
        Task {
            do {
                let ai = try KitchenAI.make()
                let recipes = try await ai.suggestRecipes(inventory: inventory, household: household, request: request)
                withAnimation {
                    ideas = recipes
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isThinking = false
        }
    }
}

struct StatTile: View {
    let value: Int
    let label: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            Text("\(value)")
                .font(.title2.bold())
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct ToolRow: View {
    let symbol: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

struct RecipeCard: View {
    let draft: RecipeDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(draft.title)
                .font(.headline)
            Text(draft.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)
            HStack(spacing: 12) {
                Label("\(draft.minutes) min", systemImage: "clock")
                Label("Serves \(draft.servings)", systemImage: "person.2")
                if draft.missingIngredients.isEmpty {
                    Label("You have it all", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    Label("Need \(draft.missingIngredients.count)", systemImage: "cart")
                        .foregroundStyle(.orange)
                }
            }
            .font(.caption)
            if !draft.usesExpiring.isEmpty {
                Text("Uses up: \(draft.usesExpiring.joined(separator: ", "))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.orange)
            }
        }
        .card()
    }
}
