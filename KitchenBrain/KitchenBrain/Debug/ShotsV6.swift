// ShotsV6.swift
// Kitchen Brain, direction "Pilot": package V6's screenshot shots (wave-2 plan, "Screenshot shots"). DEBUG only.
// The integrator makes ShotHarness.view(for:) try `shotV6` first.
//
//     "settings"      11-settings: the top of Settings with the sample household and no key saved
//     "settings-design" the same sheet opened at the Design block (Yolk / Pilot)
//     "settings-ai"   the same sheet opened at the AI block (its head 32 under the top)
//     "settings-end"  the same sheet opened at the end: Reminders and effects, Your data, About
//     "check"         11c-check: "Check my kitchen brain" before any key test
//
// The two scrolled shots are new in the screenshot round; CI takes them once they are listed in .github-shots.txt.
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
        case "settings-design":
            ShotData.useSampleHousehold()
            return AnyView(
                SettingsView(shotKeys: .noKeys, startAt: .design)
                    .modelContainer(ShotData.container())
                    .overlay(alignment: .top) { v6StatusBarGround }
            )
        case "settings-ai":
            ShotData.useSampleHousehold()
            return AnyView(
                SettingsView(shotKeys: .noKeys, startAt: .ai)
                    .modelContainer(ShotData.container())
                    .overlay(alignment: .top) { v6StatusBarGround }
            )
        case "settings-end":
            ShotData.useSampleHousehold()
            return AnyView(
                SettingsView(shotKeys: .noKeys, startAt: .end)
                    .modelContainer(ShotData.container())
                    .overlay(alignment: .top) { v6StatusBarGround }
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

    /// The shots show the Settings sheet full screen, so rows scrolled to the top would sit under the clock; a canvas
    /// strip over the status bar stands in for the sheet's own top edge (the app presents it as a sheet).
    @MainActor private static var v6StatusBarGround: some View {
        Color.clear
            .frame(height: 0)
            .background(PilotColor.canvas.ignoresSafeArea(edges: .top))
            .allowsHitTesting(false)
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
