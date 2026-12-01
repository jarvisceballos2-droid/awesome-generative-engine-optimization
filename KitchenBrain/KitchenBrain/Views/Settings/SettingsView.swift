import SwiftUI
import SwiftData

/// API key, household preferences and data tools. Shown inside a NavigationStack by its parent.
struct SettingsView: View {
    @Environment(\.modelContext) private var context

    @AppStorage(PrefKeys.householdSize) private var householdSize = 2
    @AppStorage(PrefKeys.diet) private var diet = ""
    @AppStorage(PrefKeys.allergies) private var allergies = ""
    @AppStorage(PrefKeys.dislikes) private var dislikes = ""

    @State private var apiKeyInput = ""
    @State private var hasKey = APIKeyStore.hasKey
    @State private var confirmErase = false
    @State private var toast: String?

    private var trimmedKey: String {
        apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        Form {
            Section {
                if hasKey {
                    Label("Connected to Claude", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Button("Remove API key", role: .destructive) {
                        APIKeyStore.clear()
                        hasKey = false
                    }
                } else {
                    SecureField("sk-ant-…", text: $apiKeyInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Save key") {
                        if APIKeyStore.save(trimmedKey) {
                            hasKey = true
                            apiKeyInput = ""
                            toast = "API key saved"
                        }
                    }
                    .disabled(trimmedKey.isEmpty)
                }
            } header: {
                Text("AI")
            } footer: {
                Text("Kitchen Brain uses Claude (\(ClaudeClient.model)). Your key stays in this device's Keychain and is only sent to api.anthropic.com. Create one at console.anthropic.com.")
            }

            Section {
                Stepper("Cooking for \(householdSize)", value: $householdSize, in: 1...12)
                TextField("Diet, e.g. vegetarian or low-carb", text: $diet)
                TextField("Allergies, e.g. peanuts, shellfish", text: $allergies)
                TextField("Dislikes, e.g. cilantro", text: $dislikes)
            } header: {
                Text("Household")
            } footer: {
                Text("Kitchen Brain keeps these in mind for every recipe and answer.")
            }

            Section("Data") {
                Button("Load sample kitchen") {
                    SampleData.load(into: context)
                    toast = "Sample kitchen loaded"
                }
                Button("Erase all data", role: .destructive) {
                    confirmErase = true
                }
            }

            Section("About") {
                LabeledContent("Version", value: Bundle.main.appVersion)
                LabeledContent("Model", value: ClaudeClient.model)
            }
        }
        .navigationTitle("Settings")
        .onAppear {
            hasKey = APIKeyStore.hasKey
        }
        .confirmationDialog(
            "Erase everything in your kitchen, grocery list and saved recipes?",
            isPresented: $confirmErase,
            titleVisibility: .visible
        ) {
            Button("Erase all data", role: .destructive, action: eraseAll)
        }
        .toast($toast)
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
