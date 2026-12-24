import SwiftUI
import SwiftData

@main
struct KitchenBrainApp: App {
    private let container: ModelContainer
    /// How the saved kitchen opened; ContentView sweeps orphan photos only after a normal open.
    private let storeOutcome: StoreOpenOutcome

    /// Launch path, main thread (spec (h2) step 1): each step is a UserDefaults read, a queued background load,
    /// a delegate, or the same store open as before.
    init() {
        KBDesign.migrateToPilotOnce()      // Pilot is the only look: an install saved as Yolk moves to Pilot once
        PilotFont.register()               // Figtree (Pilot) and Schibsted Grotesk (Yolk, Debug only)
        PilotEffectsDefaults.applyAtLaunch()
        // design-system 2.12: the two clicks are preloaded at launch, so the first tick of a session is on time.
        // prepare() only queues the work on PilotSound's background queue; with Effects off no sound can play.
        if Effects.isOn() { PilotSound.shared.prepare() }
        PerfLog.shared.sinceLaunch("launch.appInit")
        Household.migrateStorageKey()
        if let notice = Household.protectUnreadableStorage() {
            StoreNotice.record(notice)
        }
        // Polls go wherever the household store sends them (this phone today, iCloud later). Only a closure is set:
        // PollStore itself is still first read in a `.task` (PERF-06).
        PollStore.transportSource = { HouseholdSyncCenter.shared.pollTransport }
        RecipeLibrary.preload()
        TimerNotifications.install()
        Task.detached(priority: .utility) { await KitchenServer.refresh() }

        let store = StoreOpener.open()
        container = store.container
        storeOutcome = store.outcome
        if store.outcome != .notReadableYet {
            Self.dropLockedStoreNotice()
        }
        if let notice = StoreOpener.notice(for: store.outcome) {
            StoreNotice.record(notice)
        }
    }

    /// The first-run gate (screens spec 1.1) shows the intro and the household setup until the household is set up,
    /// then the tabs. A screenshot shot (DEBUG, KB_SHOT) replaces both.
    var body: some Scene {
        WindowGroup {
            // KBDesignRoot re-renders everything under it if the design changes (Pilot ships; Yolk is Debug only).
            KBDesignRoot {
                #if DEBUG
                Group {
                    if let shot = ShotHarness.requested { ShotHarness.view(for: shot) } else { FirstRunGate { TesterGate { ContentView(storeOutcome: storeOutcome) } } }
                }
                .task { await ShotHarness.signalReady() }
                #else
                FirstRunGate { TesterGate { ContentView(storeOutcome: storeOutcome) } }
                #endif
            }
        }
        .modelContainer(container)
    }

    /// "Your kitchen couldn't be opened yet…" asks the cook to reopen the app. In a launch that is not locked out, that
    /// sentence from an earlier launch no longer applies, so it is not shown late; every other pending sentence stays.
    private static func dropLockedStoreNotice() {
        guard let locked = StoreOpener.notice(for: .notReadableYet) else { return }
        let pending = StoreNotice.pending()
        guard pending.contains(locked) else { return }
        StoreNotice.clear()
        for message in pending where message != locked {
            StoreNotice.record(message)
        }
    }
}
