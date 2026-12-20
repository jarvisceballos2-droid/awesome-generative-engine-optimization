// PilotSlider.swift
// Kitchen Brain, direction "Pilot": the pilot slider, the one "do it" control (design-system.md 3.2, 2.7, 2.11-2.14).
// Package V0b.
//
//     PilotSlider("Close poll, cook the stew", seatedLabel: "Cooking. Ready at 6:15",
//                 isSeated: $poll.isClosed, seatFeedback: .success,
//                 onSeat: { closePoll() }, onUnseat: { reopenPoll() })
//     PilotSlider("Cook this", seatedLabel: "Cooking", isSeated: $cooking, seatFeedback: .primary, onSeat: startCooking)
//
// Under Yolk (KBDesign.isYolk) it is drawn as YolkDecisionKey instead: the Yolk Key with the yolk dot, pressed, not
// slid (the web app's Yolk .pilot-slider). The API, the bindings and the callbacks are the same.
//
// A 56 pt ink pill, a 44 pt canvas knob with the red flame, three 2 x 12 pt ticks at 30, 60 and 90% of the travel.
// Drag it home, tap it (the knob runs home by itself), or activate it with VoiceOver, Voice Control or Switch Control
// (it seats at once). Seated: a red knob with a white flame and the seated label; then onSeat runs.
//
// It sits in scrolling pages (05 is a ScrollView, 3.20), so its gesture is simultaneous with the page's scroll and the
// knob follows only a drag whose first 6 pt go more across than down: a swipe up or down that starts on the pilot
// scrolls the page and leaves the knob alone. Once seated, only a pilot with `onUnseat` can be dragged or tapped back
// (3.2: it is only ever used for things the next screen or a second tap can undo).

import Accessibility
import SwiftUI

struct PilotSlider: View {
    let restLabel: String
    let seatedLabel: String
    @Binding var isSeated: Bool
    var seatFeedback: Haptic = .primary
    var onSeat: () -> Void = {}
    var onUnseat: (() -> Void)? = nil

    init(_ restLabel: String, seatedLabel: String, isSeated: Binding<Bool>, seatFeedback: Haptic = .primary,
         onSeat: @escaping () -> Void = {}, onUnseat: (() -> Void)? = nil) {
        self.restLabel = restLabel
        self.seatedLabel = seatedLabel
        self._isSeated = isSeated
        self.seatFeedback = seatFeedback
        self.onSeat = onSeat
        self.onUnseat = onUnseat
        // A pilot that starts seated draws its knob home from the first frame (353 pt is the pill on a 393 pt phone;
        // the measured width corrects it at once).
        _x = State(initialValue: isSeated.wrappedValue ? PilotLayout.pilotTravel(width: 353) : 0)
    }

