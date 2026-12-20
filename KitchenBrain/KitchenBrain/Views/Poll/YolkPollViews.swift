// YolkPollViews.swift
// Kitchen Brain, design Yolk: the dinner poll's own pieces (kbweb css/yolk.css "the poll", shots yolk-05-poll,
// 34-poll-open, 35-vote, 37-poll-closed). The poll screens branch to these under `KBDesign.isYolk`; Pilot keeps
// PollResultRow, PlatesLine, VoteCard and QuickAnswerChip as they are.
//
//     YolkPollResultRow(title:media:voters:count:emphasis:noVotesText:placeholder:)   06, x5 and x2's option rows
//     YolkPlateMarks(total: 3, saved: 1)                                             the ink plates (saved: a ring)
//     YolkPollAskedLine(name: "Mom", tint: tint)                                     "[Mom] asked" over the title
//     YolkPollCallFooter(...)                                                        06's verdict and x2's keys
//     YolkPollPassFooter(...)                                                        x5: "Waiting on", "Pass to Sam"
//     YolkVoteCard / YolkQuickTile / YolkAskingBar / YolkTurn                        06b on the person's colour
//
// Rules (identity): yolk marks only the pick; lips only on keys and on what is selected; cards are white with a
// hairline and one soft shadow; words on the yolk are #141414.

import SwiftUI

// MARK: - The option row (06, x5, x2)

/// yolk.css .result-row: a white card, radius 20, the 1 pt hair ring and --e1, padding 8 16 8 8, the dish 72 (radius
/// 14), the title 700, the voters as who pills or "No votes" in ink 2, the count 800 28 at the end.
/// `.pick`: the faint yolk wash with the ink ring and the 2 pt yolk-deep lip. `.winner`: the yolk face, ring and lip,
/// --e2, 4 pt up. `.dimmed`: 55%. The same motion and VoiceOver as PollResultRow.
struct YolkPollResultRow: View {
    let title: String
    let media: DishMedia
    let voters: [PersonRef]
    let count: Int
    var emphasis: PollResultRow.Emphasis = .none
    var noVotesText: String = "No votes"
    var placeholder: Color = PilotColor.surface

