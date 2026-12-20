// GroceryRows.swift
// Kitchen Brain, direction "Pilot": the Groceries tab's parts (screens spec 10). Package V3b.
// The budget line and meter, the add field, a list row, a running-low row and the budget sheet, built from the V0
// components and tokens. GroceriesView.swift lays them out; the words are in GroceriesText.swift.

import SwiftUI
import UIKit

// MARK: - Budget (10)

/// The budget line in meta ink ("About $42 of your $90 week"), the quiet small "Change" on the same line (pulled 12
/// toward the edge, so its words end at the margin), and the meter 8 under it: ink, or amber over budget. The meter
/// is never red, and red is never text (DECISION 10). "Change" keeps its 44 pt target but hangs over the line, so the
/// line sits at 119 and the meter 8 under its text (10), not under the button.
struct GroceryBudgetBlock: View {
    let total: Double
    let budget: Double
    /// True when `total` comes from today's price check, false for the rough guess (`PriceEstimator`).
    var checked: Bool = false
    let onChange: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let metaLine = PilotTextStyle.meta.lineHeight * PilotTextStyle.meta.scale(at: typeSize)
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            HStack(alignment: .center, spacing: PilotSpace.s) {
                Text(GroceriesText.budgetLine(total: total, budget: budget, checked: checked))
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(GroceriesText.change, action: onChange)
                    .buttonStyle(.pilotQuiet(.small))
                    .accessibilityLabel(Text(GroceriesText.changeBudgetLabel))
                    .padding(.trailing, -PilotSpace.m)
                    .padding(.vertical, -max(0, (PilotLayout.minTarget - metaLine) / 2))
            }
            PilotMeter(value: CGFloat(GroceriesText.meterValue(total: total, budget: budget)),
                       tint: GroceriesText.isOver(total: total, budget: budget) ? PilotColor.soon : PilotColor.ink)
                .accessibilityLabel(Text(GroceriesText.budgetHead))
        }
        .padding(.horizontal, PilotLayout.margin)
    }
}

// MARK: - Add field (10)

/// Surface, 52 tall, radius 16, padding 0 14, the placeholder in ink 2; the small key "Add" 8 after it while there is
/// text. Return adds too; the field keeps focus, so a list goes in one item after another.
struct GroceryAddField: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: PilotSpace.s) {
            TextField(GroceriesText.addFieldLabel, text: $text,
                      prompt: Text(GroceriesText.addPrompt).foregroundStyle(PilotColor.ink2))
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .tint(PilotColor.ink)
                .focused(focused)
                .onSubmit(onAdd)
                .padding(.horizontal, KBDesign.isYolk ? PilotSpace.l : PilotSpace.s14)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background { KBFieldFace() }
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button(GroceriesText.add, action: onAdd)
                    .buttonStyle(.pilotKey(.small))
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }
}

// MARK: - List row (10)

