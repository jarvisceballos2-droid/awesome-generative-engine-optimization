import SwiftUI
import SwiftData

/// Plan and credits, AI access, household preferences and data tools.
/// Shown inside a NavigationStack by its parent.
struct SettingsView: View {
    @Environment(\.modelContext) private var context

    @AppStorage(PrefKeys.householdSize) private var householdSize = 2
    @AppStorage(PrefKeys.diet) private var diet = ""
    @AppStorage(PrefKeys.allergies) private var allergies = ""
    @AppStorage(PrefKeys.dislikes) private var dislikes = ""

    @State private var apiKeyInput = ""
    @State private var keySource = APIKeyStore.source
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
            aiSection

            Section {
                Stepper("Cooking for \(householdSize)", value: $householdSize, in: 1...12)
                TextField("Diet, e.g. vegetarian or low-carb", text: $diet)
                TextField("Allergies, e.g. peanuts, shellfish", text: $allergies)
                TextField("Dislikes, e.g. cilantro", text: $dislikes)
            } header: {
                SectionLabel(title: "Household")
            } footer: {
                Text("Kitchen Brain keeps these in mind for every recipe and answer.")
                    .foregroundStyle(Theme.inkTertiary)
            }
            .listRowBackground(Theme.surface)

            Section {
                Button("Load sample kitchen") {
                    SampleData.load(into: context)
                    toast = "Sample kitchen loaded"
                }
                .foregroundStyle(Theme.basil)
                Button("Erase all data", role: .destructive) {
                    confirmErase = true
                }
            } header: {
                SectionLabel(title: "Data")
            }
            .listRowBackground(Theme.surface)

            Section {
                LabeledContent("Version", value: Bundle.main.appVersion)
                LabeledContent("AI model", value: ClaudeClient.model)
            } header: {
                SectionLabel(title: "About")
            }
            .listRowBackground(Theme.surface)
        }
        .paperBackground()
        .navigationTitle("Settings")
        .toolbar(.visible, for: .navigationBar)
        .onAppear {
            keySource = APIKeyStore.source
        }
        .confirmationDialog(
            "Erase everything in your kitchen, grocery list and saved recipes?",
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

    private var planSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(membership.plan.name) plan")
                        .font(Theme.display(22))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text(membership.plan == .free ? "Free" : "\(membership.plan.priceLabel)/mo")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.inkSecondary)
                }
                ProgressView(
                    value: Double(min(membership.creditsUsed, membership.plan.monthlyCredits)),
                    total: Double(max(membership.plan.monthlyCredits, 1))
                )
                .tint(membership.creditsRemaining > 0 ? Theme.basil : Theme.tomato)
                Text("\(membership.creditsRemaining) of \(membership.plan.monthlyCredits) credits left · resets \(membership.renewsOn.formatted(date: .abbreviated, time: .omitted))")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
            }
            .padding(.vertical, 6)

            Button("Compare plans") {
                paywall = .browse
            }
            .foregroundStyle(Theme.basil)
        } header: {
            SectionLabel(title: "Your plan")
        }
        .listRowBackground(Theme.surface)
    }

    private var aiSection: some View {
        Section {
            switch keySource {
            case .personal:
                Label("Using your API key", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Theme.basil)
                Button("Remove your key", role: .destructive) {
                    APIKeyStore.clear()
                    keySource = APIKeyStore.source
                }
            case .demo, .missing:
                if keySource == .demo {
                    Label("Using the built-in demo key", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Theme.basil)
                }
                SecureField(keySource == .demo ? "Use your own key instead (optional)" : "Paste your Anthropic API key", text: $apiKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save key") {
                    if APIKeyStore.save(trimmedKey) {
                        apiKeyInput = ""
                        keySource = APIKeyStore.source
                        toast = "API key saved"
                    }
                }
                .foregroundStyle(Theme.basil)
                .disabled(trimmedKey.isEmpty)
            }
        } header: {
            SectionLabel(title: "AI access")
        } footer: {
            Text("Keys are stored in this device's Keychain and sent only to api.anthropic.com. Create one at console.anthropic.com.")
                .foregroundStyle(Theme.inkTertiary)
        }
        .listRowBackground(Theme.surface)
    }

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