    @State private var zoomed = false
    @State private var growToken = 0
    @State private var appeared = false
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var full: Bool { PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) }

    var body: some View {
        let winner: Bool = emphasis == .winner
        let lifted: Bool = winner && effectsOn
        HStack(spacing: 16) {
            DishMediaView(media, cornerRadius: 14, zoom: zoomed ? 1.08 : 1, placeholder: placeholder)
                .frame(width: 72, height: 72)
                .clipShape(PilotRadius.shape(14))
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .pilotText(.label)
                    .foregroundStyle(onYolk ? YolkPalette.onYolk : PilotColor.ink)
                    .lineLimit(2)
                voterLine
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            countText
        }
        .padding(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 20))
        .frame(minHeight: 88)
        .background { face }
        .offset(y: lifted ? -4 : 0)
        .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion), value: emphasis)
        .opacity(emphasis == .dimmed ? 0.55 : 1)
        .animation(PilotMotion.fade, value: emphasis == .dimmed)
        .onAppear {
            appeared = true
            zoomed = winner && full
        }
        .onChange(of: emphasis) { _, e in grow(e == .winner) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    private var onYolk: Bool { emphasis == .pick || emphasis == .winner }

    @ViewBuilder private var face: some View {
        let shape = PilotRadius.shape(20)
        switch emphasis {
        case .winner:
            YolkSelectedFace(shape: shape)
                .pilotShadow(.e2, in: shape, fill: YolkPalette.yolk)
        case .pick:
            YolkSelectedFace(shape: shape, face: YolkPalette.yolkWash)
                .pilotShadow(.e1, in: shape)
        case .none, .dimmed:
            shape.fill(PilotColor.canvas)
                .overlay { shape.strokeBorder(PilotColor.hair, lineWidth: 1) }
                .pilotShadow(.e1, in: shape)
        }
    }

    @ViewBuilder private var voterLine: some View {
        if voters.isEmpty {
            Text(noVotesText).pilotText(.meta).foregroundStyle(PilotColor.ink2)
        } else {
            PilotFlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(voters) { v in
                    WhoPill(name: v.name, tint: v.tint)
                        .pilotPopIn(PilotMotion.joinPop, play: full && appeared)
                        .transition(.pilotPop(full: full, effectsOn: effectsOn))
                }
            }
            .padding(.leading, 1.25)                     // the pills' canvas halo stays inside the row
        }
    }

    private var countText: some View {
        let transition: ContentTransition = full ? ContentTransition.numericText(value: Double(count)) : ContentTransition.identity
        return Text("\(count)")
            .pilotText(.count)
            .foregroundStyle(onYolk ? YolkPalette.onYolk : PilotColor.ink)
            .contentTransition(transition)
            .animation(full ? PilotMotion.select : nil, value: count)
    }

    /// 360 ms after the close the winning photo grows to 1.08; reopening springs it back (as PollResultRow).
    private func grow(_ on: Bool) {
        growToken += 1
        let token = growToken
        if on && full {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(360))
                guard token == growToken else { return }
                withAnimation(PilotMotion.photoGrow) { zoomed = true }
            }
        } else if zoomed {
            withAnimation(full ? .spring(duration: 0.3, bounce: 0) : nil) { zoomed = false }
        }
    }

    private var accessibilityText: String {
        let votes = count == 0 ? noVotesText : (count == 1 ? "1 vote" : "\(count) votes")
        let who = voters.isEmpty ? "" : ": " + ListFormatter.localizedString(byJoining: voters.map(\.name))
        let tail = emphasis == .pick ? " My pick." : (emphasis == .winner ? " Chosen." : "")
        return "\(pilotSentence(title)) \(votes)\(who).\(tail)"
    }
}

// MARK: - Plates

/// yolk.css .plate-marks: a 20 pt ink disc per plate, 4 apart; a saved plate is an ink ring. They pop in one by one
/// on the close (120 + 60 x index ms) with full motion.
struct YolkPlateMarks: View {
    let total: Int
    var saved: Int = 0
    /// False while the close holds them empty for a frame, so they pop in on their beat.
    var shown: Bool = true

    @State private var appeared = false
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let full = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
        let rings = min(max(0, saved), max(0, total))
        HStack(spacing: 4) {
            ForEach(0..<max(0, total), id: \.self) { i in
                mark(ring: i >= total - rings)
                    .opacity(shown ? 1 : 0)
                    .pilotPopIn(PilotMotion.platePop, delay: 0.12 + 0.06 * Double(i), play: full && appeared && shown)
            }
        }
        .onAppear { appeared = true }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func mark(ring: Bool) -> some View {
        if ring {
            Circle().strokeBorder(PilotColor.ink, lineWidth: 2).frame(width: 20, height: 20)
        } else {
            Circle().fill(PilotColor.ink).frame(width: 20, height: 20)
        }
    }
}

/// The plates line in Yolk: the marks first, then the words (body ink), 10 apart (yolk-05-poll's footer). One element.
struct YolkPlatesLine: View {
    let text: String
    let total: Int
    var saved: Int = 0
    var shown: Bool = true

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 10) {
            if total > 0 {
                YolkPlateMarks(total: total, saved: saved, shown: shown)
            }
            Text(text)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(text))
    }
}

// MARK: - "Mom asked"

/// The asker over the poll's title (yolk-05-poll): their who pill, then "asked" in ink 2, 12 apart.
struct YolkPollAskedLine: View {
    let name: String
    let tint: PersonTint

    var body: some View {
        HStack(spacing: 12) {
            WhoPill(name: name, tint: tint)
            Text("asked").pilotText(.body).foregroundStyle(PilotColor.ink2)
        }
        .padding(.leading, 1.25)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(name) asked"))
    }
}

// MARK: - Footers

