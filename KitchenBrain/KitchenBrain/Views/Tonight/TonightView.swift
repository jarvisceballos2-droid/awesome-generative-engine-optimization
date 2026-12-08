import SwiftUI
import SwiftData

/// "Tonight": the big photo card with tonight's pick, more ideas, and the AI tools.
struct TonightView: View {
    @Binding var selection: AppTab

    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @AppStorage(Household.storageKey) private var household = Household()

    @State private var ideas: [RecipeDraft] = []
    @State private var current = 0
    @State private var isPlanning = false
    @State private var isLoadingMore = false
    @State private var mealType: MealType = .forNow
    @State private var preferences = ""
    @State private var prioritizeExpiring = true
    @AppStorage("tonightMood") private var mood: CookingMood = .mix
    @State private var openRecipe: RecipeDraft?
    @State private var showingOptions = false
    @State private var showingAllIdeas = false
    @State private var showingScanner = false
    @State private var showingChat = false
    @State private var showingSettings = false
    @State private var paywall: PaywallReason?
    /// A paywall asked for while "See All" is open; it shows once that sheet closes.
    @State private var pendingPaywall: PaywallReason?
    @State private var errorMessage: String?
    @State private var usingDemoAI = KitchenAI.isUsingDemo
    /// The AI request still running for Tonight, so a new plan can cancel it.
    @State private var aiTask: Task<Void, Never>?
    /// What the kitchen held when the scanner opened, to tell whether the scan added anything.
    @State private var pantryBeforeScan = ""

    private var membership: Membership { .shared }

    private var urgent: [PantryItem] {
        pantry
            .filter { $0.freshness.needsAttention }
            .sorted { ($0.daysUntilExpiry ?? Int.max) < ($1.daysUntilExpiry ?? Int.max) }
    }

