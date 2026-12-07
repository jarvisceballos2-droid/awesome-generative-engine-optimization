import SwiftUI
import SwiftData

/// Plan, household, AI connection and data tools. Shown as a sheet from Tonight, inside a NavigationStack.
struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Household.storageKey) private var household = Household()

    @State private var apiKeyInput = ""
    @State private var provider = AIProvider.selected
    @State private var keySource = APIKeyStore.source(for: AIProvider.selected)
    @State private var model = ClaudeModel.selected
    @State private var geminiModel = GeminiModel.selected
    @State private var confirmErase = false
    @State private var paywall: PaywallReason?
    @State private var toast: String?

    private var membership: Membership { .shared }

    private var trimmedKey: String {
        apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        Form {
            planSection

            Section {
                NavigationLink {
                    HouseholdView()
                } label: {
                    HStack(spacing: 12) {
                        AvatarStack(members: household.members)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(household.headcountLabel)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                            Text(household.members.map(\.name).joined(separator: ", ") + (household.rules.summary.map { " · \($0)" } ?? ""))
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.inkSecondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Who's eating")
            }
            .listRowBackground(Theme.card)

            aiSection

            Section {
                Button("Load sample kitchen and family") {
                    SampleData.load(into: context)
                    toast = "Sample kitchen loaded"
                }
                .foregroundStyle(Theme.accentText)
                Button("Erase all data", role: .destructive) {
                    confirmErase = true
                }
            } header: {
                Text("Data")
            }
            .listRowBackground(Theme.card)

            Section {
                LabeledContent("Version", value: Bundle.main.appVersion)
            } header: {
                Text("About")
            }
            .listRowBackground(Theme.card)
        }
        .kitchenBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .onAppear {
            provider = AIProvider.selected
            AIProvider.selected = provider
            keySource = APIKeyStore.source(for: provider)
            model = ClaudeModel.selected
            geminiModel = GeminiModel.selected
        }
        .onChange(of: provider) { _, newValue in
            AIProvider.selected = newValue
            keySource = APIKeyStore.source(for: newValue)
            apiKeyInput = ""
        }
        .onChange(of: model) { _, newValue in
            ClaudeModel.selected = newValue
        }
        .onChange(of: geminiModel) { _, newValue in
            GeminiModel.selected = newValue
        }
        .confirmationDialog(
            "Erase everything in your fridge, list and saved recipes?",
            isPresented: $confirmErase,
            titleVisibility: .visible
        ) {
            Button("Erase all data", role: .destructive, action: eraseAll)
        }
        .sheet(item: $paywall) { reason in
            PlansView(reason: reason)
        }
        .toast($toast)
    }

    // MARK: Sections

    private var planSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Membership.demoAllAccess ? "All access" : "\(membership.plan.name) plan")
                        .font(Theme.serif(26))
                        .foregroundStyle(Color.white)
                    Spacer()
                    Text(Membership.demoAllAccess ? "Demo" : membership.plan.priceLabel)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.7))
                }
                Text(Membership.demoAllAccess
                     ? "Everything is unlocked for your testing. Nothing is charged or counted."
                     : "\(membership.creditsRemaining) of \(membership.effectivePlan.monthlyCredits) credits left · resets \(membership.renewsOn.formatted(date: .abbreviated, time: .omitted))")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.white.opacity(0.8))
            }
            .padding(.vertical, 8)
            .listRowBackground(Theme.ink)

            Button("See the plans customers get") {
                paywall = .browse
            }
            .foregroundStyle(Theme.accentText)
            .listRowBackground(Theme.card)
        } header: {
            Text("Your plan")
        }
    }

    private var aiSection: some View {
        Section {
            Picker("AI", selection: $provider) {
                ForEach(AIProvider.allCases) { option in
                    Text(option == .gemini ? "Gemini (free tier)" : "Claude").tag(option)
                }
            }
            .pickerStyle(.segmented)
            .padding(.vertical, 4)

            HStack(spacing: 12) {
                Image(systemName: keySource == .missing ? "sparkles" : "checkmark.seal.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(keySource == .missing ? Theme.accentText : Color(hex: 0x4E7D3A))
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(statusDetail)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.inkSecondary)
                }
            }
            .padding(.vertical, 4)

            switch provider {
            case .gemini:
                Picker("Model", selection: $geminiModel) {
                    ForEach(GeminiModel.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                Text(geminiModel.note)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.inkSecondary)
            case .claude:
                Picker("Model", selection: $model) {
                    ForEach(ClaudeModel.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                Text(model.note)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.inkSecondary)
            }

            switch keySource {
            case .personal:
                Button("Remove your \(provider.label) key", role: .destructive) {
                    APIKeyStore.clear(provider)
                    keySource = APIKeyStore.source(for: provider)
                }
            case .demo, .missing:
                SecureField(keySource == .demo ? "Use your own key instead" : "Paste a \(provider.label) API key", text: $apiKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save key") {
                    if APIKeyStore.save(trimmedKey, for: provider) {
                        apiKeyInput = ""
                        keySource = APIKeyStore.source(for: provider)
                        toast = "\(provider.label) connected"
                    }
                }
                .foregroundStyle(Theme.accentText)
                .disabled(trimmedKey.isEmpty)
            }
        } header: {
            Text("AI")
        } footer: {
            Text(aiFooter)
        }
        .listRowBackground(Theme.card)
    }

    private var aiFooter: String {
        var lines = [
            "Without a key, Kitchen Brain uses free demo answers.",
            "Get a \(provider.label) key at \(provider.keySite). It's stored in this device's Keychain and sent only to \(provider.apiHost).",
        ]
        if provider == .gemini {
            lines.append("Gemini's free tier is for testing: it has daily limits, and Google may use what you send to improve its products.")
        }
        return lines.joined(separator: " ")
    }

    private var statusTitle: String {
        switch keySource {
        case .personal, .demo: return "\(provider.label) connected"
        case .missing: return "Demo answers (free)"
        }
    }

    private var statusDetail: String {
        switch keySource {
        case .personal: return "Using your API key"
        case .demo: return "Using the key built into this demo"
        case .missing: return "Realistic sample answers. Add a key for real AI."
        }
    }

    // MARK: Actions

    private func eraseAll() {
        deleteAll(PantryItem.self)
        deleteAll(GroceryItem.self)
        deleteAll(Recipe.self)
        toast = "All data erased"
    }

    private func deleteAll<T: PersistentModel>(_ type: T.Type) {
        let all = (try? context.fetch(FetchDescriptor<T>())) ?? []
        for object in all {
            context.delete(object)
        }
    }
}

