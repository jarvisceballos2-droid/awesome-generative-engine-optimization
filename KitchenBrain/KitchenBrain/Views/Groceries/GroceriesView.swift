// GroceriesView.swift
// Kitchen Brain, direction "Pilot": the Groceries tab (screens spec 10, shot 13-groceries). Package V3b.
// `GroceriesView()` keeps its init, and `GroceriesView.dollars(_:)` its whole-dollar money. What to buy in aisle order
// against the weekly budget, what is running low in the kitchen, then the cart and "Put <n> away": one batch
// `KitchenStore.stock` call (PERF-12) with a shelf life only for confident category guesses (KB-21). The Send bar
// hides while the cook types (KB-25). A tick plays `.light`, Send `.primary` (spec (f6)). The parts are in
// GroceryRows.swift; the words in GroceriesText.swift (Foundation only, tested on Linux).
//
// CEO round (package Groceries):
// - Before a typed item goes on the list, the kitchen is checked (`KitchenHave`, the matching Plan uses too). When
//   it is already there, a card says "You have this: Large brown eggs, 6 left" with "Skip" and "Add anyway"; rows
//   whose item is in the kitchen carry a small "In your fridge" tag. Rows show the brand and type when known.
// - "I'm going grocery shopping today" (`ShoppingText.goingShopping`) opens "Your trip" (GroceryTripView.swift):
//   today's prices at the cook's stores near their area, and where to go.
//
// "Sous" round (package groceries-ai): the footer key is "Get it delivered" (DeliverySheet.swift: Instacart, Walmart,
// Amazon Fresh, Share list); "I'm going grocery shopping today" is the quiet button under it. "Share list" lives in
// the sheet and in the title row. Running low reads amounts only: no dates.
//
// DECISION: a plain `List` holds the rows, for the system's swipe to delete (10); every row is edge to edge on the
// canvas with no separator, and draws the Pilot spacing itself.

import SwiftData
import SwiftUI
import UIKit

