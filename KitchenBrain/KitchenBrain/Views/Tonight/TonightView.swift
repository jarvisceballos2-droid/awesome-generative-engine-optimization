import SwiftUI
import SwiftData

/// "Tonight": the dinner card from the draft, the fridge at a glance, and the AI tools.
struct TonightView: View {
    @Binding var selection: AppTab

    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @AppStorage(Household.storageKey) private var household = Household()

    @State private var ideas: [RecipeDraft] = []
    @State private var current = 0
    @State private var isPlanning = false
    @State private var mealType: MealType = .forNow
    @State private var preferences = ""
    @State private var prioritizeExpiring = true
    @State private var showingOptions = false
    @State private var cooking: RecipeDraft?
    @State private var showingScanner = false
    @State private var showingChat = false
    @State private var showingSettings = false
    @State private var paywall: PaywallReason?
    @State private var errorMessage: String?
    @State private var usingDemoAI = KitchenAI.isUsingDemo

    private var membership: Membership { .shared }

    private var urgent: [PantryItem] {
        pantry
            .filter { $0.freshness.needsAttention }
            .sorted { ($0.daysUntilExpiry ?? Int.max) < ($1.daysUntilExpiry ?? Int.max) }
    }

    /// Up to six tiles: what needs eating first, then the rest.
    private var fridgePreview: [PantryItem] {
        let rest = pantry
            .filter { !$0.freshness.needsAttention }
            .sorted { ($0.daysUntilExpiry ?? Int.max) < ($1.daysUntilExpiry ?? Int.max) }
        return Array((urgent + rest).prefix(6))
    }

