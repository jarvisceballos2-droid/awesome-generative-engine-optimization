// PilotChips.swift
// Kitchen Brain, direction "Pilot": chips, the flow layout and the quick answers (design-system.md 3.3, 3.10, 2.6,
// 2.9). Package V0b.
//
//     PilotFlowLayout { ForEach(stages) { s in PilotChip(s.title, isOn: stage == s) { stage = s } } }
//     PilotChip("Mushrooms", kind: .removable) { remove(.mushrooms) }
//     PilotChip("Add", kind: .add) { addDislike() }.accessibilityLabel("Add something Lucy doesn't eat")
//     PilotFlowLayout {
//         ForEach(PollAnswer.Kind.pilotQuickAnswers, id: \.self) { kind in
//             QuickAnswerChip(kind, isOn: answer == kind) { answer = kind }
//         }
//     }

import SwiftUI

// MARK: - 3.3 Chips

struct PilotChip: View {
    enum Kind { case toggle, removable, add, addLarge, more }

    let title: String
    var kind: Kind = .toggle
    var isOn: Bool = false
    var onTint: Bool = false
    let action: () -> Void

    init(_ title: String, kind: Kind = .toggle, isOn: Bool = false, onTint: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.kind = kind
        self.isOn = isOn
        self.onTint = onTint
        self.action = action
    }

    @State private var appeared = false
    @State private var taps = 0
    @Environment(\.isEnabled) private var isEnabled
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var full: Bool { PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) }
    /// Ink chips: a toggle that is on, and a removable chip (it is only shown when on).
    private var dark: Bool { isOn || kind == .removable }

    var body: some View {
        if KBDesign.isYolk {
            yolkBody
        } else {
            pilotBody
        }
    }

    // MARK: Yolk (css/yolk.css .chip, .chip.is-on, .chip-add, .chip-more, .stage-chip)

    /// White, radius 14, a 1 pt hair ring and --e1, 500 ink words; on: the yolk face, 1 pt ink ring, 2 pt deep-yolk
    /// lip, 500 #141414 words, no check (the yolk is the mark). Add and more: a 1 pt line ring, no shadow. On a
    /// person's food colour (`onTint`): a 14% white glass with a 35% white ring and white words, radius 12.
    /// A removable chip is shown only when on, so it wears the yolk with its remove glyph.
    private var yolkBody: some View {
        let on = isOn || kind == .removable
        let r: CGFloat = onTint ? 12 : PilotRadius.small
        let words: Color = on ? YolkPalette.onYolk : (onTint ? Color.white : PilotColor.ink)
        return Button {
            taps += 1
            action()
        } label: {
            HStack(spacing: 8) {
                switch kind {
                case .add: PilotSymbol(.plus)
                case .addLarge: PilotSymbol(.plusLarge)
                default: EmptyView()
                }
                Text(title)
                    .pilotText(kind == .addLarge ? .label : .chip)
                    .lineLimit(1)
                if kind == .removable { PilotSymbol(.remove) }
                if kind == .more { PilotSymbol(.chevronForwardSmall) }
            }
            .padding(.leading, 16)
            .padding(.trailing, trailingPadding)
            .frame(minHeight: PilotLayout.minTarget)
            .foregroundStyle(words)
        }
        .buttonStyle(YolkChipStyle(on: on, onTint: onTint, quiet: kind == .add || kind == .addLarge || kind == .more,
                                   cornerRadius: r))
        .padding(.bottom, on ? 2 : 0)                           // the lip hangs 2 pt under an on chip
        .opacity(isEnabled ? 1 : 0.4)
        .animation(PilotMotion.gated(.easeOut(duration: 0.1), effectsOn: effectsOn, reduceMotion: reduceMotion), value: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(kind == .removable ? Text("Double-tap to remove.") : Text(""))
        .sensoryFeedback(trigger: taps) { _, _ in kind == .toggle ? Effects.feedback(.selection) : nil }
    }

    private var pilotBody: some View {
        Button {
            taps += 1
            action()
        } label: {
            HStack(spacing: 8) {
                leading
                Text(title)
                    .pilotText(titleStyle)
                    .lineLimit(1)
                if kind == .removable { PilotSymbol(.remove) }
                if kind == .more { PilotSymbol(.chevronForwardSmall) }
            }
            .padding(.leading, 16)
            .padding(.trailing, trailingPadding)
            .frame(minHeight: PilotLayout.minTarget)
            .foregroundStyle(dark ? PilotColor.onInk : PilotColor.ink)
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Capsule()), rest: restFill, pressed: pressedFill,
                                       outlined: !dark && !onTint))
        .opacity(isEnabled ? 1 : 0.4)
        .animation(PilotMotion.gated(.easeOut(duration: 0.1), effectsOn: effectsOn, reduceMotion: reduceMotion), value: isOn)
        .onAppear { appeared = true }
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(kind == .removable ? Text("Double-tap to remove.") : Text(""))
        // One .selection per tap: a single-select move is one tap, so one haptic (2.9).
        .sensoryFeedback(trigger: taps) { _, _ in kind == .toggle ? Effects.feedback(.selection) : nil }
    }

    /// The leading symbol: a toggle's check pops in when it turns on (checkPop, no delay) and leaves on `leave`.
    @ViewBuilder private var leading: some View {
        switch kind {
        case .toggle:
            if isOn {
                PilotSymbol(.check)
                    .pilotPopIn(PilotMotion.checkPop, play: full && appeared)
                    .transition(.pilotPop(full: full, effectsOn: effectsOn))
            }
        case .add:
            PilotSymbol(.plus)
        case .addLarge:
            PilotSymbol(.plusLarge)
        case .removable, .more:
            EmptyView()
        }
    }

    private var titleStyle: PilotTextStyle {
        if kind == .addLarge { return .label }
        return dark ? .tag : .chip
    }

    private var trailingPadding: CGFloat {
        switch kind {
        case .more: return 10
        case .addLarge: return 20
        case .toggle, .removable, .add: return 16
        }
    }

    /// Surface, or white on a person tint; ink when on.
    private var restFill: Color {
        if dark { return PilotColor.ink }
        return onTint ? PilotColor.canvas : PilotColor.surface
    }

    /// Surface 2 (#F5F5F5 on a tint); the trail colour #2E2E2E when on.
    private var pressedFill: Color {
        if dark { return PilotColor.trail }
        return onTint ? PilotColor.surface : PilotColor.surface2
    }
}

