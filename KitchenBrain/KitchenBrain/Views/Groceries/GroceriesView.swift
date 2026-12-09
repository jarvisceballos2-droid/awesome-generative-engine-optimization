// GroceriesView.swift
// Kitchen Brain, direction "Pilot": the Groceries tab (screens spec 10, shot 13-groceries). Package V3b.
// `GroceriesView()` keeps its init, and `GroceriesView.dollars(_:)` its whole-dollar money. What to buy in aisle order
// against the weekly budget, what is running low in the kitchen, then the cart and "Put <n> away": one batch
// `KitchenStore.stock` call (PERF-12) with a shelf life only for confident category guesses (KB-21). The Send bar
// hides while the cook types (KB-25). A tick plays `.light`, Send `.primary` (spec (f6)). The parts are in
// GroceryRows.swift; the words in GroceriesText.swift (Foundation only, tested on Linux).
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
        return VStack(spacing: 0) {
            PilotNavBar(.root(title: GroceriesText.title)) {
                navButtons(share: share, canShare: !toBuy.isEmpty)
            }
            List {
                topRows(total: toBuy.reduce(0) { $0 + PriceEstimator.estimate($1) })
                if items.isEmpty && low.isEmpty {
                    PilotEmptyState(title: GroceriesText.emptyTitle, message: GroceriesText.emptyMessage)
                        .groceriesListRow()
                }
                aisleRows(toBuy)
                lowRows(low)
                cartRows(cart)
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
        .sensoryFeedback(trigger: ticks) { _, _ in Effects.feedback(.light) }
        .sensoryFeedback(trigger: sends) { _, _ in Effects.feedback(.primary) }
        .sheet(isPresented: $showsBudget) {
            GroceryBudgetSheet(budget: household.rules.weeklyBudget) { value in
                household.rules.weeklyBudget = value
            }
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
    @ViewBuilder private func topRows(total: Double) -> some View {
        GroceryBudgetBlock(total: total, budget: household.rules.weeklyBudget) { showsBudget = true }
            .padding(.top, PilotLayout.rootContentTop)
            .groceriesListRow()
        GroceryAddField(text: $newItemText, focused: $addFocused, onAdd: addTyped)
            .padding(.top, PilotSpace.margin)
            .groceriesListRow()
    }

    /// Per category, in aisle order: the aisle as a label header at +24, then its rows.
    @ViewBuilder private func aisleRows(_ toBuy: [GroceryItem]) -> some View {
        ForEach(toBuy.groupedByCategory { $0.category }) { aisle in
            SectionHeader(GroceriesText.aisle(aisle.category), kind: .label)
                .padding(.top, PilotSpace.xl)
                .padding(.bottom, PilotSpace.xs)
                .groceriesListRow()
            ForEach(aisle.items) { item in
                listRow(item)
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
                              reason: GroceriesText.lowReason(daysLeft: item.daysUntilExpiry,
                                                              quantityText: item.quantityText),
                              crop: crop(for: item)) {
                    addLow(item)
                }
                .groceriesListRow()
            }
        }
    }

    /// "In the cart" at +24 with "Put <n> away", then the ticked rows in ink 2. Hidden when the cart is empty.
    @ViewBuilder private func cartRows(_ cart: [GroceryItem]) -> some View {
        if !cart.isEmpty {
            SectionHeader(GroceriesText.inTheCart) {
                Button(GroceriesText.putAwayTitle(cart.count)) { putAway(cart) }
                    .buttonStyle(.pilotQuiet(.small))
            }
            .padding(.top, PilotSpace.xl)
            .padding(.bottom, PilotSpace.xs)
            .groceriesListRow()
            ForEach(cart) { item in
                listRow(item)
            }
        }
    }

    private func listRow(_ item: GroceryItem) -> some View {
        GroceryListRow(name: item.name, detail: item.detailText, isChecked: item.isChecked,
                       onToggle: { toggle(item) }, onRemove: { remove(item) })
            .groceriesListRow()
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    remove(item)
                } label: {
                    Label(GroceriesText.remove, systemImage: PilotIcon.delete.name)
                }
                .tint(PilotColor.ink)
            }
    }

    // MARK: - Send (10, KB-25)

    /// The key "Send <n> items", a `ShareLink` of the list. Hidden while the cook types and when nothing is left.
    @ViewBuilder private func sendBar(count: Int, share: String) -> some View {
        if !addFocused && count > 0 {
            PinnedFooter {
                ShareLink(item: share) {
                    Text(GroceriesText.sendTitle(count))
                }
                .buttonStyle(.pilotKey)
                .simultaneousGesture(TapGesture().onEnded { sends += 1 })
            }
        }
    }

    // MARK: - Words and pictures

    /// Kitchen items not on the list that are past their date or due today, or have a unit and less than 1 left;
    /// the first 3 (the old rule).
    private var runningLow: [PantryItem] {
        let lines = pantry.map { item in
            GroceriesText.KitchenLine(name: item.name, unit: item.unit, quantity: item.quantity,
                                      daysLeft: item.daysUntilExpiry)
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
    /// confirmation, so there is no toast.
    private func addTyped() {
        let typed = newItemText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        let parsed = ItemTextParser.parse(typed)
        withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            context.insert(GroceryItem(name: parsed.name, quantity: parsed.quantity, unit: parsed.unit))
        }
        try? context.save()
        newItemText = ""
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
                                   note: copy.note, addedOn: copy.addedOn)
            item.isChecked = copy.isChecked
            context.insert(item)
        }
        try? context.save()
        toast = nil
    }

    /// Put away (spec (d9), PERF-12, KB-21): one batch into the kitchen, a shelf life only where the category guess is
    /// confident; then the ticked rows go, one save, the toast and `.success`.
    private func putAway(_ cart: [GroceryItem]) {
        guard !cart.isEmpty else { return }
        let incoming = cart.map { item -> StockIncoming in
            let stocking = GroceriesText.stocking(name: item.name, listed: item.category)
            return StockIncoming(name: item.name, quantity: item.quantity, unit: item.unit,
                                 category: stocking.category, shelfLifeDays: stocking.shelfLifeDays)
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

    init(_ item: GroceryItem) {
        name = item.name
        quantity = item.quantity
        unit = item.unit
        category = item.category
        note = item.note
        addedOn = item.addedOn
        isChecked = item.isChecked
    }
}