    @State private var x: CGFloat = 0                     // knob travel from the leading end; may overshoot while springing
    @State private var touch: PilotTouch? = nil           // the finger on the pilot, from its first 6 pt
    @GestureState private var dragging = false            // the drag gesture is live; resets on its end and on a cancel
    @State private var grabbed = false
    @State private var running = false                    // the knob is running home by itself (ignite, finish)
    @State private var seatBeat = 0                       // bumps once per seat: drives the seat keyframes
    @State private var width: CGFloat = 353
    @State private var knobOpacity: Double = 1            // Reduce Motion with Effects on: the knob's own moves fade

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    private var full: Bool { PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) }
    private var travel: CGFloat { PilotLayout.pilotTravel(width: width) }
    /// A finger holds the knob (it follows the drag).
    private var holding: Bool { touch?.follows == true }

    var body: some View {
        if KBDesign.isYolk {
            // Yolk: the decision is a key you press, the yolk dot before the word (YolkComponents.swift).
            YolkDecisionKey(restLabel: restLabel, seatedLabel: seatedLabel, isSeated: $isSeated,
                            seatFeedback: seatFeedback, onSeat: onSeat, onUnseat: onUnseat)
        } else {
            pilotBody
        }
    }

    private var pilotBody: some View {
        PilotTrack(x: x, travel: travel, isSeated: isSeated, grabbed: grabbed && full, enabled: isEnabled,
                   restLabel: restLabel, seatedLabel: seatedLabel, seatBeat: seatBeat, knobOpacity: knobOpacity,
                   full: full, effectsOn: effectsOn)
            .background { PilotWidthReader { resize($0) } }
            .contentShape(Capsule())
            // Simultaneous, so the page around the pilot can still take a vertical swipe that starts on it.
            .simultaneousGesture(pilotGesture, including: isEnabled ? .all : .none)
            .onChange(of: dragging) { _, live in if !live { dragStopped() } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(isSeated ? seatedLabel : restLabel))
            .accessibilityAddTraits(isSeated ? [.isButton, .isSelected] : .isButton)
            .accessibilityHint(accessibilityHintText)
            .accessibilityAction { accessibilityActivate() }
            .accessibilityAdjustableAction { direction in
                // The brief's adjustable action: up seats (as activating does), down undoes when it can be undone.
                if direction == .increment {
                    if !isSeated { accessibilityActivate() }
                } else if direction == .decrement {
                    if isSeated { accessibilityActivate() }
                }
            }
            .onChange(of: isSeated) { _, seated in follow(seated) }
    }

    private var accessibilityHintText: Text {
        if !isSeated { return Text("Double-tap to start.") }
        return onUnseat == nil ? Text("") : Text("Double-tap to undo.")
    }

    private func resize(_ w: CGFloat) {
        width = w
        if isSeated && !holding && !running { snap(to: PilotLayout.pilotTravel(width: w)) }
    }

    // MARK: Drag (2.7)

    /// The drag, then the tap. ExclusiveGesture gives the tap only a touch the drag gave up on, one that lifted
    /// before it moved 6 pt, so a short slide is never also a tap that ignites.
    private var pilotGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($dragging) { _, live, _ in live = true }
            .onChanged { value in dragChanged(value) }
            .onEnded { value in dragEnded(value) }
            .exclusively(before: TapGesture().onEnded { tap() })
    }

    /// The first change of a touch (its 6 pt crossed) decides whether the knob follows it: more across than down, and
    /// not a seated pilot that cannot be undone. The origin is where the 6 pt was crossed, so the knob never jumps.
    /// Grabbing the knob while it is still springing starts from its model position (0 or MAX).
    private func dragChanged(_ value: DragGesture.Value) {
        let t = travel
        let held: PilotTouch
        if let current = touch, current.origin == value.startLocation {
            held = current
        } else {
            // A new touch (or one left over from a touch whose end never came): decide once, now.
            let follows = PilotSliderMath.follows(across: value.translation.width, down: value.translation.height,
                                                  isSeated: isSeated, undoable: onUnseat != nil)
            held = PilotTouch(origin: value.startLocation, follows: follows, knob: x, finger: value.translation.width)
            touch = held
            if follows {
                knobOpacity = 1
                if full { withAnimation(PilotMotion.press) { grabbed = true } } else { grabbed = true }
            }
        }
        guard held.follows else { return }                 // the page's scroll, or a pilot seated for good
        let nx = PilotSliderMath.dragX(knob: held.knob, finger: held.finger, translation: value.translation.width, travel: t)
        if isSeated {
            if PilotSliderMath.dragUnseats(nx, travel: t, undoable: onUnseat != nil) {
                unseat()
            } else if onUnseat == nil {
                snap(to: t)                                // seated by this drag, for good: the knob stays home
                return
            }
        }
        snap(to: nx)
        if !isSeated && PilotSliderMath.seats(nx, travel: t) { seat() }
    }

    private func dragEnded(_ value: DragGesture.Value) {
        guard let held = touch else { return }
        touch = nil
        guard held.follows else { return }                 // the knob never moved for this touch
        release(velocity: value.velocity.width)
    }

    /// The drag gesture is over. After onEnded there is nothing left. A touch the system cancelled (the page took it to
    /// scroll, an alert or a call came in) never reaches onEnded, so its knob is let go here, a turn later so that a
    /// normal onEnded always comes first: home, or back to MAX when seated. A cancel is never a finish.
    private func dragStopped() {
        guard let stopped = touch else { return }
        Task { @MainActor in
            guard let held = touch, held.origin == stopped.origin else { return }
            touch = nil
            guard held.follows else { return }
            ungrab()
            if isSeated { settle(to: travel) } else { goHome(velocity: 0) }
        }
    }

    /// The finger lifted from the knob: finish, spring home, or (seated, moved back less than 12 pt) settle at MAX.
    private func release(velocity: CGFloat) {
        ungrab()
        let t = travel
        if isSeated {
            if x < t - 0.5 { settle(to: t) }
            return
        }
        switch PilotSliderMath.release(x: x, travel: t, velocity: velocity) {
        case .finish:
            run(to: t, animation: PilotMotion.finish(from: x, travel: t, velocity: velocity))
        case .home:
            goHome(velocity: velocity)
        }
    }

    private func ungrab() {
        if full { withAnimation(PilotMotion.press) { grabbed = false } } else { grabbed = false }
    }

    // MARK: Tap and assistive activation

    private func tap() {
        guard isEnabled, !holding, !running else { return }
        if isSeated {
            guard onUnseat != nil else { return }
            unseat()                                       // follow(_:) springs it back
        } else {
            if full { withAnimation(PilotMotion.press) { grabbed = true } }
            run(to: travel, animation: PilotMotion.ignite(from: x, travel: travel))
        }
    }

    /// VoiceOver, Voice Control and Switch Control: seats at once, no run, and says the seated label.
    private func accessibilityActivate() {
        guard isEnabled, !holding, !running else { return }
        if isSeated {
            guard onUnseat != nil else { return }
            unseat()
        } else {
            snap(to: travel)
            seat()
            AccessibilityNotification.Announcement(seatedLabel).post()
        }
    }

    // MARK: Moves the knob makes by itself

    /// The knob runs home by itself, then seats (finish, ignite). Effects off: at once. Reduce Motion: cross-fade.
    private func run(to target: CGFloat, animation: Animation) {
        if full {
            running = true
            withAnimation(animation, completionCriteria: .logicallyComplete) {
                x = target
            } completion: {
                running = false
                withAnimation(PilotMotion.press) { grabbed = false }
                if !isSeated && x >= travel - 0.5 { seat() }
            }
        } else if effectsOn {
            grabbed = false
            crossFade(to: target) { seat() }
        } else {
            grabbed = false
            snap(to: target)
            seat()
        }
    }

    /// Back to 0: springs carrying the release speed; cross-fades under Reduce Motion with Effects on; snaps with
    /// Effects off or from under 0.5 pt (2.7).
    private func goHome(velocity: CGFloat) {
        if full && x >= 0.5 {
            withAnimation(PilotMotion.springBack(from: x, velocity: velocity)) { x = 0 }
        } else if effectsOn && reduceMotion && x >= 0.5 {
            crossFade(to: 0)
        } else {
            snap(to: 0)
        }
    }

    /// A short return to `target` that is not a run (a seated knob let go before it unseated).
    private func settle(to target: CGFloat) {
        if full {
            withAnimation(PilotMotion.release) { x = target }
        } else {
            snap(to: target)
        }
    }

    private func snap(to target: CGFloat) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) { x = target }
    }

    /// Reduce Motion with Effects on (2.7): the knob fades out where it is (100 ms) and in at the target (150 ms).
    private func crossFade(to target: CGFloat, then done: (() -> Void)? = nil) {
        running = true
        withAnimation(.easeOut(duration: 0.1), completionCriteria: .logicallyComplete) {
            knobOpacity = 0
        } completion: {
            running = false
            snap(to: target)
            withAnimation(.easeOut(duration: 0.15)) { knobOpacity = 1 }
            done?()
        }
    }

    // MARK: Seat and unseat

    private func seat() {
        guard !isSeated else { return }
        isSeated = true
        if full { seatBeat += 1 }
        Effects.play(seatFeedback)
        PilotSound.shared.play(.seat)
        onSeat()
    }

    private func unseat() {
        guard isSeated else { return }
        isSeated = false
        onUnseat?()
    }

    /// Keeps the knob in step with `isSeated`, whoever changed it: an unseat by tap springs back here; a seat set by
    /// the owner (a restored screen) snaps to MAX. During a drag the finger owns the knob.
    private func follow(_ seated: Bool) {
        guard !holding else { return }
        if seated && !running && x < travel - 0.5 { snap(to: travel) }
        if !seated && x > 0 { goHome(velocity: 0) }
    }
}

