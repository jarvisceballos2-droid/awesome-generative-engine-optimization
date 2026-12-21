// SettingsAISection.swift
// Kitchen Brain, direction "Pilot": Settings → AI (screens spec 11.1 "The AI block", spec (d7), KB-06, KB-10, KB-22).
// Package V6.
//
// The provider chips choose which key is edited; drafts and outcomes are kept per provider. `AIProvider.selected` is
// assigned in one place only, after a key was checked and saved (KB-06 "[C V1] No assignment outside the save path").
// Every Keychain and bundle read or write runs off the main thread (PERF-06), in `SettingsKeyState`, which is not a
// View so its functions are not main-actor isolated. The screen never shows, logs or copies a saved key.

import SwiftUI

/// What the AI block knows about the keys: the picked provider and where each provider's key comes from.
struct SettingsKeyState: Equatable, Sendable {
    var selected: AIProvider
    var gemini: SettingsKeyKind
    var claude: SettingsKeyKind

    func kind(_ provider: AIProvider) -> SettingsKeyKind {
        switch provider {
        case .gemini: return gemini
        case .claude: return claude
        }
    }

    mutating func set(_ kind: SettingsKeyKind, for provider: AIProvider) {
        switch provider {
        case .gemini: gemini = kind
        case .claude: claude = kind
        }
    }

    /// The provider that answers (KB-06): the picked one when it has a key, else the first with one; nil means the
    /// free sample answers.
    var active: AIProvider? {
        KitchenAI.activeProvider(selected: selected, hasKey: { kind($0) != .missing })
    }

    /// Reads the Keychain and the bundle (and `AIProvider.selected`, which may read the Keychain) on a detached task,
    /// never on the main thread.
    static func read() async -> SettingsKeyState {
        await Task.detached(priority: .userInitiated) {
            SettingsKeyState(selected: AIProvider.selected,
                             gemini: SettingsKeyState.kind(for: .gemini),
                             claude: SettingsKeyState.kind(for: .claude))
        }.value
    }

    static func kind(for provider: AIProvider) -> SettingsKeyKind {
        switch APIKeyStore.source(for: provider) {
        case .personal: return .personal
        case .demo: return .demo
        case .missing: return .missing
        }
    }

    /// Save (KB-10): `KeyCheck.run`, then the Keychain write for a valid or unconfirmed key. A refused key is not
    /// saved. On a detached task; one request per call.
    static func check(_ key: String, for provider: AIProvider) async -> SettingsKeyResult {
        await Task.detached(priority: .userInitiated) { () async -> SettingsKeyResult in
            let outcome = await KeyCheck.run(key, for: provider)
            switch outcome {
            case .rejected(let text):
                return .refused(text)
            case .valid:
                return APIKeyStore.save(key, for: provider) ? .connected : .notSaved
            case .unreachable(let text):
                return APIKeyStore.save(key, for: provider) ? .unchecked(text) : .notSaved
            }
        }.value
    }

    /// "Remove your <provider> key", on a detached task.
    static func clear(_ provider: AIProvider) async {
        await Task.detached(priority: .userInitiated) {
            APIKeyStore.clear(provider)
        }.value
    }

    /// "Test my AI key" (KB-10, PERF-16): one timed `KeyCheck.run` with the key that answers (KB-06's active provider).
    /// With no key at all it reports the engine's no-key sentence without sending anything. The key never leaves this
    /// detached task.
    static func test() async -> (result: SettingsKeyResult, milliseconds: Double) {
        await Task.detached(priority: .userInitiated) { () async -> (result: SettingsKeyResult, milliseconds: Double) in
            let provider = KitchenAI.activeProvider ?? AIProvider.selected
            let key = APIKeyStore.key(for: provider) ?? ""
            let start = Date()
            let outcome = await KeyCheck.run(key, for: provider)
            let milliseconds = Date().timeIntervalSince(start) * 1000
            switch outcome {
            case .valid:
                return (.connected, milliseconds)
            case .rejected(let text):
                return (.refused(text), milliseconds)
            case .unreachable(let text):
                return (.unchecked(text), milliseconds)
            }
        }.value
    }

    #if DEBUG
    /// No key anywhere and Gemini picked: the "settings" shot (no Keychain read).
    static let noKeys = SettingsKeyState(selected: .gemini, gemini: .missing, claude: .missing)
    #endif
}

/// The "AI" section: its header, the provider chips, the status of the provider that answers, the models (Gemini: one
/// menu; Claude: "Photos" and "Chat with Sous", each a Best / Balanced / Saver chip row), the key field and
/// "Save key" (or "Remove your <provider> key"), the outcome and the footer.
struct SettingsAISection: View {
    @Binding var toast: PilotToastItem?
    private let startKeys: SettingsKeyState?

