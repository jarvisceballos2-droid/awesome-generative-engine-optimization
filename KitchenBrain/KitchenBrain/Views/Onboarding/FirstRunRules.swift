// FirstRunRules.swift
// Kitchen Brain, direction "Pilot": what the first-run gate shows at launch (screens spec 1.1 and 2.1,
// design-system.md 2.10, 2.13 and 2.14). Foundation only, so the decision table is tested on Linux (eng/tests/V4a);
// FirstRunGate.swift reads the inputs (UserDefaults, Effects, UIAccessibility) and makes the writes.

import Foundation

enum FirstRunRules {
    /// Set at the intro's end or on a skip; the intro never plays again.
    static let introSeenKey = "pilot.introSeen"
    /// DEBUG launch argument `-firstRun YES`: clears the setup flag and introSeenKey for that run, so the first-run
    /// flow can be seen and screenshotted on a phone that is already set up.
    static let firstRunKey = "firstRun"
    /// Launch argument `-sampleKitchen YES` (LaunchOptions in ContentView.swift): screenshot runs start on the tabs,
    /// so it also counts as a finished setup.
    static let sampleKitchenKey = "sampleKitchen"

    enum Start: Equatable {
        /// The app (ContentView).
        case app
        /// The first-run flow (03, 04, 09), with or without the intro over 03.
        case setup(intro: Bool)
    }

    struct Inputs: Equatable {
        /// Household.isSetupCompleted(): the flag, or any saved household.
        var setupCompleted: Bool
        var introSeen: Bool
        /// The DEBUG `firstRun` argument, on its first read in this process.
        var forceFirstRun: Bool = false
        var sampleKitchen: Bool = false
        var effectsOn: Bool = true
        var reduceMotion: Bool = false
        var voiceOver: Bool = false
        /// A household saved by a version from before this first run, which never set the setup flag
        /// (`Household.setupCompletedKey`): `setupCompleted` is true only because of that household. The setup then
        /// runs once, from that household (SetupDraft.resume), so the people updating see the intro and the new
        /// questions too; its end (or Skip) sets the flag for good.
        var updatingFromOldVersion: Bool = false
    }

    static func start(_ inputs: Inputs) -> Start {
        if inputs.forceFirstRun {
            // The argument clears introSeen as well, so the intro plays if it may.
            return .setup(intro: playsIntro(introSeen: false, effectsOn: inputs.effectsOn,
                                            reduceMotion: inputs.reduceMotion, voiceOver: inputs.voiceOver))
        }
        if inputs.sampleKitchen || (inputs.setupCompleted && !inputs.updatingFromOldVersion) { return .app }
        return .setup(intro: playsIntro(introSeen: inputs.introSeen, effectsOn: inputs.effectsOn,
                                        reduceMotion: inputs.reduceMotion, voiceOver: inputs.voiceOver))
    }

    /// Once, with Effects on, Reduce Motion off and VoiceOver off; otherwise 03 shows at once.
    static func playsIntro(introSeen: Bool, effectsOn: Bool, reduceMotion: Bool, voiceOver: Bool) -> Bool {
        !introSeen && effectsOn && !reduceMotion && !voiceOver
    }

    /// The setup flag is written when the setup ends, and at launch for a sample-kitchen run.
    static func marksSetupCompleted(_ inputs: Inputs) -> Bool {
        !inputs.forceFirstRun && inputs.sampleKitchen
    }
}
