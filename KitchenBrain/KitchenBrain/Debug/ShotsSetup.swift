// ShotsSetup.swift
// Kitchen Brain, "Sous" round, package setup-scan: its screenshot shots. DEBUG only. ShotHarness.view(for:) asks
// `shotSetup` after V1 to V6; it answers only these names.
//
//     "setup-rotation"         step 4 of the first run with the sample household: four everyday dinners picked
//                              (tacos, spaghetti, sheet-pan chicken, pizza) and Friday as the spice-it-up night
//     "setup-rotation-empty"   the same step as a new household meets it: nothing picked, "No thanks" on
//     "scan-photos"            the photo scan's camera with three photos in the tray and "Read 3 photos"
//     "scan-photos-found"      the three photos read together: the boxes on the cover photo, the crops, the add key
//     "plan-spice"             the Plan tab with the spice-it-up night two days out, empty: "Try something new"
//
// The setup shots hand FirstRunFlow a household directly (its shot init keeps no draft and never saves). The scan
// shots are ScanSession's DEBUG states over the bundled sample photo, cut into three shelf photos. The plan shot saves
// the sample household with the spice day moved two days out (a day the week leaves empty), so it reads the same on
// any weekday.

#if DEBUG
import SwiftData
import SwiftUI

extension ShotHarness {
    @MainActor static func shotSetup(_ name: String) -> AnyView? {
        switch name {
        case "setup-rotation":
            return AnyView(setupRotation(picked: true))
        case "setup-rotation-empty":
            return AnyView(setupRotation(picked: false))
        case "scan-photos":
            return AnyView(setupScan(.photos))
        case "scan-photos-found":
            return AnyView(setupScan(.photosFound))
        case "plan-spice":
            return AnyView(setupPlanSpice())
        default:
            return nil
        }
    }

    /// The rotation step with the sample household; `picked` keeps its four staples and Friday, else neither.
    @MainActor private static func setupRotation(picked: Bool) -> some View {
        var sample = Household.sample
        if !picked {
            sample.rules.rotation = []
            sample.rules.spiceDay = nil
        }
        return FirstRunFlow(onFinish: {}, household: sample, step: .rotation)
            .pilotRoot()
            .modelContainer(ShotData.container())
    }

    /// The scan cover in one of ScanSession's photo states, as ContentView's full-screen cover shows it.
    @MainActor private static func setupScan(_ shot: ScanSession.Shot) -> some View {
        ShotData.useSampleHousehold()
        return ScanGroceriesView(shot: shot)
            .environment(PilotRouter())
            .modelContainer(ShotData.container())
    }

    /// The Plan tab with the sample household's spice-it-up night two days from today.
    @MainActor private static func setupPlanSpice() -> some View {
        var sample = Household.sample
        let inTwo = Calendar.current.date(byAdding: .day, value: 2, to: Date()) ?? Date()
        sample.rules.spiceDay = Calendar.current.component(.weekday, from: inTwo)
        Household.save(sample)
        Household.markSetupCompleted()
        return PlanView()
            .environment(PilotRouter())
            .pilotRoot()
            .modelContainer(ShotData.container())
    }
}
#endif