/// 06's footer in Yolk (yolk-05-poll): the verdict ("I’d cook chicken karahi.", head 800), its reason in ink 2, the
/// plates (ink marks and words), then the decision key ("Close poll and cook", the Yolk Key with the yolk dot).
/// x2 (37-poll-closed): the seated key ("Cooking. Ready at 7:35 PM"), then "Open the recipe" as the secondary key.
/// The decision key is one `PilotSlider` in one place across the close, so it seats in place.
struct YolkPollCallFooter: View {
    let head: String
    let meta: String
    let platesText: String
    let plates: Int
    let saved: Int
    let restLabel: String
    let seatedLabel: String
    let closed: Bool
    let enabled: Bool
    let onSeat: () -> Void
    /// x2's "Open the recipe"; nil hides it.
    var onOpenRecipe: (() -> Void)? = nil

    var body: some View {
        PinnedFooter(lead: closed ? .control : .headLine) {
            VStack(alignment: .leading, spacing: 0) {
                if !closed {
                    verdict
                        .padding(.bottom, PilotSpace.m)
                        .transition(AnyTransition.opacity.animation(PilotMotion.fade))
                }
                PilotSlider(restLabel, seatedLabel: seatedLabel, isSeated: .constant(closed), seatFeedback: .success,
                            onSeat: onSeat)
                    .disabled(!enabled)
                if closed, let onOpenRecipe {
                    Button("Open the recipe", action: onOpenRecipe)
                        .buttonStyle(.pilotSecondary)
                        .padding(.top, PilotSpace.m)
                        .transition(AnyTransition.opacity.animation(PilotMotion.fade))
                }
            }
        }
    }

