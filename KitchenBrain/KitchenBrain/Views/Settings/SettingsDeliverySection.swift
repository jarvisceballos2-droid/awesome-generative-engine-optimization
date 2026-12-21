// SettingsDeliverySection.swift
// Kitchen Brain, "Sous" round, package groceries-ai: Settings → "Delivery", after Shopping.
//
// The Instacart key: where it stands (saved or not, in plain words), then the secure field and "Save key" or
// "Remove Instacart key", the test-server switch for development keys, where to get a key and where it is kept.
// Like the AI key, every Keychain read and write runs on a detached task, and the key is never shown, logged or
// copied. The words are in Views/Groceries/DeliveryText.swift.

import SwiftUI

struct SettingsDeliverySection: View {
    @Binding var toast: PilotToastItem?
    private let shotHasKey: Bool?

    /// nil until the Keychain has been read.
    @State private var hasKey: Bool?
    @State private var draft = ""
    @State private var saving = false
    @State private var removing = false
    @State private var message: String?
    @State private var testServer = DeliveryKeyStore.usesTestServer
    @Environment(\.dynamicTypeSize) private var typeSize

    init(toast: Binding<PilotToastItem?>) {
        _toast = toast
        shotHasKey = nil
    }

    #if DEBUG
    /// Screenshot shots: the key state is given, nothing reads the Keychain.
    init(toast: Binding<PilotToastItem?>, shotHasKey: Bool) {
        _toast = toast
        self.shotHasKey = shotHasKey
        _hasKey = State(initialValue: shotHasKey)
    }
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(DeliveryText.settingsHead, kind: SettingsLook.head, detail: DeliveryText.settingsDetail)
            if let hasKey {
                statusRow(hasKey).padding(.top, PilotSpace.m)
                keyControls(hasKey)
                if let message {
                    SettingsNoteLine(text: message, ink: true)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.top, PilotSpace.s)
                }
                #if DEBUG
                // Development keys only: never shown in a release build.
                SettingsToggleRow(title: DeliveryText.testServer, detail: DeliveryText.testServerDetail,
                                  isOn: $testServer)
                    .padding(.top, PilotSpace.l)
                #endif
                footer.padding(.top, PilotSpace.m)
            } else {
                Color.clear.frame(height: 120).accessibilityHidden(true)
            }
        }
        .onChange(of: testServer) { _, on in DeliveryKeyStore.usesTestServer = on }
        .task {
            guard shotHasKey == nil else { return }
            await refresh()
        }
    }

    // MARK: Status

    private func statusRow(_ hasKey: Bool) -> some View {
        HStack(alignment: .top, spacing: PilotSpace.m) {
            PilotSymbol(.truck)
                .foregroundStyle(PilotColor.ink)
                .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                .background(PilotRadius.shape(PilotRadius.small).fill(PilotColor.surface))
            VStack(alignment: .leading, spacing: 2) {
                Text(hasKey ? DeliveryText.keyConnected : DeliveryText.noKey)
                    .pilotText(.label).foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(hasKey ? DeliveryText.keyConnectedDetail : DeliveryText.noKeyDetail)
                    .pilotText(.meta).foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .padding(.horizontal, PilotLayout.margin)
    }

    // MARK: Key

    @ViewBuilder private func keyControls(_ hasKey: Bool) -> some View {
        if hasKey {
            Button(DeliveryText.removeKey) { removing = true }
                .buttonStyle(.pilotQuiet(.small))
                .padding(.leading, PilotLayout.margin - 12)
                .padding(.top, PilotSpace.s)
                .confirmationDialog(DeliveryText.removeKeyTitle, isPresented: $removing, titleVisibility: .visible) {
                    Button(DeliveryText.remove, role: .destructive) { remove() }
                    Button(DeliveryText.cancel, role: .cancel) {}
                }
        } else {
            keyField.padding(.top, PilotSpace.l)
        }
    }

    /// The 52 pt secure field, then the small key: side by side, or stacked at accessibility sizes.
    private var keyField: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return layout {
            SettingsFieldBox {
                SecureField(DeliveryText.keyFieldLabel, text: $draft,
                            prompt: Text(DeliveryText.keyPrompt).foregroundStyle(PilotColor.ink2))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { save() }
            }
            Button(DeliveryText.saveKey) { save() }
                .buttonStyle(.pilotKey(.small, loading: saving))
                .disabled(trimmed.isEmpty || saving)
        }
        .padding(.horizontal, PilotLayout.margin)
        .onChange(of: draft) { _, _ in message = nil }
    }

    private var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let site = URL(string: DeliveryText.howToURL) {
                Link(destination: site) {
                    Text(DeliveryText.howTo)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.pilotQuiet(.small))
                .padding(.leading, -12)
                .accessibilityAddTraits(.isLink)
            }
            SettingsNoteLine(text: DeliveryText.keyPrivacy)
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    // MARK: Actions

    private func refresh() async {
        hasKey = await Task.detached(priority: .userInitiated) { DeliveryKeyStore.key() != nil }.value
    }

    /// Saved as typed; Instacart checks it on the first send (a refused key says so there, and the list is copied).
    private func save() {
        let key = trimmed
        guard !key.isEmpty, !saving else { return }
        saving = true
        Task {
            let saved = await Task.detached(priority: .userInitiated) { DeliveryKeyStore.save(key) }.value
            if saved { draft = "" }
            await refresh()
            saving = false
            message = saved ? DeliveryText.keySaved : DeliveryText.keyNotSaved
            AccessibilityNotification.Announcement(message ?? "").post()
            Effects.play(saved ? .success : .error)
        }
    }

    private func remove() {
        Task {
            await Task.detached(priority: .userInitiated) { DeliveryKeyStore.clear() }.value
            message = nil
            await refresh()
            toast = PilotToastItem(text: DeliveryText.removedKey)
        }
    }
}
