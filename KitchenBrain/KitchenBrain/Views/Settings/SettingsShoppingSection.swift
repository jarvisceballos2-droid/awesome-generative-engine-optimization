// SettingsShoppingSection.swift
// Kitchen Brain, CEO round, package Groceries: Settings → "Shopping", the same question as the first run's
// "Where do you shop?" step. Two value rows, "Stores" ("Target, Whole Foods, Amazon Fresh, Aldi and Publix") and
// "Area" ("Aventura, FL 33180"); either opens `GroceryStoresSheet`, which writes `ShoppingPrefs` and the other stores
// once, when it closes. The words are in Views/Groceries/StoresText.swift.

import SwiftUI

struct SettingsShoppingSection: View {
    @AppStorage(ShoppingPrefs.storageKey) private var prefs = ShoppingPrefs()
    @AppStorage(StoresText.otherKey) private var otherStores = ""
    @State private var showsStores = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(StoresText.settingsHead, kind: SettingsLook.head)
            VStack(spacing: 0) {
                SettingsValueRow(title: StoresText.storesRow,
                                 value: StoresText.storesValue(prefs, other: otherStores)) {
                    showsStores = true
                }
                .settingsLeadRow()
                SettingsValueRow(title: StoresText.areaRow, value: StoresText.areaValue(prefs)) {
                    showsStores = true
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
            SettingsNoteLine(text: StoresText.settingsNote)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.s)
        }
        .sheet(isPresented: $showsStores) {
            GroceryStoresSheet(prefs: prefs, other: otherStores) { newPrefs, newOther in
                if newPrefs != prefs { prefs = newPrefs }
                if newOther != otherStores { otherStores = newOther }
            }
        }
    }
}