// MARK: - The flow layout

/// Wraps children left to right, rows `lineSpacing` apart, children `spacing` apart and centred in their row (chips,
/// quick answers). It takes the proposed width; a child wider than a row is narrowed to it.
struct PilotFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = Self.finite(proposal.width)
        let rows = PilotFlowRows.arrange(subviews.map { $0.sizeThatFits(.unspecified) }, maxWidth: maxWidth,
                                         spacing: spacing)
        let size = PilotFlowRows.size(of: rows, lineSpacing: lineSpacing)
        return CGSize(width: maxWidth ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = PilotFlowRows.arrange(subviews.map { $0.sizeThatFits(.unspecified) }, maxWidth: bounds.width,
                                         spacing: spacing)
        for place in PilotFlowRows.places(rows, spacing: spacing, lineSpacing: lineSpacing) {
            subviews[place.index].place(at: CGPoint(x: bounds.minX + place.frame.minX, y: bounds.minY + place.frame.minY),
                                        proposal: ProposedViewSize(place.frame.size))
        }
    }

    private static func finite(_ width: CGFloat?) -> CGFloat? {
        guard let width, width.isFinite else { return nil }
        return width
    }
}

/// The flow layout's arithmetic (Foundation only, so it is unit-tested on Linux).
enum PilotFlowRows {
    struct Row: Equatable {
        var indices: [Int] = []
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    struct Place: Equatable {
        let index: Int
        let frame: CGRect
    }

