// IntroView.swift
// Kitchen Brain, direction "Pilot": the first-launch intro, 01 and 02 (design-system.md 2.10, screens spec 2.1).
// Under Yolk the stage plays YolkIntro.swift instead: the thought on ink, the yolk lands, the mark flies to 03.
// The oven arrives with its lights off, its lamp clicks red, its window flashes and settles to lamplight, the wordmark
// rises under it, then it flies onto screen 03's own header mark while 03 rises in under it. Package V4.
//
//     IntroStage(playsIntro: intro) { FirstRunFlow(onFinish: finish) }   // FirstRunGate: the intro over 03
//     IntroStage(stillAt: IntroBeat.stillA) { Color.clear }               // DEBUG shots: 01-intro-a (640 ms)
//
// Every value is a function of time (IntroTimeline.swift, ported from the prototype's generator), read from one
// TimelineView clock, so the stills match the mockups frame for frame and nothing can drift. A task does the side
// effects only: the lamp's `.light` haptic and tick at 464 ms, and the end. The intro sets "pilot.introSeen" at its end
// or on a skip. It never plays with Effects off, under Reduce Motion or with VoiceOver (FirstRunRules); if Reduce
// Motion or VoiceOver comes on while it plays, 03 shows at once.

import SwiftUI
import UIKit

// MARK: - The stage: 03 with the intro over it