/// The pilot drawn still, for the component gallery and screenshots: no gestures, no haptics, no sounds.
/// `PilotSliderStill("Cook this", seatedLabel: "Cooking", progress: 0.6)` is the knob at 60% with two ticks lit;
/// `isSeated: true` is the seated pilot (a live `PilotSlider` with `isSeated: .constant(true)` looks the same).
struct PilotSliderStill: View {
    let restLabel: String
    let seatedLabel: String
    let progress: CGFloat
    var isSeated: Bool = false
    var grabbed: Bool = false

    init(_ restLabel: String, seatedLabel: String, progress: CGFloat, isSeated: Bool = false, grabbed: Bool = false) {
        self.restLabel = restLabel
        self.seatedLabel = seatedLabel
        self.progress = progress
        self.isSeated = isSeated
        self.grabbed = grabbed
    }

    @State private var width: CGFloat = 353
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        if KBDesign.isYolk {
            YolkDecisionKey(restLabel: restLabel, seatedLabel: seatedLabel, isSeated: .constant(isSeated), still: true)
        } else {
            pilotBody
        }
    }

    @ViewBuilder private var pilotBody: some View {
        let travel = PilotLayout.pilotTravel(width: width)
        let fraction = isSeated ? 1 : min(1, max(0, progress))
        PilotTrack(x: fraction * travel, travel: travel, isSeated: isSeated, grabbed: grabbed, enabled: isEnabled,
                   restLabel: restLabel, seatedLabel: seatedLabel, seatBeat: 0, knobOpacity: 1,
                   full: false, effectsOn: false)
            .background { PilotWidthReader { width = $0 } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(isSeated ? seatedLabel : restLabel))
    }
}

