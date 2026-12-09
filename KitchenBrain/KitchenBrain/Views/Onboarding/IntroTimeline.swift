// IntroTimeline.swift
// Kitchen Brain, direction "Pilot": the first-launch intro (design-system.md 2.10) as pure functions of time.
// Ported line for line from design/a-pilot/w7/gen-intro.js, the generator of intro.html, so every frame matches the
// prototype and its stills: the same springs (SwiftUI spring(duration:bounce:) step responses, landed exactly), the
// same CSS curves and the same hand-off search. IntroView.swift draws one IntroFrame per display frame.
// Foundation only, so it is tested on Linux (eng/tests/V4a). Times are in milliseconds after the intro starts; lengths
// are in points, in screen coordinates (x from the left edge, y from the top of the screen, status bar included).

import Foundation

// MARK: - Beats

/// The beats (ms), named as gen-intro.js names them.
enum IntroBeat {
    /// The oven arrives with its lights off: opacity in 140 ms (ease-out), scale 0.96 -> 1 on spring(0.36, 0).
    static let arrive0: Double = 80, arriveFade: Double = 140, arriveLen: Double = 300
    /// The lamp clicks: down to 82% in 36 ms (ease-in), red at 464 (haptic and tick), back on spring(0.2, 0.25).
    static let click0: Double = 440, clickDown: Double = 36, red: Double = 464, clickLen: Double = 180
    /// The light comes on: the window flashes in 60 ms, its glow spreads in 90 ms.
    static let light0: Double = 510, lightUp: Double = 60, glowUp: Double = 90
    /// It settles to lamplight: the flash fades in 380 ms, the glow in 460 ms.
    static let settle0: Double = 680, flashDown: Double = 380, glowDown: Double = 460
    /// The wordmark rises 8 pt and fades in.
    static let wm0: Double = 800, wmDur: Double = 320
    /// The oven flies into 03's header slot on spring(0.4, 0); the wordmark lifts 4 pt and fades in 140 ms.
    static let dock0: Double = 1700, dockLen: Double = 520, wmOut: Double = 140
    /// 03 rises 8 pt and fades in, once the oven is clear of its title.
    static let revealDur: Double = 320, rise: Double = 8
    /// The oven lands: 03's own header mark appears under it and the flier fades off it in 100 ms.
    static let swap: Double = dock0 + dockLen
    static let handOff: Double = 100
    /// The stills: 01 (the flash at its peak) and 02 (the oven at rest over its name).
    static let stillA: Double = 640, stillB: Double = 1140
}

// MARK: - Curves

enum IntroCurve {
    /// SwiftUI spring(duration:bounce:) step response from rest; t in seconds.
    static func spring(_ t: Double, duration: Double, bounce: Double) -> Double {
        if t <= 0 { return 0 }
        let w0 = 2 * Double.pi / duration
        let z = 1 - bounce
        if z >= 1 { return 1 - exp(-w0 * t) * (1 + w0 * t) }
        let wd = w0 * (1 - z * z).squareRoot()
        return 1 - exp(-z * w0 * t) * (cos(wd * t) + (z * w0 / wd) * sin(wd * t))
    }

    static func smooth(_ u: Double) -> Double {
        if u <= 0 { return 0 }
        if u >= 1 { return 1 }
        return u * u * (3 - 2 * u)
    }

    /// A spring that lands exactly on 1 at `length` (s): the last residual is blended out over its final 30%.
    static func springTo1(_ t: Double, duration: Double, bounce: Double, length: Double) -> Double {
        if t <= 0 { return 0 }
        if t >= length { return 1 }
        let p = spring(t, duration: duration, bounce: bounce)
        return p + (1 - p) * smooth((t - 0.7 * length) / (0.3 * length))
    }

    /// CSS cubic-bezier(x1, y1, x2, y2) as a function of x, by bisection (40 steps), as the prototype does.
    static func bezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        var lo = 0.0
        var hi = 1.0
        var t = x
        for _ in 0..<40 {
            t = (lo + hi) / 2
            if cubic(t, x1, x2) < x { lo = t } else { hi = t }
        }
        return cubic(t, y1, y2)
    }

    private static func cubic(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t
    }

    /// Entrances (the wordmark, 03's rise): (0.2, 0.8, 0.2, 1).
    static func easeOut(_ x: Double) -> Double { bezier(0.2, 0.8, 0.2, 1, x) }
    /// Light settling, quick at first with a long tail: (0.25, 0.6, 0.3, 1).
    static func decay(_ x: Double) -> Double { bezier(0.25, 0.6, 0.3, 1, x) }
    /// Exits: (0.4, 0, 1, 1).
    static func easeIn(_ x: Double) -> Double { bezier(0.4, 0, 1, 1, x) }

    static func clamp(_ v: Double) -> Double { max(0, min(1, v)) }
}