/// Screen 03 (`content`) with the intro over it in one ZStack, so the oven lands on 03's own header mark. With
/// `playsIntro` false it is 03 alone. 03 keeps its identity and state when the intro ends.
///
/// The hand-off contract with 03: its `PilotNavBar(.flow(...))` sits flush with the top of the safe area, across the
/// full width, under no system bar (screens spec 2.2: the bar at y 59 on the reference phone). The oven docks on the
/// bar's mark (28 pt wide at the margin, centred in the bar); a canvas patch hides the real mark until the oven lands
/// on it (2220 ms), then the oven fades off it in 100 ms. 03 rises 8 pt and fades in as one block once the oven is
/// clear of its title (1960 ms on the reference phone), and takes touches from then on.
@MainActor
struct IntroStage<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var playing: Bool
    /// The clock's zero. nil until the intro is on screen, so a slow cold launch never eats the first beats.
    @State private var start: Date? = nil
    /// Bumped by a skip, so the beat task starts again on the moved clock.
    @State private var run = 0
    @State private var plans = IntroPlanCache()

    /// DEBUG shots only: the intro frozen at this time (ms).
    private let still: Double?
    private let content: Content

    init(playsIntro: Bool, @ViewBuilder content: () -> Content) {
        _playing = State(initialValue: playsIntro)
        still = nil
        self.content = content()
    }

    #if DEBUG
    /// Screenshots: the intro frozen at `ms` (`IntroBeat.stillA` for 01-intro-a, `IntroBeat.stillB` for 02-intro-b).
    /// No clock, no haptic, no sound, no skip.
    init(stillAt ms: Double, @ViewBuilder content: () -> Content) {
        _playing = State(initialValue: true)
        still = ms
        self.content = content()
    }
    #endif

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: nil, paused: !playing || still != nil)) { context in
                stage(at: context.date, in: proxy)
            }
        }
        .background(PilotColor.canvas)
        .task(id: run) { @MainActor in await beats() }
        .onChange(of: reduceMotion) { _, on in
            if on { finish() }
        }
        .onChange(of: voiceOverOn) { _, on in
            if on { finish() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && overdue { finish() }
        }
    }

    @ViewBuilder
    private func stage(at date: Date, in proxy: GeometryProxy) -> some View {
        if KBDesign.isYolk {
            yolkStage(at: date, in: proxy)
        } else {
            pilotStage(at: date, in: proxy)
        }
    }

    /// Yolk: the thought on ink, the yolk lands, the mark flies to 03's header (YolkIntro.swift).
    private func yolkStage(at date: Date, in proxy: GeometryProxy) -> some View {
        let layout = YolkIntroLayout(g: geometry(proxy))
        let frame: YolkIntroFrame? = playing ? YolkIntroFrame.at(elapsed(at: date), layout) : nil
        return ZStack {
            content
                .opacity(frame?.revealOpacity ?? 1)
                .offset(y: frame?.revealY ?? 0)
                .allowsHitTesting(frame?.interactive ?? true)
                .accessibilityHidden(!(frame?.interactive ?? true))
            if let frame {
                YolkIntroView(frame: frame, layout: layout, onSkip: { skip() })
            }
        }
        .frame(width: proxy.size.width, height: proxy.size.height)
    }

    private func pilotStage(at date: Date, in proxy: GeometryProxy) -> some View {
        let plan: IntroPlan? = playing ? plans.plan(for: geometry(proxy)) : nil
        let frame: IntroFrame = plan?.frame(at: elapsed(at: date)) ?? IntroPlan.resting
        return ZStack {
            content
                .opacity(frame.revealOpacity)
                .offset(y: frame.revealY)
                .allowsHitTesting(frame.interactive)
                .accessibilityHidden(!frame.interactive)
            if let plan {
                IntroView(frame: frame, geometry: plan.geometry, onSkip: { skip() })
            }
        }
        .frame(width: proxy.size.width, height: proxy.size.height)
    }

    /// The screen in screen coordinates. The reader is the safe area; the intro is laid out on the whole screen.
    private func geometry(_ proxy: GeometryProxy) -> IntroGeometry {
        let insets = proxy.safeAreaInsets
        return IntroGeometry(screenWidth: Double(proxy.size.width + insets.leading + insets.trailing),
                             screenHeight: Double(proxy.size.height + insets.top + insets.bottom),
                             safeTop: Double(insets.top), safeLeading: Double(insets.leading),
                             barHeight: Double(flowBarHeight))
    }

    /// 03's flow bar: 44, or its Skip label's line where Dynamic Type makes that taller (PilotNavBar's quiet Skip
    /// button is `.say` text at a 44 pt minimum), so the oven lands on the mark at every text size.
    private var flowBarHeight: CGFloat {
        max(PilotLayout.navHeight, PilotTextStyle.say.lineHeight * PilotTextStyle.say.scale(at: dynamicTypeSize))
    }

    /// Milliseconds on the intro's clock.
    private func elapsed(at date: Date) -> Double {
        if let still { return still }
        guard let start else { return 0 }
        return max(0, date.timeIntervalSince(start) * 1000)
    }

    private var overdue: Bool {
        guard playing, still == nil, let start else { return false }
        return Date().timeIntervalSince(start) * 1000 >= endMs
    }

    /// When the intro ends (ms).
    private var endMs: Double { KBDesign.isYolk ? YolkIntroBeat.end : plans.end }
    /// A skip jumps to the fly.
    private var skipTo: Double { KBDesign.isYolk ? YolkIntroBeat.fly0 : IntroBeat.dock0 }

    /// The side effects; the frames come from the clock. Starts the clock, clicks the lamp at 464 ms (not when a skip
    /// jumped over it), then ends the intro.
    private func beats() async {
        guard playing, still == nil else { return }
        let begin: Date
        if let start {
            begin = start
        } else {
            begin = Date()
            start = begin
            PilotSound.shared.prepare()
        }
        if KBDesign.isYolk {
            // The yolk lands (medium), the mark lands in the header (selection).
            for (ms, haptic) in [(YolkIntroBeat.yolkLands, Haptic.primary), (YolkIntroBeat.land, Haptic.selection)] {
                let wait = ms / 1000 - Date().timeIntervalSince(begin)
                if wait <= -0.1 { continue }
                if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
                if Task.isCancelled { return }
                Effects.play(haptic)
            }
        } else {
            let toLamp = IntroBeat.red / 1000 - Date().timeIntervalSince(begin)
            if toLamp > -0.1 {
                if toLamp > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(toLamp * 1_000_000_000))
                }
                if Task.isCancelled { return }
                Effects.play(.light)
                PilotSound.shared.play(.tick)
            }
        }
        while !Task.isCancelled {
            let left = endMs / 1000 - Date().timeIntervalSince(begin)
            if left <= 0 { break }
            try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000) + 1_000_000)
        }
        if Task.isCancelled { return }
        finish()
    }

    /// A tap before the fly jumps to it (1700 ms).
    private func skip() {
        guard playing, still == nil else { return }
        let now = Date()
        let t = start.map { now.timeIntervalSince($0) * 1000 } ?? 0
        guard t < skipTo else { return }
        start = now.addingTimeInterval(-skipTo / 1000)
        UserDefaults.standard.set(true, forKey: FirstRunRules.introSeenKey)
        run += 1
    }

    /// The intro is over (or cut short): 03 as it is, and the intro never plays again.
    private func finish() {
        guard playing, still == nil else { return }
        playing = false
        UserDefaults.standard.set(true, forKey: FirstRunRules.introSeenKey)
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }
}