    private var currentIdea: RecipeDraft? {
        ideas.indices.contains(current) ? ideas[current] : nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                moodPicker
                    .padding(.top, 14)
                heroCard
                    .padding(.top, 16)
                if ideas.count > 1 {
                    alsoGood
                        .padding(.top, 28)
                }
                tools
                    .padding(.top, 28)
                if usingDemoAI {
                    demoNote
                        .padding(.top, 14)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .fullScreenCover(item: $openRecipe) { recipe in
            RecipeDetailView(draft: recipe, saved: nil)
        }
        .fullScreenCover(isPresented: $showingScanner, onDismiss: replanIfStocked) {
            ScanGroceriesView()
        }
        .sheet(isPresented: $showingChat) {
            NavigationStack {
                ChatView()
            }
        }
        .sheet(isPresented: $showingSettings, onDismiss: { usingDemoAI = KitchenAI.isUsingDemo }) {
            NavigationStack {
                SettingsView()
            }
        }
        .sheet(isPresented: $showingAllIdeas, onDismiss: showPendingPaywall) {
            AllIdeasSheet(ideas: ideas, isLoadingMore: isLoadingMore, errorMessage: $errorMessage, onLoadMore: { loadMore() }) { index in
                current = index
                showingAllIdeas = false
            }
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
        .task(id: pantry.isEmpty) {
            // Plan as soon as there's food, so Tonight opens with a pick ready.
            if ideas.isEmpty && !pantry.isEmpty && !isPlanning {
                plan()
            }
        }
    }

    // MARK: Header

    private var header: some View {
        ScreenHeader(eyebrow: Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()), title: "Tonight") {
            Button {
                showingSettings = true
            } label: {
                AvatarStack(members: household.members)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Household and settings")
            .padding(.bottom, 4)
        }
    }

    // MARK: Mood

    /// Family favorites, something new or gourmet. Picking one plans again.
    private var moodPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CookingMood.allCases) { option in
                    Chip(title: option.label, isSelected: option == mood) {
                        guard option != mood else { return }
                        mood = option
                        if !pantry.isEmpty {
                            plan()
                        }
                    }
                }
            }
        }
        .scrollClipDisabled()
    }

    // MARK: Hero

    private var heroCard: some View {
        let idea = currentIdea
        return ZStack(alignment: .bottomLeading) {
            // Color.clear sets the size; the filled photo overflows it and is clipped.
            Color.clear
                .overlay { DishPhoto(title: idea?.title ?? "Za'atar chicken & crushed potatoes") }
                .clipped()
            LinearGradient(
                colors: [Color.black.opacity(0.05), Color.black.opacity(0.12), Color.black.opacity(0.8)],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 0) {
                if let tag = expiryTag(for: idea) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 7, height: 7)
                        Text(tag)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.white)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.45), in: Capsule())
                }
                Spacer(minLength: 0)
                heroText(idea)
            }
            .padding(18)
        }
        .frame(height: 430)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 20, y: 10)
        .animation(.easeInOut(duration: 0.3), value: current)
        .animation(.easeInOut(duration: 0.3), value: isPlanning)
    }

    @ViewBuilder
    private func heroText(_ idea: RecipeDraft?) -> some View {
        if isPlanning {
            SmallCaps("Planning for \(household.headcountLabel)", color: Color.white.opacity(0.85))
            Text("Reading your fridge…")
                .font(Theme.serif(32))
                .foregroundStyle(Color.white)
                .padding(.top, 6)
            ProgressView()
                .tint(Color.white)
                .frame(height: 52)
                .padding(.top, 12)
        } else if let idea {
            SmallCaps("\(mood.pickLabel) · \(idea.onHandCount) of \(idea.ingredients.count) on hand", color: Color.white.opacity(0.85))
            Text(idea.title)
                .font(Theme.serif(32))
                .foregroundStyle(Color.white)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Text("\(idea.minutes) min · Serves \(idea.servings) · \(idea.kindLabel)")
                .font(.system(size: 15))
                .foregroundStyle(Color.white.opacity(0.85))
                .padding(.top, 6)
            if let bridge = idea.bridge, !bridge.isEmpty {
                // "If you like teriyaki, start here": a way in to a dish the family doesn't know yet.
                Text(bridge)
                    .font(Theme.serif(17).italic())
                    .foregroundStyle(Color.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            HStack(spacing: 10) {
                Button("Let's Cook") { openRecipe = idea }
                    .buttonStyle(.whitePill)
                if isLoadingMore && current >= ideas.count - 1 {
                    ProgressView()
                        .tint(Color.white)
                        .frame(width: 52, height: 52)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1.5))
                } else {
                    OutlineCircleButton(symbol: "shuffle", label: "Next idea", ink: .white, action: nextIdea)
                }
            }
            .padding(.top, 16)
        } else if pantry.isEmpty {
            SmallCaps("Tonight", color: Color.white.opacity(0.85))
            Text("What's for dinner?")
                .font(Theme.serif(32))
                .foregroundStyle(Color.white)
                .padding(.top, 6)
            Text("Scan your groceries and Kitchen Brain plans dinner for everyone.")
                .font(.system(size: 15))
                .foregroundStyle(Color.white.opacity(0.85))
                .padding(.top, 6)
            Button("Scan Groceries", action: openScanner)
                .buttonStyle(.whitePill)
                .padding(.top, 16)
        } else {
            SmallCaps("\(mealType.label) · for \(household.headcount)", color: Color.white.opacity(0.85))
            Text(mealType.headline)
                .font(Theme.serif(32))
                .foregroundStyle(Color.white)
                .padding(.top, 6)
            HStack(spacing: 10) {
                Button("Plan Tonight") { plan() }
                    .buttonStyle(.whitePill)
                OutlineCircleButton(symbol: "slider.horizontal.3", label: "Meal options", ink: .white) {
                    showingOptions = true
                }
            }
            .padding(.top, 16)
        }
    }

    /// "Chicken expires tomorrow", for the first expiring item the pick uses.
    private func expiryTag(for idea: RecipeDraft?) -> String? {
        let item: PantryItem?
        if let idea, let name = idea.usesExpiring.first {
            item = pantry.first { $0.name.lowercased() == name.lowercased() } ?? urgent.first
        } else {
            item = urgent.first
        }
        guard let item else { return nil }
        let name = item.name
        let lower = name.lowercased()
        let plural = lower.hasSuffix("s") && !lower.hasSuffix("ss")
        let verb = plural ? "expire" : "expires"
        switch item.freshness {
        case .expired: return plural ? "\(name) have expired" : "\(name) has expired"
        case .today: return "\(name) \(verb) today"
        case .soon(let days): return days == 1 ? "\(name) \(verb) tomorrow" : "\(name) \(verb) in \(days) days"
        case .fresh, .unknown: return nil
        }
    }

    // MARK: More ideas

    private var alsoGood: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Also Good Tonight")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("See All") { showingAllIdeas = true }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.accentText)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(ideas.enumerated()), id: \.element.id) { index, idea in
                        if index != current {
                            Button {
                                current = index
                            } label: {
                                IdeaThumbnail(idea: idea)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Button {
                        loadMore()
                    } label: {
                        MoreIdeasTile(isLoading: isLoadingMore)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoadingMore)
                }
            }
            .scrollClipDisabled()
        }
    }

    // MARK: Tools

    private var tools: some View {
        HStack(spacing: 12) {
            ActionCard(
                symbol: AIFeature.photoScan.symbol,
                title: "Scan groceries",
                subtitle: "Fridge, haul or receipt",
                action: openScanner
            )
            ActionCard(
                symbol: AIFeature.chat.symbol,
                title: "Ask the kitchen",
                subtitle: "Swaps, storage, plans",
                action: openChat
            )
        }
    }

    private var demoNote: some View {
        Text("Ideas come from Kitchen Brain's cookbook of \(RecipeLibrary.all.count.formatted()) recipes, free. Add a free Gemini key in Settings → AI to also get ideas written for your exact fridge.")
            .font(.system(size: 13))
            .foregroundStyle(Theme.inkSecondary)
            .card(padding: 14, radius: 16)
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    // MARK: Actions

    /// A new plan. With a real AI key, the cookbook's best fits show at once and the ideas the AI writes
    /// for this exact fridge slot in right after the card on screen when they arrive, so nobody waits.
    private func plan() {
        if let reason = membership.paywallReason(for: .recipeIdeas) {
            paywall = reason
            return
        }
        // A new plan replaces whatever was still loading (say, after the mood changed).
        aiTask?.cancel()
        isLoadingMore = false

        let request = recipeRequest(avoiding: [])
        let inventory = pantry.promptInventory
        let household = self.household
        let ai = KitchenAI.make()

        let quick = ai.isDemo ? [] : cookbookIdeas(for: request)
        if !quick.isEmpty {
            ideas = quick
            current = 0
            isPlanning = false
            isLoadingMore = true
        } else {
            isPlanning = true
        }

        var aiRequest = request
        aiRequest.avoidTitles = quick.map(\.title)
        aiTask = Task {
            do {
                let recipes = try await ai.suggestRecipes(inventory: inventory, household: household, request: aiRequest)
                guard !Task.isCancelled else { return }
                if !ai.isDemo {
                    membership.charge(.recipeIdeas)
                }
                if quick.isEmpty {
                    ideas = recipes
                    current = 0
                } else {
                    let shown = Set(ideas.map { $0.title.lowercased() })
                    let new = recipes.filter { !shown.contains($0.title.lowercased()) }
                    ideas.insert(contentsOf: new, at: min(current + 1, ideas.count))
                }
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
            isPlanning = false
            isLoadingMore = false
        }
    }

    private func recipeRequest(avoiding titles: [String]) -> RecipeRequest {
        RecipeRequest(
            mealType: mealType,
            preferences: preferences,
            prioritizeExpiring: prioritizeExpiring,
            count: membership.effectivePlan.recipesPerAsk,
            pantryNames: pantry.map(\.name),
            expiringNames: urgent.map(\.name),
            avoidTitles: titles,
            mood: mood
        )
    }

    /// The cookbook's best fits for this kitchen and table. Local, so they're ready instantly.
    private func cookbookIdeas(for request: RecipeRequest) -> [RecipeDraft] {
        let have = request.pantryNames.map { $0.lowercased() }
        return RecipeLibrary.suggest(for: request, household: household, count: request.count).map {
            $0.draft(have: have, expiringNames: request.expiringNames, household: household)
        }
    }

    /// Shows the next idea. At the end of the list it asks for more, so the ideas never run out.
    private func nextIdea() {
        if current < ideas.count - 1 {
            current += 1
        } else {
            loadMore(showFirstNew: true)
        }
    }

    /// Adds more ideas that don't repeat any already shown.
    private func loadMore(showFirstNew: Bool = false) {
        guard !isLoadingMore, !isPlanning else { return }
        if let reason = membership.paywallReason(for: .recipeIdeas) {
            if showingAllIdeas {
                pendingPaywall = reason
                showingAllIdeas = false
            } else {
                paywall = reason
            }
            return
        }
        let request = recipeRequest(avoiding: ideas.map(\.title))
        let inventory = pantry.promptInventory
        let household = self.household
        let ai = KitchenAI.make()

        // With a real key, cookbook fits show at once too; the AI's ideas join the end when ready.
        let quick = ai.isDemo ? [] : cookbookIdeas(for: request)
        if !quick.isEmpty {
            let firstNew = ideas.count
            ideas.append(contentsOf: quick)
            if showFirstNew {
                current = firstNew
            }
        }

        var aiRequest = request
        aiRequest.avoidTitles = ideas.map(\.title)
        isLoadingMore = true
        aiTask = Task {
            do {
                let recipes = try await ai.suggestRecipes(inventory: inventory, household: household, request: aiRequest)
                guard !Task.isCancelled else { return }
                if !ai.isDemo {
                    membership.charge(.recipeIdeas)
                }
                let shown = Set(ideas.map { $0.title.lowercased() })
                let new = recipes.filter { !shown.contains($0.title.lowercased()) }
                if new.isEmpty {
                    if quick.isEmpty {
                        errorMessage = "No new ideas came back that time. Try again."
                    }
                } else {
                    let firstNew = ideas.count
                    ideas.append(contentsOf: new)
                    if showFirstNew && quick.isEmpty {
                        current = firstNew
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
            isLoadingMore = false
        }
    }

    private func showPendingPaywall() {
        if let reason = pendingPaywall {
            pendingPaywall = nil
            paywall = reason
        }
    }

    private func openScanner() {
        if let reason = membership.paywallReason(for: .photoScan) {
            paywall = reason
        } else {
            pantryBeforeScan = pantrySignature
            showingScanner = true
        }
    }

    private var pantrySignature: String {
        pantry.map { "\($0.name)|\($0.quantity)" }.joined(separator: ",")
    }

    /// After a scan adds food, plan again with it. (An empty kitchen that just got food plans on its own.)
    private func replanIfStocked() {
        guard !pantryBeforeScan.isEmpty, !pantry.isEmpty, pantrySignature != pantryBeforeScan else { return }
        plan()
    }

    private func openChat() {
        if let reason = membership.paywallReason(for: .chat) {
            paywall = reason
        } else {
            showingChat = true
        }
    }
}

/// Photo card in "Also Good Tonight".
struct IdeaThumbnail: View {
    let idea: RecipeDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DishPhoto(title: idea.title)
                .frame(width: 124, height: 116)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(idea.title)
                .font(Theme.serif(17))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text("\(idea.minutes) min · \(idea.kindLabel)")
                .font(.system(size: 13))
                .foregroundStyle(Theme.inkSecondary)
        }
        .frame(width: 124, alignment: .leading)
    }
}

/// Last card in "Also Good Tonight": asks for more ideas.
struct MoreIdeasTile: View {
    let isLoading: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.accentSoft)
                if isLoading {
                    ProgressView()
                        .tint(Theme.accentText)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Theme.accentText)
                }
            }
            .frame(width: 124, height: 116)
            Text(isLoading ? "Finding more…" : "More ideas")
                .font(Theme.serif(17))
                .foregroundStyle(Theme.ink)
            Text("Never the same twice")
                .font(.system(size: 13))
                .foregroundStyle(Theme.inkSecondary)
        }
        .frame(width: 124, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isLoading ? "Finding more ideas" : "More ideas")
    }
}