    private var currentIdea: RecipeDraft? {
        ideas.indices.contains(current) ? ideas[current] : nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    heroCard
                        .padding(.top, 18)
                    if ideas.count > 1 {
                        moreIdeas
                            .padding(.top, 12)
                    }
                    fridgeSection
                        .padding(.top, 26)
                    toolsSection
                        .padding(.top, 26)
                    if usingDemoAI {
                        demoNote
                            .padding(.top, 16)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.bg)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showingChat) {
                ChatView()
            }
            .navigationDestination(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(item: $cooking) { idea in
                NavigationStack {
                    RecipeDetailView(draft: idea, saved: nil)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { cooking = nil }
                            }
                        }
                }
            }
            .sheet(isPresented: $showingScanner) {
                ScanGroceriesView()
            }
            .sheet(isPresented: $showingOptions) {
                TonightOptionsSheet(
                    mealType: $mealType,
                    preferences: $preferences,
                    prioritizeExpiring: $prioritizeExpiring
                ) {
                    showingOptions = false
                    plan()
                }
                .presentationDetents([.medium])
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
                usingDemoAI = KitchenAI.isUsingDemo
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            ScreenTitle(title: "Tonight") {
                Text("\(Date.now.formatted(.dateTime.weekday(.abbreviated))) · \(household.headcountLabel)")
                    .font(Brand.font(14, .regular))
                    .foregroundStyle(Theme.textSecondary)
            }
            Button {
                showingSettings = true
            } label: {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 40, height: 40)
                    .background(Theme.surface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Household and settings")
        }
    }

    // MARK: Dinner card

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isPlanning {
                planningContent
            } else if let idea = currentIdea {
                ideaContent(idea)
            } else {
                promptContent
            }
        }
        .foregroundStyle(Theme.onCoral)
        .padding(EdgeInsets(top: 20, leading: 20, bottom: 18, trailing: 20))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.coral, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .animation(.spring(duration: 0.35), value: current)
        .animation(.spring(duration: 0.35), value: isPlanning)
    }

    private var promptContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(mealType.label) · for \(household.headcount)")
                Spacer()
                Text(pantry.count == 1 ? "1 thing in your fridge" : "\(pantry.count) things in your fridge")
            }
            .font(Brand.font(13, .semibold))

            Text(mealType.headline)
                .font(Brand.font(34, .heavy))
                .tracking(-1)
                .padding(.top, 34)

            Text(pantry.isEmpty
                 ? "Scan your groceries or load the sample kitchen in Settings, then plan."
                 : "Kitchen Brain plans one meal for everyone, using what's about to go off first.")
                .font(.system(size: 15))
                .padding(.top, 6)

            HStack(spacing: 8) {
                Button(pantry.isEmpty ? "Scan groceries" : "Plan tonight") {
                    if pantry.isEmpty {
                        openScanner()
                    } else {
                        plan()
                    }
                }
                .buttonStyle(.pill(fill: Theme.onCoral, ink: Theme.onCoralSoft))
                CircleIconButton(symbol: "slider.horizontal.3", label: "Meal options", ink: Theme.onCoral) {
                    showingOptions = true
                }
            }
            .padding(.top, 16)
        }
    }

    private func ideaContent(_ idea: RecipeDraft) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(idea.styleLabel) · \(idea.minutes) min")
                Spacer()
                Text("\(idea.onHandCount) of \(idea.ingredients.count) on hand")
            }
            .font(Brand.font(13, .semibold))

            Text(idea.title)
                .font(Brand.font(34, .heavy))
                .tracking(-1)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 34)

            Text(idea.summary)
                .font(.system(size: 15))
                .lineLimit(3)
                .padding(.top, 6)

            if let first = idea.adaptations.first {
                Text(idea.adaptations.count > 1 ? "\(first) +\(idea.adaptations.count - 1) more" : first)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(2)
                    .padding(.top, 8)
            }

            HStack(spacing: 8) {
                Button("Cook it") { cooking = idea }
                    .buttonStyle(.pill(fill: Theme.onCoral, ink: Theme.onCoralSoft))
                CircleIconButton(symbol: "shuffle", label: "Next idea", ink: Theme.onCoral) {
                    current = (current + 1) % max(ideas.count, 1)
                }
                CircleIconButton(symbol: "arrow.clockwise", label: "New ideas", ink: Theme.onCoral) {
                    plan()
                }
            }
            .padding(.top, 16)
        }
        .id(idea.id)
        .transition(.opacity)
    }

    private var planningContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(mealType.label) · for \(household.headcount)")
                .font(Brand.font(13, .semibold))
            Text("Reading your fridge…")
                .font(Brand.font(34, .heavy))
                .tracking(-1)
                .padding(.top, 34)
            Text("Checking what expires first and who's eating.")
                .font(.system(size: 15))
                .padding(.top, 6)
            ProgressView()
                .tint(Theme.onCoral)
                .frame(height: 50)
                .padding(.top, 16)
        }
    }

    private var moreIdeas: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(ideas.enumerated()), id: \.element.id) { index, idea in
                    let isCurrent = index == current
                    Button {
                        current = index
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(idea.minutes) min")
                                .font(Brand.font(12, .semibold))
                                .foregroundStyle(isCurrent ? Theme.onCoral : Theme.textSecondary)
                            Text(idea.title)
                                .font(Brand.font(15, .semibold))
                                .foregroundStyle(isCurrent ? Theme.onCoral : Theme.text)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(12)
                        .frame(width: 170, height: 78, alignment: .topLeading)
                        .background(isCurrent ? Theme.coral.opacity(0.85) : Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Fridge

    private var fridgeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your fridge")
                    .font(Brand.font(20, .heavy))
                    .tracking(-0.4)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button {
                    selection = .fridge
                } label: {
                    Text(pantry.count == 1 ? "1 thing" : "\(pantry.count) things")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            if pantry.isEmpty {
                Text("Nothing here yet. Scan a receipt or a photo of your fridge to fill it in.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textSecondary)
                    .surfaceCard()
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(fridgePreview) { item in
                        Button {
                            selection = .fridge
                        } label: {
                            FoodTile(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: Tools

    private var toolsSection: some View {
        HStack(spacing: 8) {
            ToolTile(
                symbol: AIFeature.photoScan.symbol,
                title: "Scan groceries",
                subtitle: "Receipt or fridge photo",
                fill: Theme.sky,
                ink: Theme.onSky,
                action: openScanner
            )
            ToolTile(
                symbol: AIFeature.chat.symbol,
                title: "Ask the kitchen",
                subtitle: "Swaps, storage, plans",
                fill: Theme.plum,
                ink: Theme.onPlum,
                action: openChat
            )
        }
    }

    private var demoNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "sparkle")
                .foregroundStyle(Theme.butter)
            Text("Demo answers are on, so everything works free. Add an Anthropic API key in Settings for real AI.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
        }
        .surfaceCard(padding: 14, radius: 18)
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    // MARK: Actions

    @MainActor
    private func plan() {
        if let reason = membership.paywallReason(for: .recipeIdeas) {
            paywall = reason
            return
        }
        let request = RecipeRequest(
            mealType: mealType,
            preferences: preferences,
            prioritizeExpiring: prioritizeExpiring,
            count: membership.effectivePlan.recipesPerAsk,
            pantryNames: pantry.map(\.name),
            expiringNames: urgent.map(\.name)
        )
        let inventory = pantry.promptInventory
        let household = self.household
        isPlanning = true
        Task {
            do {
                let ai = KitchenAI.make()
                let recipes = try await ai.suggestRecipes(inventory: inventory, household: household, request: request)
                if !ai.isDemo {
                    membership.charge(.recipeIdeas)
                }
                ideas = recipes
                current = 0
            } catch {
                errorMessage = error.localizedDescription
            }
            isPlanning = false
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

/// A colored tool tile on the Tonight screen.
struct ToolTile: View {
    let symbol: String
    let title: String
    let subtitle: String
    let fill: Color
    let ink: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                Spacer(minLength: 14)
                Text(title)
                    .font(Brand.font(17, .heavy))
                    .tracking(-0.3)
                Text(subtitle)
                    .font(.system(size: 13))
                    .opacity(0.8)
            }
            .foregroundStyle(ink)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 120)
            .background(fill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Meal, cravings and "use expiring first", before planning.
struct TonightOptionsSheet: View {
    @Binding var mealType: MealType
    @Binding var preferences: String
    @Binding var prioritizeExpiring: Bool
    let onPlan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Plan a meal")
                .font(Brand.font(28, .heavy))
                .tracking(-0.8)
                .foregroundStyle(Theme.text)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MealType.allCases) { meal in
                        Chip(title: meal.label, isSelected: meal == mealType) {
                            mealType = meal
                        }
                    }
                }
            }

            TextField("Anything specific? Quick, spicy, kid-friendly…", text: $preferences, axis: .vertical)
                .lineLimit(1...3)
                .font(.system(size: 16))
                .foregroundStyle(Theme.text)
                .padding(14)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            Toggle(isOn: $prioritizeExpiring) {
                Text("Use what's expiring first")
                    .font(Brand.font(16, .semibold))
                    .foregroundStyle(Theme.text)
            }
            .tint(Theme.coral)

            Spacer(minLength: 0)

            Button("Plan it", action: onPlan)
                .buttonStyle(.pill)
        }
        .padding(20)
        .presentationBackground(Theme.bg)
    }
}