/// This week's shopping: the budget, the list by aisle, what is running low, the cart.
struct GroceriesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PilotRouter.self) private var router: PilotRouter?
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @AppStorage(Household.storageKey) private var household = Household()
    @AppStorage(ShoppingPrefs.storageKey) private var prefs = ShoppingPrefs()

    @Query(sort: \GroceryItem.addedOn) private var items: [GroceryItem]
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]

    @State private var newItemText = ""
    @FocusState private var addFocused: Bool
    @State private var showsBudget = false
    @State private var toast: PilotToastItem? = nil
    /// Running-low crops by `RecipeCropWant.key`, decoded off the main thread.
    @State private var crops: [String: UIImage] = [:]
    /// Counts ticks and sends, for their haptics.
    @State private var ticks = 0
    @State private var sends = 0
    /// A typed item that is already in the kitchen, waiting for "Skip" or "Add anyway".
    @State private var pending: PendingAdd? = nil
    @State private var showsTrip = false
    @State private var showsDelivery = false
    /// "Which cheese?" for a typed generic item, or for a row's "Pick type and brand".
    @State private var choosing: GroceryChoosing? = nil

    init() {}

    /// Money as the list shows it: whole US dollars ("$42"). Kept from the old screen.
    static func dollars(_ value: Double) -> String {
        GroceriesText.dollars(value)
    }

    var body: some View {
        let toBuy = items.filter { !$0.isChecked }
        let cart = items.filter { $0.isChecked }
        let low = runningLow
        let share = shareText(toBuy)
        let wants = cropWants(low)
        let kitchen = kitchenCandidates
        return VStack(spacing: 0) {
            PilotNavBar(.root(title: GroceriesText.title)) {
                navButtons(share: share, canShare: !toBuy.isEmpty)
            }
            List {
                topRows(budgetTotal(toBuy))
                if items.isEmpty && low.isEmpty {
                    PilotEmptyState(title: GroceriesText.emptyTitle, message: GroceriesText.emptyMessage)
                        .groceriesListRow()
                }
                aisleRows(toBuy, kitchen: kitchen)
                lowRows(low)
                cartRows(cart, kitchen: kitchen)
                Color.clear
                    .frame(height: PilotSpace.xl)
                    .accessibilityHidden(true)
                    .groceriesListRow()
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .environment(\.defaultMinListRowHeight, 0)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .pilotToast($toast)
        .safeAreaInset(edge: .bottom, spacing: 0) { sendBar(count: toBuy.count, share: share) }
        .sheet(isPresented: $showsTrip) {
            GroceryTripView(items: priceLookups(toBuy), listCount: toBuy.count)
        }
        .sheet(isPresented: $showsDelivery) {
            DeliverySheet(lines: DeliveryService.lines(from: toBuy), shareText: share)
        }
        .onChange(of: router?.showsDelivery, initial: true) { _, asked in
            guard asked == true else { return }
            router?.showsDelivery = false
            if !toBuy.isEmpty { showsDelivery = true }
        }
        .sensoryFeedback(trigger: ticks) { _, _ in Effects.feedback(.light) }
        .sensoryFeedback(trigger: sends) { _, _ in Effects.feedback(.primary) }
        .sheet(isPresented: $showsBudget) {
            GroceryBudgetSheet(budget: household.rules.weeklyBudget) { value in
                household.rules.weeklyBudget = value
            }
        }
        .sheet(item: $choosing) { which in
            choosingSheet(which)
        }
        .task(id: wants) { await loadCrops(wants) }
        .pilotRoot()
    }

    // MARK: - Title row (10)

    /// The gear, then the share button (a `ShareLink` of the list text in the 44 pt icon button's frame). The pair is
    /// pulled 12 toward the edge, so the share glyph ends at the margin.
    private func navButtons(share: String, canShare: Bool) -> some View {
        HStack(spacing: 0) {
            PilotIconButton(.settings, label: GroceriesText.settings) { router?.showsSettings = true }
            ShareLink(item: share) {
                PilotSymbol(.share)
                    .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(DimOnPressStyle())
            .foregroundStyle(canShare ? PilotColor.ink : PilotColor.ink2)
            .disabled(!canShare)
            .accessibilityLabel(Text(GroceriesText.shareList))
        }
        .padding(.trailing, -PilotSpace.m)
    }

    // MARK: - Rows (10)

    /// The budget at 8 under the title row; the add field at +20.
    @ViewBuilder private func topRows(_ total: (value: Double, checked: Bool)) -> some View {
        GroceryBudgetBlock(total: total.value, budget: household.rules.weeklyBudget, checked: total.checked) {
            showsBudget = true
        }
            .padding(.top, PilotLayout.rootContentTop)
            .groceriesListRow()
        GroceryAddField(text: $newItemText, focused: $addFocused, onAdd: addTyped)
            .padding(.top, PilotSpace.margin)
            .groceriesListRow()
        if let pending {
            GroceryHaveCard(line: pending.line, tag: pending.tag,
                            onSkip: { skip(pending) }, onAddAnyway: { addAnyway(pending) })
                .padding(.top, PilotSpace.m)
                .transition(.opacity)
                .groceriesListRow()
        }
    }

    /// Per category, in aisle order: the aisle as a label header at +24, then its rows.
    @ViewBuilder private func aisleRows(_ toBuy: [GroceryItem], kitchen: [KitchenHave.Candidate]) -> some View {
        ForEach(toBuy.groupedByCategory { $0.category }) { aisle in
            SectionHeader(GroceriesText.aisle(aisle.category), kind: .label)
                .padding(.top, PilotSpace.xl)
                .padding(.bottom, PilotSpace.xs)
                .groceriesListRow()
            ForEach(aisle.items) { item in
                listRow(item, kitchen: kitchen, topLine: KBDesign.isYolk && item.id != aisle.items.first?.id)
            }
        }
    }

    /// "Running low" at +24, hidden when nothing is.
    @ViewBuilder private func lowRows(_ low: [PantryItem]) -> some View {
        if !low.isEmpty {
            SectionHeader(GroceriesText.runningLow)
                .padding(.top, PilotSpace.xl)
                .padding(.bottom, PilotSpace.xs)
                .groceriesListRow()
            ForEach(low) { item in
                let kitchenItem = RecipeKitchenItem(name: item.name, category: item.category,
                                                    photoFileName: item.photoFileName)
                GroceryLowRow(item: kitchenItem,
                              reason: GroceriesText.lowReason(quantityText: item.quantityText),
                              crop: crop(for: item)) {
                    addLow(item)
                }
                .groceriesListRow()
            }
        }
    }

    /// "In the cart" at +24 with "Put <n> away", then the ticked rows in ink 2. Hidden when the cart is empty.
    @ViewBuilder private func cartRows(_ cart: [GroceryItem], kitchen: [KitchenHave.Candidate]) -> some View {
        if !cart.isEmpty {
            SectionHeader(GroceriesText.inTheCart) {
                Button(GroceriesText.putAwayTitle(cart.count)) { putAway(cart) }
                    .buttonStyle(.pilotQuiet(.small))
            }
            .padding(.top, PilotSpace.xl)
            .padding(.bottom, PilotSpace.xs)
            .groceriesListRow()
            ForEach(cart) { item in
                listRow(item, kitchen: kitchen)
            }
        }
    }

    private func listRow(_ item: GroceryItem, kitchen: [KitchenHave.Candidate], topLine: Bool = false) -> some View {
        GroceryListRow(name: item.name, detail: item.detailText, brandLine: item.brandLine,
                       haveTag: haveTag(item, kitchen: kitchen), isChecked: item.isChecked, topLine: topLine,
                       onToggle: { toggle(item) }, onRemove: { remove(item) })
            .groceriesListRow()
            .contextMenu {
                Button(GroceriesText.pickTypeAndBrand) { chooseType(for: item) }
                Button(GroceriesText.remove, role: .destructive) { remove(item) }
            }
            .accessibilityAction(named: Text(GroceriesText.pickTypeAndBrand)) { chooseType(for: item) }
            .swipeActions(edge: .leading) {
                Button {
                    chooseType(for: item)
                } label: {
                    Text(GroceriesText.pickTypeAndBrand)
                }
                .tint(PilotColor.ink2)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    remove(item)
                } label: {
                    Label(GroceriesText.remove, systemImage: PilotIcon.delete.name)
                }
                .tint(PilotColor.ink)
            }
    }

    // MARK: - Going shopping (CEO round; was Send, 10, KB-25)

    /// The key "Get it delivered" (Instacart, Walmart, Amazon Fresh or share, in `DeliverySheet`), then the quiet
    /// "I'm going grocery shopping today", which opens "Your trip". Hidden while the cook types and when nothing is
    /// left to buy.
    @ViewBuilder private func sendBar(count: Int, share: String) -> some View {
        if !addFocused && count > 0 {
            PinnedFooter {
                VStack(spacing: PilotSpace.xxs) {
                    Button {
                        sends += 1
                        showsDelivery = true
                    } label: {
                        Label {
                            Text(DeliveryText.getItDelivered)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        } icon: {
                            PilotSymbol(.truck)
                        }
                    }
                    .buttonStyle(.pilotKey)
                    Button {
                        showsTrip = true
                    } label: {
                        Text(ShoppingText.goingShopping)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .buttonStyle(.pilotQuiet(.small))
                }
            }
        }
    }

    // MARK: - Already in the kitchen (CEO round)

    /// The kitchen as `KitchenHave` reads it: names, types and amounts (used-up items never count).
    private var kitchenCandidates: [KitchenHave.Candidate] {
        pantry.map { KitchenHave.Candidate(name: $0.name, variety: $0.variety, quantity: $0.quantity) }
    }

    /// "In your fridge" when the kitchen has this line's item, else nil.
    private func haveTag(_ item: GroceryItem, kitchen: [KitchenHave.Candidate]) -> String? {
        guard let index = KitchenHave.matchIndex(for: item.name, variety: item.variety, in: kitchen),
              index < pantry.count else { return nil }
        return GroceriesText.inKitchenTag(pantry[index].location)
    }

    /// The budget line's dollars: today's checked total when "Your trip" priced every item at one store (and not as
    /// samples), else the rough guess from `PriceEstimator`, labelled as one.
    private func budgetTotal(_ toBuy: [GroceryItem]) -> (value: Double, checked: Bool) {
        let guess = toBuy.reduce(0) { $0 + PriceEstimator.estimate($1) }
        guard !toBuy.isEmpty, toBuy.count <= GroceryTripText.maxItems else { return (guess, false) }
        let key = GroceryTripCache.key(items: priceLookups(toBuy), prefs: prefs)
        guard let report = GroceryTripCache.shared.report(for: key), !report.isSample,
              let best = report.recommendation.bestStore, best.missing.isEmpty else { return (guess, false) }
        return (best.total, true)
    }

    /// The list as the price check reads it: every line still to buy, with its brand, type and amount.
    private func priceLookups(_ toBuy: [GroceryItem]) -> [PriceLookupItem] {
        toBuy.map { item in
            PriceLookupItem(name: item.name, brand: item.brand, variety: item.variety,
                            quantity: item.quantity, unit: item.unit)
        }
    }

    // MARK: - Words and pictures

    /// Kitchen items not on the list that have a unit and less than 1 left; the first 3.
    private var runningLow: [PantryItem] {
        let lines = pantry.map { item in
            GroceriesText.KitchenLine(name: item.name, unit: item.unit, quantity: item.quantity)
        }
        return GroceriesText.runningLow(lines, listNames: items.map(\.name)).map { pantry[$0] }
    }

    /// "Groceries", then each aisle and its bullets, as Send and the share button send it.
    private func shareText(_ toBuy: [GroceryItem]) -> String {
        let aisles: [(name: String, items: [(name: String, detail: String)])] = toBuy
            .groupedByCategory { $0.category }
            .map { aisle in
                (name: GroceriesText.aisle(aisle.category),
                 items: aisle.items.map { (name: $0.name, detail: $0.detailText) })
            }
        return GroceriesText.shareText(aisles)
    }

    /// The running-low crops at 44 pt (132 px).
    private func cropWants(_ low: [PantryItem]) -> [RecipeCropWant] {
        low.compactMap { item in
            item.photoFileName.map { RecipeCropWant(fileName: $0, maxPixel: PilotLayout.minTarget * 3) }
        }
    }

    private func crop(for item: PantryItem) -> UIImage? {
        guard let fileName = item.photoFileName else { return nil }
        return crops[RecipeCropWant(fileName: fileName, maxPixel: PilotLayout.minTarget * 3).key]
    }

    private func loadCrops(_ wants: [RecipeCropWant]) async {
        for want in wants where crops[want.key] == nil {
            guard let image = await RecipeCropLoader.load(want), !Task.isCancelled else { continue }
            crops[want.key] = image
        }
    }

    // MARK: - Actions

    /// "2 lb chicken thighs" → 2, "lb", "chicken thighs" (`ItemTextParser`). The field keeps focus; the new row is the
    /// confirmation, so there is no toast. When the kitchen already has it, the "You have this" card asks first.
    private func addTyped() {
        let typed = newItemText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        let parsed = ItemTextParser.parse(typed)
        let kitchen = kitchenCandidates
        if let index = KitchenHave.matchIndex(for: parsed.name, in: kitchen), index < pantry.count {
            let had = pantry[index]
            let ask = PendingAdd(name: parsed.name, quantity: parsed.quantity, unit: parsed.unit,
                                 line: GroceriesText.haveLine(name: had.name, brand: had.brand, variety: had.variety,
                                                              quantityText: had.quantityText),
                                 tag: GroceriesText.inKitchenTag(had.location))
            withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
                pending = ask
            }
            newItemText = ""
            return
        }
        newItemText = ""
        if KitchenCatalog.isGeneric(parsed.name) {
            // "cheese", "eggs": the type and brand first, so the trip prices the right thing.
            addFocused = false
            choosing = GroceryChoosing(pick: Self.pick(name: parsed.name, quantity: parsed.quantity, unit: parsed.unit),
                                       row: nil)
            return
        }
        insert(name: parsed.name, quantity: parsed.quantity, unit: parsed.unit)
        addFocused = true
    }

    private func insert(name: String, quantity: Double, unit: String, brand: String = "", variety: String = "",
                        category: FoodCategory? = nil) {
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            context.insert(GroceryItem(name: name, quantity: quantity, unit: unit, category: category,
                                       brand: brand, variety: variety))
        }
        try? context.save()
    }

    // MARK: - Type and brand (CEO round: "add cheese → show brands and types")

    /// A typed line as the picker reads it.
    private static func pick(name: String, quantity: Double, unit: String, category: FoodCategory? = nil,
                             brand: String = "", variety: String = "") -> KitchenPick {
        let shown = KitchenCatalog.capitalized(name.trimmingCharacters(in: .whitespacesAndNewlines))
        let kind = category ?? CategoryGuesser.guess(shown)
        let amount = quantity.isFinite && quantity > 0 ? min(quantity, 999) : 1
        return KitchenPick(name: shown, quantity: amount, unit: unit, category: kind, location: kind.defaultLocation,
                           brand: brand, variety: variety)
    }

    /// A row's "Pick type and brand": the picker with what the row already says.
    private func chooseType(for item: GroceryItem) {
        addFocused = false
        choosing = GroceryChoosing(pick: Self.pick(name: item.name, quantity: item.quantity, unit: item.unit,
                                                   category: item.category, brand: item.brand, variety: item.variety),
                                   row: item.persistentModelID)
    }

    /// A new line: "Add to the list" or "Just cheese". A row: "Use this" saves the brand, type and amount onto it.
    @ViewBuilder private func choosingSheet(_ which: GroceryChoosing) -> some View {
        if let rowID = which.row {
            KitchenOptionsSheet(pick: which.pick, mode: .choose(onChoose: { pick in update(rowID, with: pick) }))
        } else {
            KitchenOptionsSheet(pick: which.pick, mode: .shop(onChoose: { pick in addChosen(pick) },
                                                              onPlain: { pick in addChosen(pick) }))
        }
    }

    private func addChosen(_ pick: KitchenPick) {
        insert(name: pick.name, quantity: pick.quantity, unit: pick.unit, brand: pick.brand, variety: pick.variety,
               category: pick.category)
        toast = PilotToastItem(text: GroceriesText.addedToast(pick.name))
    }

    private func update(_ rowID: PersistentIdentifier, with pick: KitchenPick) {
        guard let row = items.first(where: { $0.persistentModelID == rowID }) else { return }
        row.brand = pick.brand
        row.variety = pick.variety
        row.quantity = pick.quantity
        row.unit = pick.unit
        try? context.save()
    }


    /// "Skip": the item stays off the list; the card goes and a toast says so.
    private func skip(_ ask: PendingAdd) {
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            pending = nil
        }
        toast = PilotToastItem(text: GroceriesText.skippedToast(ask.name))
        addFocused = true
    }

    /// "Add anyway": on the list as typed; its row then carries the kitchen tag.
    private func addAnyway(_ ask: PendingAdd) {
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            pending = nil
        }
        insert(name: ask.name, quantity: ask.quantity, unit: ask.unit)
        addFocused = true
    }

    /// Running low → the list: `GroceryItem(name:unit:category:)` with no note (DECISION 10).
    private func addLow(_ item: PantryItem) {
        let name = item.name
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            context.insert(GroceryItem(name: name, unit: item.unit, category: item.category))
        }
        try? context.save()
        toast = PilotToastItem(text: GroceriesText.addedToast(name))
    }

    /// Into the cart or back, with the selection's own motion; `.light` (spec (f6)).
    private func toggle(_ item: GroceryItem) {
        withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            item.isChecked.toggle()
        }
        try? context.save()
        ticks += 1
    }

    /// Swipe or VoiceOver "Remove": gone, with "Undo" on the toast.
    private func remove(_ item: GroceryItem) {
        let copy = GroceryCopy(item)
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            context.delete(item)
        }
        try? context.save()
        toast = PilotToastItem(text: GroceriesText.removedToast(copy.name), actionTitle: GroceriesText.undo,
                               action: { restore(copy) })
    }

    private func restore(_ copy: GroceryCopy) {
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            let item = GroceryItem(name: copy.name, quantity: copy.quantity, unit: copy.unit, category: copy.category,
                                   note: copy.note, addedOn: copy.addedOn, brand: copy.brand, variety: copy.variety)
            item.isChecked = copy.isChecked
            context.insert(item)
        }
        try? context.save()
        toast = nil
    }

    /// Put away (spec (d9), PERF-12, KB-21): one batch into the kitchen (no dates); then the ticked rows go, one save,
    /// the toast and `.success`.
    private func putAway(_ cart: [GroceryItem]) {
        guard !cart.isEmpty else { return }
        let incoming = cart.map { item -> StockIncoming in
            let stocking = GroceriesText.stocking(name: item.name, listed: item.category)
            return StockIncoming(name: item.name, quantity: item.quantity, unit: item.unit,
                                 category: stocking.category, shelfLifeDays: stocking.shelfLifeDays,
                                 brand: item.brand, variety: item.variety)
        }
        KitchenStore.stock(incoming, mode: .add, in: context)
        withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            for item in cart {
                context.delete(item)
            }
        }
        try? context.save()
        toast = PilotToastItem(text: GroceriesText.putAwayToast(cart.count))
        Effects.play(.success)
    }
}

/// A removed row's values, so "Undo" can put it back as it was.
private struct GroceryCopy {
    let name: String
    let quantity: Double
    let unit: String
    let category: FoodCategory
    let note: String
    let addedOn: Date
    let isChecked: Bool
    let brand: String
    let variety: String

    init(_ item: GroceryItem) {
        name = item.name
        quantity = item.quantity
        unit = item.unit
        category = item.category
        note = item.note
        addedOn = item.addedOn
        isChecked = item.isChecked
        brand = item.brand
        variety = item.variety
    }
}

/// What "Which cheese?" is open for: a new line (`row` nil) or a row already on the list.
private struct GroceryChoosing: Identifiable {
    let id = UUID()
    let pick: KitchenPick
    let row: PersistentIdentifier?
}

/// A typed item that the kitchen already has, and what the "You have this" card says about it.
private struct PendingAdd: Equatable {
    let name: String
    let quantity: Double
    let unit: String
    /// "Large brown eggs (Vital Farms), 6 left".
    let line: String
    /// "In your fridge".
    let tag: String
}
