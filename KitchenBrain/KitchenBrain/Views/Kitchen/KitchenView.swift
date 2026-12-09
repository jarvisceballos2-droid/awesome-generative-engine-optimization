// KitchenView.swift
// Kitchen Brain, direction "Pilot": the Kitchen tab, 07 (screens spec 6.1), and the empty kitchen, x4 (6.2).
// Package V2. Replaces the list-based Kitchen and its `UseSoonCard`; `KitchenView()` keeps its init (wave 2).
//
// - The root title row: the gear opens Settings and "Scan" opens the scan, both through the router (1.4, 1.5).
// - Then, from the kitchen's `@Query`: the last-scan strip, "Use the kale today." and its items (a tap opens Ask on
//   that item), "Past its date" with "Still good" and "Toss" (KB-11), the fridge and freezer rails and the cupboard.
//   Any other item opens the item editor (6.3); every item has "Add to groceries", "Edit" and "Remove".
// - "Remove" and "Toss" delete the row at once with an Undo toast. Its photo file is deleted only when that toast
//   closes without Undo, off the main thread.
// - Every change is at most one fetch and one save (PERF-12). Crops and the last-scan photo are read off the main
//   thread (KitchenCrops, LastScan.photo).
// - With nothing in the kitchen: x4, "Scan the fridge" (the scan) or "Type it in" (the editor).
//
// No haptic or sound: Kitchen's keys, presses, toasts and sheets have none (design-system 2.11). Motion is the V0
// components' own (toasts, meters, presses), each behind the PilotMotion gates.

import Combine
import SwiftData
import SwiftUI
import UIKit