/// 52 tall at least: the tick in a 44 pt Button (an open circle; `SelectionCheck` once in the cart), the name (body)
/// and `detailText` in meta ink 2; in the cart the name is ink 2 too. The circle's edge sits on the margin.
/// One VoiceOver element: "Olive oil, 2 cans", a button that ticks it, "In the cart" once ticked, and "Remove".
struct GroceryListRow: View {
    let name: String
    let detail: String
    /// CEO round: "Vital Farms · Large brown eggs", shown before the amount; "" when any brand and type will do.
    var brandLine: String = ""
    /// CEO round: "In your fridge" when the kitchen already has this item; nil otherwise.
    var haveTag: String? = nil
    let isChecked: Bool
    /// Yolk: a hair line along the row's top, between rows of one aisle (kbweb 06-groceries).
    var topLine: Bool = false
    let onToggle: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: PilotSpace.xxs) {
            Button(action: onToggle) {
                GroceryTick(isOn: isChecked)
                    .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(DimOnPressStyle())
            VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s6) {
                    Text(name)
                        .pilotText(KBDesign.isYolk ? .label : .body)       // Yolk: names are 700 (.row-name)
                        .foregroundStyle(isChecked ? PilotColor.ink2 : PilotColor.ink)
                    if let haveTag, !isChecked {
                        GroceryTag(text: haveTag)
                    }
                }
                if !shownDetail.isEmpty {
                    Text(shownDetail)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, PilotSpace.xs)
        }
        .padding(.leading, PilotLayout.margin - GroceryTick.inset)
        .padding(.trailing, PilotLayout.margin)
        .frame(minHeight: 52)
        .overlay(alignment: .top) {
            if topLine {
                Rectangle().fill(PilotColor.hair).frame(height: PilotLine.hairline)
                    .padding(.horizontal, PilotLayout.margin)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(GroceriesText.rowLabel(name: name, detail: shownDetail,
                                                        tag: isChecked ? nil : haveTag)))
        .accessibilityValue(Text(isChecked ? GroceriesText.inTheCart : ""))
        .accessibilityAddTraits(isChecked ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction { onToggle() }
        .accessibilityAction(named: Text(GroceriesText.remove), onRemove)
    }

    private var shownDetail: String {
        GroceriesText.rowDetail(brandLine: brandLine, detail: detail)
    }
}

// MARK: - "You have this" (CEO round)

/// Shown under the add field when what was typed is already in the kitchen: "You have this" and the tag ("In your
/// fridge"), the kitchen item ("Large brown eggs, 6 left"), then the small key "Skip" (the item stays off the list)
/// and the quiet "Add anyway". A surface card, radius 16, at the margins.
struct GroceryHaveCard: View {
    let line: String
    let tag: String
    let onSkip: () -> Void
    let onAddAnyway: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s6) {
                    Text(GroceriesText.youHaveThis)
                        .pilotText(.label)
                        .foregroundStyle(PilotColor.ink)
                    GroceryTag(text: tag, tint: PilotColor.canvas)
                }
                Text(line)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(GroceriesText.haveLabel(line: line, tag: tag)))
            HStack(spacing: PilotSpace.s) {
                Button(GroceriesText.skip, action: onSkip)
                    .buttonStyle(.pilotKey(.small))
                Button(GroceriesText.addAnyway, action: onAddAnyway)
                    .buttonStyle(.pilotQuiet(.small))
                Spacer(minLength: 0)
            }
            .padding(.top, PilotSpace.m)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PilotSpace.l)
        .background {
            if KBDesign.isYolk {
                Color.clear.yolkCard()                        // yolk.css .have-card: white, hair ring, --e1
            } else {
                PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }
}

/// The tick: an open 24 pt circle (1.5 pt `line`) until the item is in the cart, then `SelectionCheck`.
struct GroceryTick: View {
    let isOn: Bool

    /// The space between the 44 pt button's edge and the 24 pt circle.
    static let inset: CGFloat = (PilotLayout.minTarget - 24) / 2

    var body: some View {
        ZStack {
            if KBDesign.isYolk {
                yolkTick
            } else if isOn {
                SelectionCheck()
            } else {
                Circle()
                    .strokeBorder(PilotColor.line, lineWidth: PilotLine.dash)
                    .frame(width: 24, height: 24)
            }
        }
        .accessibilityHidden(true)
    }

    /// Yolk (yolk.css .tick): a 24 pt rounded square, radius 8, a 1.5 pt line ring; in the cart, the yolk face with
    /// an ink ring and an ink check.
    @ViewBuilder private var yolkTick: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        if isOn {
            ZStack {
                shape.fill(YolkPalette.yolk)
                shape.strokeBorder(YolkPalette.onYolk, lineWidth: PilotLine.dash)
                PilotSymbol(.check).foregroundStyle(YolkPalette.onYolk)
            }
            .frame(width: 24, height: 24)
        } else {
            shape.strokeBorder(PilotColor.line, lineWidth: PilotLine.dash)
                .frame(width: 24, height: 24)
        }
    }
}