    @State private var keys: SettingsKeyState?
    @State private var editing: AIProvider = .gemini
    @State private var userPicked = false
    @State private var drafts: [AIProvider: String] = [:]
    @State private var results: [AIProvider: SettingsKeyResult] = [:]
    @State private var saving: AIProvider?
    @State private var removing = false
    @State private var geminiModel: GeminiModel = GeminiModel.selected
    @State private var photoModel: ClaudeModel = ClaudeModel.scanModel
    @State private var chatModel: ClaudeModel = ClaudeModel.chatModel
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `startKeys` (DEBUG shots) shows that state at once and skips the Keychain read.
    init(toast: Binding<PilotToastItem?>, startKeys: SettingsKeyState? = nil) {
        _toast = toast
        self.startKeys = startKeys
        if let startKeys {
            _keys = State(initialValue: startKeys)
            _editing = State(initialValue: startKeys.active ?? startKeys.selected)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(SettingsText.aiHead, kind: SettingsLook.head)     // a section head, like the others (design-system 1.8)
            providerChips.padding(.top, 12)
            if let keys {
                statusRow(keys).padding(.top, 16)
                modelRow.padding(.top, 12)
                keyControls(keys)
                footer.padding(.top, 16)
            } else {
                // The Keychain is read in .task (a few milliseconds, during the sheet's rise).
                Color.clear.frame(height: 160).accessibilityHidden(true)
            }
        }
        .task {
            guard startKeys == nil else { return }
            await refreshKeys()
        }
        .onChange(of: geminiModel) { _, model in GeminiModel.selected = model }
        .onChange(of: photoModel) { _, model in ClaudeModel.scanModel = model }
        .onChange(of: chatModel) { _, model in ClaudeModel.chatModel = model }
    }

    // MARK: Provider

