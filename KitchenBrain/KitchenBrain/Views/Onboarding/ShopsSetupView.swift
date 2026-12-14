// ShopsSetupView.swift
// Kitchen Brain, CEO round, package Groceries: "Where do you shop?", the last step of the first run.
//
//     ShopsSetupView(prefs: $prefs, other: $otherStores, onSkip: finish, onFinish: finish)
//
// The store chips (Target, Whole Foods, Amazon Fresh, Aldi and Publix on by default, more to turn on), "Other stores"
// as text, and the area: "Aventura, FL" and "33180" prefilled. FirstRunFlow keeps the answers and saves them with
// the household when the flow ends. The words are in Views/Groceries/StoresText.swift.

import SwiftUI

struct ShopsSetupView: View {
    @Binding var prefs: ShoppingPrefs
    @Binding var other: String
    /// Skip: the setup ends with what is set (the defaults, unless changed).
    let onSkip: () -> Void
    /// "Open my kitchen": the setup ends.
    let onFinish: () -> Void

    var body: some View {
        SetupPage(bar: .flow(step: FirstRunFlow.stepCount, of: FirstRunFlow.stepCount, onSkip: onSkip),
                  key: SetupText.finishKey, onKey: onFinish) {
            VStack(alignment: .leading, spacing: 0) {
                SetupHeading(title: StoresText.setupTitle, subtitle: StoresText.setupSubtitle)
                GroceryStorePicker(prefs: $prefs, other: $other)
                    .padding(.top, PilotSpace.xl)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }
}
