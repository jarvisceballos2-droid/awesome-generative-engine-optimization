// KitchenView.swift
// Kitchen Brain: the Kitchen tab, the first thing the app shows and the heart of it (CEO round; before that screens
// spec 6.1 and 6.2, package V2). `KitchenView()` keeps its init (wave 2) and `KitchenView(shotScan:)` its shots.
//
// - The root title row: "Kitchen" and the gear (Settings, through the router).
// - KitchenWelcomeHeader: the open-fridge photo, "Welcome to the home of your kitchen.", the status line
//   ("32 things · 3 to use soon") and the black key "Scan the fridge" (the scan, through the router).
// - "Is this right? · 6 to check" (the confirm step) as one row for what a scan added and nobody has checked; it opens
//   a sheet with the last-scan strip and every item. The welcome header shrinks to a band once the kitchen has items,
//   and shows the last scan's photo when there is one.
// - "Use the kale today." (a tap opens Ask on that item, in Recipes) and "Past its date" with "Still good" and "Toss".
// - Pinned while it scrolls: Fridge · Freezer · Pantry and the "Type what's missing" field. Return adds what is typed
//   at once to the place on screen ("2 lb chicken thighs"); a generic item ("cheese", "eggs") opens "Which cheese?"
//   (KitchenOptionsSheet) first, so what is saved is specific. While something is typed, the list below is searched;
//   when it already matches items, Return only closes the keyboard and the add row reads "Add another milk".
// - The place's list, grouped by category, then "The scan missed something?".
// - Any item opens the item editor; every item has "Add to groceries", "Edit" and "Remove". "Remove" and "Toss" delete
//   the row at once with an Undo toast; its photo file is deleted only when that toast closes without Undo.
// - Every change is at most one fetch and one save (PERF-12). Crops and the last-scan photo are read off the main
//   thread (KitchenCrops, LastScan.photo).

import Combine
import SwiftData
import SwiftUI
import UIKit