    private var providerChips: some View {
        PilotFlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(AIProvider.allCases) { provider in
                PilotChip(provider.label, isOn: editing == provider) {
                    userPicked = true
                    editing = provider
                }
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// The provider that answers, not the chip: tapping the other chip never turns a working key off (KB-06).
    private func statusRow(_ keys: SettingsKeyState) -> some View {
        let active = keys.active
        let status = SettingsText.status(provider: active?.label, kind: active.map { keys.kind($0) } ?? .missing)
        return VStack(alignment: .leading, spacing: 2) {
            Text(status.title).pilotText(.label).foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(status.detail).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .padding(.horizontal, PilotLayout.margin)
    }

    // MARK: Model

    /// Gemini: a value row with a Menu of its models, the note under it. Claude: one chip row per job, "Photos" and
    /// "Chat with Sous", each Best / Balanced / Saver with the model's name, what it is good at and a rough cost.
    @ViewBuilder private var modelRow: some View {
        switch editing {
        case .gemini:
            VStack(alignment: .leading, spacing: 2) {
                Menu {
                    Picker(SettingsText.modelHead, selection: $geminiModel) {
                        ForEach(GeminiModel.allCases) { model in Text(model.label).tag(model) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    SettingsRowContent(title: SettingsText.modelHead, value: geminiModel.label, chevron: true)
                }
                .accessibilityLabel(Text(SettingsText.modelHead))
                .accessibilityValue(Text(geminiModel.label))
                SettingsNoteLine(text: SettingsText.curly(geminiModel.note))
            }
            .padding(.horizontal, PilotLayout.margin)
        case .claude:
            VStack(alignment: .leading, spacing: 0) {
                modelJob(.photos, selection: $photoModel)
                modelJob(.chat, selection: $chatModel)
            }
            .id(SettingsScrollStart.aiModels)
        }
    }

    /// One job: its title and what it does, the three tier chips, then the picked model's name, note and cost.
    private func modelJob(_ job: SettingsText.ModelJob, selection: Binding<ClaudeModel>) -> some View {
        let picked = selection.wrappedValue
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(SettingsText.modelJobTitle(job)).pilotText(.label).foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(SettingsText.modelJobDetail(job)).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PilotFlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(ClaudeModel.tiers) { model in
                    PilotChip(model.tier, isOn: picked == model) { selection.wrappedValue = model }
                        .accessibilityValue(Text(model.label))
                }
            }
            .padding(.top, PilotSpace.m)
            SettingsNoteLine(text: SettingsText.modelLine(picked.label, note: picked.note,
                                                          cost: SettingsText.modelCost(job, model: picked)))
                .padding(.top, PilotSpace.s)
                .animation(nil, value: picked)
        }
        .padding(.vertical, PilotSpace.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { SettingsHairline() }
        .padding(.horizontal, PilotLayout.margin)
    }

    // MARK: Key

    /// Without a personal key: the field and "Save key". With one: "Remove your <provider> key". Then the outcome.
    @ViewBuilder private func keyControls(_ keys: SettingsKeyState) -> some View {
        let provider = editing
        let kind = keys.kind(provider)
        if kind == .personal {
            Button(SettingsText.removeKey(provider.label)) { removing = true }
                .buttonStyle(.pilotQuiet(.small))
                .padding(.leading, PilotLayout.margin - 12)
                .padding(.top, 8)
                .confirmationDialog(SettingsText.removeKeyTitle(provider.label), isPresented: $removing,
                                    titleVisibility: .visible) {
                    Button(SettingsText.remove) { remove(provider) }
                    Button(SettingsText.cancel, role: .cancel) {}
                }
        } else {
            keyField(provider, hasDemo: kind == .demo).padding(.top, 16)
        }
        if let result = results[provider] {
            SettingsNoteLine(text: SettingsText.curly(SettingsText.saveMessage(result)), ink: true)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 8)
        }
    }

    /// The 52 pt secure field, then the small key: side by side, or stacked at accessibility sizes.
    private func keyField(_ provider: AIProvider, hasDemo: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return layout {
            SettingsFieldBox {
                SecureField(SettingsText.keyFieldLabel(provider.label), text: draft(provider),
                            prompt: Text(SettingsText.keyPrompt(provider.label, hasDemo: hasDemo))
                                .foregroundStyle(PilotColor.ink2))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { save(provider) }
            }
            // One check at a time: while the other provider's key is being checked (up to 15 s), this Save reads dimmed
            // instead of taking a tap that `save` would drop.
            Button(SettingsText.saveKey) { save(provider) }
                .buttonStyle(.pilotKey(.small, loading: saving == provider))
                .disabled(trimmedDraft(provider).isEmpty || (saving != nil && saving != provider))
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// The typed key for one provider. Typing clears that provider's last outcome.
    private func draft(_ provider: AIProvider) -> Binding<String> {
        Binding(
            get: { drafts[provider] ?? "" },
            set: { text in
                if text != (drafts[provider] ?? "") { results[provider] = nil }
                drafts[provider] = text
            }
        )
    }

    private func trimmedDraft(_ provider: AIProvider) -> String {
        (drafts[provider] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Footer

    /// "Without a key…", the key site as a Link, where the key is kept, and Gemini's free-tier sentence.
    private var footer: some View {
        let provider = editing
        return VStack(alignment: .leading, spacing: 0) {
            SettingsNoteLine(text: SettingsText.footerLead)
            if let site = URL(string: "https://" + provider.keySite) {
                Link(destination: site) {
                    Text(SettingsText.getKey(provider: provider.label, site: provider.keySite))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.pilotQuiet(.small))
                .padding(.leading, -12)
            }
            SettingsNoteLine(text: SettingsText.keyPrivacy(host: provider.apiHost))
            if provider == .gemini {
                SettingsNoteLine(text: SettingsText.geminiFreeTier).padding(.top, 8)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    // MARK: Actions

    private func refreshKeys() async {
        let state = await SettingsKeyState.read()
        if !userPicked {
            editing = state.active ?? state.selected
        }
        keys = state
    }

    /// KB-10: check, then save a valid or unconfirmed key; only then pick its provider and lift any pause (KB-06).
    private func save(_ provider: AIProvider) {
        let key = trimmedDraft(provider)
        guard !key.isEmpty, saving == nil else { return }
        saving = provider
        results[provider] = nil
        Task {
            let result = await SettingsKeyState.check(key, for: provider)
            switch result {
            case .connected, .unchecked:
                AIProvider.selected = provider          // the only assignment in the app's screens (KB-06)
                AIPause.clear()
                drafts[provider] = ""
            case .refused, .notSaved:
                break
            }
            await refreshKeys()
            results[provider] = result
            saving = nil
            // The outcome arrives seconds after the tap, in a meta line: VoiceOver hears it too.
            AccessibilityNotification.Announcement(SettingsText.curly(SettingsText.saveMessage(result))).post()
            switch result {
            case .connected:
                Effects.play(.success)
            case .refused, .notSaved:
                Effects.play(.error)
            case .unchecked:
                break
            }
        }
    }

    private func remove(_ provider: AIProvider) {
        Task {
            await SettingsKeyState.clear(provider)
            AIPause.clear()                             // a key changed (AIPause.clear's contract)
            results[provider] = nil
            await refreshKeys()
            toast = PilotToastItem(text: SettingsText.removedKey(provider.label))
        }
    }
}
