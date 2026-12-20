// KitchenOptionsSheet.swift
// Kitchen Brain: "Which cheese?" (CEO round). Typing a generic item ("cheese", "eggs") on the Kitchen home opens this
// sheet so the saved item is specific: the types (ChoiceCard, one), the brands (chips, one, or "Other" typed in), the
// amount. The item editor's "Show types and brands" opens it too, for any item.
//
// - The local list (KitchenCatalog) shows at once, offline. With an AI key the sheet also asks
//   `itemOptions(for:shopping:)`, which knows the cook's stores and area, and merges its answer over the local one. A
//   failed or slow call changes nothing on screen; the local list stays.
// - `.add`: the key "Add to the fridge" stocks the pick (KitchenAdd.stock) and closes; "Just cheese" adds it plain.
// - `.choose`: the key "Use this" hands the pick back to the editor, which saves it with its own key.
// - `.shop`: Groceries. "Add to the list" hands the pick back for the shopping list; "Just cheese" hands back the plain
//   name. A specific line gets a specific price on "Your trip".

import SwiftData
import SwiftUI

struct KitchenOptionsSheet: View {
    enum Mode {
        /// Adds the pick to the kitchen; the closure gets the saved name for the toast.
        case add(onAdded: (KitchenPick) -> Void)
        /// Hands the pick back.
        case choose(onChoose: (KitchenPick) -> Void)
        /// Groceries: the key "Add to the list" hands the pick back; "Just cheese" hands back the plain name. Nothing
        /// is stocked in the kitchen.
        case shop(onChoose: (KitchenPick) -> Void, onPlain: (KitchenPick) -> Void)
    }

    private let start: KitchenPick
    private let mode: Mode

    @State private var options: ItemOptions
    @State private var checking = false
    @State private var varietyName: String?
    @State private var brandName: String?
    @State private var otherBrand = ""
    @State private var typingBrand = false
    @State private var quantity: Double
    @State private var unit: String
    @FocusState private var brandFocused: Bool

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// `pick` is what was typed (name, amount, place); its brand and type, when it has them, start selected.
    init(pick: KitchenPick, mode: Mode) {
        self.start = pick
        self.mode = mode
        let seed = KitchenCatalog.options(for: pick.name)
        _options = State(initialValue: seed)
        _quantity = State(initialValue: pick.quantity)
        _unit = State(initialValue: pick.unit)
        let brand = pick.brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let variety = pick.variety.trimmingCharacters(in: .whitespacesAndNewlines)
        _varietyName = State(initialValue: variety.isEmpty ? nil : variety)
        if brand.isEmpty {
            _brandName = State(initialValue: nil)
        } else if seed.brands.contains(where: { $0.name.lowercased() == brand.lowercased() }) {
            _brandName = State(initialValue: brand)
        } else {
            _otherBrand = State(initialValue: brand)
            _typingBrand = State(initialValue: true)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            titleRow
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(KitchenHomeText.pickerDetail)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    if checking {
                        HStack(spacing: PilotSpace.s) {
                            ProgressView().controlSize(.small).tint(PilotColor.ink2)
                            Text(KitchenHomeText.checking)
                                .pilotText(.meta)
                                .foregroundStyle(PilotColor.ink2)
                        }
                        .padding(.top, PilotSpace.s)
                        .transition(.opacity)
                    }
                    if options.varieties.isEmpty && options.brands.isEmpty && !checking {
                        Text(KitchenHomeText.noOptions)
                            .pilotText(.meta)
                            .foregroundStyle(PilotColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, PilotSpace.s)
                    }
                    if !options.varieties.isEmpty {
                        ScanEditorSection(label: KitchenHomeText.typeLabel, labelIsSpoken: true) { varieties }
                            .padding(.top, PilotSpace.xl)
                    }
                    ScanEditorSection(label: KitchenHomeText.brandLabel, labelIsSpoken: true) { brands }
                        .padding(.top, PilotSpace.xl)
                    ScanEditorSection(label: KitchenHomeText.amountLabel, labelIsSpoken: false) { amount }
                        .padding(.top, PilotSpace.xl)
                }
                .padding(.top, PilotSpace.s)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.bottom, PilotSpace.xl)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedFooter {
                VStack(spacing: PilotSpace.xs) {
                    Button(keyTitle, action: commit)
                        .buttonStyle(.pilotKey)
                    if offersPlain {
                        Button(KitchenHomeText.justPlain(start.name), action: addPlain)
                            .buttonStyle(.pilotQuiet(.small, weight: .regular))
                    }
                }
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .task { await askAI() }
        .presentationDetents([.large])
        .pilotSheet()
    }