// MARK: - The pilot's numbers (2.7, 3.2). Foundation only.

/// One finger on the pilot, as its first change found it: where the touch began (a new start is a new touch), whether
/// the knob follows it, and where the knob and the finger were when its 6 pt were crossed.
private struct PilotTouch {
    let origin: CGPoint
    let follows: Bool
    let knob: CGFloat
    let finger: CGFloat
}

enum PilotSliderMath {
    enum Release: Equatable { case finish, home }

    /// Whether the knob follows a touch, decided once, when its first 6 pt are crossed: only a drag that goes more
    /// across than down (anything else is the page's scroll), and never on a seated pilot that cannot be undone.
    static func follows(across dx: CGFloat, down dy: CGFloat, isSeated: Bool, undoable: Bool) -> Bool {
        if isSeated && !undoable { return false }
        return abs(dx) > abs(dy)
    }

    /// Knob position under a drag: clamp(x0 + translation, 0, MAX), from where the 6 pt was crossed.
    static func dragX(knob: CGFloat, finger: CGFloat, translation: CGFloat, travel: CGFloat) -> CGFloat {
        min(max(knob + translation - finger, 0), max(0, travel))
    }

    /// Where the knob is drawn: a spring that overshoots a hard end bounces off it (x < 0 -> -x, x > MAX -> 2 MAX - x).
    static func shown(_ x: CGFloat, travel: CGFloat) -> CGFloat {
        let t = max(0, travel)
        if x < 0 { return min(-x, t) }
        if x > t { return max(2 * t - x, 0) }
        return x
    }

    /// How many ticks are lit with the knob drawn at `shown` (each tick at its fraction of MAX).
    static func litCount(shown: CGFloat, travel: CGFloat, ticks: [CGFloat]) -> Int {
        guard travel > 0 else { return 0 }
        return ticks.filter { shown >= $0 * travel - 0.01 }.count
    }

    /// The lit trail: from the pill's leading edge to 6 pt past the knob (x + 56), fading in over the first 12 pt.
    static func trailWidth(shown: CGFloat, travel: CGFloat) -> CGFloat { min(shown, max(0, travel)) + 56 }
    static func trailOpacity(shown: CGFloat) -> Double { Double(min(1, max(0, shown / 12))) }

