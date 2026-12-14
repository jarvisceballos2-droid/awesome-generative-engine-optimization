import Foundation

// CloudKitHouseholdSync.swift — NOT USED YET. The place for sharing the household between phones with iCloud.
//
// TODO (founder, after the paid Apple Developer Program enrollment is active):
//   1. In Xcode, select the KitchenBrain target → Signing & Capabilities → "+ Capability" → iCloud.
//      Tick "CloudKit" and create a container, e.g. "iCloud.<your bundle id>". Xcode writes the entitlements file
//      and the project changes itself; nobody edits project.pbxproj or entitlements by hand.
//   2. Also add "Background Modes" → "Remote notifications", so other phones hear about changes.
//   3. Then an engineer fills in this class (below) and, in KitchenBrainApp, sets
//      `HouseholdSyncCenter.shared = CloudKitHouseholdSync(containerID: "iCloud.<your bundle id>")`.
//
// TODO (engineer, once step 1 is done):
//   - `import CloudKit` here (deliberately not imported yet: nothing in the app may touch CloudKit before the
//     capability exists, or it crashes at run time).
//   - Keep the household in a custom zone in the admin's private database and share the zone with CKShare, so
//     members (family or roommates) accept an invite link and see the same members, polls and shopping list.
//   - `save`: write the household JSON (`Household.rawValue`) to one record; `changes()`: a CKDatabaseSubscription
//     plus fetch on push and on becoming active, yielding the merged household.
//   - `pollTransport`: a `PollTransport` that writes each `DinnerPoll` and `PollVote` as records in the shared zone.
//   - Only the admin (`Household.adminID`) may remove members or delete the household; members can vote and add to
//     the shopping list.
//   - Move every direct household write listed above `HouseholdSync` (HouseholdSync.swift) to
//     `HouseholdSyncCenter.shared.save`, and have screens follow `changes()` instead of only
//     `@AppStorage(Household.storageKey)`; otherwise edits on one phone never reach the others.
//   - Polls need nothing more: `PollStore.transportSource` already reads `HouseholdSyncCenter.shared.pollTransport`.
//   - Until then, `save` and `changes` below behave like the phone-only store, so switching to this class early is
//     harmless.

/// iCloud household sharing. A stand-in today: it stores on this phone and reports `.thisPhone` until the TODOs
/// above are done. Not referenced anywhere in the app yet.
@MainActor
final class CloudKitHouseholdSync: HouseholdSync {
    /// The CloudKit container to use, e.g. "iCloud.com.example.KitchenBrain". Unused until CloudKit is wired up.
    let containerID: String
    private let local: LocalHouseholdSync

    init(containerID: String, defaults: UserDefaults = .standard) {
        self.containerID = containerID
        self.local = LocalHouseholdSync(defaults: defaults)
    }

    /// Reports `.iCloud` only once the CloudKit work is done; until then it is honest about staying on the phone.
    var mode: HouseholdSyncMode { .thisPhone }

    var currentMemberID: UUID? {
        get { local.currentMemberID }
        set { local.currentMemberID = newValue }
    }

    func load() -> Household { local.load() }

    func save(_ household: Household) async throws {
        // TODO(CloudKit): write to the shared zone, then keep the local copy for offline use.
        try await local.save(household)
    }

    func changes() -> AsyncStream<Household> {
        // TODO(CloudKit): yield households fetched after a push or on becoming active.
        local.changes()
    }

    var pollTransport: PollTransport { local.pollTransport }
}