    // MARK: Parts

    private var titleRow: some View {
        Text(KitchenHomeText.pickerTitle(options.item.isEmpty ? start.name : options.item))
            .pilotText(KitchenSheetTitle.style)
            .foregroundStyle(PilotColor.ink)
            .lineLimit(2)
            .accessibilityAddTraits(.isHeader)
            .padding(.trailing, PilotLayout.minTarget + PilotSpace.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.xl)
            .overlay(alignment: .topTrailing) {
                PilotIconButton(.close, label: KitchenText.close) { dismiss() }
                    .padding(.trailing, PilotSpace.s)
                    .padding(.top, PilotSpace.xl - (PilotLayout.minTarget - KitchenSheetTitle.line) / 2)
            }
    }

    /// One card a type, full width, its detail under its name. A second tap on the chosen one clears it.
    private var varieties: some View {
        VStack(spacing: PilotSpace.s) {
            ForEach(options.varieties) { option in
                ChoiceCard(option.name,
                           detail: KitchenHomeText.varietyDetail(detail: option.detail, unit: option.unit,
                                                                 calories100g: option.calories100g,
                                                                 caloriesUnit: option.caloriesUnit),
                           isSelected: isChosen(option)) {
                    varietyName = isChosen(option) ? nil : option.name
                }
            }
        }
    }

