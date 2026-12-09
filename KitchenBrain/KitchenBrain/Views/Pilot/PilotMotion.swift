// PilotMotion.swift
// Kitchen Brain, direction "Pilot": the curves, springs and gates of design-system.md 2.1 and 2.2, as
// handoff/pilot/Theme.swift.txt declares them. The pop and rise modifiers that play them (PilotPopIn,
// `.pilotPopIn`, `.pilotRiseIn` and their transitions) belong to the components files.

import SwiftUI
import UIKit

// MARK: - Motion (2.2)

enum PilotMotion {
    static let press = Animation.spring(duration: 0.2, bounce: 0)
    static let keyDown = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.09)
    static let keyUp = Animation.spring(duration: 0.32, bounce: 0.3)
    static let release = Animation.spring(duration: 0.42, bounce: 0.3)
    static let select = Animation.spring(duration: 0.36, bounce: 0)
    static let deselect = Animation.spring(duration: 0.3, bounce: 0)
    static let photoGrow = Animation.spring(duration: 0.36, bounce: 0.15)
    static let lamp = Animation.spring(duration: 0.2, bounce: 0.25)
    static let fly = Animation.spring(duration: 0.4, bounce: 0)
    static let fade = Animation.easeOut(duration: 0.15)
    static let float = Animation.timingCurve(0.2, 0.7, 0.3, 1, duration: 0.6)

    static let seatFace = Spring(duration: 0.3, bounce: 0.4)
    static let flameY = Spring(duration: 0.36, bounce: 0.32)
    static let flameX = Spring(duration: 0.42, bounce: 0.2)

    /// Things that go away: 140 ms (vote row, check), 120 ms (unseat flame), 200 ms (unseat red).
    static func leave(_ seconds: Double = 0.14) -> Animation { .timingCurve(0.4, 0, 1, 1, duration: seconds) }
    /// Ease-out (.2, .8, .2, 1): "+1" 0.22, red spread 0.24, tick kick 0.2, wordmark 0.32.
    static func soft(_ seconds: Double) -> Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: seconds) }

    /// Pilot knob home to 0 carrying the release speed. `velocity` is pt/s; SwiftUI wants it relative to the distance.
    static func springBack(from x: CGFloat, velocity: CGFloat) -> Animation {
        let relative: Double = x > 0.5 ? Double(velocity / -x) : 0
        return .interpolatingSpring(duration: 0.42, bounce: 0.25, initialVelocity: relative)
    }

    /// A tap at rest: the knob runs home by itself (560 ms from 0).
    static func ignite(from x: CGFloat, travel: CGFloat) -> Animation {
        let ms: CGFloat = 300 + 260 * (1 - min(1, max(0, x / max(travel, 1))))
        return .timingCurve(0.45, 0, 0.35, 0.95, duration: Double(ms) / 1000)
    }

    /// Released past the third tick or flung: the knob completes the turn, keeping the finger's speed.
    static func finish(from x: CGFloat, travel: CGFloat, velocity: CGFloat) -> Animation {
        let d: CGFloat = max(1, travel - x)
        let ms: CGFloat = min(320, max(140, 110 + 1.2 * d))
        let slope: CGFloat = max(0, velocity) * ms / 1000 / d
        return .timingCurve(0.25, Double(min(0.9, 0.25 * slope)), 0.6, 0.95, duration: Double(ms) / 1000)
    }

    /// A pop: starts at `from`, overshoots to `peak`, settles at `to`. `startVelocity` (value units per second) was
    /// solved numerically for the peak with the prototype's spring (work/springs.py).
    struct Pop {
        var from: Double
        var to: Double
        var peak: Double
        var spring: Spring
        var startVelocity: Double
        var settle: TimeInterval
        var fadeIn: TimeInterval
    }

    static let checkPop = Pop(from: 0.5, to: 1, peak: 1.12, spring: Spring(duration: 0.3, bounce: 0.3),
                              startVelocity: 15.684, settle: 0.41, fadeIn: 0.04)
    static let namePop = Pop(from: 0.6, to: 1.2, peak: 1.32, spring: Spring(duration: 0.42, bounce: 0.45),
                             startVelocity: 7.364, settle: 0.73, fadeIn: 0.06)
    static let joinPop = Pop(from: 0.6, to: 1.0, peak: 1.12, spring: Spring(duration: 0.42, bounce: 0.45),
                             startVelocity: 7.121, settle: 0.73, fadeIn: 0.06)
    static let platePop = Pop(from: 0.5, to: 1, peak: 1.1, spring: Spring(duration: 0.24, bounce: 0.3),
                              startVelocity: 17.863, settle: 0.33, fadeIn: 0.06)

    /// A spring struck at rest: 0 -> out -> 0. On spring(0.3, 0.4) a start speed of 1/s peaks at 0.02382 after 55 ms.
    struct Kick {
        var spring = Spring(duration: 0.3, bounce: 0.4)
        var duration: TimeInterval = 0.36
        var delay: TimeInterval = 0.02
        static let unitPeak = 0.02382
        func startVelocity(forPeak peak: Double) -> Double { peak / Kick.unitPeak }
    }

    /// Quick-answer emoji: rotation -14 deg (-588 deg/s), scale +0.30 (+12.6/s), rise -2 pt (-84 pt/s).
    static let emojiKick = Kick()

    /// How long the voter's row waits after the morph starts (2.5): 90 ms on a 112 pt card, 130 ms on 142 pt.
    static func rowWait(selectedHeight h1: CGFloat) -> TimeInterval { h1 > 112.5 ? 0.13 : 0.09 }

    /// The pilot's ticks, as fractions of its travel.
    static let pilotTicks: [CGFloat] = [0.3, 0.6, 0.9]

    /// Full motion: Effects on and Reduce Motion off (2.1).
    static func isFull(effectsOn: Bool, reduceMotion: Bool) -> Bool { effectsOn && !reduceMotion }

    /// `motion` when full, otherwise the 150 ms fade.
    static func animation(_ motion: Animation, full: Bool) -> Animation { full ? motion : fade }

    /// `motion` with full motion; the 150 ms fade under Reduce Motion with Effects on; nil (instant) with Effects off.
    static func gated(_ motion: Animation, effectsOn: Bool, reduceMotion: Bool) -> Animation? {
        guard effectsOn else { return nil }
        return reduceMotion ? fade : motion
    }
}

// MARK: - Effects default at launch (2.13)

extension PilotEffectsDefaults {
    /// `applyFirstLaunchDefault` with the system's Reduce Motion setting, for `KitchenBrainApp.init()`
    /// (main actor) before the first view exists.
    @MainActor
    static func applyAtLaunch(defaults: UserDefaults = .standard) {
        applyFirstLaunchDefault(reduceMotion: UIAccessibility.isReduceMotionEnabled, defaults: defaults)
    }
}
