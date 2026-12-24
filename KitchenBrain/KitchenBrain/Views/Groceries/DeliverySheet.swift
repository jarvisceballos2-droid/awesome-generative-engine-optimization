// DeliverySheet.swift
// Kitchen Brain, "Sous" round, package groceries-ai: "Get it delivered", opened from the Groceries footer.
//
// One job per screen: a truck tile, the title and the count, then one big key. With an Instacart key it is
// "Send to Instacart" (the cart page opens with the list in it); without one it is "Copy list & open Instacart", with
// an honest line saying what one-tap needs. Under it, quiet rows for Walmart and Amazon Fresh (copy and open) and
// "Share list". The Keychain is read off the main thread; the key is never shown. The words are in DeliveryText.swift,
// the sending in Services/DeliveryService.swift.

import SwiftUI

struct DeliverySheet: View {
    let lines: [DeliveryLine]
    /// The list as Groceries shares it (aisles and bullets), for "Share list" and the clipboard.
    let shareText: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Effects.settingKey) private var effectsOn = true

    /// nil until the Keychain has been read.
    @State private var hasKey: Bool?
    @State private var sending = false
    @State private var outcome: DeliveryOutcome?
    @State private var toast: PilotToastItem?
    private let shotKey: Bool?

    init(lines: [DeliveryLine], shareText: String) {
        self.lines = lines
        self.shareText = shareText
        shotKey = nil
    }

    #if DEBUG
    /// Screenshot shots: the key state is given, nothing reads the Keychain.
    init(lines: [DeliveryLine], shareText: String, shotHasKey: Bool) {
        self.lines = lines
        self.shareText = shareText
        shotKey = shotHasKey
        _hasKey = State(initialValue: shotHasKey)
    }
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                primary.padding(.top, PilotSpace.xl)
                outcomeView
                others.padding(.top, PilotSpace.xxl)
            }
            .padding(.top, PilotSpace.xl)
            .padding(.bottom, PilotSpace.xl)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .pilotToast($toast)
        .task {
            guard shotKey == nil else { return }
            hasKey = await Task.detached(priority: .userInitiated) { DeliveryKeyStore.key() != nil || KitchenServer.hasInstacart }.value
        }
        .presentationDetents([.large])
        .pilotSheet()
    }

    // MARK: Header

    /// The truck on a surface tile with "Done" across from it, then the title and the count.
    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                PilotSymbol(.truck)
                    .foregroundStyle(PilotColor.ink)
                    .frame(width: 56, height: 56)
                    .background(PilotRadius.shape(PilotRadius.small).fill(PilotColor.surface))
                    .accessibilityHidden(true)
                Spacer(minLength: PilotSpace.s)
                Button(DeliveryText.done) { dismiss() }
                    .buttonStyle(.pilotQuiet())
                    .padding(.trailing, -PilotSpace.m)
            }
            Text(DeliveryText.title)
                .pilotText(.title)
                .foregroundStyle(PilotColor.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, PilotSpace.l)
            Text(DeliveryText.count(lines.count))
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink2)
                .padding(.top, PilotSpace.xxs)
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    // MARK: The key

    /// "Send to Instacart" (with a key) or "Copy list & open Instacart", then the line that says what happens.
    private var primary: some View {
        let withKey = hasKey == true
        return VStack(alignment: .leading, spacing: PilotSpace.s10) {
            Button {
                send(.instacart)
            } label: {
                Text(withKey ? DeliveryText.sendToInstacart : DeliveryText.copyAndOpenInstacart)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .buttonStyle(.pilotKey(loading: sending))
            .disabled(lines.isEmpty || hasKey == nil || sending)
            .accessibilityHint(Text(withKey ? DeliveryText.withKeyNote : DeliveryText.noKeyNote))
            if hasKey != nil {
                Text(withKey ? DeliveryText.withKeyNote : DeliveryText.noKeyNote)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// What the last send came to: a check line, or the error in words with "Try again".
    @ViewBuilder private var outcomeView: some View {
        switch outcome {
        case .openedCart?:
            doneLine(DeliveryText.openedCart).padding(.top, PilotSpace.l)
        case .copiedAndOpened(let partner)?:
            doneLine(DeliveryText.copied(partner.label)).padding(.top, PilotSpace.l)
        case .cartFailed(let keyRefused)?:
            PilotInlineError(message: keyRefused ? DeliveryText.keyRefused : DeliveryText.failed,
                             retryTitle: DeliveryText.tryAgain) {
                send(.instacart)
            }
            .padding(.top, PilotSpace.l)
        case nil:
            EmptyView()
        }
    }

    private func doneLine(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s) {
            PilotSymbol(.check).foregroundStyle(PilotColor.ink)
            Text(text).pilotText(.label).foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PilotLayout.margin)
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }

    // MARK: Other stores

    /// Walmart and Amazon Fresh (copy and open), then "Share list".
    private var others: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(DeliveryText.otherStores, kind: .label)
                .padding(.bottom, PilotSpace.s)
            VStack(spacing: 0) {
                ForEach([DeliveryPartner.walmart, .amazonFresh]) { partner in
                    PilotValueRow(title: partner.label, value: DeliveryText.copyAndOpen) { send(partner) }
                        .disabled(lines.isEmpty || sending)
                }
                ShareLink(item: shareText) {
                    SettingsRowContent(title: DeliveryText.shareList, value: DeliveryText.shareDetail, chevron: true)
                }
                .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Rectangle()), rest: PilotColor.canvas,
                                               pressed: PilotColor.surface, outlined: false))
                .accessibilityLabel(Text(DeliveryText.shareList))
                Rectangle().fill(PilotColor.hair).frame(height: PilotLine.hairline).accessibilityHidden(true)
            }
            .padding(.horizontal, PilotLayout.margin)
        }
    }

    // MARK: Sending

    private func send(_ partner: DeliveryPartner) {
        guard !sending, !lines.isEmpty else { return }
        sending = partner == .instacart && hasKey == true
        let animation = PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)
        withAnimation(animation) { outcome = nil }
        Task {
            let result = await DeliveryService.open(lines: lines, partner: partner, copyText: shareText) { url in
                openURL(url)
            }
            sending = false
            withAnimation(animation) { outcome = result }
            switch result {
            case .openedCart, .copiedAndOpened:
                Effects.play(.success)
            case .cartFailed:
                break       // PilotInlineError plays the error haptic
            }
        }
    }
}
