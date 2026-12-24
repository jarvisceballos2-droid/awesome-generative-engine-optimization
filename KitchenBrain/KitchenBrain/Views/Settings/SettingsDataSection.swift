// SettingsDataSection.swift
// Kitchen Brain, direction "Pilot": Settings → "Sounds and effects", "Your data" and "About" (screens spec 11.1,
// spec (d7) "Effects" and "Sample data", KB-18), package V6.

import SwiftData
import SwiftUI

/// "Sounds and effects": `EffectsRow()` (11.3), with the hair line along its top like every Settings row. The
/// use-it-up reminder is gone with expiry dates; ContentView cancels any reminder an older build left pending.
struct SettingsRemindersSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(SettingsText.remindersHead, kind: SettingsLook.head)
            EffectsRow()
                .padding(.top, PilotSpace.m)    // rows start 12 under a head (design-system 3.19, 3.25)
                .settingsLeadRow()
        }
    }
}

/// "Your data" (KB-18): "Add sample food" (a dialog with the three choices), "Remove sample data" (only does something
/// while there is sample data) and "Erase all data" (asks first; the household stays).
struct SettingsDataSection: View {
    /// The key `SampleData.load(into:replaceHousehold: true)` keeps the cook's household under (KB-18).
    private static let savedHouseholdKey = "sampleData.savedHousehold"

    @Binding var toast: PilotToastItem?
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<PantryItem> { item in item.notes == "Sample" }) private var sampleRows: [PantryItem]
    @State private var askingSample = false
    @State private var askingErase = false
    @State private var changes = 0

    /// Sample rows in the kitchen, or a household kept aside by "Add food and sample family".
    private var hasSample: Bool {
        _ = changes
        return !sampleRows.isEmpty || !(UserDefaults.standard.string(forKey: Self.savedHouseholdKey) ?? "").isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(SettingsText.dataHead, kind: SettingsLook.head)
            VStack(spacing: 0) {
                SettingsLinkRow(title: SettingsText.addSample) { askingSample = true }
                    .settingsLeadRow()
                    .confirmationDialog(SettingsText.sampleDialogTitle, isPresented: $askingSample,
                                        titleVisibility: .visible) {
                        Button(SettingsText.sampleFoodOnly) { addSample(family: false) }
                        Button(SettingsText.sampleWithFamily) { addSample(family: true) }
                        Button(SettingsText.cancel, role: .cancel) {}
                    } message: {
                        Text(SettingsText.sampleDialogMessage)
                    }
                SettingsLinkRow(title: SettingsText.removeSample) { removeSample() }
                    .disabled(!hasSample)
                    .opacity(hasSample ? 1 : 0.4)
                SettingsLinkRow(title: SettingsText.eraseAll) { askingErase = true }
                    .confirmationDialog(SettingsText.eraseTitle, isPresented: $askingErase, titleVisibility: .visible) {
                        Button(SettingsText.eraseConfirm) { eraseAll() }
                        Button(SettingsText.cancel, role: .cancel) {}
                    }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)        // value rows sit 12 under a head (design-system 3.19, 3.25)
        }
    }

    /// "Add food only" leaves the household alone; "Add food and sample family" keeps it aside until removal.
    private func addSample(family: Bool) {
        SampleData.load(into: context, replaceHousehold: family)
        changes += 1
        toast = PilotToastItem(text: SettingsText.addedSample(family: family))
    }

    /// The sample rows go; the household kept aside comes back.
    private func removeSample() {
        let count = SampleData.remove(from: context)
        changes += 1
        toast = PilotToastItem(text: SettingsText.removedSample(count))
    }

    /// Every PantryItem, GroceryItem and Recipe (as before), then the photos those pantry rows named (11.1), once the
    /// deletion is saved. Only those files go, through `ItemPhotoStore.delete` as when one item is deleted (spec (c4)):
    /// no sweep here, so crops named by a set-aside or unopened store are never touched, and any older leftovers wait
    /// for ContentView's guarded launch sweep. The household and the settings stay.
    /// When a fetch or the save fails nothing is erased: the deletions are rolled back, so the lists keep showing what
    /// the store still holds (and a later autosave cannot finish the erase unseen), and the toast says it failed.
    private func eraseAll() {
        changes += 1
        guard let pantry = try? context.fetch(FetchDescriptor<PantryItem>()),
              let groceries = try? context.fetch(FetchDescriptor<GroceryItem>()),
              let recipes = try? context.fetch(FetchDescriptor<Recipe>()) else {
            showEraseFailure()
            return
        }
        let photos = Set(pantry.compactMap { $0.photoFileName })
        for item in pantry {
            context.delete(item)
        }
        for item in groceries {
            context.delete(item)
        }
        for recipe in recipes {
            context.delete(recipe)
        }
        guard (try? context.save()) != nil else {
            context.rollback()
            showEraseFailure()
            return
        }
        if !photos.isEmpty {
            Task.detached(priority: .utility) {
                let store = ItemPhotoStore.shared
                for name in photos {
                    store.delete(name)
                }
            }
        }
        toast = PilotToastItem(text: SettingsText.erased)
    }

    /// Something failed (design-system 2.11): the words in the toast and the error haptic once.
    private func showEraseFailure() {
        toast = PilotToastItem(text: SettingsText.eraseFailed)
        Effects.play(.error)
    }
}

/// "About": "Check my kitchen brain" (pushes 11.4) and "Version".
struct SettingsAboutSection: View {
    let openCheck: () -> Void
    let openCredits: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(SettingsText.aboutHead, kind: SettingsLook.head)
            VStack(spacing: 0) {
                SettingsLinkRow(title: SettingsText.checkTitle, action: openCheck)
                    .settingsLeadRow()
                SettingsLinkRow(title: SettingsText.photoCredits, action: openCredits)
                SettingsInfoRow(title: SettingsText.version, value: Bundle.main.appVersion)
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)        // value rows sit 12 under a head (design-system 3.19, 3.25)
        }
    }
}