// MARK: - The values, as functions of time (ms)

enum IntroTimeline {
    /// The oven's box: opacity and scale (about its centre).
    static func arrive(_ t: Double) -> (opacity: Double, scale: Double) {
        let x = t - IntroBeat.arrive0
        let o = IntroCurve.clamp(IntroCurve.easeOut(IntroCurve.clamp(x / IntroBeat.arriveFade)))
        let s = 0.96 + 0.04 * IntroCurve.springTo1(x / 1000, duration: 0.36, bounce: 0, length: IntroBeat.arriveLen / 1000)
        return (o, s)
    }

    /// The lamp: scale (about BrandBox.lampAnchor) and whether it is lit red.
    static func lamp(_ t: Double) -> (scale: Double, lit: Bool) {
        let x = t - IntroBeat.click0
        var s = 1.0
        if x > 0 && x <= IntroBeat.clickDown {
            s = 1 - 0.18 * IntroCurve.easeIn(x / IntroBeat.clickDown)
        } else if x > IntroBeat.clickDown {
            s = 0.82 + 0.18 * IntroCurve.springTo1((x - IntroBeat.clickDown) / 1000, duration: 0.2, bounce: 0.25,
                                                   length: (IntroBeat.clickLen - IntroBeat.clickDown) / 1000)
        }
        return (s, t >= IntroBeat.red)
    }

    /// The cream-white flash over lamplight: 0 off, 1 at the flash.
    static func flash(_ t: Double) -> Double {
        if t <= IntroBeat.light0 { return 0 }
        if t <= IntroBeat.light0 + IntroBeat.lightUp { return IntroCurve.easeOut((t - IntroBeat.light0) / IntroBeat.lightUp) }
        if t <= IntroBeat.settle0 { return 1 }
        return 1 - IntroCurve.decay(IntroCurve.clamp((t - IntroBeat.settle0) / IntroBeat.flashDown))
    }

    /// The light spilling over the oven's face (OvenGlow's amount).
    static func glow(_ t: Double) -> Double {
        if t <= IntroBeat.light0 { return 0 }
        if t <= IntroBeat.light0 + IntroBeat.glowUp { return IntroCurve.easeOut((t - IntroBeat.light0) / IntroBeat.glowUp) }
        if t <= IntroBeat.settle0 { return 1 }
        return 1 - IntroCurve.decay(IntroCurve.clamp((t - IntroBeat.settle0) / IntroBeat.glowDown))
    }

    /// The window under the flash, from dark glass to lit.
    static func windowOn(_ t: Double) -> Double {
        IntroCurve.clamp(IntroCurve.easeOut(IntroCurve.clamp((t - IntroBeat.light0) / IntroBeat.lightUp)))
    }

    /// The window as two layers: a base (dark glass until the light settles, then lamplight) and the cream-white
    /// flash over it at an opacity. gen-intro.js mixes the same two colours by the same amount.
    static func window(_ t: Double) -> (base: IntroWindow, flash: Double) {
        if t <= IntroBeat.light0 { return (.dark, 0) }
        if t <= IntroBeat.settle0 { return (.dark, windowOn(t)) }
        return (.lamplight, flash(t))
    }

    /// The wordmark: in (rises 8 pt), holds, out (lifts 4 pt).
    static func wordmark(_ t: Double) -> (opacity: Double, y: Double) {
        if t <= IntroBeat.wm0 { return (0, 8) }
        if t <= IntroBeat.wm0 + IntroBeat.wmDur {
            let u = (t - IntroBeat.wm0) / IntroBeat.wmDur
            return (IntroCurve.easeOut(IntroCurve.clamp(u / 0.6)), 8 * (1 - IntroCurve.easeOut(u)))
        }
        if t <= IntroBeat.dock0 { return (1, 0) }
        let u = IntroCurve.clamp((t - IntroBeat.dock0) / IntroBeat.wmOut)
        return (1 - IntroCurve.easeIn(u), -4 * IntroCurve.easeOut(u))
    }

