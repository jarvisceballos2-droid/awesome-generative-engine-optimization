import SwiftUI
import SwiftData

/// "Tonight": the big photo card with tonight's pick, more ideas, and the AI tools.
struct TonightView: View {
    @Binding var selection: AppTab

    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @AppStorage(Household.storageKey) private var household = Household()

    /// Ideas for every mood. Lives as long as the tab, so nothing reloads when you come back.
    @State private var planner = TonightPlanner()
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
    @State private var usingDemoAI = KitchenAI.isUsingDemo
    /// What the kitchen held when the scanner opened, to tell whether the scan added anything.
    @State private var pantryBeforeScan = ""
    /// The table before Settings opened, to plan again if someone's diet or allergies changed.
    @State private var householdBeforeSettings: Household?

    private var membership: Membership { .shared }

    private var urgent: [PantryItem] {
        pantry
            .filter { $0.freshness.needsAttention }
            .sorted { ($0.daysUntilExpiry ?? Int.max) < ($1.daysUntilExpiry ?? Int.max) }
    }

    private var ideas: [RecipeDraft] {
        planner.ideas(for: mood)
    }

    private var current: Int {
        planner.position(for: mood)
    }

    private var currentIdea: RecipeDraft? {
        ideas.indices.contains(current) ? ideas[current] : nil
    }