/// Who's at the table, their diets and allergies, and the house rules.
struct HouseholdView: View {
    @AppStorage(Household.storageKey) private var household = Household()
    @State private var paywall: PaywallReason?

    private var plan: Plan { Membership.shared.effectivePlan }

    var body: some View {
        Form {
            Section {
                ForEach($household.members) { $member in
                    MemberRow(member: $member)
                }
                .onDelete { offsets in
                    household.members.remove(atOffsets: offsets)
                }
                Button {
                    addMember()
                } label: {
                    Label("Add someone", systemImage: "person.badge.plus")
                }
                .foregroundStyle(Theme.accentText)
            } header: {
                Text("At the table · \(household.headcountLabel)")
            } footer: {
                Text("Kitchen Brain plans one meal for everyone and adds a swap for anyone who can't eat it. Swipe left to remove someone.")
            }
            .listRowBackground(Theme.card)

            Section {
                Toggle("Kosher: keep meat and dairy apart", isOn: ruleBinding(\.kosher))
                Toggle("Halal", isOn: ruleBinding(\.halal))
                Toggle("Budget-friendly", isOn: ruleBinding(\.budget))
                TextField("Never cook with… (e.g. cilantro)", text: $household.rules.dislikes)
            } header: {
                Text("House rules")
            }
            .listRowBackground(Theme.card)
            .tint(Theme.accent)

            Section {
                Stepper(value: $household.rules.weeklyBudget, in: 20...1000, step: 10) {
                    LabeledContent("Weekly groceries", value: household.rules.weeklyBudget.formatted(.currency(code: "USD").precision(.fractionLength(0))))
                }
            } header: {
                Text("Budget")
            } footer: {
                Text("The ring on Groceries compares your list with this.")
            }
            .listRowBackground(Theme.card)
        }
        .kitchenBackground()
        .navigationTitle("Household")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $paywall) { reason in
            PlansView(reason: reason)
        }
    }

    private func addMember() {
        if !Membership.demoAllAccess && household.members.count >= plan.profileLimit {
            paywall = .profileLimit(plan.profileLimit)
            return
        }
        household.members.append(HouseholdMember(name: "Person \(household.members.count + 1)"))
    }

    private func ruleBinding(_ keyPath: WritableKeyPath<HouseRules, Bool>) -> Binding<Bool> {
        Binding(
            get: { household.rules[keyPath: keyPath] },
            set: { newValue in
                if newValue && !Membership.demoAllAccess && !plan.includesHouseRules {
                    paywall = .houseRules
                    return
                }
                household.rules[keyPath: keyPath] = newValue
            }
        )
    }
}

struct MemberRow: View {
    @Binding var member: HouseholdMember

    private var initial: String {
        member.name.first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(initial)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 38, height: 38)
                    .background(Theme.avatarPeach, in: Circle())
                TextField("Name", text: $member.name)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            Picker("Diet", selection: $member.diet) {
                ForEach(Diet.allCases) { diet in
                    Text(diet.label).tag(diet)
                }
            }
            TextField("Allergies, e.g. tree nuts", text: $member.allergies)
                .font(.system(size: 15))
        }
        .padding(.vertical, 6)
    }
}