/// The plan for the current screen, worked out once per geometry instead of on every frame. Main thread only.
final class IntroPlanCache {
    private var last: IntroPlan?

    func plan(for geometry: IntroGeometry) -> IntroPlan {
        if let last, last.geometry == geometry { return last }
        let plan = IntroPlan(geometry: geometry)
        last = plan
        return plan
    }

    /// When the intro ends (ms): 2320 on every phone measured (eng/tests/V4a).
    var end: Double { last?.end ?? IntroBeat.swap + IntroBeat.handOff }
}

// MARK: - One frame

/// One frame of the intro over 03, in the safe area's coordinates: the canvas patch over 03's own header mark (until
/// the oven lands on it), the oven (moved and resized, never scaled, so its vectors stay crisp) and the wordmark.
/// Hidden from VoiceOver. Before the fly a tap anywhere skips to it.
struct IntroView: View {
    let frame: IntroFrame
    let geometry: IntroGeometry
    var onSkip: () -> Void = {}

    var body: some View {
        ZStack {
            if frame.catchesTaps {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onSkip)
                    .ignoresSafeArea()
            }
            if frame.coversMark {
                PilotColor.canvas
                    .frame(width: patch.width, height: patch.height)
                    .position(point(patch.midX, patch.midY))
            }
            IntroOven(frame: frame)
                .frame(width: frame.oven.width, height: frame.oven.height)
                .scaleEffect(frame.ovenScale)
                .opacity(frame.ovenOpacity)
                .position(point(frame.oven.midX, frame.oven.midY))
            Wordmark()
                .frame(width: geometry.wordmark.width, height: geometry.wordmark.height)
                .opacity(frame.wordmarkOpacity)
                .position(point(geometry.wordmark.midX, geometry.wordmark.midY + frame.wordmarkY))
        }
        .allowsHitTesting(frame.catchesTaps)
        .accessibilityHidden(true)
    }

    /// 03's header mark, 2 pt around it, and 8 pt more below for 03's rise.
    private var patch: IntroRect {
        let d = geometry.dock
        return IntroRect(x: d.x - 2, y: d.y - 2, width: d.width + 4, height: d.height + 4 + IntroBeat.rise)
    }

    /// Screen coordinates to the safe area's.
    private func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x - geometry.safeLeading, y: y - geometry.safeTop)
    }
}

/// The oven mark as the intro lights it: OvenMark's layers in OvenMark's order, with the lamp grey (OvenPalette.off)
/// until it clicks red about its centre, the glow (OvenGlow) between the handle and the window, and the window as
/// dark glass or lamplight with the cream-white flash (OvenLight.flash) over it.
struct IntroOven: View {
    let frame: IntroFrame

    var body: some View {
        ZStack {
            OvenBody().fill(OvenPalette.light.body)
            OvenKnobs().fill(OvenPalette.light.knob)
            OvenLamp()
                .fill(frame.lampLit ? OvenPalette.light.lamp : OvenPalette.off.lamp)
                .scaleEffect(frame.lampScale, anchor: BrandBox.lampAnchor)
            OvenHandle().fill(OvenPalette.light.handle)
            if frame.glow > 0.001 {
                OvenGlow(amount: frame.glow)
            }
            OvenWindow().fill(frame.windowBase == .dark ? OvenPalette.off.window : OvenPalette.light.window)
            OvenWindow().fill(OvenLight.flash).opacity(frame.windowFlash)
            OvenPot().fill(OvenPalette.light.pot)
        }
        .aspectRatio(BrandBox.ovenAspect, contentMode: .fit)
    }
}
