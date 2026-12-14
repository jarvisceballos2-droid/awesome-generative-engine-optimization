import Foundation

/// Where the household lives. Today everything is on this iPhone (`.thisPhone`): the admin (e.g. Mom) and every
/// member are profiles on one phone, polls are answered by passing the phone round. `.iCloud` is the later step
/// (CloudKitHouseholdSync.swift), once the founder's paid Apple developer account can turn on iCloud.
enum HouseholdSyncMode: String, Sendable {
    case thisPhone, iCloud
}

/// The seam between the household (members, admin, polls) and where it is stored and shared. Polls already follow it
/// (`PollStore.transportSource`, set at launch), and the admin and household kind save through it
/// (`HouseholdSaving`). Screens READ the household with `@AppStorage(Household.storageKey)`, which only works while
/// the household lives in this phone's UserDefaults. These writes still go straight to UserDefaults and must move to
/// `HouseholdSyncCenter.shared.save` before iCloud is turned on (see CloudKitHouseholdSync.swift):
/// - FirstRunFlow.finish (`Household.save`), the first setup;
/// - HouseholdEditorView.save (`Household.save`), adding, editing and removing members;
/// - TableSetupView and DietSetupView (`household = next` on their binding), the editor's pages;
/// - SettingsHouseSection's house-rule switches and text fields (`$household.rules…`);
/// - KitchenStore's "Add food and sample family" (`Household.save`).
@MainActor
protocol HouseholdSync: AnyObject {
    var mode: HouseholdSyncMode { get }
    /// Who is holding this phone right now (a member id of the household), for votes and "only the admin can…".
    /// Nil = not chosen yet; screens then treat the admin as the person using the phone.
    var currentMemberID: UUID? { get set }
    /// The household as saved.
    func load() -> Household
    /// Saves the household (and, with iCloud, shares it with everyone in it).
    func save(_ household: Household) async throws
    /// Changes made on other phones. The local store never has any, so its stream ends at once.
    func changes() -> AsyncStream<Household>
    /// Where polls are published and votes submitted (`PollStore` takes one).
    var pollTransport: PollTransport { get }
}

extension HouseholdSync {
    /// `currentMemberID` when it is still in the household, else the admin.
    func currentMember(in household: Household) -> HouseholdMember? {
        if let id = currentMemberID, let member = household.members.first(where: { $0.id == id }) {
            return member
        }
        return household.admin
    }

    /// True when the person holding the phone is the household's admin.
    func currentMemberIsAdmin(in household: Household) -> Bool {
        household.isAdmin(currentMember(in: household)?.id)
    }
}

/// Everything on this iPhone: the household is the same JSON `@AppStorage(Household.storageKey)` reads, so screens
/// that use AppStorage and screens that use this object always agree. Works today with no Apple account changes.
@MainActor
final class LocalHouseholdSync: HouseholdSync {
    /// UserDefaults key for the person holding the phone. No dots (AppStorage).
    static let currentMemberKey = "householdCurrentMemberID"

    private let defaults: UserDefaults
    private let polls: PollTransport

    init(defaults: UserDefaults = .standard, pollTransport: PollTransport? = nil) {
        self.defaults = defaults
        self.polls = pollTransport ?? LocalPollTransport()
    }

    var mode: HouseholdSyncMode { .thisPhone }

    var currentMemberID: UUID? {
        get { defaults.string(forKey: Self.currentMemberKey).flatMap { UUID(uuidString: $0) } }
        set {
            if let newValue {
                defaults.set(newValue.uuidString, forKey: Self.currentMemberKey)
            } else {
                defaults.removeObject(forKey: Self.currentMemberKey)
            }
        }
    }

    func load() -> Household { Household.current(defaults) }

    func save(_ household: Household) async throws {
        Household.save(household, defaults)
    }

    func changes() -> AsyncStream<Household> { AsyncStream { $0.finish() } }

    var pollTransport: PollTransport { polls }
}

/// The one household store the app uses. `LocalHouseholdSync` today; set to `CloudKitHouseholdSync()` at launch once
/// iCloud is turned on (see CloudKitHouseholdSync.swift).
@MainActor
enum HouseholdSyncCenter {
    static var shared: HouseholdSync = LocalHouseholdSync()
}
