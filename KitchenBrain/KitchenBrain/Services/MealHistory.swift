import Foundation
import Observation

/// "We cooked this" and its rating, kept in Application Support/KitchenBrain/MealHistory.json (spec (c)).
@MainActor
@Observable
final class MealHistory {
    static let shared = MealHistory()

    /// Oldest first; at most 500 (oldest dropped).
    private(set) var records: [MealRecord] = []

    private let file: JSONFile<[MealRecord]>
    /// False after `.notReadableYet` until a later load succeeds (spec (c4) "Not readable yet"): nothing is written
    /// while it is false, so a file that is only locked is never overwritten.
    @ObservationIgnored private var canSave = true
    @ObservationIgnored private var toldNotReadable = false

    private static let limit = 500
    private static let unreadableNotice = "Your cooking history couldn't be read, so it starts fresh. The old file was kept."
    private static let notReadableNotice = "Your cooking history couldn't be opened yet. Nothing was changed."

    /// Loads the file at once (it is small). An undecodable file is set aside by `JSONFile` and a `StoreNotice` is recorded:
    /// "Your cooking history couldn't be read, so it starts fresh. The old file was kept."
    /// `.notReadableYet`: spec (c4) "Not readable yet" (works in memory, never saves until a later load succeeds),
    /// notice "Your cooking history couldn't be opened yet. Nothing was changed."
    init(file: JSONFile<[MealRecord]>? = nil) {
        self.file = file ?? JSONFile(url: AppFolders.support.appendingPathComponent("MealHistory.json"))
        switch self.file.load() {
        case .missing:
            records = []
        case .value(let saved):
            records = Self.ordered(saved)
        case .unreadable:
            StoreNotice.record(Self.unreadableNotice)
            records = []
        case .notReadableYet:
            canSave = false
            noteNotReadable()
        }
        KitchenMemoryBox.shared.update(records: records)
    }

    /// Retries the load after `.notReadableYet` and merges (spec (c4)); does nothing otherwise. ContentView calls it
    /// whenever the scene becomes active; every mutating call also calls it first.
    func reloadIfNeeded() {
        guard !canSave else { return }
        switch file.load() {
        case .value(let saved):
            // Every saved entry, then each in-memory entry whose id is not saved; for an id in both, the in-memory
            // entry wins, because only this session could have changed it.
            let mine = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
            let savedIDs = Set(saved.map(\.id))
            let merged = saved.map { mine[$0.id] ?? $0 } + records.filter { !savedIDs.contains($0.id) }
            records = Self.ordered(merged)
            canSave = true
            save()
        case .missing:
            canSave = true
            save()
        case .unreadable:
            StoreNotice.record(Self.unreadableNotice)
            canSave = true
            save()
        case .notReadableYet:
            break
        }
    }

    @discardableResult
    func record(title: String, cookedOn: Date = .now, pollID: UUID? = nil) -> MealRecord {
        reloadIfNeeded()
        let record = MealRecord(title: title.trimmingCharacters(in: .whitespacesAndNewlines), cookedOn: cookedOn, pollID: pollID)
        // Oldest first: a dinner logged late goes in its place, after anything cooked at the same time or earlier.
        let index = records.lastIndex(where: { $0.cookedOn <= cookedOn }).map { $0 + 1 } ?? 0
        records.insert(record, at: index)
        if records.count > Self.limit {
            records.removeFirst(records.count - Self.limit)
        }
        save()
        return record
    }

    func rate(_ id: UUID, _ rating: MealRating) {
        reloadIfNeeded()
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        records[index].rating = rating
        save()
    }

    /// `MealLog.recentTitles(records, days: 14, now: .now)`.
    var recentTitles: [String] { MealLog.recentTitles(records, days: 14, now: .now) }

    /// `MealLog.notAgainTitles(records)`.
    var notAgainTitles: [String] { MealLog.notAgainTitles(records) }

    /// `MealLog.lovedTitles(records, days: 60, now: .now)`.
    var lovedTitles: [String] { MealLog.lovedTitles(records, days: 60, now: .now) }

    func daysSinceCooked(_ title: String, now: Date = .now) -> Int? {
        MealLog.daysSinceCooked(title, in: records, now: now)
    }

    // MARK: - Private

    /// Never writes while the file could not be opened (`canSave` false). A failed write keeps everything in memory;
    /// the next change writes the whole list again.
    private func save() {
        // Every change passes here: keep the AI's picture of how the household eats current (CEO round).
        KitchenMemoryBox.shared.update(records: records)
        guard canSave else { return }
        try? file.save(records)
    }

    private func noteNotReadable() {
        guard !toldNotReadable else { return }
        toldNotReadable = true
        StoreNotice.record(Self.notReadableNotice)
    }

    /// Oldest first (records cooked at the same moment keep their order), at most `limit`, oldest dropped.
    private static func ordered(_ list: [MealRecord]) -> [MealRecord] {
        let sorted = list.indices
            .sorted { list[$0].cookedOn != list[$1].cookedOn ? list[$0].cookedOn < list[$1].cookedOn : $0 < $1 }
            .map { list[$0] }
        return sorted.count > limit ? Array(sorted.suffix(limit)) : sorted
    }
}
