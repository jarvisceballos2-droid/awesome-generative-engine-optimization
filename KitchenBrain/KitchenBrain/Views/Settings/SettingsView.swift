import SwiftUI
import SwiftData

/// Plan, household, AI connection and data tools. Pushed from the Tonight screen.
struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(Household.storageKey) private var household = Household()

    @State private var apiKeyInput = ""
    @State private var keySource = APIKeyStore.source
    @State private var model = ClaudeModel.selected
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
                    VStack(alignment: .leading, spacing: 3) {
                        Text(household.headcountLabel)
                            .font(Brand.font(17, .heavy))
                            .foregroundStyle(Theme.text)
                        Text(household.members.map(\.name).joined(separator: ", ") + (household.rules.summary.map { " · \($0)" } ?? ""))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(2)
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Who's eating")
            }
            .listRowBackground(Theme.surface)

            aiSection

            Section {
                Button("Load sample kitchen and family") {
                    SampleData.load(into: context)
                    toast = "Sample kitchen loaded"
                }
                .foregroundStyle(Theme.coral)
                Button("Erase all data", role: .destructive) {
                    confirmErase = true
                }
            } header: {
                Text("Data")
            }
            .listRowBackground(Theme.surface)

            Section {
                LabeledContent("Version", value: Bundle.main.appVersion)
                LabeledContent("Typeface", value: "Bricolage Grotesque (OFL)")
            } header: {
                Text("About")
            }
            .listRowBackground(Theme.surface)
        }
        .kitchenBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear {
            keySource = APIKeyStore.source
            model = ClaudeModel.selected
        }
        .onChange(of: model) { _, newValue in
            ClaudeModel.selected = newValue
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
                        .font(Brand.font(24, .heavy))
                        .tracking(-0.6)
                        .foregroundStyle(Theme.onCoral)
                    Spacer()
                    Text(Membership.demoAllAccess ? "Demo" : membership.plan.priceLabel)
                        .font(Brand.font(14, .semibold))
                        .foregroundStyle(Theme.onCoral)
                }
                Text(Membership.demoAllAccess
                     ? "Everything is unlocked for your testing. Nothing is charged or counted."
                     : "\(membership.creditsRemaining) of \(membership.effectivePlan.monthlyCredits) credits left · resets \(membership.renewsOn.formatted(date: .abbreviated, time: .omitted))")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.onCoral)
            }
            .padding(.vertical, 8)
            .listRowBackground(Theme.coral)

            Button("See the plans customers get") {
                paywall = .browse
            }
            .foregroundStyle(Theme.coral)
            .listRowBackground(Theme.surface)
        } header: {
            Text("Your plan")
        }
    }

    private var aiSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: keySource == .missing ? "sparkles" : "checkmark.seal.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(keySource == .missing ? Theme.butter : Theme.herb)
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(Brand.font(16, .semibold))
                        .foregroundStyle(Theme.text)
                    Text(statusDetail)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.vertical, 4)

            Picker("Model", selection: $model) {
                ForEach(ClaudeModel.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            Text(model.note)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)

            switch keySource {
            case .personal:
                Button("Remove your key", role: .destructive) {
                    APIKeyStore.clear()
                    keySource = APIKeyStore.source
                }
            case .demo, .missing:
                SecureField(keySource == .demo ? "Use your own key instead" : "Paste an Anthropic API key", text: $apiKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save key") {
                    if APIKeyStore.save(trimmedKey) {
                        apiKeyInput = ""
                        keySource = APIKeyStore.source
                        toast = "Claude connected"
                    }
                }
                .foregroundStyle(Theme.coral)
                .disabled(trimmedKey.isEmpty)
            }
        } header: {
            Text("AI")
        } footer: {
            Text("Without a key, Kitchen Brain uses free demo answers. A key is stored in this device's Keychain and sent only to api.anthropic.com.")
        }
        .listRowBackground(Theme.surface)
    }

    private var statusTitle: String {
        switch keySource {
        case .personal: return "Claude connected"
        case .demo: return "Claude connected"
        case .missing: return "Demo answers (free)"
        }
    }

    private var statusDetail: String {
        switch keySource {
        case .personal: return "Using your API key"
        case .demo: return "Using the key built into this demo"
        case .missing: return "Realistic sample answers, no API needed"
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
                .foregroundStyle(Theme.coral)
            } header: {
                Text("At the table · \(household.headcountLabel)")
            } footer: {
                Text("Kitchen Brain plans one meal for everyone and adds a swap for anyone who can't eat it. Swipe left to remove someone.")
            }
            .listRowBackground(Theme.surface)

            Section {
                Toggle("Kosher: keep meat and dairy apart", isOn: ruleBinding(\.kosher))
                Toggle("Halal", isOn: ruleBinding(\.halal))
                Toggle("Budget-friendly", isOn: ruleBinding(\.budget))
                TextField("Never cook with… (e.g. cilantro)", text: $household.rules.dislikes)
            } header: {
                Text("House rules")
            }
            .listRowBackground(Theme.surface)
            .tint(Theme.coral)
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
                    .font(Brand.font(17, .heavy))
                    .foregroundStyle(Theme.onCoral)
                    .frame(width: 38, height: 38)
                    .background(Theme.coral, in: Circle())
                TextField("Name", text: $member.name)
                    .font(Brand.font(18, .heavy))
                    .foregroundStyle(Theme.text)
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
