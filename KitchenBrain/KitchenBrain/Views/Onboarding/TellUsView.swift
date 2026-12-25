// TellUsView.swift
// Kitchen Brain for testers: what's missing, wrong, liked or disliked, in their own words. One note at a time, sent to
// the app's own server with the tester's code (KitchenServer.sendNote). Opened from Sous's first screen and Settings.
// Also the camera's choice between a full and a quick scan, with how many of each are left.

import SwiftUI

struct TellUsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kind: KitchenServer.NoteKind
    @State private var text: String
    @State private var sending = false
    @State private var sent = false
    @State private var problem: String?
    @FocusState private var typing: Bool

    init(kind: KitchenServer.NoteKind = .missing, text: String = "") {
        _kind = State(initialValue: kind)
        _text = State(initialValue: text)
    }

    private var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SetupHeading(title: TellUsText.title, subtitle: TellUsText.subtitle)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: PilotSpace.s), GridItem(.flexible())],
                          alignment: .leading, spacing: PilotSpace.s) {
                    ForEach(KitchenServer.NoteKind.allCases) { choice in
                        PilotChip(TellUsText.name(choice), isOn: kind == choice) {
                            kind = choice
                            sent = false
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.xl)
                SettingsFieldBox {
                    TextField(TellUsText.name(kind), text: $text,
                              prompt: Text(TellUsText.example(kind)).foregroundStyle(PilotColor.ink2), axis: .vertical)
                        .lineLimit(4...10)
                        .focused($typing)
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.l)
                if let line = problem ?? (sent ? TellUsText.thanks : nil) {
                    Text(line)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.top, PilotSpace.m)
                }
            }
            .padding(.top, PilotSpace.xxl)
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedFooter {
                VStack(spacing: PilotSpace.s) {
                    Button(TellUsText.send, action: send)
                        .buttonStyle(.pilotKey(loading: sending))
                        .disabled(words.isEmpty || sending)
                    Button(TellUsText.done) { dismiss() }.buttonStyle(.pilotQuiet())
                }
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
    }

    private func send() {
        guard !sending, !words.isEmpty else { return }
        sending = true
        sent = false
        problem = nil
        typing = false
        let (chosen, note) = (kind, words)
        Task {
            let arrived = await KitchenServer.sendNote(chosen, note)
            sending = false
            sent = arrived
            if arrived {
                text = ""
                Effects.play(.success)
            } else {
                problem = TellUsText.failed
            }
            AccessibilityNotification.Announcement(arrived ? TellUsText.thanks : TellUsText.failed).post()
        }
    }
}

/// Sous's first screen: one quiet line that opens `TellUsView`.
struct TellUsButton: View {
    @State private var showing = false

    var body: some View {
        Button(TesterText.tellUs) { showing = true }
            .buttonStyle(.pilotQuiet())
            .padding(.leading, -12)
            .sheet(isPresented: $showing) { TellUsView().pilotSheet() }
    }
}

/// On the camera, above "Read N photos": a full or a quick scan, each with how many are left.
struct ScanKindPicker: View {
    @AppStorage(KitchenServer.fullLeftKey) private var fullLeft = 0
    @AppStorage(KitchenServer.quickLeftKey) private var quickLeft = 0
    @AppStorage(KitchenServer.kindKey) private var picked = KitchenServer.ScanKind.full.rawValue

    private var kind: KitchenServer.ScanKind {
        fullLeft > 0 ? KitchenServer.ScanKind(rawValue: picked) ?? .full : .quick
    }

    var body: some View {
        VStack(spacing: PilotSpace.s) {
            HStack(spacing: PilotSpace.s) {
                choice(.full, TesterText.fullChoice(fullLeft)).disabled(fullLeft <= 0).opacity(fullLeft <= 0 ? 0.5 : 1)
                choice(.quick, TesterText.quickChoice(quickLeft))
            }
            Text(kind == .full ? TesterText.fullDetail : TesterText.quickDetail)
                .pilotText(.meta)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(PilotColor.onInk)
        .padding(.horizontal, PilotLayout.margin)
    }

    private func choice(_ option: KitchenServer.ScanKind, _ title: String) -> some View {
        let on = option == kind
        return Button { picked = option.rawValue } label: {
            Text(title)
                .pilotText(.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(on ? Color.black : PilotColor.onInk)
                .padding(.horizontal, PilotSpace.m)
                .frame(maxWidth: .infinity, minHeight: PilotLayout.minTarget)
                .background { Capsule().fill(on ? Color.white : Color.black.opacity(0.45)) }
                .overlay { Capsule().strokeBorder(Color.white.opacity(on ? 0 : 0.6), lineWidth: 1) }
                .contentShape(Capsule())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension TesterText {
    static func fullChoice(_ left: Int) -> String { "Full, \(max(left, 0)) left" }
    static func quickChoice(_ left: Int) -> String { "Quick, \(max(left, 0)) left" }
    static let fullDetail = "Finds the most. Best for your whole kitchen."
    static let quickDetail = "For everyday updates. It can miss things."
    static let quickNote = "Quick scans can miss things. Add anything it missed below."
}

enum TellUsText {
    static let title = "Tell us what you think"
    static let subtitle = "Pick one, then say it in your own words. We see it with your tester code."
    static let send = "Send"
    static let done = "Done"
    static let thanks = "Thank you. We got it."
    static let failed = "Couldn\u{2019}t send that. Check your connection and try again."

    static func name(_ kind: KitchenServer.NoteKind) -> String {
        switch kind {
        case .missing: return "What\u{2019}s missing"
        case .wrong: return "What\u{2019}s wrong"
        case .liked: return "What I like"
        case .disliked: return "What I don\u{2019}t like"
        }
    }

    static func example(_ kind: KitchenServer.NoteKind) -> String {
        switch kind {
        case .missing: return "I wish it could\u{2026}"
        case .wrong: return "It said I had milk, but\u{2026}"
        case .liked: return "The best part is\u{2026}"
        case .disliked: return "It annoyed me when\u{2026}"
        }
    }
}