    /// Children in order, a new row whenever the next one would pass `maxWidth` (nil: one row).
    static func arrange(_ sizes: [CGSize], maxWidth: CGFloat?, spacing: CGFloat) -> [Row] {
        let limit = maxWidth ?? .infinity
        var rows: [Row] = []
        var row = Row()
        for (index, original) in sizes.enumerated() {
            var size = original
            size.width = min(size.width, limit)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if !row.indices.isEmpty && needed > limit + 0.001 {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            row.sizes.append(size)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }

    static func size(of rows: [Row], lineSpacing: CGFloat) -> CGSize {
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: rows.map(\.width).max() ?? 0, height: height)
    }

    /// Each child's frame from the layout's top leading corner.
    static func places(_ rows: [Row], spacing: CGFloat, lineSpacing: CGFloat) -> [Place] {
        var out: [Place] = []
        var y: CGFloat = 0
        for row in rows {
            var x: CGFloat = 0
            for (index, size) in zip(row.indices, row.sizes) {
                out.append(Place(index: index, frame: CGRect(x: x, y: y + (row.height - size.height) / 2,
                                                              width: size.width, height: size.height)))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
        return out
    }
}

// MARK: - 3.10 Quick answers

extension PollAnswer.Kind {
    /// The four quick answers, in the order that sits in two rows on a 393 pt phone (DECISION 3.10).
    static let pilotQuickAnswers: [PollAnswer.Kind] = [.notEating, .alreadyAte, .later, .anything]

    var pilotEmoji: String {
        switch self {
        case .notEating: return "\u{1F634}"            // 😴
        case .alreadyAte: return "\u{1F60B}"           // 😋
        case .later: return "\u{1F64F}"                // 🙏
        case .anything: return "\u{1F937}"             // 🤷
        case .dish: return "\u{1F37D}\u{FE0F}"         // 🍽️
        }
    }

    var pilotWords: String {
        switch self {
        case .notEating: return "Not hungry"
        case .alreadyAte: return "Already ate"
        case .later: return "Save me a plate"
        case .anything: return "Anything"
        case .dish: return "A dish"
        }
    }

    /// The pinned line after choosing (06b); `asker` is the person who asked. Post it as an announcement too.
    func pilotPinnedLine(asker: String) -> String {
        switch self {
        case .notEating: return "Got it. \(asker) won\u{2019}t count you in."
        case .alreadyAte: return "Got it. \(asker) knows you ate."
        case .later: return "\(asker) will save you a plate."
        case .anything: return "Got it. \(asker) counts you in."
        case .dish: return "Your vote is in."
        }
    }
}

/// 56 tall, capsule, emoji then the words. On: ink fill, white 600 words at 30 ms. Choosing one kicks its emoji and
/// floats a copy up (2.6). The emoji is decoration; the button reads the words.
struct QuickAnswerChip: View {
    let kind: PollAnswer.Kind
    let isOn: Bool
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var emojiSize: CGFloat = 22
    @State private var wordsOn: Bool
    @State private var taps = 0
    @State private var kick = 0
    @State private var copies: [Int] = []
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ kind: PollAnswer.Kind, isOn: Bool, action: @escaping () -> Void) {
        self.kind = kind
        self.isOn = isOn
        self.action = action
        _wordsOn = State(initialValue: isOn)
    }

    private var full: Bool { PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) }

    var body: some View {
        Button {
            taps += 1
            let choosing = !isOn
            action()
            if choosing && full {
                kick += 1
                floatCopy()
            }
        } label: {
            HStack(spacing: 10) {
                emoji
                Text(kind.pilotWords)
                    .pilotText(KBDesign.isYolk ? .chip : (wordsOn ? .label : .say))
                    .foregroundStyle(KBDesign.isYolk ? (wordsOn ? YolkPalette.onYolk : PilotColor.ink)
                                                     : (wordsOn ? PilotColor.onInk : PilotColor.ink))
                    .lineLimit(1)
            }
            .padding(.leading, 16)
            .padding(.trailing, 20)
            .frame(minHeight: 56)
            .background {
                if KBDesign.isYolk {
                    // Yolk .quick-chip: white, radius 28, hair ring and --e1; on: the yolk with the ink ring and lip.
                    let shape = PilotRadius.shape(28)
                    if isOn {
                        YolkSelectedFace(shape: shape)
                    } else {
                        shape.fill(PilotColor.canvas)
                            .overlay { shape.strokeBorder(PilotColor.hair, lineWidth: 1) }
                            .pilotShadow(.e1, in: shape)
                    }
                } else {
                    // Surface with the Increase Contrast hair border at rest (1.4); ink, no border, when on.
                    PilotSurface(shape: AnyShape(Capsule()), color: isOn ? PilotColor.ink : PilotColor.surface, outlined: !isOn)
                        .animation(PilotMotion.gated(.easeOut(duration: 0.1), effectsOn: effectsOn, reduceMotion: reduceMotion),
                                   value: isOn)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(LiftOnPressStyle())
        .accessibilityLabel(Text(kind.pilotWords))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .onChange(of: isOn) { _, on in switchWords(on) }
        .sensoryFeedback(trigger: taps) { _, _ in Effects.feedback(.light) }
    }

    /// The emoji, 22 pt on a 24 pt line (scales like body), with its kick and the floating copies.
    private var emoji: some View {
        Text(kind.pilotEmoji)
            .font(.system(size: emojiSize))
            .frame(height: emojiSize + 2)
            .keyframeAnimator(initialValue: KickFrame(), trigger: kick) { view, f in
                view.rotationEffect(.degrees(f.rotation)).scaleEffect(1 + f.grow).offset(y: f.rise)
            } keyframes: { _ in
                // Tilts to -14 deg, grows 30% and rises 2 pt, then settles: one spring struck at rest (2.2 "Kick").
                let k = PilotMotion.emojiKick
                KeyframeTrack(\.rotation) {
                    MoveKeyframe(0)
                    LinearKeyframe(0, duration: k.delay)
                    SpringKeyframe(0, duration: k.duration, spring: k.spring, startVelocity: k.startVelocity(forPeak: -14))
                }
                KeyframeTrack(\.grow) {
                    MoveKeyframe(0)
                    LinearKeyframe(0, duration: k.delay)
                    SpringKeyframe(0, duration: k.duration, spring: k.spring, startVelocity: k.startVelocity(forPeak: 0.30))
                }
                KeyframeTrack(\.rise) {
                    MoveKeyframe(0)
                    LinearKeyframe(0, duration: k.delay)
                    SpringKeyframe(0, duration: k.duration, spring: k.spring, startVelocity: k.startVelocity(forPeak: -2))
                }
            }
            .overlay {
                ForEach(copies, id: \.self) { _ in
                    // 22 pt scaled like body inside EmojiFloat, the same as `emojiSize`.
                    EmojiFloat(emoji: kind.pilotEmoji, size: 22, dx: -4, rotation: -12, rise: 24, delay: 0.06)
                        .offset(y: -2)
                }
            }
            .accessibilityHidden(true)
    }

    /// The words switch hard at 30 ms, so they never sit grey on grey while the fill changes (2.6). Reduce Motion
    /// with Effects on: at 60 ms of the 150 ms fade. Effects off: at once.
    private func switchWords(_ on: Bool) {
        guard effectsOn else { wordsOn = on; return }
        let wait = full ? 30 : 60
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(wait))
            wordsOn = on
        }
    }

    /// One copy of the emoji rises 24 pt and fades (600 ms after 60 ms); it is removed when done.
    private func floatCopy() {
        let id = kick
        copies.append(id)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(760))
            copies.removeAll { $0 == id }
        }
    }
}

/// The emoji kick's animated values.
private struct KickFrame {
    var rotation: Double = 0
    var grow: Double = 0
    var rise: Double = 0
}

// MARK: - Yolk chip face

/// The Yolk chip's face (rest, pressed, on), drawn by its button style so the press shades it.
struct YolkChipStyle: ButtonStyle {
    let on: Bool
    var onTint: Bool = false
    /// Add and more chips: a 1 pt line ring, no shadow.
    var quiet: Bool = false
    var cornerRadius: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        let shape = PilotRadius.shape(cornerRadius)
        return configuration.label
            .background {
                if on {
                    YolkSelectedFace(shape: shape, face: configuration.isPressed ? YolkPalette.yolkPressed : YolkPalette.yolk)
                } else if onTint {
                    shape.fill(Color.white.opacity(configuration.isPressed ? 0.24 : 0.14))
                        .overlay { shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 1) }
                } else if quiet {
                    shape.fill(configuration.isPressed ? PilotColor.surface : PilotColor.canvas)
                        .overlay { shape.strokeBorder(PilotColor.line, lineWidth: 1) }
                } else {
                    shape.fill(configuration.isPressed ? PilotColor.surface : PilotColor.canvas)
                        .overlay { shape.strokeBorder(PilotColor.hair, lineWidth: 1) }
                        .pilotShadow(.e1, in: shape)
                }
            }
            .contentShape(shape)
    }
}
