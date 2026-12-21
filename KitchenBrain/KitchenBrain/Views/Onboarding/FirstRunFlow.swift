// FirstRunFlow.swift
// Kitchen Brain, direction "Pilot": the first-run questionnaire behind one StepBars (screens spec section 2): 03 "Who's
// at the table?" (step 1, TableSetupView), 04 "Who eats what?" (step 2, DietSetupView) and 09 "How long on a
// weeknight?" (step 3, WeeknightsSetupView). Package V4. Sous round: step 4, "What's on repeat at your house?"
// (RotationSetupView): the easy dinners they make all the time, and one spice-it-up night. CEO round (package
// Groceries): step 5, "Where do you shop?" (ShopsSetupView): the stores to compare prices at and the area (Aventura, FL 33180 prefilled). Its answers are
// `ShoppingPrefs` and the "Other stores" text, saved with the household when the flow ends (and kept as the cook
// goes, so a flow that comes back halfway still has them).
//
//     FirstRunFlow(onFinish: { finishSetup() })     // FirstRunGate, under the intro
//
// - The steps edit one local household. It is saved (`Household.save`) once, when the flow ends: "Open my
//   kitchen" on the shops step, or Skip on any step ("Skip" keeps what is set; on 03 untouched, that is one adult). Then `onFinish`,
//   which marks the setup completed and shows the app with a 150 ms cross-fade.
// - Household.isSetupCompleted() is true once any household is saved, so the household itself is never written
//   mid-flow. The answers and the step are kept as a draft instead (SetupDraft, keys the gate never reads): at each
//   step and whenever the app leaves the foreground, because iOS may end it in the background. When the flow comes
//   back (the app was ended or quit halfway), it opens on the step it was on, with everyone and every answer from the
//   draft. The one real save removes the draft.
// - Steps change with the same 150 ms cross-fade, in every Effects and Reduce Motion setting; the first run has no
//   back step (the stills' flow bar has none).
// - The intro's landing slot (IntroView.swift): step 1's `PilotNavBar(.flow(step: 1, of: stepCount, onSkip:))` sits flush
//   with the top of the safe area, across the full width, under no system navigation bar (SetupPage), and the title
//   starts 12 pt under it.

import SwiftUI

struct FirstRunFlow: View {
    /// The raw value names the step in the draft.
    enum Step: String, Hashable {
        case table, diet, weeknights, rotation, shops
    }

    /// How many steps the bar shows.
    static let stepCount = 5

    /// Continue on the last step, or Skip on any step, after the household is saved.
    let onFinish: () -> Void

    @State private var household: Household
    @State private var step: Step
    @State private var shopping = ShoppingPrefs.current()
    @State private var otherStores = UserDefaults.standard.string(forKey: StoresText.otherKey) ?? ""
    private let asking: UUID?
    private let selected: UUID?
    /// The real first run keeps a draft (SetupDraft); shots and previews never read or write it.
    private let keepsDraft: Bool

    @Environment(\.scenePhase) private var scenePhase

    /// The first run: the draft and its step when an earlier launch left one; else the saved household, else just
    /// "Me", on 03.
    init(onFinish: @escaping () -> Void) {
        let resumed = SetupDraft.resume()
        let resumedStep: Step = resumed.step.flatMap { Step(rawValue: $0) } ?? .table
        self.init(onFinish: onFinish, household: resumed.household, step: resumedStep, asking: nil, selected: nil,
                  keepsDraft: true)
    }

    /// Shots and previews: a given household on a given step; `asking` is the 03 card that asks, `selected` the
    /// person 04 opens on. No draft is read or written.
    init(onFinish: @escaping () -> Void, household: Household, step: Step, asking: UUID? = nil,
         selected: UUID? = nil) {
        self.init(onFinish: onFinish, household: household, step: step, asking: asking, selected: selected,
                  keepsDraft: false)
    }

    private init(onFinish: @escaping () -> Void, household: Household, step: Step, asking: UUID?, selected: UUID?,
                 keepsDraft: Bool) {
        self.onFinish = onFinish
        _household = State(initialValue: household)
        _step = State(initialValue: step)
        self.asking = asking
        self.selected = selected
        self.keepsDraft = keepsDraft
    }

    var body: some View {
        ZStack {
            switch step {
            case .table:
                TableSetupView(household: $household,
                               mode: .firstRun(onSkip: finish, onContinue: { go(.diet) }),
                               asking: asking)
                    .transition(.opacity)
            case .diet:
                DietSetupView(household: $household,
                              mode: .firstRun(onSkip: finish, onContinue: { go(.weeknights) }),
                              selected: selected)
                    .transition(.opacity)
            case .weeknights:
                WeeknightsSetupView(rules: $household.rules, onSkip: finish, onFinish: { go(.rotation) })
                    .transition(.opacity)
            case .rotation:
                RotationSetupView(rules: $household.rules,
                                  mode: .firstRun(onSkip: finish, onContinue: { go(.shops) }))
                    .transition(.opacity)
            case .shops:
                ShopsSetupView(prefs: $shopping, other: $otherStores, onSkip: finish, onFinish: finish)
                    .transition(.opacity)
            }
        }
        .background(PilotColor.canvas)
        .onChange(of: scenePhase) { _, phase in
            // Inactive comes first on the way to the background, and when the app switcher opens.
            if phase != .active { keepDraft() }
        }
    }

    private func go(_ next: Step) {
        keepDraft(on: next)
        withAnimation(PilotMotion.fade) {
            step = next
        }
    }

    /// The household and the step (`current`, or the one showing) as the draft.
    private func keepDraft(on current: Step? = nil) {
        guard keepsDraft else { return }
        SetupDraft.write(household, step: (current ?? step).rawValue)
        saveShopping()
    }

    /// The one save, then the gate takes over.
    private func finish() {
        Household.save(household)
        if keepsDraft { saveShopping() }
        if keepsDraft { SetupDraft.clear() }
        onFinish()
    }

    /// The stores and area, as the first run has them (shots and previews never write them).
    private func saveShopping() {
        ShoppingPrefs.save(StoresText.cleaned(shopping))
        UserDefaults.standard.set(StoresText.cleanOther(otherStores), forKey: StoresText.otherKey)
    }
}
