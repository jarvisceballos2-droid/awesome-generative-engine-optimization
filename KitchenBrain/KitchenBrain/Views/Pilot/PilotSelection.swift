// PilotSelection.swift
// Kitchen Brain, direction "Pilot": the one selected treatment, the check, the choice card, the vote card and the
// emoji float (design-system.md 3.7, 3.8, 3.9, 2.5, 2.9). Package V0b. `.pilotRing` and `.pilotLit` are V0a's
// (PilotTheme.swift), so they are not declared here.
//
//     ChoiceCard("Vegetarian", detail: "No meat or fish", isSelected: style == .vegetarian) { style = .vegetarian }
//     VoteCard(title: o.dish.title, note: o.note, media: .tile(motif), voters: others, me: me,
//              isMine: myVote == o.id, burst: ["🤤", dishEmoji, reaction ?? "😋"]) { vote(o.id) }

import SwiftUI

// MARK: - 3.7 Selected and the check

extension View {
    /// When on: canvas fill instead of `rest`, a 2 pt ink ring outside, the .selected shadow. When off: the `rest`
    /// fill with the Increase Contrast hair border (3.7). Put it on a view that has no fill of its own. The fill and
    /// the shadow are one shape in both states, so they ride the caller's animation (`select`) instead of swapping.
    ///
    /// Yolk: off is the white card (hair ring, e1; `rest` surface 2 reads as pressed and shades to surface), on is the
    /// yolk face with the 1 pt ink ring and the 2 pt yolk-deep lip (yolk.css `.sel`).
    @ViewBuilder
    func pilotSelected(_ on: Bool, cornerRadius r: CGFloat = PilotRadius.card, rest: Color = PilotColor.surface) -> some View {
        if KBDesign.isYolk {
            if on {
                self.yolkSelected(true, cornerRadius: r)
            } else {
                self.yolkCard(cornerRadius: r, pressed: rest == PilotColor.surface2)
            }
        } else {
            pilotSelectedPilot(on, cornerRadius: r, rest: rest)
        }
    }

    private func pilotSelectedPilot(_ on: Bool, cornerRadius r: CGFloat, rest: Color) -> some View {
        self
            .background {
                PilotSurface(shape: AnyShape(PilotRadius.shape(r)), color: on ? PilotColor.selectedFill : rest,
                             outlined: !on)
                    .pilotShadowLayer(.selected, amount: on ? 1 : 0)
            }
            .pilotRing(on, cornerRadius: r)
    }
}

/// A 24 pt ink circle, a 2 pt canvas ring outside it, a white check (bold 12 in a 16 box). It sits at top 10,
/// trailing 10 inside a selected card.
struct SelectionCheck: View {
    var body: some View {
        ZStack {
            if KBDesign.isYolk {
                // Yolk: an ink disc on the yolk face, the check in yolk (no canvas halo; it would read as a hole).
                Circle().fill(YolkPalette.ink).frame(width: 24, height: 24)
                PilotSymbol(.check).foregroundStyle(YolkPalette.yolk)
            } else {
                Circle().fill(PilotColor.canvas).frame(width: 28, height: 28)
                Circle().fill(PilotColor.ink).frame(width: 24, height: 24)
                PilotSymbol(.check).foregroundStyle(PilotColor.onInk)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

// MARK: - 3.8 Choice card (04 eating style)

/// Half the grid width, min height 68, padding 12 14 12 16, radius 16, surface; title 600 17/22, the meta at +2.
/// Pressed: surface 2. Selected: `.pilotSelected(true)` and the check (pops at 40 ms); the height does not change.
struct ChoiceCard: View {
    let title: String
    let detail: String
    let isSelected: Bool
    let action: () -> Void

    init(_ title: String, detail: String, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.isSelected = isSelected
        self.action = action
    }

    @State private var appeared = false
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var full: Bool { PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .padding(.trailing, isSelected ? 24 : 0)
                Text(detail)
                    .pilotText(.meta)
                    .foregroundStyle(isSelected && KBDesign.isYolk ? YolkPalette.onYolkDetail : PilotColor.ink2)
            }
            .frame(maxWidth: .infinity, minHeight: 68 - 24, alignment: .topLeading)
            .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 14))
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    SelectionCheck()
                        .pilotPopIn(PilotMotion.checkPop, delay: 0.04, play: full && appeared)
                        .padding(10)
                        .transition(.pilotPop(full: full, effectsOn: effectsOn))
                }
            }
        }
        .buttonStyle(ChoiceCardStyle(isSelected: isSelected))
        .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion), value: isSelected)
        .onAppear { appeared = true }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(trigger: isSelected) { _, new in new ? Effects.feedback(.selection) : nil }
    }
}

