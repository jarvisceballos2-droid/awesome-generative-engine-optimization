// PilotPollViews.swift
// Kitchen Brain, direction "Pilot": the poll's result rows, the plates line and the facts under the rows
// (design-system.md 3.16, the close beat of 2.8). Package V0b.
//
//     PollResultRow(title: o.dish.title, media: media, voters: voters, count: tally.dishVotes[o.id] ?? 0,
//                   emphasis: .pick /* .none, .winner, .dimmed */)
//     PollFact(name: "Lucy", tint: tints[lucy.id] ?? .honey, text: "Already ate 😋")
//     PlatesLine(text: closed ? "4 plates, 1 saved for Dad." : "4 plates, 1 of them saved for Dad.",
//                total: 4, filled: closed ? 4 : 0, media: winnerMedia, style: closed ? .closed : .open)
//
// The close beat (2.8): the winner lifts on `select`, the others dim on `fade`, the plates fill at 120, 180, 240 and
// 300 ms with a `.light` haptic each, and the winning photo grows to 1.08 at 360 ms. With Effects off the winner keeps
// only the lit ring, the plates fade in together over 150 ms, and nothing grows or buzzes. No sounds.

import SwiftUI

// MARK: - 3.16 Poll result row

/// Open (06): surface card, radius 16, min 88, padding 8 16 8 8, media 72 (radius 8), the title (two lines at
/// most), then this dish's voters as who pills or "No votes", and the count (600 28/32 tabular; ink 2 at zero).
/// `.pick`: lit. `.winner`: lifted on white with the `.winner` shadow and lit. `.dimmed`: 40%.
/// One element: "Spinach and chickpea stew. 1 vote: Rosa. My pick." A closed winner says "Chosen."
/// DECISION: the voters wrap onto another line (PilotFlowLayout) when they do not fit one; one line looks exactly
/// like the mockup's HStack.
struct PollResultRow: View {
    enum Emphasis { case none, pick, winner, dimmed }
    let title: String
    let media: DishMedia
    let voters: [PersonRef]
    let count: Int
    var emphasis: Emphasis = .none
    var noVotesText: String = "No votes"
    /// What a photo fades in over: the dish's tint ground.
    var placeholder: Color = PilotColor.surface

    @State private var zoomed = false
    @State private var growToken = 0
    @State private var appeared = false
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var full: Bool { PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) }

    var body: some View {
        let winner = emphasis == .winner
        let lifted = winner && effectsOn                   // Effects off: the winner keeps only the lit ring (2.8)
        HStack(spacing: 12) {
            DishMediaView(media, cornerRadius: PilotRadius.thumbSmall, zoom: zoomed ? 1.08 : 1, placeholder: placeholder)
                .frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).pilotText(.label).lineLimit(2)
                voterLine
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            countText
        }
        .foregroundStyle(PilotColor.ink)
        .padding(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 16))
        .frame(minHeight: 88)
        .background { rowBackground(lifted: lifted) }
        .pilotLit(emphasis == .pick || winner)
        .offset(y: lifted ? -4 : 0)
        .scaleEffect(lifted ? 1.02 : 1)
        .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion), value: emphasis)
        .opacity(emphasis == .dimmed ? 0.4 : 1)
        .animation(PilotMotion.fade, value: emphasis == .dimmed)
        .onAppear {
            appeared = true
            zoomed = winner && full
        }
        .onChange(of: emphasis) { _, e in grow(e == .winner) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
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
        }
    }

    private var countText: some View {
        let transition: ContentTransition = full ? ContentTransition.numericText(value: Double(count)) : ContentTransition.identity
        return Text("\(count)")
            .pilotText(.count)
            .foregroundStyle(count == 0 ? PilotColor.ink2 : PilotColor.ink)
            .contentTransition(transition)
            .animation(full ? PilotMotion.select : nil, value: count)
    }

    @ViewBuilder private func rowBackground(lifted: Bool) -> some View {
        if lifted {
            PilotRadius.shape(PilotRadius.card).fill(PilotColor.selectedFill)
                .pilotShadow(.winner, in: PilotRadius.shape(PilotRadius.card), fill: PilotColor.selectedFill)
        } else {
            PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface)
        }
    }

    /// 360 ms after the seat the winning photo grows to 1.08 on photoGrow; reopening springs it back (2.8).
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

    /// "Spinach and chickpea stew. 1 vote: Rosa. My pick."
    private var accessibilityText: String {
        let votes = count == 0 ? noVotesText : (count == 1 ? "1 vote" : "\(count) votes")
        let who = voters.isEmpty ? "" : ": " + ListFormatter.localizedString(byJoining: voters.map(\.name))
        let tail = emphasis == .pick ? " My pick." : (emphasis == .winner ? " Chosen." : "")
        return "\(pilotSentence(title)) \(votes)\(who).\(tail)"
    }
}

