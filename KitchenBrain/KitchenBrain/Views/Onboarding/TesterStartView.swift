// TesterStartView.swift
// Kitchen Brain for testers: the code from the invite, then what is sent and to whom, before the AI is used at all.
//
//     TesterGate { ContentView() }     // once, after the household setup, in a build with a server address
//     TesterStartView(onDone: ...)     // Settings → Sous → Tester code
//
// Nothing is sent to an AI before "Agree and continue". "Not now" leaves the cookbook, kitchen, plan and lists working.

import SwiftUI

/// Shows the code screen once before the app, when this build has a server.
struct TesterGate<Content: View>: View {
    @State private var asking = KitchenServer.shouldAsk
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) { self.content = content }

    var body: some View {
        if asking {
            TesterStartView {
                withAnimation(PilotMotion.fade) { asking = false }
            }
            .transition(.opacity)
        } else {
            content().transition(.opacity)
        }
    }
}

struct TesterStartView: View {
    let onDone: () -> Void

    @State private var code = ""
    @State private var status: KitchenServer.Status?
    @State private var checking = false
    @State private var problem: String?

    init(onDone: @escaping () -> Void) { self.onDone = onDone }

    #if DEBUG
    /// Screenshot shots: a state, with nothing sent.
    init(shotCode: String, status: KitchenServer.Status?) {
        onDone = {}
        _code = State(initialValue: shotCode)
        _status = State(initialValue: status)
    }
    #endif

    var body: some View {
        ScrollView {
            Group {
                if let status { agreement(status) } else { codeStep }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, PilotSpace.xxl)
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedFooter {
                VStack(spacing: PilotSpace.s) {
                    if let status {
                        Button(TesterText.agree) { agree(status) }.buttonStyle(.pilotKey)
                    } else {
                        Button(TesterText.next, action: check)
                            .buttonStyle(.pilotKey(loading: checking))
                            .disabled(KitchenServer.clean(code).isEmpty || checking)
                    }
                    Button(TesterText.notNow) {
                        KitchenServer.skip()
                        onDone()
                    }
                    .buttonStyle(.pilotQuiet())
                }
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
    }

    private var codeStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            SetupHeading(title: TesterText.codeTitle, subtitle: TesterText.codeSubtitle)
            SetupTextField(label: TesterText.codeLabel, placeholder: TesterText.codePlaceholder, text: $code)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit(check)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.xl)
            problemLine
        }
    }

    private func agreement(_ status: KitchenServer.Status) -> some View {
        let who = TesterText.names(status.ai)
        return VStack(alignment: .leading, spacing: 0) {
            SetupHeading(title: TesterText.agreeTitle, subtitle: TesterText.agreeSubtitle(who))
            VStack(alignment: .leading, spacing: PilotSpace.m) {
                ForEach(TesterText.sent, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s) {
                        PilotSymbol(.check).foregroundStyle(PilotColor.ink).accessibilityHidden(true)
                        Text(line).pilotText(.body).foregroundStyle(PilotColor.ink)
                    }
                }
                Text(TesterText.after).pilotText(.body).foregroundStyle(PilotColor.ink2)
                if let page = KitchenServer.privacyPage {
                    Link(destination: page) {
                        Text(TesterText.privacy).pilotText(.label).underline().foregroundStyle(PilotColor.ink)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.xl)
            problemLine
        }
    }

    @ViewBuilder private var problemLine: some View {
        if let problem {
            Text(problem)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.m)
        }
    }

    private func check() {
        guard !checking, !KitchenServer.clean(code).isEmpty else { return }
        checking = true
        problem = nil
        Task {
            let result = await KitchenServer.check(code)
            checking = false
            switch result {
            case .valid(let answer) where !answer.ai.isEmpty:
                withAnimation(PilotMotion.fade) { status = answer }
            case .refused:
                problem = TesterText.refused
            case .valid, .unreachable:
                problem = TesterText.unreachable
            }
            if let problem { AccessibilityNotification.Announcement(problem).post() }
        }
    }

    private func agree(_ status: KitchenServer.Status) {
        if KitchenServer.agree(code: code, status: status) {
            Effects.play(.success)
            onDone()
        } else {
            problem = TesterText.notSaved
        }
    }
}