private struct ChoiceCardStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .pilotSelected(isSelected, rest: configuration.isPressed ? PilotColor.surface2 : PilotColor.surface)
            .contentShape(PilotRadius.shape(PilotRadius.card))
    }
}

// MARK: - 3.9 Vote card (06b)

/// The 06b dish card. At rest: full width, min height 88, the photo or tile 72 x 72 at (8, 8), title, then a note row
/// with the other voters' pills. Mine: it morphs into the one selected card (2.5): taller, canvas, ringed, the media
/// full bleed on the leading side, my pill at 1.2 with "+1", the check, and three emoji rising out of my row.
struct VoteCard: View {
    let title: String
    let note: String
    let media: DishMedia
    let voters: [PersonRef]          // everyone else who voted for this dish, in vote order
    let me: PersonRef
    let isMine: Bool
    let burst: [String]              // [🤤, the dish's emoji, my reaction ?? 😋] (2.5)
    /// What a photo fades in over: the dish's tint ground.
    var placeholder: Color = PilotColor.surface
    let action: () -> Void

    @State private var restColumn: CGFloat = 54      // measured text columns: 22 + 4 + 28 for one line at rest
    @State private var mineColumn: CGFloat = 84      // 22 + 4 + 20 + 10 + 28 for one line, bare note row
    @State private var taps = 0
    @State private var burstBeat = 0
    @State private var appeared = false
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var full: Bool { PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) }
    private var h0: CGFloat { VoteCardGeometry.restHeight(column: restColumn) }
    private var h1: CGFloat { VoteCardGeometry.selectedHeight(column: mineColumn) }
    private var rowWait: TimeInterval { PilotMotion.rowWait(selectedHeight: h1) }

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            VoteCardMorph(p: isMine ? 1 : 0, h0: h0, h1: h1, media: media, placeholder: placeholder,
                          lifted: effectsOn, full: full) {
                column(mine: isMine)
            } decoration: {
                decoration
            }
        }
        .buttonStyle(SqueezeOnPressStyle())
        .animation(morphAnimation, value: isMine)
        .background(measure)
        .onAppear { appeared = true }
        .onChange(of: isMine) { _, mine in if mine && full { burstBeat += 1 } }
        // One .light per tap: vote, take back, or move my vote here (2.5, 2.11).
        .sensoryFeedback(trigger: taps) { _, _ in Effects.feedback(.light) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityValue(isMine ? Text("Your vote") : Text(""))
        .accessibilityAddTraits(isMine ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(isMine ? Text("Double-tap to take back your vote.") : Text("Double-tap to vote."))
    }

    private var morphAnimation: Animation? {
        PilotMotion.gated(isMine ? PilotMotion.select : PilotMotion.deselect, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    /// One column for both states (the frame around it morphs): title, the note row (note leading, the other voters'
    /// pills trailing, gap 6), and when it is mine my row at +10.
    private func column(mine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .pilotText(.label)
                .foregroundStyle(PilotColor.ink)
                .lineLimit(2)
                .padding(.trailing, mine ? 24 : 0)
            noteRow(mine: mine)
                .padding(.top, 4)
            if mine {
                mineRow
                    .padding(.top, 10)
                    .transition(.pilotPop(full: full, effectsOn: effectsOn))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func noteRow(mine: Bool) -> some View {
        HStack(spacing: 8) {
            Text(note)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .lineLimit(2)
            Spacer(minLength: 0)
            if !voters.isEmpty {
                HStack(spacing: 6) {
                    ForEach(voters) { v in
                        WhoPill(name: v.name, tint: v.tint)
                            .pilotPopIn(PilotMotion.joinPop, play: full && appeared)    // a live vote joins (2.9)
                            .transition(.pilotPop(full: full, effectsOn: effectsOn))
                    }
                }
            }
        }
        .frame(minHeight: voters.isEmpty && mine ? 20 : 28)
    }

    /// My pill (1.2 from the leading edge, .pillPop shadow; Effects off: 1.0, no shadow), then "+1".
    private var mineRow: some View {
        PlusOneLayout(pillScale: effectsOn ? 1.2 : 1) {
            WhoPill(name: me.name, tint: me.tint)
                .background {
                    if effectsOn { Color.clear.pilotShadow(.pillPop, in: Capsule(), fill: me.tint.tint) }
                }
                .pilotPopIn(myPillPop, delay: 0.06 + rowWait, anchor: .leading, play: full && appeared)
            Text("+1")
                .pilotText(.tag)
                .monospacedDigit()
                .foregroundStyle(PilotColor.ink)
                .pilotRiseIn(distance: 6, duration: 0.22, delay: 0.14 + rowWait, play: full && appeared)
        }
        .frame(minHeight: 28)
    }

    private var myPillPop: PilotMotion.Pop {
        var pop = PilotMotion.namePop
        if !effectsOn { pop.to = 1 }
        return pop
    }

    /// The check at (10, 10) and the emoji, inside the card's clip.
    private var decoration: some View {
        ZStack(alignment: .topTrailing) {
            if isMine {
                SelectionCheck()
                    .pilotPopIn(PilotMotion.checkPop, delay: 0.04, play: full && appeared)
                    .padding(10)
                    .transition(.pilotPop(full: full, effectsOn: effectsOn))
            }
            if isMine && burstBeat > 0 {
                burstLayer.id(burstBeat)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }

    /// Three emoji rising out of my row at 200, 260 and 320 ms + the row wait (2.5).
    private var burstLayer: some View {
        GeometryReader { geo in
            let spots = VoteCardGeometry.emojiSpots(width: geo.size.width, selectedHeight: h1)
            ForEach(0..<min(spots.count, burst.count), id: \.self) { i in
                EmojiFloat(emoji: burst[i], dx: spots[i].dx, rotation: spots[i].turn, rise: 16,
                           delay: 0.2 + 0.06 * Double(i) + rowWait)
                    .position(x: spots[i].x + 12, y: spots[i].y + 14)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Both column heights, laid out off-screen at the card's width (2.5), so h0 and h1 are known before the tap.
    private var measure: some View {
        ZStack(alignment: .topLeading) {
            column(mine: false)
                .padding(.leading, 92)
                .padding(.trailing, 16)
                .fixedSize(horizontal: false, vertical: true)
                .background(VoteColumnReader { restColumn = $0 })
            column(mine: true)
                .padding(.leading, 128)
                .padding(.trailing, 16)
                .fixedSize(horizontal: false, vertical: true)
                .background(VoteColumnReader { mineColumn = $0 })
        }
        .hidden()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// "Bandeja paisa. Steak, chorizo and pork belly. Mateo voted."
    private var accessibilityText: String {
        var parts = [pilotSentence(title), pilotSentence(note)]
        if !voters.isEmpty {
            parts.append(ListFormatter.localizedString(byJoining: voters.map(\.name)) + " voted.")
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// Reports a measured column's height.
private struct VoteColumnReader: View {
    let changed: (CGFloat) -> Void

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { changed(geo.size.height) }
                .onChange(of: geo.size.height) { _, h in changed(h) }
        }
    }
}

/// Places my pill at the leading edge and "+1" 22 pt after the pill's unscaled trailing edge (the row gap 8 + 14),
/// or 8 pt after the scaled pill if that is further (a long name at 1.2). Both are vertically centred (2.5).
private struct PlusOneLayout: Layout {
    var pillScale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let pill = subviews[0].sizeThatFits(.unspecified)
        let plus = subviews[1].sizeThatFits(.unspecified)
        let x = VoteCardGeometry.plusOneX(pillWidth: pill.width, pillScale: pillScale)
        return CGSize(width: x + plus.width, height: max(pill.height, plus.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let pill = subviews[0].sizeThatFits(.unspecified)
        let plus = subviews[1].sizeThatFits(.unspecified)
        let x = VoteCardGeometry.plusOneX(pillWidth: pill.width, pillScale: pillScale)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(pill))
        subviews[1].place(at: CGPoint(x: bounds.minX + x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(plus))
    }
}

/// The card frame that grows from h0 to h1 as p goes 0 -> 1 (2.5). Every number comes from p, so all of it rides the
/// same spring. Only the inside is clipped: the ring and the shadow sit outside the card's shape.
private struct VoteCardMorph<Column: View, Decoration: View>: View, Animatable {
    var p: Double
    let h0: CGFloat
    let h1: CGFloat
    let media: DishMedia
    let placeholder: Color
    let lifted: Bool                          // Effects on: the selected shadow
    let full: Bool
    @ViewBuilder let column: () -> Column
    @ViewBuilder let decoration: () -> Decoration
    @Environment(\.pilotPressed) private var pressed

    nonisolated var animatableData: Double {
        get { p }
        set { p = newValue }
    }

    var body: some View {
        let g = VoteCardGeometry(p: CGFloat(p), h0: h0, h1: h1)
        let c = g.amount
        let shape = PilotRadius.shape(PilotRadius.card)
        let corners = RectangleCornerRadii(topLeading: g.leadingCorner, bottomLeading: g.leadingCorner,
                                           bottomTrailing: g.trailingCorner, topTrailing: g.trailingCorner)
        ZStack(alignment: .topLeading) {
            PilotSurface(shape: AnyShape(shape), color: pressed && !full && c == 0 ? PilotColor.surface2 : PilotColor.surface)
            shape.fill(PilotColor.selectedFill).opacity(c)                   // #F5F5F5 -> #FFFFFF, linear in p
            DishMediaView(media, corners: corners, placeholder: placeholder)
                .frame(width: g.mediaSize.width, height: g.mediaSize.height)
                .offset(x: g.mediaInset, y: g.mediaInset)
            column()
                .padding(.leading, g.textLeading)
                .padding(.trailing, 16)
                .padding(.top, g.textTop)
            decoration()
        }
        .frame(height: g.height, alignment: .top)
        .clipShape(shape)
        .background {
            if lifted && c > 0 {
                shape.fill(PilotColor.selectedFill).pilotShadowLayer(.selected, amount: c)
            }
        }
        .overlay {
            if c > 0 {
                PilotRadius.shape(PilotRadius.card + 1)
                    .stroke(PilotColor.ink, lineWidth: PilotLine.ring)
                    .padding(-1)
                    .opacity(c)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(shape)
    }
}

/// The vote card's numbers (2.5, 3.9). Foundation only, so they are unit-tested on Linux.
struct VoteCardGeometry {
    /// The morph value: 0 at rest, 1 selected.
    let p: CGFloat
    let h0: CGFloat
    let h1: CGFloat

    /// h0 = max(88, 17 + rest column + 17).
    static func restHeight(column: CGFloat) -> CGFloat { max(88, 17 + column + 17) }
    /// h1 = max(112, 14 + selected column + 14).
    static func selectedHeight(column: CGFloat) -> CGFloat { max(112, 14 + column + 14) }

    /// p clamped to 0...1, for fills, the ring and the shadow.
    var amount: Double { Double(min(1, max(0, p))) }
    var height: CGFloat { h0 + (h1 - h0) * p }
    /// 72 x 72 at rest, 112 x h1 selected.
    var mediaSize: CGSize { CGSize(width: 72 + 40 * p, height: 72 + (h1 - 72) * p) }
    /// x and y 8 at rest, 0 selected.
    var mediaInset: CGFloat { 8 * (1 - p) }
    /// Corners 8, 8, 8, 8 at rest; 16 leading and 0 trailing selected.
    var leadingCorner: CGFloat { 8 + 8 * p }
    var trailingCorner: CGFloat { max(0, 8 - 8 * p) }
    /// The text column origin: x 92, y 17 at rest; x 128, y 14 selected.
    var textLeading: CGFloat { 92 + 36 * p }
    var textTop: CGFloat { 17 - 3 * p }

    /// "+1" sits 22 pt after the pill's unscaled trailing edge, or 8 pt after the scaled pill if that is further.
    static func plusOneX(pillWidth w: CGFloat, pillScale: CGFloat) -> CGFloat { max(w + 22, w * pillScale + 8) }

    /// Where the three emoji start (2.5): my row is the column's last line, so its top is h1 - 14 - 28.
    static func emojiSpots(width w: CGFloat, selectedHeight h1: CGFloat) -> [(x: CGFloat, y: CGFloat, dx: CGFloat, turn: Double)] {
        let rowTop = h1 - 14 - 28
        return [(w - 105, rowTop + 6, -6, -10), (w - 71, rowTop + 4, 4, 12), (w - 41, rowTop + 14, 8, -6)]
    }
}

// MARK: - The emoji float

/// One emoji rising and fading: 600 ms on PilotMotion.float, keyframes at q = 0, 0.2, 0.55, 1 (2.5). Decorative.
struct EmojiFloat: View {
    let emoji: String
    let dx: CGFloat
    let rotation: Double
    let rise: CGFloat
    let delay: TimeInterval
    @ScaledMetric private var size: CGFloat
    @State private var q: Double = 0

    init(emoji: String, size: CGFloat = 24, dx: CGFloat, rotation: Double, rise: CGFloat, delay: TimeInterval) {
        self.emoji = emoji
        self.dx = dx
        self.rotation = rotation
        self.rise = rise
        self.delay = delay
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        Text(emoji)
            .font(.system(size: size))
            .modifier(EmojiFloatEffect(q: q, dx: dx, rotation: rotation, rise: rise))
            .onAppear { withAnimation(PilotMotion.float.delay(max(0, delay))) { q = 1 } }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct EmojiFloatEffect: ViewModifier, Animatable {
    var q: Double
    let dx: CGFloat
    let rotation: Double
    let rise: CGFloat

    nonisolated var animatableData: Double {
        get { q }
        set { q = newValue }
    }

    func body(content: Content) -> some View {
        let k = EmojiFloatKeys.sample(q)
        return content
            .opacity(k.opacity)
            .scaleEffect(CGFloat(k.scale))
            .rotationEffect(.degrees(rotation * k.turn))
            .offset(x: dx * CGFloat(k.drift), y: -rise * CGFloat(k.lift))
    }
}

/// The emoji float's piecewise-linear table (2.5): q, opacity, share of dx, share of the rise, scale, share of the turn.
/// Foundation only, so it is unit-tested on Linux.
enum EmojiFloatKeys {
    struct Key: Equatable {
        var q: Double
        var opacity: Double
        var drift: Double
        var lift: Double
        var scale: Double
        var turn: Double
    }

    static let keys: [Key] = [
        Key(q: 0.00, opacity: 0, drift: 0.00, lift: 0.000, scale: 0.70, turn: 0.0),
        Key(q: 0.20, opacity: 1, drift: 0.25, lift: 0.250, scale: 1.06, turn: 0.4),
        Key(q: 0.55, opacity: 1, drift: 0.60, lift: 0.625, scale: 1.00, turn: 0.8),
        Key(q: 1.00, opacity: 0, drift: 1.00, lift: 1.000, scale: 0.94, turn: 1.0),
    ]

    static func sample(_ q: Double) -> Key {
        let t = min(1, max(0, q))
        for i in 1..<keys.count where t <= keys[i].q {
            let a = keys[i - 1], b = keys[i]
            let u = (t - a.q) / (b.q - a.q)
            func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * u }
            return Key(q: t, opacity: mix(a.opacity, b.opacity), drift: mix(a.drift, b.drift), lift: mix(a.lift, b.lift),
                       scale: mix(a.scale, b.scale), turn: mix(a.turn, b.turn))
        }
        return keys[keys.count - 1]
    }
}