// MARK: - Running-low row (10)

/// 56 tall at least: the item's 44 pt picture, the name, the reason in meta ink 2, and quiet small "Add" trailing
/// (pulled 12 toward the edge). The words are one VoiceOver element; "Add kale to your list" is its own.
struct GroceryLowRow: View {
    let item: RecipeKitchenItem
    let reason: String
    let crop: UIImage?
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: PilotSpace.m) {
            GroceryKitchenThumb(item: item, crop: crop)
            VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                Text(item.name)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                Text(reason)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button(GroceriesText.add, action: onAdd)
                .buttonStyle(.pilotQuiet(.small))
                .accessibilityLabel(Text(GroceriesText.addLowLabel(item.name)))
                .padding(.trailing, -PilotSpace.m)
        }
        .padding(.horizontal, PilotLayout.margin)
        .padding(.vertical, PilotSpace.s6)
        .frame(minHeight: 56)
    }
}

/// A kitchen item as a 44 pt picture, radius 10 (`.thumb`): its crop, else its motif tile, else the `.pantry` ground
/// with its category glyph at half the side (motif-map.md 6, as the recipe's 28 pt thumbs).
struct GroceryKitchenThumb: View {
    let item: RecipeKitchenItem
    let crop: UIImage?

    var body: some View {
        Group {
            if let crop {
                DishMediaView(.photo(crop), cornerRadius: PilotRadius.thumb)
            } else if let motif = DishMotif.forItem(named: item.name) {
                DishTile(motif, cornerRadius: PilotRadius.thumb)
            } else {
                ZStack {
                    PilotRadius.shape(PilotRadius.thumb).fill(DishTint.pantry.background)
                    Image(systemName: item.category.symbol)
                        .resizable()
                        .scaledToFit()
                        .frame(width: PilotLayout.minTarget / 2, height: PilotLayout.minTarget / 2)
                        .foregroundStyle(PilotColor.ink2)
                }
            }
        }
        .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
        .accessibilityHidden(true)
    }
}

// MARK: - Budget sheet (10)

/// Head "Weekly budget", the meta under it, the field "Dollars" (focused, decimal pad) and the key "Save", which
/// waits for a value from 1 to 100,000. Detent 260; it scrolls at large text sizes.
struct GroceryBudgetSheet: View {
    let onSave: (Double) -> Void

    init(budget: Double, onSave: @escaping (Double) -> Void) {
        self.onSave = onSave
        _text = State(initialValue: GroceriesText.budgetText(budget))
    }

    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @FocusState private var focused: Bool

    var body: some View {
        let value = GroceriesText.budgetValue(text)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(GroceriesText.budgetHead)
                    .pilotText(.head)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(GroceriesText.budgetMeta)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .padding(.top, PilotSpace.xxs)
                TextField(GroceriesText.budgetField, text: $text,
                          prompt: Text(GroceriesText.budgetField).foregroundStyle(PilotColor.ink2))
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .tint(PilotColor.ink)
                    .keyboardType(.decimalPad)
                    .focused($focused)
                    .padding(.horizontal, PilotSpace.s14)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .background { KBFieldFace() }
                    .padding(.top, PilotSpace.l)
                Button(GroceriesText.save) { save(value) }
                    .buttonStyle(.pilotKey)
                    .disabled(value == nil)
                    .padding(.top, PilotSpace.l)
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.xl)
            .padding(.bottom, PilotSpace.l)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .onAppear { focused = true }
        .presentationDetents([.height(260)])
        .pilotSheet()
    }

    private func save(_ value: Double?) {
        guard let value else { return }
        onSave(value)
        dismiss()
    }
}

// MARK: - List rows

extension View {
    /// A Groceries list row: edge to edge on the canvas, no separator; the row draws its own padding.
    func groceriesListRow() -> some View {
        self
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(PilotColor.canvas)
    }
}