// MARK: - 3.16 Plates

/// 20 pt plate: rim r 9.25 (#B8B8B8, 1.5) on canvas, inner ring r 5.9 (#D0D0D0, 1). Filled: a 13 pt disc of the
/// dish pops in on platePop after `delay` (2.8); Effects off: it fades in over 150 ms; emptied: it fades out in 120 ms.
struct PlateMark: View {
    var filled: Bool
    var media: DishMedia?
    /// Its place in the close beat: 0.12 + 0.06 x index.
    var delay: TimeInterval = 0.12
    /// What a photo fades in over: the dish's tint ground.
    var placeholder: Color = PilotColor.surface

    @State private var appeared = false
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let full = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
        ZStack {
            Circle().fill(PilotColor.canvas).frame(width: 18.5, height: 18.5)
            Circle().stroke(PilotColor.plateRim, lineWidth: PilotLine.plateRim).frame(width: 18.5, height: 18.5)
            Circle().stroke(PilotColor.plateRing, lineWidth: PilotLine.plateRing).frame(width: 11.8, height: 11.8)
            if filled, let media {
                DishMediaView(media, cornerRadius: 6.5, placeholder: placeholder)
                    .frame(width: 13, height: 13)
                    .clipShape(Circle())
                    .pilotPopIn(PilotMotion.platePop, delay: delay, play: full && appeared)
                    .transition(fillTransition(full: full))
            }
        }
        .frame(width: 20, height: 20)
        .onAppear { appeared = true }
        .accessibilityHidden(true)
    }

    private func fillTransition(full: Bool) -> AnyTransition {
        let insertion: AnyTransition = full ? .identity : AnyTransition.opacity.animation(.easeOut(duration: 0.15))
        let removal: AnyTransition = AnyTransition.opacity.animation(.easeOut(duration: 0.12))
        return .asymmetric(insertion: insertion, removal: removal)
    }
}

/// "4 plates, 1 of them saved for Dad." with a plate per eater, empty while the poll is open (DECISION 3.16); they
/// fill one by one when it closes, each with a .light haptic (2.8). Keep one PlatesLine in place across the close
/// (change only text, style and filled), so the marks fill in place. `total: 0` draws the words alone.
struct PlatesLine: View {
    /// open: meta in ink 2 (06). closed: body in ink, under "Stew it is." (states.html x2).
    enum Style { case open, closed }

    let text: String
    let total: Int
    let filled: Int
    let media: DishMedia?
    var style: Style = .open
    /// What the dish's photo fades in over: its tint ground.
    var placeholder: Color = PilotColor.surface

    @AppStorage(Effects.settingKey) private var effectsOn = true

    var body: some View {
        HStack(spacing: 12) {
            Text(text)
                .pilotText(style == .open ? .meta : .body)
                .foregroundStyle(style == .open ? PilotColor.ink2 : PilotColor.ink)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(0..<max(0, total), id: \.self) { i in
                    PlateMark(filled: i < filled, media: media, delay: 0.12 + 0.06 * Double(i), placeholder: placeholder)
                }
            }
        }
        .onChange(of: filled) { old, new in buzz(from: old, to: new) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(text))
    }

    /// One `.light` per plate that fills, on its beat (120 + 60 x index ms). None when plates empty or Effects is off.
    private func buzz(from old: Int, to new: Int) {
        let lower = max(0, old)
        let upper = min(new, total)
        guard upper > lower, effectsOn else { return }
        for i in lower..<upper {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120 + 60 * i))
                Effects.play(.light)
            }
        }
    }
}

// MARK: - 3.16 Facts

/// A fact under the poll rows (06): a who pill, then words in meta ink, gap 10. Reads "Lucy: Already ate 😋".
struct PollFact: View {
    let name: String
    let tint: PersonTint
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            WhoPill(name: name, tint: tint)
            Text(text).pilotText(.meta).foregroundStyle(PilotColor.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(name): \(text)"))
    }
}
