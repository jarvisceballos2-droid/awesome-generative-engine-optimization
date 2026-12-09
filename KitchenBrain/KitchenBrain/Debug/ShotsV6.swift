// ShotsV6.swift
// Kitchen Brain, direction "Pilot": package V6's screenshot shots (wave-2 plan, "Screenshot shots"). DEBUG only.
// The integrator makes ShotHarness.view(for:) try `shotV6` first.
//
//     "settings"  11-settings: the top of Settings with the sample household and no key saved
//     "check"     11c-check: "Check my kitchen brain" before any key test
//
// No network, AI, permission prompt, sound or Keychain access: the AI block starts from `SettingsKeyState.noKeys`
// (SettingsView(shotKeys:)), and the check screen gets its BrainLines and cookbook value through its DEBUG init, worked
// out here first (blocking on the cookbook is fine in DEBUG, as in ShotData.dishes). Nothing animates on appear.

#if DEBUG
import SwiftData
import SwiftUI

extension ShotHarness {
    @MainActor static func shotV6(_ name: String) -> AnyView? {
        switch name {
        case "settings":
            ShotData.useSampleHousehold()
            return AnyView(
                SettingsView(shotKeys: .noKeys)
                    .modelContainer(ShotData.container())
            )
        case "check":
            ShotData.useSampleHousehold()
            let known = v6KitchenBrain()
            return AnyView(
                KitchenCheckView(shotLines: known.lines, shotCookbook: known.cookbook)
                    .pilotRoot()
                    .modelContainer(ShotData.container())
            )
        default:
            return nil
        }
    }

    /// The BrainLines for the saved (sample) household and the "Cookbook" value, from the loaded cookbook.
    @MainActor private static func v6KitchenBrain() -> (lines: [String], cookbook: String?) {
        _ = RecipeLibrary.all                                   // waits for the one cookbook load (DEBUG only)
        guard let index = RecipeLibrary.loadedIndex else { return ([], nil) }
        let lines = BrainLines.lines(household: Household.current(), index: index)
        let cookbook = SettingsText.cookbookValue(count: index.recipes.count, milliseconds: RecipeLibrary.loadMilliseconds)
        return (lines, cookbook)
    }
}
#endif