    private var isPlanning: Bool {
        planner.isBusy(mood)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                moodPicker
                    .padding(.top, 14)
                heroCard
                    .padding(.top, 16)
                if let problem = planner.aiProblem {
                    aiProblemNote(problem)
                        .padding(.top, 12)
                }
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
        .sheet(isPresented: $showingSettings, onDismiss: settingsClosed) {
            NavigationStack {
                SettingsView()
            }
        }
        .sheet(isPresented: $showingAllIdeas) {
            AllIdeasSheet(
                ideas: ideas,
                isLoadingMore: planner.extending.contains(mood),
                isWriting: planner.writing.contains(mood),
                aiProblem: planner.aiProblem,
                onLoadMore: { loadMore() }
            ) { id in
                planner.select(id: id, for: mood)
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
        .onAppear {
            usingDemoAI = KitchenAI.isUsingDemo
        }
        .task(id: pantry.isEmpty) {
            // Plan as soon as there's food, so Tonight opens with a pick ready.
            if pantry.isEmpty {
                planner.clear()
            } else if !planner.hasPlan {
                plan()
            }
        }
    }

    // MARK: Header

    private var header: some View {
        ScreenHeader(eyebrow: Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()), title: "Tonight") {
            Button {
                openSettings()
            } label: {
                AvatarStack(members: household.members)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Household and settings")
            .padding(.bottom, 4)
        }
    }

    // MARK: Mood

    /// Family favorites, something new or gourmet. Each mood keeps its own ideas, so switching is instant.
    private var moodPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CookingMood.allCases) { option in
                    Chip(title: option.label, isSelected: option == mood) {
                        guard option != mood else { return }
                        mood = option
                        if !pantry.isEmpty {
                            planner.show(mood: option, inputs: inputs)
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
        .animation(.easeInOut(duration: 0.25), value: idea?.id)
    }

    @ViewBuilder
    private func heroText(_ idea: RecipeDraft?) -> some View {
        if let idea {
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
                // Always tappable: the next idea is ready at once, even while the AI writes more.
                OutlineCircleButton(symbol: "shuffle", label: "Next idea", ink: .white, action: nextIdea)
            }
            .padding(.top, 16)
        } else if isPlanning {
            SmallCaps("Planning for \(household.headcountLabel)", color: Color.white.opacity(0.85))
            Text("Finding dinner…")
                .font(Theme.serif(32))
                .foregroundStyle(Color.white)
                .padding(.top, 6)
            ProgressView()
                .tint(Color.white)
                .frame(height: 52)
                .padding(.top, 12)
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
                Button("Plan Tonight", action: planThisMood)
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
            if planner.writing.contains(mood) {
                // A quiet note, never a lock: everything stays tappable while the AI writes.
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Theme.accentText)
                    Text("Writing ideas for your fridge…")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.inkSecondary)
                }
                .transition(.opacity)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(ideas) { idea in
                        if idea.id != currentIdea?.id {
                            Button {
                                planner.select(id: idea.id, for: mood)
                            } label: {
                                IdeaThumbnail(idea: idea)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Button {
                        loadMore()
                    } label: {
                        MoreIdeasTile(isLoading: planner.extending.contains(mood))
                    }
                    .buttonStyle(.plain)
                }
            }
            .scrollClipDisabled()
        }
        .animation(.easeInOut(duration: 0.2), value: planner.writing.contains(mood))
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

    /// Why the AI's ideas didn't come. Quiet and dismissible; cookbook ideas keep working.
    private func aiProblemNote(_ problem: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(Theme.accentText)
            Text("Ideas for your exact fridge didn't load. \(problem)")
                .font(.system(size: 13))
                .foregroundStyle(Theme.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                planner.aiProblem = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.inkSecondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .card(padding: 12, radius: 16)
    }

    // MARK: Actions

    /// What the planner works from: the kitchen, the table and the meal options, right now.
    private var inputs: PlanInputs {
        PlanInputs(
            inventory: pantry.promptInventory,
            pantryNames: pantry.map(\.name),
            expiringNames: urgent.map(\.name),
            household: household,
            mealType: mealType,
            preferences: preferences,
            prioritizeExpiring: prioritizeExpiring,
            count: membership.effectivePlan.recipesPerAsk
        )
    }

    /// A fresh plan for every mood. Cookbook picks show at once; with a real AI key, ideas written for
    /// this exact fridge are added in the background.
    private func plan() {
        guard !pantry.isEmpty else { return }
        planner.replan(mood: mood, inputs: inputs)
    }

    /// Tries this mood again without touching the ideas other moods already have.
    private func planThisMood() {
        guard !pantry.isEmpty else { return }
        if planner.hasPlan {
            planner.show(mood: mood, inputs: inputs)
        } else {
            plan()
        }
    }

    /// Shows the next idea. At the end of the list it adds more, so the ideas never run out.
    private func nextIdea() {
        if current < ideas.count - 1 {
            planner.select(current + 1, for: mood)
        } else {
            planner.more(mood: mood, inputs: inputs, showFirstNew: true)
        }
    }

    /// Adds more ideas that don't repeat any already shown.
    private func loadMore() {
        guard !pantry.isEmpty else { return }
        planner.more(mood: mood, inputs: inputs, showFirstNew: false)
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

    private func openSettings() {
        householdBeforeSettings = household
        showingSettings = true
    }

    /// A new key, or a change to who's at the table, means new ideas.
    private func settingsClosed() {
        let wasDemo = usingDemoAI
        usingDemoAI = KitchenAI.isUsingDemo
        let tableChanged = householdBeforeSettings.map { $0 != household } ?? false
        householdBeforeSettings = nil
        if tableChanged || wasDemo != usingDemoAI {
            plan()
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
    /// The AI is writing more ideas in the background; they join this list when ready.
    let isWriting: Bool
    /// Why the AI's ideas didn't come, if they didn't.
    let aiProblem: String?
    let onLoadMore: () -> Void
    let onPick: (RecipeDraft.ID) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(ideas) { idea in
                    Button {
                        onPick(idea.id)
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

                // The last row asks for more, so the list keeps going. It never locks.
                VStack(spacing: 8) {
                    Button(isLoadingMore ? "Finding more…" : "Load more ideas", action: onLoadMore)
                        .foregroundStyle(Theme.accentText)
                    if isWriting {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Theme.accentText)
                            Text("Writing ideas for your fridge…")
                                .font(.system(size: 13))
                        }
                    } else if let aiProblem {
                        Text("Ideas for your exact fridge didn't load. \(aiProblem)")
                            .font(.system(size: 13))
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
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