    /// Brand chips, then "Other" (a field opens under them), and the chosen brand's stores and price tier.
    private var brands: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                ForEach(options.brands) { option in
                    PilotChip(option.name, isOn: !typingBrand && brandName == option.name) {
                        typingBrand = false
                        brandName = brandName == option.name ? nil : option.name
                    }
                }
                PilotChip(KitchenHomeText.otherBrand, kind: typingBrand ? .toggle : .add, isOn: typingBrand) {
                    typingBrand.toggle()
                    if typingBrand {
                        brandName = nil
                        brandFocused = true
                    }
                }
            }
            if typingBrand {
                ScanEditorField(title: KitchenHomeText.brandLabel, prompt: KitchenHomeText.otherBrandPrompt,
                                text: $otherBrand)
                    .focused($brandFocused)
                    .submitLabel(.done)
                    .onSubmit { brandFocused = false }
            } else if let chosen = options.brands.first(where: { $0.name == brandName }) {
                let detail = KitchenHomeText.brandDetail(stores: storeNames(chosen), tier: chosen.priceTier,
                                                         note: chosen.note)
                if !detail.isEmpty {
                    Text(detail)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var amount: some View {
        HStack(spacing: PilotSpace.m) {
            ScanEditorStepper(
                label: KitchenHomeText.amountLabel,
                value: Quantity.format(quantity, unit: ""),
                spokenValue: Quantity.format(quantity, unit: ScanEditSteps.trimmed(unit)),
                canLess: quantity > 0.25,
                canMore: quantity < 999,
                less: { quantity = ScanEditSteps.amount(quantity, up: false) },
                more: { quantity = ScanEditSteps.amount(quantity, up: true) }
            )
            ScanEditorField(title: KitchenText.unitLabel, prompt: KitchenText.unitPlaceholder, text: $unit)
        }
    }

    // MARK: Rules

    private var keyTitle: String {
        switch mode {
        case .add: return KitchenHomeText.addTo(start.location)
        case .choose: return KitchenHomeText.useThis
        case .shop: return KitchenHomeText.addToList
        }
    }

    /// "Just cheese" under the key, when the sheet adds something.
    private var offersPlain: Bool {
        switch mode {
        case .add, .shop: return true
        case .choose: return false
        }
    }

    private func isChosen(_ option: ItemVarietyOption) -> Bool {
        guard let varietyName else { return false }
        return option.name.lowercased() == varietyName.lowercased()
    }

    /// The brand's stores as the cook knows them ("Whole Foods"), else as the AI wrote them.
    private func storeNames(_ brand: ItemBrandOption) -> [String] {
        let known = brand.groceryStores.map(\.name)
        return known.isEmpty ? brand.stores : known
    }

    /// The pick as chosen: the type's kind, place (unless the cook is adding to a place), calories and plain unit.
    private var pick: KitchenPick {
        var result = start
        result.quantity = quantity
        result.unit = ScanEditSteps.trimmed(unit)
        let typed = otherBrand.trimmingCharacters(in: .whitespacesAndNewlines)
        result.brand = typingBrand ? typed : (brandName ?? "")
        if let chosen = options.varieties.first(where: { isChosen($0) }) {
            result.variety = chosen.name
            result.category = chosen.foodCategory
            if case .choose = mode {
                result.location = chosen.storage
            }
            result.caloriesPer100g = chosen.calories100g
            result.caloriesPerUnit = chosen.caloriesUnit
            if result.unit.isEmpty {
                result.unit = KitchenPick.plainUnit(chosen.unit)
            }
        } else if let varietyName {
            result.variety = varietyName
        } else {
            result.variety = ""
        }
        return result
    }

    // MARK: Actions

    private func commit() {
        let chosen = pick
        switch mode {
        case let .add(onAdded):
            KitchenAdd.stock(chosen, in: context)
            onAdded(chosen)
        case let .choose(onChoose):
            onChoose(chosen)
        case let .shop(onChoose, _):
            onChoose(chosen)
        }
        dismiss()
    }

    private func addPlain() {
        var plain = start
        plain.quantity = quantity
        plain.unit = ScanEditSteps.trimmed(unit)
        switch mode {
        case let .add(onAdded):
            KitchenAdd.stock(plain, in: context)
            onAdded(plain)
        case let .shop(_, onPlain):
            onPlain(plain)
        case .choose:
            break
        }
        dismiss()
    }

    /// The AI's types and brands for the cook's stores, merged over the local list. Only with a key: without one the
    /// demo answer is the same local list.
    private func askAI() async {
        let ai = KitchenAI.make()
        guard !ai.isDemo else { return }
        let prefs = ShoppingPrefs.current()
        checking = true
        defer { checking = false }
        do {
            let found = try await ai.itemOptions(for: start.name, shopping: prefs)
            guard !Task.isCancelled else { return }
            options = KitchenCatalog.merged(seed: options, ai: found)
        } catch {
            // The local list stays; nothing to say.
        }
    }
}

// MARK: - Stocking a pick

/// Where a pick goes into the kitchen. Called on the main context, as KitchenStore is.
enum KitchenAdd {
    /// A row with the same name, unit, brand and type takes the amount (and keeps the earlier date); anything else is a
    /// new row, so "Kraft shredded mozzarella" and "Tillamook sharp cheddar" stay two items. One fetch, one save.
    static func stock(_ pick: KitchenPick, in context: ModelContext, now: Date = Date()) {
        let name = pick.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let unit = pick.unit.trimmingCharacters(in: .whitespacesAndNewlines)
        let brand = pick.brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let variety = pick.variety.trimmingCharacters(in: .whitespacesAndNewlines)
        let expires = KitchenDates.estimate(shelfLifeDays: pick.shelfLifeDays, now: now)
        let rows = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
        let same: (PantryItem) -> Bool = { row in
            KitchenText.folded(row.name) == KitchenText.folded(name)
                && KitchenText.folded(row.unit) == KitchenText.folded(unit)
                && KitchenText.folded(row.brand) == KitchenText.folded(brand)
                && KitchenText.folded(row.variety) == KitchenText.folded(variety)
        }
        if let row = rows.first(where: same) {
            row.quantity += pick.quantity
            if let expires {
                row.expiresOn = row.expiresOn.map { min($0, expires) } ?? expires
            }
            if row.caloriesPer100g == nil { row.caloriesPer100g = pick.caloriesPer100g }
            if row.caloriesPerUnit == nil { row.caloriesPerUnit = pick.caloriesPerUnit }
        } else {
            context.insert(PantryItem(name: name, quantity: pick.quantity, unit: unit, category: pick.category,
                                      location: pick.location, expiresOn: expires, brand: brand, variety: variety,
                                      caloriesPer100g: pick.caloriesPer100g, caloriesPerUnit: pick.caloriesPerUnit,
                                      confirmed: true))
        }
        try? context.save()
    }
}