    private var verdict: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(head)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !meta.isEmpty {
                Text(meta)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.xs)
            }
            YolkPlatesLine(text: platesText, total: plates, saved: saved)
                .padding(.top, PilotSpace.s10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// x5's footer in Yolk (34-poll-open): "Waiting on" (700) with the waiting people as pills on its line (a pill opens
/// the 5.4 sheet for them), "Pass to Sam" (the Yolk Key) 14 below, then "Everyone votes on this phone, or answers your
/// text." centred in ink 2 under the key.
struct YolkPollPassFooter: View {
    let poll: DinnerPoll
    let look: PollLook
    let onTap: (UUID) -> Void
    let onPass: (UUID) -> Void

    var body: some View {
        let waiting: [UUID] = poll.status == .open ? PollVoteRules.waiting(poll) : []
        PinnedFooter(lead: .metaLine) {
            VStack(spacing: PilotSpace.m) {
                if !waiting.isEmpty {
                    HStack(alignment: .center, spacing: PilotSpace.l) {
                        Text("Waiting on")
                            .pilotText(.label)
                            .foregroundStyle(PilotColor.ink)
                            .accessibilityAddTraits(.isHeader)
                        PollWaitingPills(ids: waiting, look: look, onTap: onTap)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if poll.status == .open, let first = PollVoteRules.firstVoter(poll) {
                    Button("Pass to \(look.name(first))") { onPass(first) }
                        .buttonStyle(.pilotKey)
                }
                Text("Everyone votes on this phone, or answers your text.")
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - 06b: the turn

/// On a person's turn the vote sheet takes their food colour (yolk.css .vote-sheet --turn): white words, white cards.
enum YolkTurn {
    /// The page's ground for `tint`: the person's food colour (the cook, Ink, is #141414).
    static func ground(_ tint: PersonTint) -> Color {
        Color(uiColor: UIColor(pilotHex: tint.yolkFoodHex))
    }

    /// The question and the pinned line on the turn colour: white at 86%.
    static let soft = Color.white.opacity(0.86)
    /// The hairline over the pinned footer on the turn colour.
    static let line = Color.white.opacity(0.14)
}

/// The vote sheet's bar in Yolk (35-vote): the mark in white at the leading margin, "<cook> is asking" in white 700
/// with the asker's dot (their colour in a 1.5 pt white ring) in the middle, and the close button in white.
struct YolkAskingBar: View {
    let name: String
    let tint: PersonTint
    let onClose: () -> Void

    var body: some View {
        ZStack {
            HStack(spacing: 8) {
                Circle()
                    .fill(YolkTurn.ground(tint))
                    .frame(width: 14, height: 14)
                    .overlay { Circle().strokeBorder(Color.white, lineWidth: 1.5) }
                    .accessibilityHidden(true)
                Text("\(name) is asking").pilotText(.label).lineLimit(1)
            }
            .padding(.horizontal, PilotLayout.navMiddleInset)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack {
                YolkMark(color: .white).frame(width: 32, height: 32 / YolkMark.aspect)
                    .padding(.leading, PilotLayout.margin)
                Spacer()
                Button(action: onClose) {
                    PilotSymbol(.close)
                        .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(DimOnPressStyle())
                .accessibilityLabel(Text("Close"))
                .padding(.trailing, 8)
            }
        }
        .foregroundStyle(Color.white)
        .frame(minHeight: PilotLayout.navHeight)
    }
}

/// yolk.css .vote-card on the turn colour: white, radius 20, the dish full-bleed down its leading 108 pt, the title
/// 800 20/24, the note in #5C5C5C, the other voters' pills; chosen, the yolk face with a 2 pt ink ring, a 3 pt ink lip
/// and the ink check with a yolk tick. A tap votes (`.light`).
struct YolkVoteCard: View {
    let title: String
    let note: String
    let media: DishMedia
    let voters: [PersonRef]
    let isMine: Bool
    var placeholder: Color = PilotColor.surface
    let action: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Color.clear.frame(width: 108)              // the dish is drawn behind, the card's full height
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.pilot(.extraBold, size: 20, relativeTo: .title3))
                        .tracking(-0.4)
                        .foregroundStyle(YolkPalette.onYolk)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if !note.isEmpty {
                        Text(note)
                            .pilotText(.meta)
                            .foregroundStyle(isMine ? YolkPalette.onYolkDetail : Color(uiColor: UIColor(pilotHex: 0x5C5C5C)))
                            .lineLimit(2)
                    }
                    if !voters.isEmpty {
                        PilotFlowLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(voters) { v in WhoPill(name: v.name, tint: v.tint) }
                        }
                        .padding(.top, 4)
                        .padding(.leading, 1.25)
                    }
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.trailing, 44)
            .frame(minHeight: 96)
            .background(alignment: .leading) {
                DishMediaView(media, cornerRadius: 0, placeholder: placeholder)
                    .frame(width: 108)
                    .frame(maxHeight: .infinity)
                    .clipped()
            }
            .background(isMine ? YolkPalette.yolk : Color.white)
            .clipShape(PilotRadius.shape(20))
            .overlay(alignment: .trailing) {
                if isMine {
                    check
                        .padding(.trailing, 14)
                        .transition(.pilotPop(full: full, effectsOn: effectsOn))
                }
            }
            .overlay {
                if isMine {
                    PilotRadius.shape(20).strokeBorder(YolkPalette.onYolk, lineWidth: 2).allowsHitTesting(false)
                }
            }
            .background {
                let shape = PilotRadius.shape(20)
                ZStack {
                    if isMine { shape.fill(YolkPalette.onYolk).offset(y: 3) }
                    shape.fill(isMine ? YolkPalette.onYolk : Color.white)
                        .shadow(color: Color(red: 10 / 255, green: 20 / 255, blue: 70 / 255).opacity(isMine ? 0.22 : 0.16),
                                radius: isMine ? 11 : 9, x: 0, y: isMine ? 10 : 8)
                        .shadow(color: Color(red: 10 / 255, green: 20 / 255, blue: 70 / 255).opacity(0.12),
                                radius: 1, x: 0, y: 1)
                }
            }
            .contentShape(PilotRadius.shape(20))
            .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion), value: isMine)
        }
        .buttonStyle(TintPressStyle(shape: AnyShape(PilotRadius.shape(20))))
        .sensoryFeedback(trigger: isMine) { _, new in new ? Effects.feedback(.light) : nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityAddTraits(isMine ? [.isButton, .isSelected] : .isButton)
    }

    private var full: Bool { PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) }

    /// The ink check with the yolk tick (yolk.css .sel-check).
    private var check: some View {
        Circle()
            .fill(YolkPalette.onYolk)
            .frame(width: 24, height: 24)
            .overlay {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(YolkPalette.yolk)
            }
            .accessibilityHidden(true)
    }

    private var accessibilityText: String {
        var parts: [String] = [pilotSentence(title)]
        if !note.isEmpty { parts.append(pilotSentence(note)) }
        if !voters.isEmpty {
            parts.append(pilotSentence("Also voted: " + ListFormatter.localizedString(byJoining: voters.map(\.name))))
        }
        return parts.joined(separator: " ")
    }
}

/// A quick answer as a tile on the turn colour (yolk.css .vote-sheet .quick-chip): white, radius 20, 84 tall, the
/// emoji (24) over the words (700 15), centred; on, the yolk face with the 2 pt ink ring and 3 pt ink lip.
struct YolkQuickTile: View {
    let kind: PollAnswer.Kind
    let isOn: Bool
    let action: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(kind.pilotEmoji)
                    .font(.system(size: 24))
                    .frame(height: 26)
                    .accessibilityHidden(true)
                Text(kind.pilotWords)
                    .pilotText(.tag)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(YolkPalette.onYolk)
            .padding(.horizontal, 6)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity, alignment: .top)
            .background {
                let shape = PilotRadius.shape(20)
                ZStack {
                    if isOn { shape.fill(YolkPalette.onYolk).offset(y: 3) }
                    shape.fill(isOn ? YolkPalette.yolk : Color.white)
                        .shadow(color: Color(red: 10 / 255, green: 20 / 255, blue: 70 / 255).opacity(isOn ? 0 : 0.14),
                                radius: 7, x: 0, y: 6)
                        .shadow(color: Color(red: 10 / 255, green: 20 / 255, blue: 70 / 255).opacity(isOn ? 0 : 0.12),
                                radius: 1, x: 0, y: 1)
                    if isOn { shape.strokeBorder(YolkPalette.onYolk, lineWidth: 2) }
                }
            }
            .contentShape(PilotRadius.shape(20))
            .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion), value: isOn)
        }
        .buttonStyle(TintPressStyle(shape: AnyShape(PilotRadius.shape(20))))
        .sensoryFeedback(trigger: isOn) { _, new in new ? Effects.feedback(.light) : nil }
        .accessibilityLabel(Text(kind.pilotWords))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// The vote sheet's key on the turn colour (yolk.css .vote-sheet .key-primary): an ink (#141414) face on the black lip;
/// waiting for a choice, a flat 16% white face with 70% white words and no lip.
struct YolkTurnKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        YolkTurnKeyBody(configuration: configuration)
    }

    private struct YolkTurnKeyBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = PilotRadius.shape(14)
            let down = configuration.isPressed && isEnabled
            configuration.label
                .pilotText(.label)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .foregroundStyle(isEnabled ? Color.white : Color.white.opacity(0.7))
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: PilotLayout.keyHeight)
                .offset(y: isEnabled ? YolkKeyFace.travel(pressed: down) : 0)
                .background {
                    if isEnabled {
                        ZStack {
                            shape.fill(Color.black).offset(y: down ? 1 : 4)
                                .shadow(color: Color.black.opacity(down ? 0 : 0.16), radius: 4, x: 0, y: 6)
                            shape.fill(YolkPalette.onYolk)
                                .offset(y: YolkKeyFace.travel(pressed: down))
                        }
                    } else {
                        shape.fill(Color.white.opacity(0.16))
                    }
                }
                .padding(.bottom, 4)
                .contentShape(shape)
        }
    }
}
