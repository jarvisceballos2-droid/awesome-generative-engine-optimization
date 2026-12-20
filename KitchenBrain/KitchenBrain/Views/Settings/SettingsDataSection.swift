// SettingsDataSection.swift
// Kitchen Brain, direction "Pilot": Settings → "Reminders and effects", "Your data" and "About" (screens spec 11.1,
// spec (d7) "Reminder", "Effects" and "Sample data", KB-18), package V6.

import SwiftData
import SwiftUI
import UIKit
import UserNotifications

/// "Reminders and effects": the use-it-up reminder (`@AppStorage(UseItText.settingKey)`, off by default), then
/// `EffectsRow()` (11.3), both with the hair line along their top like every Settings row.
struct SettingsRemindersSection: View {
    @AppStorage(UseItText.settingKey) private var reminderOn = false
    @State private var denied = false
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(SettingsText.remindersHead, kind: SettingsLook.head)
            SettingsToggleRow(title: SettingsText.reminderTitle,
                              detail: denied ? SettingsText.reminderDenied : SettingsText.reminderDetail(hour: UseItText.hour),
                              isOn: $reminderOn)
                .padding(.top, PilotSpace.m)    // rows start 12 under a head (design-system 3.19, 3.25)
                .settingsLeadRow()
            if denied, let appSettings = URL(string: UIApplication.openSettingsURLString) {
                Link(destination: appSettings) { Text(SettingsText.openSettings) }
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.leading, PilotLayout.margin - 12)
            }
            EffectsRow().settingsRowLine()
        }
        .onChange(of: reminderOn) { _, on in
            if on {
                scheduleReminder()
            } else {
                UseItReminder.cancel()
            }
        }
        // Reading the permission never asks for it; the first ask comes from UseItReminder when the switch turns on.
        .task { denied = await Self.notificationsDenied() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { denied = await Self.notificationsDenied() }
        }
    }

    /// Spec (d7): the pantry is fetched once, items 0–3 days from their date become `ExpiringItem`s (soonest first),
    /// and `UseItReminder.reschedule(expiring:)` takes it from there (it asks permission the first time).
    private func scheduleReminder() {
        let expiring = SettingsUseItReminder.expiring(in: context)
        Task {
            if let expiring {
                await UseItReminder.reschedule(expiring: expiring)
            }
            denied = await Self.notificationsDenied()
        }
    }

    /// True when the cook turned notifications off for the app. On a detached task.
    private static func notificationsDenied() async -> Bool {
        await Task.detached(priority: .utility) {
            await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
        }.value
    }
}

/// The use-it-up reminder follows the kitchen (spec (d7)). It is one non-repeating notification, so Settings builds it
/// when the switch turns on and builds it again after "Add sample food", "Remove sample data" and "Erase all data":
/// the reminder never names food that is gone. ContentView builds it on launch and when the app becomes active.
enum SettingsUseItReminder {
    /// The pantry's items 0–3 days from their date as `ExpiringItem`s, soonest first, then by name, as ContentView
    /// builds them. Nil when the fetch fails (a failed fetch never counts as an empty kitchen) or when the kitchen on
    /// screen is not the saved one: a locked or unopenable store runs in memory this session, and ContentView skips it too.
    @MainActor static func expiring(in context: ModelContext) -> [ExpiringItem]? {
        guard !context.container.configurations.contains(where: { $0.isStoredInMemoryOnly }),
              let pantry = try? context.fetch(FetchDescriptor<PantryItem>()) else { return nil }
        return pantry
            .compactMap { item -> ExpiringItem? in
                guard let days = item.daysUntilExpiry, (0...3).contains(days) else { return nil }
                return ExpiringItem(name: item.name, daysLeft: days)
            }
            .sorted { $0.daysLeft != $1.daysLeft ? $0.daysLeft < $1.daysLeft : $0.name < $1.name }
    }

    /// After a change to the kitchen, while the switch is on: the pending reminder is built again from the kitchen as
    /// it is now. With nothing due, `UseItReminder.reschedule` only removes it. Off, nothing is pending.
    @MainActor static func kitchenChanged(in context: ModelContext) {
        guard UseItText.isOn(), let expiring = expiring(in: context) else { return }
        Task {
            await UseItReminder.reschedule(expiring: expiring)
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

    /// "Add food only" leaves the household alone; "Add food and sample family" keeps it aside until removal. Some
    /// sample food is due soon, so a reminder that is on is built again.
    private func addSample(family: Bool) {
        SampleData.load(into: context, replaceHousehold: family)
        changes += 1
        SettingsUseItReminder.kitchenChanged(in: context)
        toast = PilotToastItem(text: SettingsText.addedSample(family: family))
    }

    /// The sample rows go, so a reminder that is on stops naming them.
    private func removeSample() {
        let count = SampleData.remove(from: context)
        changes += 1
        SettingsUseItReminder.kitchenChanged(in: context)
        toast = PilotToastItem(text: SettingsText.removedSample(count))
    }

    /// Every PantryItem, GroceryItem and Recipe (as before), then the photos those pantry rows named (11.1), once the
    /// deletion is saved. Only those files go, through `ItemPhotoStore.delete` as when one item is deleted (spec (c4)):
    /// no sweep here, so crops named by a set-aside or unopened store are never touched, and any older leftovers wait
    /// for ContentView's guarded launch sweep. The household and the settings stay. A reminder that is on is built
    /// again, which removes it (nothing is left to use up).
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
        SettingsUseItReminder.kitchenChanged(in: context)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(SettingsText.aboutHead, kind: SettingsLook.head)
            VStack(spacing: 0) {
                SettingsLinkRow(title: SettingsText.checkTitle, action: openCheck)
                    .settingsLeadRow()
                SettingsInfoRow(title: SettingsText.version, value: Bundle.main.appVersion)
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)        // value rows sit 12 under a head (design-system 3.19, 3.25)
        }
    }
}