/// Settings → Sous, in a build with a server: the code, how much is used, and "Turn off AI".
struct SettingsTesterSection: View {
    @State private var active = KitchenServer.isActive
    @State private var percent = KitchenServer.percentUsed
    @State private var entering = false
    @State private var confirming = false
    @State private var telling = false
    @AppStorage(KitchenServer.fullLeftKey) private var fullLeft = 0
    @AppStorage(KitchenServer.quickLeftKey) private var quickLeft = 0

    #if DEBUG
    /// Screenshot shots: a working code, with nothing read or sent.
    init(shotActive: Bool) {
        _active = State(initialValue: shotActive)
        shot = shotActive
    }
    #endif
    init() {}
    private var shot = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(TesterText.settingsHead, kind: SettingsLook.head)
            VStack(alignment: .leading, spacing: 0) {
                if active {
                    SettingsInfoRow(title: TesterText.fullScans, value: TesterText.left(fullLeft)).settingsLeadRow()
                    SettingsInfoRow(title: TesterText.quickScans, value: TesterText.left(quickLeft))
                    SettingsInfoRow(title: TesterText.share, value: TesterText.used(percent))
                    SettingsInfoRow(title: TesterText.answeredBy, value: TesterText.names(KitchenServer.agreedTo))
                    SettingsLinkRow(title: TesterText.tellUs) { telling = true }
                    SettingsLinkRow(title: TesterText.turnOff) { confirming = true }
                    SettingsNoteLine(text: TesterText.usedUp).padding(.top, PilotSpace.s)
                } else {
                    SettingsLinkRow(title: TesterText.enterCode) { entering = true }.settingsLeadRow()
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
        }
        .task {
            guard !shot else { return }
            await KitchenServer.refresh()
            reload()
        }
        .sheet(isPresented: $telling) { TellUsView().pilotSheet() }
        .sheet(isPresented: $entering) {
            TesterStartView {
                entering = false
                reload()
            }
            .pilotSheet()
        }
        .confirmationDialog(TesterText.turnOffTitle, isPresented: $confirming, titleVisibility: .visible) {
            Button(TesterText.turnOff, role: .destructive) {
                KitchenServer.turnOff()
                reload()
            }
        } message: {
            Text(TesterText.turnOffDetail)
        }
    }

    private func reload() {
        active = KitchenServer.isActive
        percent = KitchenServer.percentUsed
    }
}

enum TesterText {
    static let codeTitle = "Turn on Sous"
    static let codeSubtitle = "Type the tester code from your invite. It turns on photo scans, chat with Sous and new dinner ideas."
    static let codeLabel = "Tester code"
    static let codePlaceholder = "kb-maple-7rq4"
    static let next = "Continue"
    static let notNow = "Not now"
    static let refused = "That code isn\u{2019}t active. Check it against your invite."
    static let unreachable = "Couldn\u{2019}t check the code. Check your connection and try again."
    static let notSaved = "Couldn\u{2019}t save the code on this iPhone. Try again."

    static let agreeTitle = "What Sous sends"
    static func agreeSubtitle(_ who: String) -> String {
        "Sous\u{2019}s answers come from \(who)\u{2019}s AI. When you scan, chat or ask for ideas, the app sends \(who), through our server:"
    }
    static let sent = [
        "The photos you scan and what you type",
        "What\u{2019}s in your kitchen, on your plan and on your list",
        "How your household eats: diets, allergies, and who\u{2019}s an adult or a child. Names are left out.",
        "Your stores and area, when you check prices",
    ]
    static let after = "AI can be wrong, so check labels yourself for allergies. You can turn this off any time in Settings, and the cookbook, kitchen, plan and lists keep working."
    static let privacy = "Read the privacy page"
    static let agree = "Agree and continue"

    static let settingsHead = "Sous"
    static let enterCode = "Enter your tester code"
    static let fullScans = "Full scans"
    static let quickScans = "Quick scans"
    static func left(_ count: Int) -> String { "\(max(count, 0)) left" }
    static let usedUp = "When your scans run out, you can still type food in. When the whole share is used, the cookbook, kitchen, plan and lists keep working."
    static let tellUs = "Tell us what you think"
    static let share = "Your share of the test"
    static let answeredBy = "Answers by"
    static let turnOff = "Turn off AI"
    static let turnOffTitle = "Turn off AI?"
    static let turnOffDetail = "Nothing more is sent. You can turn it on again with your code."
    static func used(_ percent: Int) -> String { "\(percent)% used" }

    /// "Anthropic", "Anthropic and OpenAI".
    static func names(_ list: [String]) -> String { list.joined(separator: " and ") }
}