    /// Release: x >= 0.9 MAX, or flung faster than 800 pt/s past 0.35 MAX, finishes; anything else goes home.
    static func release(x: CGFloat, travel: CGFloat, velocity: CGFloat) -> Release {
        if x >= 0.9 * travel || (velocity > 800 && x > 0.35 * travel) { return .finish }
        return .home
    }

    /// A drag seats within 0.5 pt of MAX, and a seated knob dragged back more than 12 pt unseats.
    static func seats(_ x: CGFloat, travel: CGFloat) -> Bool { x >= travel - 0.5 }
    static func unseats(_ x: CGFloat, travel: CGFloat) -> Bool { x < travel - 12 }

    /// A drag unseats only a pilot that can be undone (it has onUnseat, 3.2); one without stays seated.
    static func dragUnseats(_ x: CGFloat, travel: CGFloat, undoable: Bool) -> Bool { undoable && unseats(x, travel: travel) }
}

// MARK: - Drawing

/// Reports its width: the pill measures itself for MAX.
private struct PilotWidthReader: View {
    let changed: (CGFloat) -> Void

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { changed(geo.size.width) }
                .onChange(of: geo.size.width) { _, w in changed(w) }
        }
    }
}

/// Everything drawn from the animated knob position, so the trail, ticks and their clicks follow a running spring.
/// Layers, bottom to top: pill, labels, lit trail and ticks (clipped to the pill), knob (2.7, 3.2).
private struct PilotTrack: View, Animatable {
    var x: CGFloat
    let travel: CGFloat
    let isSeated: Bool
    let grabbed: Bool
    let enabled: Bool
    let restLabel: String
    let seatedLabel: String
    let seatBeat: Int
    let knobOpacity: Double
    let full: Bool
    let effectsOn: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    nonisolated var animatableData: CGFloat {
        get { x }
        set { x = newValue }
    }

    private var shown: CGFloat { PilotSliderMath.shown(x, travel: travel) }
    private var litCount: Int { PilotSliderMath.litCount(shown: shown, travel: travel, ticks: PilotMotion.pilotTicks) }
    private var lines: Int { typeSize.isAccessibilitySize ? 2 : 1 }
    private var shrink: CGFloat { typeSize.isAccessibilitySize ? 0.8 : 0.9 }

    var body: some View {
        labels
            .frame(maxWidth: .infinity, minHeight: PilotLayout.pilotHeight)
            .overlay(alignment: .leading) {
                if enabled { trailAndTicks }
            }
            .background { pill }
            .overlay(alignment: .leading) {
                PilotKnob(isSeated: isSeated, grabbed: grabbed, enabled: enabled, seatBeat: seatBeat, full: full,
                          effectsOn: effectsOn)
                    .opacity(knobOpacity)
                    .offset(x: PilotLayout.knobInset + shown)
            }
            .onChange(of: litCount) { old, new in
                // A tick lights: click and haptic (its kick is in PilotTick). Going back over a tick is silent, and so
                // is a jump straight to a seat (accessibility, Effects off, a cross-fade).
                guard new > old, effectsOn, !isSeated else { return }
                Effects.play(.light)
                PilotSound.shared.play(.tick)
            }
    }