    /// How far the oven has flown into 03's header slot, 0...1, on spring(0.4, 0), landed at 520 ms.
    static func dockProgress(_ t: Double) -> Double {
        IntroCurve.springTo1((t - IntroBeat.dock0) / 1000, duration: 0.4, bounce: 0, length: IntroBeat.dockLen / 1000)
    }

    /// 03 rising as one block from r0: opacity and its offset (pt, down).
    static func reveal(_ t: Double, from r0: Double) -> (opacity: Double, y: Double) {
        let u = IntroCurve.clamp((t - r0) / IntroBeat.revealDur)
        return (IntroCurve.easeOut(IntroCurve.clamp(u / 0.6)), IntroBeat.rise * (1 - IntroCurve.easeOut(u)))
    }

    /// The flier's own opacity: whole until it lands, then off the real mark in 100 ms (linear).
    static func handOff(_ t: Double) -> Double {
        if t <= IntroBeat.swap { return 1 }
        return 1 - IntroCurve.clamp((t - IntroBeat.swap) / IntroBeat.handOff)
    }
}

/// The window's base colour: OvenPalette.off.window (dark glass) or OvenPalette.light.window (lamplight).
enum IntroWindow: Equatable {
    case dark, lamplight
}

// MARK: - Geometry

struct IntroRect: Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    var maxY: Double { y + height }
    var midX: Double { x + width / 2 }
    var midY: Double { y + height / 2 }
}

/// Where everything sits on one screen (2.10). The oven: 152 pt wide, centred, its centre at 45.24% of the screen
/// height. The wordmark: 40 pt tall, centred, its top 30.29 pt under the oven. The slot: 03's header mark, 28 pt wide
/// at the margin, centred in the flow bar under the status bar. The title: its glyph tops, 12 + 7 under the bar.
/// On the 393 x 852 reference these are screens.html's numbers: oven (120.5, 312), wordmark (57.67, 489.22),
/// slot (20, 67.47), title 122.
struct IntroGeometry: Equatable {
    static let ovenWidth: Double = 152
    static let ovenAspect: Double = 600.0 / 580.0                    // BrandBox.ovenAspect
    static let ovenCentreY: Double = (312 + ovenWidth / ovenAspect / 2) / 852
    static let wordmarkHeight: Double = 40
    static let wordmarkAspect: Double = 5831.0 / 840.0                // BrandBox.wordmarkAspect
    static let wordmarkGap: Double = 489.22 - (312 + ovenWidth / ovenAspect)
    static let markWidth: Double = 28                                  // OvenMark().frame(width: 28) in PilotNavBar
    static let margin: Double = 20                                     // PilotLayout.margin
    static let standardBarHeight: Double = 44                          // PilotLayout.navHeight
    static let titleBelowBar: Double = 12 + 7                          // contentTopUnderBar, then display 34/40 glyph tops

    /// The mockups' phone: 393 x 852, a 59 pt status bar.
    static let reference = IntroGeometry(screenWidth: 393, screenHeight: 852, safeTop: 59)

    var screenWidth: Double
    var screenHeight: Double
    var safeTop: Double
    var safeLeading: Double
    /// 03's flow bar: 44, or taller when its Skip label grows with Dynamic Type.
    var barHeight: Double

    init(screenWidth: Double, screenHeight: Double, safeTop: Double, safeLeading: Double = 0,
         barHeight: Double = IntroGeometry.standardBarHeight) {
        self.screenWidth = screenWidth
        self.screenHeight = screenHeight
        self.safeTop = safeTop
        self.safeLeading = safeLeading
        self.barHeight = max(IntroGeometry.standardBarHeight, barHeight)
    }

    var oven: IntroRect {
        let w = IntroGeometry.ovenWidth
        let h = w / IntroGeometry.ovenAspect
        return IntroRect(x: (screenWidth - w) / 2, y: screenHeight * IntroGeometry.ovenCentreY - h / 2, width: w, height: h)
    }

    var wordmark: IntroRect {
        let h = IntroGeometry.wordmarkHeight
        let w = h * IntroGeometry.wordmarkAspect
        return IntroRect(x: (screenWidth - w) / 2, y: oven.maxY + IntroGeometry.wordmarkGap, width: w, height: h)
    }

    var dock: IntroRect {
        let w = IntroGeometry.markWidth
        let h = w / IntroGeometry.ovenAspect
        return IntroRect(x: safeLeading + IntroGeometry.margin, y: safeTop + (barHeight - h) / 2, width: w, height: h)
    }