struct KitchenView: View {
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]

    @Environment(\.modelContext) private var context
    @Environment(PilotRouter.self) private var router: PilotRouter?
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var toast: PilotToastItem?
    @State private var sheet: KitchenSheet?
    @State private var strip: KitchenStrip
    /// Bumped when a scan has added things, to read its new photo.
    @State private var stripReads = 0
    /// Rows removed while their Undo toast is up, by the toast's id.
    @State private var removals: [UUID: KitchenStore.Removed] = [:]
    /// The place on screen, kept between launches.
    @AppStorage("kitchen.place") private var placeRaw = StorageLocation.fridge.rawValue
    /// The "Type what's missing" field.
    @State private var typed = ""
    @FocusState private var fieldFocused: Bool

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
            KitchenTitleRow(showsScan: false, onSettings: openSettings, onScan: openScan)
            home
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .pilotToast($toast)
        .sheet(item: $sheet) { target in
            sheetView(for: target)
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

    private var place: StorageLocation {
        (StorageLocation(rawValue: placeRaw) ?? .fridge).kitchenTab
    }

    private var placeBinding: Binding<StorageLocation> {
        Binding(get: { place }, set: { placeRaw = $0.kitchenTab.rawValue })
    }

    private var unconfirmed: [PantryItem] {
        pantry.filter { !$0.confirmed }
    }

    private var home: some View {
        let groups = KitchenGroups(pantry)
        let lead = useFirstLead(groups.useFirst.first)
        let actions = itemActions
        let checking = unconfirmed
        let status = KitchenHomeText.status(count: pantry.count, useSoon: groups.useFirst.count,
                                            pastDate: groups.pastDate.count, toCheck: checking.count)
        let rows = typeSize >= .xxxLarge
        let shown = stripContent
        return GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PilotSpace.xl, pinnedViews: [.sectionHeaders]) {
                        KitchenWelcomeHeader(status: status, count: pantry.count, compact: !pantry.isEmpty, photo: shown?.image,
                                             onScan: openScan)
                            .padding(.top, PilotLayout.rootContentTop)
                            // Yolk: the Scan key's shadow fades out before the pinned list bar's opaque ground
                            // when the bar comes straight after it.
                            .padding(.bottom, KBDesign.isYolk && checking.isEmpty && groups.useFirst.isEmpty
                                     && groups.pastDate.isEmpty ? PilotSpace.margin : 0)
                        if !checking.isEmpty {
                            KitchenConfirmRow(count: checking.count) { sheet = .confirm }
                        }
                        if let lead, !groups.useFirst.isEmpty {
                            KitchenUseFirstBlock(entries: groups.useFirst, head: lead.head, meta: lead.meta,
                                                 columnWidth: columnWidth(geo.size.width), rows: rows,
                                                 actions: actions)
                        }
                        if !groups.pastDate.isEmpty {
                            KitchenPastDateSection(entries: groups.pastDate, actions: actions,
                                                   onStillGood: { stillGood($0) },
                                                   onToss: { remove($0, tossed: true) })
                        }
                        Section {
                            placeList(actions: actions)
                            // Yolk: an empty place's note already says "Type it above, or scan it" (08-kitchen-empty).
                            if !(KBDesign.isYolk && placeIsEmpty) {
                                KitchenMissedCard { focusField(proxy) }
                                    .padding(.top, PilotSpace.s)
                            }
                        } header: {
                            listBar
                                .id(KitchenView.listBarID)
                        }
                    }
                    .padding(.bottom, PilotSpace.xl)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
    }

    private static let listBarID = "kitchen.listBar"

    /// Three columns and two 12 pt gaps across the content width (6.1).
    private func columnWidth(_ width: CGFloat) -> CGFloat {
        max(72, (width - 2 * PilotLayout.margin - 2 * PilotLayout.railGap) / 3)
    }

    private var listBar: some View {
        let counts = Dictionary(grouping: pantry, by: \.kitchenTab).mapValues(\.count)
        let segments = StorageLocation.kitchenTabs.map { tab in
            PilotSegmentBar<StorageLocation>.Segment(
                value: tab, title: KitchenHomeText.tabTitle(tab), count: counts[tab] ?? 0,
                spoken: KitchenHomeText.spokenTab(tab, count: counts[tab] ?? 0))
        }
        let pick = KitchenPick.typed(typed, in: place)
        let query = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        // Typing "milk" to see whether there is milk: the list shows it, and Return only closes the keyboard.
        let hasMatches = !query.isEmpty && pantry.contains {
            KitchenListRules.matches(name: $0.name, brand: $0.brand, variety: $0.variety, query: query)
        }
        return KitchenListBar(
            segments: segments,
            place: placeBinding,
            text: $typed,
            focus: $fieldFocused,
            addTitle: pick.map { hasMatches ? KitchenHomeText.addAnother($0.name) : KitchenHomeText.addRow(query) },
            addDetail: KitchenHomeText.addRowDetail(place, picksType: pick.map { KitchenCatalog.isGeneric($0.name) } ?? false),
            onAdd: addTyped,
            onSubmit: hasMatches ? { fieldFocused = false } : nil
        )
    }

    /// The place's items, searched by what is typed, grouped by category in aisle order; each group soonest date
    /// first, then by name. With nothing to show: a note, and while searching, where else it is.
    /// This place has nothing in it and nothing is typed: the list shows only its empty note.
    private var placeIsEmpty: Bool {
        typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !pantry.contains { $0.kitchenTab == place }
    }

    @ViewBuilder private func placeList(actions: KitchenItemActions) -> some View {
        let here = pantry.filter { $0.kitchenTab == place }
        let query = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = query.isEmpty ? here : here.filter {
            KitchenListRules.matches(name: $0.name, brand: $0.brand, variety: $0.variety, query: query)
        }
        let groups = found.groupedByCategory(\.category)
        if found.isEmpty {
            if query.isEmpty {
                KitchenListNote(text: KitchenHomeText.emptyTab(place))
            } else {
                ForEach(elsewhere(query), id: \.place) { other in
                    Text(KitchenHomeText.alsoIn(other.place, names: other.names))
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, PilotLayout.margin)
                }
            }
        } else {
            ForEach(groups) { group in
                KitchenCategoryGroup(category: group.category, entries: entries(group.items), actions: actions)
            }
        }
    }

    /// A group's rows: soonest date first, undated last, then by name. A list tap edits (no Ask from the list).
    private func entries(_ items: [PantryItem]) -> [KitchenEntry] {
        let dated = items.map { (item: $0, days: $0.daysUntilExpiry) }
        return dated
            .sorted { a, b in
                switch (a.days, b.days) {
                case let (x?, y?) where x != y: return x < y
                case (.some, nil): return true
                case (nil, .some): return false
                default: return KitchenText.folded(a.item.name) < KitchenText.folded(b.item.name)
                }
            }
            .map { KitchenEntry($0.item, days: $0.days, useFirst: false, lit: false) }
    }

    /// While searching: matches in the other places, by place.
    private func elsewhere(_ query: String) -> [KitchenElsewhere] {
        StorageLocation.kitchenTabs.filter { $0 != place }.compactMap { other in
            let names = pantry
                .filter { $0.kitchenTab == other }
                .filter { KitchenListRules.matches(name: $0.name, brand: $0.brand, variety: $0.variety, query: query) }
                .map(\.name)
            return names.isEmpty ? nil : KitchenElsewhere(place: other, names: Array(names.prefix(4)))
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
    /// the item (`router.tonightPick`, which Recipes keeps): by name (`usesExpiring`) or standing in for one of its
    /// ingredients (the kale for the stew's spinach).
    private func useFirstLead(_ first: KitchenEntry?) -> KitchenLead? {
        // Expiry dates are gone (the Sous round): there is never a date-driven lead.
        guard let first, first.days != nil else { return nil }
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

    @ViewBuilder private func sheetView(for target: KitchenSheet) -> some View {
        switch target {
        case .add:
            PantryItemEditor(item: nil, onAdded: { name in
                toast = PilotToastItem(text: KitchenText.addedToKitchen(name))
            }, onRemove: nil)
        case let .edit(item):
            PantryItemEditor(item: item, onAdded: nil, onRemove: { gone in
                remove(gone, tossed: false)
            })
        case let .options(pick):
            KitchenOptionsSheet(pick: pick, mode: .add(onAdded: { added in
                toast = PilotToastItem(text: KitchenHomeText.added(added.name, to: added.location))
            }))
        case .confirm:
            KitchenConfirmSheet(items: unconfirmed, strip: stripContent, onYes: { confirm($0) },
                                onFix: { sheet = .edit($0) }, onAll: confirmAll)
        }
    }

    // MARK: - Adding and checking

    /// Return in the field, or the add row: a generic item opens "Which cheese?"; anything else goes in the place on
    /// screen at once (merged with a row of the same name and unit, one fetch, one save), and the caret stays for the
    /// next one.
    private func addTyped() {
        guard let pick = KitchenPick.typed(typed, in: place) else { return }
        typed = ""
        if KitchenCatalog.isGeneric(pick.name) {
            fieldFocused = false
            sheet = .options(pick)
            return
        }
        let incoming = StockIncoming(name: pick.name, quantity: pick.quantity, unit: pick.unit,
                                     category: pick.category, location: pick.location,
                                     shelfLifeDays: pick.shelfLifeDays)
        KitchenStore.stock([incoming], mode: .add, in: context)
        toast = PilotToastItem(text: KitchenHomeText.added(pick.name, to: pick.location))
        // Return ends editing first; the caret comes back on the next turn, ready for the next thing.
        Task { @MainActor in fieldFocused = true }
    }

    /// "The scan missed something?": the bar to the top and the caret in the field.
    private func focusField(_ proxy: ScrollViewProxy) {
        withAnimation(PilotMotion.select) {
            proxy.scrollTo(KitchenView.listBarID, anchor: .top)
        }
        fieldFocused = true
    }

    private func confirm(_ item: PantryItem) {
        item.confirmed = true
        try? context.save()
        if unconfirmed.isEmpty, case .confirm = sheet { sheet = nil }
    }

    private func confirmAll() {
        let items = unconfirmed
        guard !items.isEmpty else { return }
        for item in items {
            item.confirmed = true
        }
        try? context.save()
        if case .confirm = sheet { sheet = nil }
        toast = PilotToastItem(text: KitchenHomeText.confirmedToast(items.count))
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
            router.tab = .recipes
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
        context.insert(GroceryItem(name: name, category: item.category, brand: item.brand, variety: item.variety))
        try? context.save()
        toast = PilotToastItem(text: KitchenText.addedToList(name))
    }

    /// "Remove" and "Toss": the row goes now, in one save; "Undo" puts it back exactly as it was. Its photo file goes
    /// once the toast closes without Undo (`settle`).
    private func remove(_ item: PantryItem, tossed: Bool) {
        let gone = KitchenStore.Removed(name: item.name, quantity: item.quantity, unit: item.unit,
                                        categoryRaw: item.categoryRaw, locationRaw: item.locationRaw,
                                        expiresOn: item.expiresOn, addedOn: item.addedOn, notes: item.notes,
                                        photoFileName: item.photoFileName,
                                        brand: item.brand, variety: item.variety,
                                        caloriesPer100g: item.caloriesPer100g, caloriesPerUnit: item.caloriesPerUnit,
                                        lastPrice: item.lastPrice, lastPriceStore: item.lastPriceStore,
                                        confirmed: item.confirmed)
        context.delete(item)
        try? context.save()
        var next = PilotToastItem(text: tossed ? KitchenText.tossed(gone.name) : KitchenText.removed(gone.name),
                                  actionTitle: KitchenText.undo)
        let id = next.id
        next.action = { undo(id) }
        removals[id] = gone
        toast = next
    }

    /// Undo: the row back (`KitchenStore.restore` skips one already there) with its brand, type, calories, price and
    /// checked state, and the toast closes.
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
        guard let closed else { return }
        guard let gone = removals.removeValue(forKey: closed),
              let file = gone.photoFileName, !file.isEmpty else { return }
        guard !pantry.contains(where: { $0.photoFileName == file }) else { return }
        KitchenCrops.shared.forget(file)
        Task.detached(priority: .utility) {
            ItemPhotoStore.shared.delete(file)
        }
    }

    /// "Still good" (KB-11). Expiry dates are gone (the Sous round), so nothing is written: the item simply stays.
    private func stillGood(_ item: PantryItem) {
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
    /// "Which cheese?" for a generic item typed in.
    case options(KitchenPick)
    /// "Is this right?": every item a scan added that nobody has checked.
    case confirm

    var id: String {
        switch self {
        case .add: return "add"
        case let .edit(item): return "edit-\(ObjectIdentifier(item).hashValue)"
        case let .options(pick): return "options-\(pick.name.lowercased())"
        case .confirm: return "confirm"
        }
    }
}

/// While searching: what matched in another place.
struct KitchenElsewhere {
    let place: StorageLocation
    let names: [String]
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