    /// The lit trail (#2E2E2E, leading edge to the knob + 6) and the ticks, clipped to the pill.
    private var trailAndTicks: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(PilotColor.trail)
                .frame(width: PilotSliderMath.trailWidth(shown: shown, travel: travel))
                .frame(maxHeight: .infinity)
                .opacity(isSeated ? 0 : PilotSliderMath.trailOpacity(shown: shown))
                .animation(trailAnimation, value: isSeated)
            PilotTicks(lit: isSeated ? 3 : litCount, kicks: full)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 22)
        }
        .clipShape(Capsule())
        .allowsHitTesting(false)
    }

    @ViewBuilder private var pill: some View {
        if enabled {
            Capsule()
                .fill(PilotColor.ink
                    .shadow(.inner(color: PilotColor.pilotHighlight, radius: 0, x: 0, y: 1))
                    .shadow(.inner(color: PilotColor.pilotShade, radius: 0, x: 0, y: -2)))
                .pilotShadow(.raised, in: Capsule(), fill: PilotColor.ink)
        } else {
            Capsule().fill(PilotColor.surface2)
        }
    }

    // Seating: the rest label goes in 80 ms, the seated one comes in 240 ms after 80 ms. Unseating: the rest label is
    // back at once, the seated one fades out in 100 ms. Calm (Effects off or Reduce Motion): the leaving label goes at
    // once and the arriving one fades in 150 ms.
    private var labels: some View {
        ZStack(alignment: .leading) {
            Text(restLabel)
                .pilotText(.label)
                .lineLimit(lines)
                .minimumScaleFactor(shrink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.leading, 56)
                .padding(.trailing, 52)
                .opacity(isSeated ? 0 : 1)
                .animation(restLabelAnimation, value: isSeated)
            Text(seatedLabel)
                .pilotText(.label)
                .lineLimit(lines)
                .minimumScaleFactor(shrink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 24)
                .padding(.trailing, 64)
                .opacity(isSeated ? 1 : 0)
                .animation(seatedLabelAnimation, value: isSeated)
        }
        .padding(.vertical, (PilotLayout.pilotHeight - 22) / 2)   // 56 for one line; a second line grows the pill
        .foregroundStyle(enabled ? PilotColor.onInk : PilotColor.ink2)
        .accessibilityHidden(true)
    }

    private var restLabelAnimation: Animation? {
        if isSeated { return full ? .easeOut(duration: 0.08) : nil }
        return full ? nil : .easeOut(duration: 0.15)
    }

    private var seatedLabelAnimation: Animation? {
        if isSeated { return full ? Animation.easeOut(duration: 0.24).delay(0.08) : .easeOut(duration: 0.15) }
        return full ? .easeOut(duration: 0.1) : nil
    }

    /// The trail fades out at the seat (240 ms after 60 ms; calm: 150 ms) and is back at once on unseat.
    private var trailAnimation: Animation? {
        guard isSeated else { return nil }
        return full ? Animation.easeOut(duration: 0.24).delay(0.06) : .easeOut(duration: 0.15)
    }
}

private struct PilotTicks: View {
    let lit: Int
    let kicks: Bool

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                PilotTick(isLit: i < lit, kicks: kicks)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A 2 x 12 bar, white 34% -> white. Lighting with full motion it kicks: scaleY 1 -> 1.5 at 30% of 200 ms -> 1, each
/// step on `soft`'s curve (.2, .8, .2, 1), as CSS keyframes run their timing function per step (2.7).
private struct PilotTick: View {
    let isLit: Bool
    let kicks: Bool
    @State private var kick = 0

    var body: some View {
        RoundedRectangle(cornerRadius: PilotRadius.hairline)
            .fill(isLit ? PilotColor.tickOn : PilotColor.tickOff)
            .frame(width: 2, height: 12)
            .keyframeAnimator(initialValue: 1.0, trigger: kick) { view, s in
                view.scaleEffect(x: 1, y: s)
            } keyframes: { _ in
                let soft = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.2, y: 0.8),
                                            endControlPoint: UnitPoint(x: 0.2, y: 1))
                MoveKeyframe(1.0)
                LinearKeyframe(1.5, duration: 0.06, timingCurve: soft)
                LinearKeyframe(1.0, duration: 0.14, timingCurve: soft)
            }
            .onChange(of: isLit) { _, lit in if lit && kicks { kick += 1 } }
    }
}

/// The white flame's animated values (2.7).
private struct FlameFrame {
    var x: Double = 1
    var y: Double = 1
    var opacity: Double = 1
}

/// The 44 pt knob. Layers: face, red flame, red spread, white flame. The flame box (15.5, 8.84, 13 x 26.32) is centred
/// in the knob. The face carries the shadow, the grab scale and the seat click.
private struct PilotKnob: View {
    let isSeated: Bool
    let grabbed: Bool
    let enabled: Bool
    let seatBeat: Int
    let full: Bool
    let effectsOn: Bool