    var titleTop: Double { safeTop + barHeight + IntroGeometry.titleBelowBar }

    /// The flier's box at dock progress p: moved and resized (never scaled), so the vectors redraw crisp. Exactly the
    /// slot once landed, so the hand-off to 03's own mark has no sub-point step.
    func flier(_ p: Double) -> IntroRect {
        let a = oven
        let b = dock
        if p <= 0 { return a }
        if p >= 1 { return b }
        let s = 1 + (b.width / a.width - 1) * p
        return IntroRect(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p, width: a.width * s, height: a.height * s)
    }
}

// MARK: - One screen's plan, and one frame of it

/// Everything one frame needs (drawn by IntroView, applied to 03 by IntroStage).
struct IntroFrame: Equatable {
    var oven: IntroRect
    var ovenOpacity: Double
    var ovenScale: Double
    var lampScale: Double
    var lampLit: Bool
    var windowBase: IntroWindow
    var windowFlash: Double
    var glow: Double
    var wordmarkOpacity: Double
    var wordmarkY: Double
    /// 03 under the intro.
    var revealOpacity: Double
    var revealY: Double
    /// 03's own header mark is still covered (until the oven lands on it).
    var coversMark: Bool
    /// A tap skips to the fly (until it starts).
    var catchesTaps: Bool
    /// 03 takes touches and VoiceOver (once it starts to rise).
    var interactive: Bool
}

struct IntroPlan: Equatable {
    let geometry: IntroGeometry
    /// When 03 starts to rise (ms): 1960 on the reference phone.
    let reveal0: Double

    init(geometry: IntroGeometry) {
        self.geometry = geometry
        self.reveal0 = IntroPlan.revealStart(for: geometry)
    }

    /// The intro is over (ms): the flier has faded off the mark and 03 has risen.
    var end: Double { max(IntroBeat.swap + IntroBeat.handOff, reveal0 + IntroBeat.revealDur) }

    /// 03 starts to rise only once the oven has cleared its title by 4 pt for the whole rise, so nothing ever crosses
    /// the rising title: from the fly, in 10 ms steps (never after the landing, where it is always clear).
    static func revealStart(for g: IntroGeometry) -> Double {
        var r0 = IntroBeat.dock0
        while r0 < IntroBeat.swap && !isClear(r0, g) { r0 += 10 }
        return r0
    }

    static func isClear(_ r0: Double, _ g: IntroGeometry) -> Bool {
        for i in 0...Int(IntroBeat.revealDur / 2) {
            let t = r0 + Double(2 * i)
            let v = IntroTimeline.reveal(t, from: r0)
            if v.opacity > 0.01 && g.flier(IntroTimeline.dockProgress(t)).maxY + 4 > g.titleTop + v.y { return false }
        }
        return true
    }

    func frame(at t: Double) -> IntroFrame {
        let a = IntroTimeline.arrive(t)
        let l = IntroTimeline.lamp(t)
        let w = IntroTimeline.window(t)
        let m = IntroTimeline.wordmark(t)
        let r = IntroTimeline.reveal(t, from: reveal0)
        // The flier holds the landed value through the hand-off.
        let box = geometry.flier(IntroTimeline.dockProgress(min(t, IntroBeat.swap)))
        return IntroFrame(oven: box, ovenOpacity: a.opacity * IntroTimeline.handOff(t), ovenScale: a.scale,
                          lampScale: l.scale, lampLit: l.lit, windowBase: w.base, windowFlash: w.flash,
                          glow: IntroTimeline.glow(t), wordmarkOpacity: m.opacity, wordmarkY: m.y,
                          revealOpacity: r.opacity, revealY: r.y, coversMark: t < IntroBeat.swap,
                          catchesTaps: t < IntroBeat.dock0, interactive: t >= reveal0)
    }

    /// No intro: 03 as it is.
    static let resting = IntroFrame(oven: IntroRect(x: 0, y: 0, width: 0, height: 0), ovenOpacity: 0, ovenScale: 1,
                                    lampScale: 1, lampLit: true, windowBase: .lamplight, windowFlash: 0, glow: 0,
                                    wordmarkOpacity: 0, wordmarkY: 0, revealOpacity: 1, revealY: 0, coversMark: false,
                                    catchesTaps: false, interactive: true)
}
