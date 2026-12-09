// PilotEffectsDefaults.swift
// Kitchen Brain, direction "Pilot": the Effects switch's first-launch default (design-system.md 2.13).
// Foundation-only; uses the engine's `Effects.settingKey` (Services/EffectsRules.swift). The UIKit convenience
// `applyAtLaunch(defaults:)`, which reads Reduce Motion itself, is in PilotMotion.swift.

import Foundation

/// First launch only: Effects defaults to off when Reduce Motion is on (DECISION 2.13). After that only the user
/// changes it. Call once at launch: `applyAtLaunch()` from `KitchenBrainApp.init()`, or this from the app root's
/// `.onAppear` with the environment's Reduce Motion value.
enum PilotEffectsDefaults {
    /// When `Effects.settingKey` has never been written, writes `!reduceMotion`: off under Reduce Motion, otherwise
    /// on (the same as the engine's unset default). Writing both answers settles the first-launch decision, so turning
    /// Reduce Motion on later never switches Effects off by itself. A stored value is never changed.
    static func applyFirstLaunchDefault(reduceMotion: Bool, defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: Effects.settingKey) == nil else { return }
        defaults.set(!reduceMotion, forKey: Effects.settingKey)
    }
}