struct KitchenView: View {
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]

    @Environment(\.modelContext) private var context
    @Environment(PilotRouter.self) private var router: PilotRouter?

    @State private var toast: PilotToastItem?
    @State private var sheet: KitchenSheet?
    @State private var strip: KitchenStrip
    /// Bumped when a scan has added things, to read its new photo.
    @State private var stripReads = 0
    /// Rows removed while their Undo toast is up, by the toast's id.
    @State private var removals: [UUID: KitchenStore.Removed] = [:]

    /// Screenshot shots only: the strip's photo in place of the saved one.
    private let fixedScan: LastScanPhoto?
    private let usesFixedScan: Bool

    /// The contract (wave 2).
    init() {
        fixedScan = nil
        usesFixedScan = false
        _strip = State(initialValue: KitchenStrip.start(defaults: .standard, now: Date()))
    }

    #if DEBUG
    /// Screenshot shots: the strip shows `shotScan` (nil: no strip). Nothing is read from disk for it.
    init(shotScan: LastScanPhoto?) {
        fixedScan = shotScan
        usesFixedScan = true
        _strip = State(initialValue: .hidden)
    }
    #endif

    var body: some View {
        VStack(spacing: 0) {
            KitchenTitleRow(showsScan: !pantry.isEmpty, onSettings: openSettings, onScan: openScan)
            if pantry.isEmpty {
                KitchenEmptyState(onScan: openScan, onType: { sheet = .add }, onSettings: openSettings)
            } else {
                shelves
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .pilotToast($toast)
        .sheet(item: $sheet) { target in
            editor(for: target)
        }
        .onChange(of: toast?.id) { closed, _ in
            settle(closed)
        }
        .onReceive(NotificationCenter.default.publisher(for: ScanEvents.didAdd).receive(on: RunLoop.main)) { note in
            scanAdded(note)
        }
        .task(id: stripReads) {
            await readLastScan()
        }
        .pilotRoot()
    }

    // MARK: - Content

    private var shelves: some View {
        let groups = KitchenGroups(pantry)
        let lead = useFirstLead(groups.useFirst.first)
        let shown = stripContent
        let actions = itemActions
        return GeometryReader { geo in
            ScrollView {
                KitchenShelves(groups: groups, strip: shown, lead: lead, width: geo.size.width, actions: actions,
                               onStillGood: { stillGood($0) }, onToss: { remove($0, tossed: true) })
            }
        }
    }

    private var itemActions: KitchenItemActions {
        KitchenItemActions(
            open: { open($0) },
            addToList: { addToList($0) },
            edit: { sheet = .edit($0) },
            remove: { remove($0, tossed: false) },
            opensAsk: router != nil
        )
    }

    /// The head and meta from the first, soonest use-first item (6.1). The meta names tonight's dish when it uses
    /// the item (`router.tonightPick`, which Tonight keeps): by name (`usesExpiring`) or standing in for one of its
    /// ingredients (the kale for the stew's spinach).
    private func useFirstLead(_ first: KitchenEntry?) -> KitchenLead? {
        guard let first else { return nil }
        let pick = router?.tonightPick
        let uses = (pick?.usesExpiring ?? []) + (pick?.ingredients.compactMap(\.standIn) ?? [])
        return KitchenLead(
            head: KitchenText.useFirstHead(name: first.name, days: first.days ?? 0),
            meta: KitchenText.useFirstMeta(name: first.name, pickUses: uses,
                                           pickNickname: pick.map { DishText.nickname($0.title) })
        )
    }

    /// The strip's photo and words, or nil: no record, or one older than yesterday.
    private var stripContent: KitchenStripContent? {
        let now = Date()
        if usesFixedScan {
            guard let fixedScan, let tag = KitchenStrip.tag(fixedScan.scannedAt, now: now) else { return nil }
            return KitchenStripContent(image: fixedScan.image, tag: tag)
        }
        switch strip {
        case .hidden:
            return nil
        case let .waiting(date):
            guard let tag = KitchenStrip.tag(date, now: now) else { return nil }
            return KitchenStripContent(image: nil, tag: tag)
        case let .shown(photo):
            guard let tag = KitchenStrip.tag(photo.scannedAt, now: now) else { return nil }
            return KitchenStripContent(image: photo.image, tag: tag)
        }
    }

    @ViewBuilder private func editor(for target: KitchenSheet) -> some View {
        switch target {
        case .add:
            PantryItemEditor(item: nil, onAdded: { name in
                toast = PilotToastItem(text: KitchenText.addedToKitchen(name))
            }, onRemove: nil)
        case let .edit(item):
            PantryItemEditor(item: item, onAdded: nil, onRemove: { gone in
                remove(gone, tossed: false)
            })
        }
    }

    // MARK: - Actions

    private func openSettings() {
        router?.showsSettings = true
    }

    /// ContentView presents the scan while `showsScan` is true (1.4).
    private func openScan() {
        router?.showsScan = true
    }

    /// A use-first item opens Ask on it: `pendingAsk`, then the Tonight tab (6.1). Any other item, or any item
    /// without the router, opens the editor.
    private func open(_ entry: KitchenEntry) {
        if entry.useFirst, let router {
            router.pendingAsk = .useUp(entry.name)
            router.tab = .tonight
        } else {
            sheet = .edit(entry.item)
        }
    }

    /// "Add to groceries": one fetch of the list; a name already on it (not yet bought, case-insensitive) is not added
    /// twice. One save.
    private func addToList(_ item: PantryItem) {
        let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = KitchenText.folded(name)
        // A failed fetch is not an empty list: nothing is added rather than a second copy.
        guard !key.isEmpty, let list = try? context.fetch(FetchDescriptor<GroceryItem>()) else { return }
        if list.contains(where: { !$0.isChecked && KitchenText.folded($0.name) == key }) {
            toast = PilotToastItem(text: KitchenText.alreadyOnList)
            return
        }
        context.insert(GroceryItem(name: name, category: item.category))
        try? context.save()
        toast = PilotToastItem(text: KitchenText.addedToList(name))
    }

    /// "Remove" and "Toss": the row goes now, in one save; "Undo" puts it back exactly as it was. Its photo file goes
    /// once the toast closes without Undo (`settle`).
    private func remove(_ item: PantryItem, tossed: Bool) {
        let gone = KitchenStore.Removed(name: item.name, quantity: item.quantity, unit: item.unit,
                                        categoryRaw: item.categoryRaw, locationRaw: item.locationRaw,
                                        expiresOn: item.expiresOn, addedOn: item.addedOn, notes: item.notes,
                                        photoFileName: item.photoFileName)
        context.delete(item)
        try? context.save()
        var next = PilotToastItem(text: tossed ? KitchenText.tossed(gone.name) : KitchenText.removed(gone.name),
                                  actionTitle: KitchenText.undo)
        let id = next.id
        next.action = { undo(id) }
        removals[id] = gone
        toast = next
    }

    /// Undo: the row back (`KitchenStore.restore` skips one already there), and the toast closes.
    private func undo(_ id: UUID) {
        guard let gone = removals.removeValue(forKey: id) else { return }
        KitchenStore.restore([gone], in: context)
        if toast?.id == id {
            toast = nil
        }
    }

    /// A toast closed, or another replaced it. If it was a removal's and Undo was not tapped, the row's photo file is
    /// deleted now, off the main thread, unless a row uses it again.
    private func settle(_ closed: UUID?) {
        guard let closed, let gone = removals.removeValue(forKey: closed),
              let file = gone.photoFileName, !file.isEmpty else { return }
        guard !pantry.contains(where: { $0.photoFileName == file }) else { return }
        KitchenCrops.shared.forget(file)
        Task.detached(priority: .utility) {
            ItemPhotoStore.shared.delete(file)
        }
    }

    /// "Still good" (KB-11): the date moves to 3 days from today, in one save.
    private func stillGood(_ item: PantryItem) {
        item.expiresOn = KitchenDates.stillGood(now: Date())
        try? context.save()
        toast = PilotToastItem(text: KitchenText.movedOn(item.name))
    }

    /// The scan added things (7.4): its photo is the new strip, and the toast shows where the cook is (Kitchen, or
    /// anywhere without the router). A count of 0 is the sample fridge with every name already here.
    private func scanAdded(_ note: Notification) {
        stripReads += 1
        guard (router?.tab ?? .kitchen) == .kitchen else { return }
        let count = ScanEvents.count(in: note)
        toast = PilotToastItem(text: count > 0 ? ScanText.addedToast(count) : ScanText.nothingNewToast)
    }

    /// Reads the last-scan photo off the main thread when its record is today's or yesterday's. The strip keeps its
    /// place (a surface block) while it is read, and keeps the old photo until a new one is ready.
    private func readLastScan() async {
        guard !usesFixedScan else { return }
        let start = KitchenStrip.start(defaults: .standard, now: Date())
        guard case .waiting = start else {
            strip = .hidden
            return
        }
        if !strip.isShown {
            strip = start
        }
        let photo = await LastScan.photo(maxPixel: KitchenStrip.pixels)
        guard !Task.isCancelled else { return }
        if let photo {
            strip = .shown(photo)
        } else {
            strip = .hidden
        }
    }
}

// MARK: - State

/// The item editor's sheet (6.3): a new item, or one to edit.
enum KitchenSheet: Identifiable {
    case add
    case edit(PantryItem)

    var id: ObjectIdentifier? {
        switch self {
        case .add: return nil
        case let .edit(item): return ObjectIdentifier(item)
        }
    }
}

/// The last-scan strip (6.1 DECISION). The scan writes its record: "pilot.lastScanAt" and LastScan.jpg.
enum KitchenStrip {
    /// No record, or one older than yesterday.
    case hidden
    /// Today's or yesterday's record; its photo is being read.
    case waiting(Date)
    case shown(LastScanPhoto)

    /// The 353 x 96 pt strip at 3x fills from a 1440 px read of the 1600 px photo.
    static let pixels: CGFloat = 1440

    /// From the saved time alone (UserDefaults, no file read), so the strip keeps its place from the first frame.
    static func start(defaults: UserDefaults, now: Date) -> KitchenStrip {
        guard let date = defaults.object(forKey: LastScan.dateKey) as? Date, tag(date, now: now) != nil else {
            return .hidden
        }
        return .waiting(date)
    }

    /// "Scanned at 4:12 PM", "Scanned yesterday at 4:12 PM"; nil for anything older (the strip hides).
    static func tag(_ scannedAt: Date, now: Date) -> String? {
        LastScan.tagText(scannedAt: scannedAt, now: now, calendar: .current,
                         time: scannedAt.formatted(date: .omitted, time: .shortened))
    }

    var isShown: Bool {
        if case .shown = self { return true }
        return false
    }
}
