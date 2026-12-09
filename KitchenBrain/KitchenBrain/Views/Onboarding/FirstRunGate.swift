// FirstRunGate.swift
// Kitchen Brain, direction "Pilot": the first-run gate (screens spec 1.1 and section 2). Package V4.
// KitchenBrainApp wraps its root with it, in the release path and in the DEBUG else-branch, and changes nothing else:
//
//     FirstRunGate { ContentView(storeOutcome: storeOutcome) }
//
// Until the household is set up it shows the first-run flow (FirstRunFlow: 03, 04, 09), with the intro (01, 02) over
// 03 on the very first launch; then `content`. The check runs once, in init (never in a body). People who already use
// the app (the setup flag, or any saved household) get `content` in the first frame and never see the intro.

import SwiftUI
import UIKit

@MainActor
struct FirstRunGate<Content: View>: View {
    @State private var start: FirstRunRules.Start
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
        _start = State(initialValue: FirstRunLaunch.start())
    }

    var body: some View {
        ZStack {
            switch start {
            case .app:
                content()
                    .transition(.opacity)
            case .setup(let intro):
                IntroStage(playsIntro: intro) {
                    FirstRunFlow(onFinish: { finishSetup() })
                }
                .pilotRoot()
                .transition(.opacity)
            }
        }
    }

    /// Continue on the last step, or Skip on any step: the setup is done for good, and the tabs come in with a
    /// 150 ms cross-fade (no slide, in every Effects and Reduce Motion setting).
    private func finishSetup() {
        Household.markSetupCompleted()
        withAnimation(PilotMotion.fade) {
            start = .app
        }
    }
}

/// The launch check (screens spec 1.1 and 2.1): reads UserDefaults, Effects, Reduce Motion and VoiceOver once, and
/// makes the two launch writes (FirstRunRules has the decision).
@MainActor
enum FirstRunLaunch {
    #if DEBUG
    /// The `-firstRun YES` launch argument is honoured once per process.
    private static var handledFirstRunArgument = false
    #endif

    static func start(_ defaults: UserDefaults = .standard) -> FirstRunRules.Start {
        #if DEBUG
        let force = takeFirstRunArgument(defaults)
        #else
        let force = false
        #endif
        let setupCompleted = Household.isSetupCompleted(defaults)
        let inputs = FirstRunRules.Inputs(setupCompleted: setupCompleted,
                                          introSeen: defaults.bool(forKey: FirstRunRules.introSeenKey),
                                          forceFirstRun: force,
                                          sampleKitchen: defaults.bool(forKey: FirstRunRules.sampleKitchenKey),
                                          effectsOn: Effects.isOn(defaults),
                                          reduceMotion: UIAccessibility.isReduceMotionEnabled,
                                          voiceOver: UIAccessibility.isVoiceOverRunning,
                                          updatingFromOldVersion: setupCompleted
                                              && !defaults.bool(forKey: Household.setupCompletedKey))
        if FirstRunRules.marksSetupCompleted(inputs) {
            Household.markSetupCompleted(defaults)
        }
        return FirstRunRules.start(inputs)
    }

    #if DEBUG
    /// True on the first read in this process when the app was launched with `-firstRun YES`; it then clears the
    /// setup flag, introSeenKey and an earlier unfinished run's draft (SetupDraft), so the flow (and the intro) can be
    /// seen from its first step on a phone that is already set up.
    private static func takeFirstRunArgument(_ defaults: UserDefaults) -> Bool {
        guard !handledFirstRunArgument else { return false }
        handledFirstRunArgument = true
        guard defaults.bool(forKey: FirstRunRules.firstRunKey) else { return false }
        defaults.removeObject(forKey: Household.setupCompletedKey)
        defaults.removeObject(forKey: FirstRunRules.introSeenKey)
        SetupDraft.clear(defaults)
        return true
    }
    #endif
}
