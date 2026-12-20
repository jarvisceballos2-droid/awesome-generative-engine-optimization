// ShotsV4.swift
// Kitchen Brain, direction "Pilot": package V4's screenshot shots (wave-2 plan, "Screenshot shots"; screens spec 14.2).
// DEBUG only. ShotHarness.view(for:) asks `shotV4` in its turn (V1 to V6); it answers only these names.
//
//     "intro-a"     01-intro-a.png: the intro at 640 ms, the flash at its peak
//     "intro-b"     02-intro-b.png: the intro at 1140 ms, the oven at rest over its name
//     "table"       03-table.png: step 1 with the sample household, Dad asking "How old is Dad?"
//     "diet"        04-diet.png: step 2 with the sample household, Lucy selected
//     "weeknights"  09-weeknights (no still): step 3 with the sample household
//     "household"   11b-household (no still): the household editor's root, 03 in edit mode, with the sample household
//
// All of them show the first run or the editor, so none calls ShotData.useSampleHousehold(): the screens are handed
// `Household.sample` directly, through the internal inits FirstRunFlow and HouseholdEditorView keep for this, and
// nothing is saved (the flow shots never finish and keep no draft; the editor shot passes `persists: false`). The intro
// shots are frozen frames of the real intro (IntroStage(stillAt:)): no clock, no haptic, no sound. 03 sits under the
// intro at opacity 0 at both times, so it is left out (Color.clear). Nothing animates on its own; the person colours
// come from PersonTints, which gives the sample Elena honey, Rosa sage, Mateo sky, Lucy lilac and Dad sea.

#if DEBUG
import SwiftData
import SwiftUI

extension ShotHarness {
    @MainActor static func shotV4(_ name: String) -> AnyView? {
        switch name {
        case "intro-a":
            return AnyView(v4IntroStill(KBDesign.isYolk ? YolkIntroBeat.stillA : IntroBeat.stillA))
        case "intro-b":
            return AnyView(v4IntroStill(KBDesign.isYolk ? YolkIntroBeat.stillB : IntroBeat.stillB))
        case "table":
            return AnyView(v4Flow(.table))
        case "diet":
            return AnyView(v4Flow(.diet))
        case "weeknights":
            return AnyView(v4Flow(.weeknights))
        case "household":
            return AnyView(v4Household())
        default:
            return nil
        }
    }

    @MainActor private static func v4IntroStill(_ ms: Double) -> some View {
        IntroStage(stillAt: ms) {
            Color.clear
        }
        .pilotRoot()
        .modelContainer(ShotData.container())
    }

    /// The first run on `step` with the sample household: on 03 the last person (Dad) asks; 04 opens on Lucy.
    @MainActor private static func v4Flow(_ step: FirstRunFlow.Step) -> some View {
        let sample = Household.sample
        let lucy = sample.members.first(where: { $0.name == "Lucy" })?.id
        return FirstRunFlow(onFinish: {}, household: sample, step: step,
                            asking: step == .table ? sample.members.last?.id : nil,
                            selected: lucy)
            .pilotRoot()
            .modelContainer(ShotData.container())
    }

    @MainActor private static func v4Household() -> some View {
        HouseholdEditorView(household: Household.sample, persists: false)
            .pilotRoot()
            .modelContainer(ShotData.container())
    }
}
#endif