    /// Calm moves: a 150 ms fade under Reduce Motion with Effects on, at once with Effects off.
    private var calm: Animation? { effectsOn ? PilotMotion.fade : nil }

    var body: some View {
        ZStack {
            Circle()
                .fill(isSeated && enabled ? PilotColor.red : PilotColor.canvas)
                .animation(faceAnimation, value: isSeated)
            Flame()
                .fill(enabled ? PilotColor.red : PilotColor.ink2)
                .frame(width: 13, height: 26.32)
            if enabled && full { spread }
            if enabled { whiteFlame }
        }
        .frame(width: PilotLayout.knob, height: PilotLayout.knob)
        .background {
            if enabled {
                Circle().fill(PilotColor.canvas).pilotShadowLayer(grabbed ? .knobGrabbed : .knob)
            }
        }
        // The seat click: 40 ms in (10 ms steps), then the seatFace spring out.
        .keyframeAnimator(initialValue: 1.0, trigger: seatBeat) { view, s in
            view.scaleEffect(s)
        } keyframes: { _ in
            MoveKeyframe(1.0)
            LinearKeyframe(0.975, duration: 0.01)
            LinearKeyframe(0.945, duration: 0.01)
            LinearKeyframe(0.915, duration: 0.01)
            LinearKeyframe(0.9, duration: 0.01)
            SpringKeyframe(1.0, duration: 0.475, spring: PilotMotion.seatFace)
        }
        .scaleEffect(grabbed ? 1.04 : 1)
        .animation(PilotMotion.press, value: grabbed)
    }

    /// Seating: the face turns red underneath at 100 ms; unseating: white at once while the spread draws back.
    private var faceAnimation: Animation? {
        guard full else { return calm }
        return isSeated ? Animation.linear(duration: 0.01).delay(0.09) : nil
    }

    /// The red spread: a 50 pt circle centred on the knob, growing from the knob's point (22, 30), that is (25, 33)
    /// of its own box, on soft(0.24), clipped to the knob. Unseat: back to 0 in 200 ms. Full motion only: calm
    /// seats are the face colour alone.
    private var spread: some View {
        Circle()
            .fill(PilotColor.red)
            .frame(width: 50, height: 50)
            .scaleEffect(isSeated ? 1 : 0.001, anchor: UnitPoint(x: 0.5, y: 33.0 / 50.0))
            .animation(isSeated ? PilotMotion.soft(0.24) : PilotMotion.leave(0.2), value: isSeated)
            .frame(width: PilotLayout.knob, height: PilotLayout.knob)
            .clipShape(Circle())
    }

    /// A white flame catches where the red one was: after 70 ms, scaleY 0.35 -> 1 on flameY, scaleX 0.45 -> 1 on
    /// flameX 20 ms later, opacity over 50 ms, anchored at its bottom centre. Unseat: to 0.5 and opacity 0 in 120 ms.
    private var whiteFlame: some View {
        Flame()
            .fill(PilotColor.canvas)
            .frame(width: 13, height: 26.32)
            .keyframeAnimator(initialValue: FlameFrame(), trigger: seatBeat) { view, f in
                view.scaleEffect(x: f.x, y: f.y, anchor: .bottom).opacity(f.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.y) {
                    MoveKeyframe(0.35)
                    LinearKeyframe(0.35, duration: 0.07)
                    SpringKeyframe(1, duration: 0.56, spring: PilotMotion.flameY)
                }
                KeyframeTrack(\.x) {
                    MoveKeyframe(0.45)
                    LinearKeyframe(0.45, duration: 0.09)
                    SpringKeyframe(1, duration: 0.54, spring: PilotMotion.flameX)
                }
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(0)
                    LinearKeyframe(0, duration: 0.07)
                    LinearKeyframe(1, duration: 0.05)
                }
            }
            .scaleEffect(isSeated ? 1 : 0.5, anchor: .bottom)
            .opacity(isSeated ? 1 : 0)
            .animation(whiteFlameAnimation, value: isSeated)
    }

    private var whiteFlameAnimation: Animation? {
        guard full else { return calm }
        return isSeated ? nil : PilotMotion.leave(0.12)
    }
}