/// White card with an orange icon, for the AI tools.
struct ActionCard: View {
    let symbol: String
    let title: String
    let subtitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Theme.accentText)
                    .frame(width: 40, height: 40)
                    .background(Theme.accentSoft, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.inkSecondary)
                }
            }
            .card(padding: 14, radius: 20)
        }
        .buttonStyle(.plain)
    }
}

/// Every idea from this plan, with photos.
struct AllIdeasSheet: View {
    @Environment(\.dismiss) private var dismiss

    let ideas: [RecipeDraft]
    let isLoadingMore: Bool
    @Binding var errorMessage: String?
    let onLoadMore: () -> Void
    let onPick: (Int) -> Void

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(ideas.enumerated()), id: \.element.id) { index, idea in
                    Button {
                        onPick(index)
                    } label: {
                        HStack(spacing: 14) {
                            DishPhoto(title: idea.title)
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(idea.title)
                                    .font(Theme.serif(18))
                                    .foregroundStyle(Theme.ink)
                                Text("\(idea.minutes) min · \(idea.kindLabel) · \(idea.onHandCount) of \(idea.ingredients.count) on hand")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.inkSecondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }

                // The last row asks for more, so the list keeps going.
                HStack(spacing: 10) {
                    Spacer()
                    if isLoadingMore {
                        ProgressView()
                            .tint(Theme.accentText)
                        Text("Finding more ideas…")
                    } else {
                        Button("Load more ideas", action: onLoadMore)
                            .foregroundStyle(Theme.accentText)
                    }
                    Spacer()
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.vertical, 10)
                .listRowBackground(Color.clear)
            }
            .kitchenBackground()
            .navigationTitle("Tonight's ideas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Kitchen Brain hit a snag", isPresented: errorIsPresented) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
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
                .font(Theme.serif(30))
                .foregroundStyle(Theme.ink)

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
                .padding(14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            Toggle("Use what's expiring first", isOn: $prioritizeExpiring)
                .tint(Theme.accent)

            Spacer(minLength: 0)

            Button("Plan It", action: onPlan)
                .buttonStyle(.accentPill)
        }
        .padding(20)
        .presentationBackground(Theme.bg)
    }
}
