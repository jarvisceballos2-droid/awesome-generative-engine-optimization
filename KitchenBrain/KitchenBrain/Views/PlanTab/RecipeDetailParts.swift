// RecipeDetailParts.swift
// Kitchen Brain, direction "Pilot": the parts the recipe (08) and cooking mode (08b) share, screens spec 8.1 and 3.2.
// Package V3a. Built from the V0 components and tokens (Views/Pilot). The local pieces, each made from the tokens and
// reported: the ingredient row's 16 pt missing circle, the facts block (Tonight's is V1's own file), the 28 pt kitchen
// thumb's no-motif ground (motif-map.md 6) and its dashed slot (the missing ingredient's grey motif, as 05 draws it),
// and the day sheet's layout.

import SwiftUI
import UIKit

// MARK: - Ingredient row (8.1)

/// One ingredient: an 18 pt mark in a 24 pt column (the check in ink when it is in the kitchen, a 16 pt `line` circle
/// when it is not), the name in body ink, "Use your <stand-in>" under it, and the amount trailing in meta ink 2, never
/// hidden (KB-05). A missing row adds a quiet small "Add", or "On list" when the list has it. Min height 44, padding
/// 10 0. At accessibility sizes the amount moves under the name. One VoiceOver element; "Add" is its action.
/// The trailing amount is one line (DECISION, screenshot round): the cookbook's note after its comma ("drained") goes
/// under the name in meta ink 2, and a quantity too long to trail goes there whole (`RecipeScreenText.amountParts`).
struct RecipeIngredientRow: View {
    let ingredient: RecipeIngredient
    /// The grocery list already has this missing ingredient.
    var onList: Bool = false
    /// The row's own add button (the recipe); nil shows none (cooking mode).
    var onAdd: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let line = PilotTextStyle.body.lineHeight * PilotTextStyle.body.scale(at: typeSize)
        let stacked = typeSize.isAccessibilitySize
        let parts = RecipeScreenText.amountParts(amount, limit: amountLimit)
        HStack(alignment: .top, spacing: 0) {
            RecipeIngredientMark(inKitchen: ingredient.inPantry)
                .frame(width: 24, height: line, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let standIn {
                    underLine(RecipeScreenText.standInLine(standIn))
                }
                if stacked {
                    if !amount.isEmpty { underLine(amount) }
                } else if let note = parts.note {
                    underLine(note)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !stacked && !parts.trailing.isEmpty {
                Text(parts.trailing)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .multilineTextAlignment(.trailing)
                    .frame(minHeight: line)
                    .padding(.leading, PilotSpace.s)
                    .layoutPriority(1)
            }
            trailing(line: line)
        }
        .padding(.vertical, PilotSpace.s10)
        .frame(minHeight: PilotLayout.minTarget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(RecipeScreenText.ingredientSpoken(name: name, amount: amount,
                                                                   inKitchen: ingredient.inPantry,
                                                                   standIn: standIn, onList: onList)))
        .accessibilityActions {
            if canAdd, let onAdd {
                Button(RecipeScreenText.addSpoken, action: onAdd)
            }
        }
    }

    private var name: String { ingredient.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var amount: String { ingredient.amount.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The longest quantity that trails the name: 18 characters at the default size, fewer as the text grows.
    private var amountLimit: Int {
        let scale = max(PilotTextStyle.meta.scale(at: typeSize), 1)
        return max(8, Int((CGFloat(RecipeScreenText.trailingAmountLimit) / scale).rounded(.down)))
    }

    /// A meta ink 2 line under the name: the stand-in, the amount's note, or the amount itself.
    private func underLine(_ text: String) -> some View {
        Text(text)
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The kitchen item standing in, shown only while the ingredient counts as in the kitchen.
    private var standIn: String? {
        guard ingredient.inPantry, let use = ingredient.standIn?.trimmingCharacters(in: .whitespacesAndNewlines),
              !use.isEmpty else { return nil }
        return use
    }

    private var canAdd: Bool { !ingredient.inPantry && !onList && onAdd != nil }

    /// "On list" in meta ink 2, or the quiet small "Add": 44 tall to touch, drawn on the name's first line (it hangs
    /// over the row's padding), its word ending at the margin.
    @ViewBuilder private func trailing(line: CGFloat) -> some View {
        if !ingredient.inPantry {
            if onList {
                Text(RecipeScreenText.onList)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .frame(minHeight: line)
                    .padding(.leading, PilotSpace.s)
            } else if let onAdd {
                Button(RecipeScreenText.addOne, action: onAdd)
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.vertical, -max(0, (PilotLayout.minTarget - line) / 2))
                    .padding(.trailing, -PilotSpace.m)
            }
        }
    }
}

/// The ingredient row's 18 pt mark: the check in ink, or a 16 pt circle of 1.5 pt `line` (8.1).
private struct RecipeIngredientMark: View {
    let inKitchen: Bool

    var body: some View {
        Group {
            if inKitchen && KBDesign.isYolk {
                // yolk.css .ing-mark.is-have: the check in ink on an 18 pt yolk disc.
                Circle().fill(YolkPalette.yolk)
                    .overlay {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(YolkPalette.onYolk)
                    }
                    .frame(width: 18, height: 18)
            } else if inKitchen {
                PilotSymbol(.check).foregroundStyle(PilotColor.ink)
            } else {
                Circle()
                    .strokeBorder(PilotColor.line, lineWidth: PilotLine.dash)
                    .frame(width: 16, height: 16)
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}

// MARK: - Kitchen rows and their crops (3.2, 3.6)

/// A kitchen row as the recipe reads it: a snapshot, so no SwiftData object reaches the facts block.
struct RecipeKitchenItem: Hashable {
    let name: String
    let category: FoodCategory
    let photoFileName: String?
}

/// One kitchen crop a view wants: the 28 pt thumbs at 84 px, the 64 pt fridge crop at 192 px (3.2, 3.6).
struct RecipeCropWant: Hashable {
    let fileName: String
    let maxPixel: CGFloat

    var key: String { "\(fileName)@\(Int(maxPixel))" }

    static func thumb(_ fileName: String) -> RecipeCropWant { RecipeCropWant(fileName: fileName, maxPixel: 84) }
    static func fridge(_ fileName: String) -> RecipeCropWant { RecipeCropWant(fileName: fileName, maxPixel: 192) }
}

/// Decodes kitchen crops (`PantryItem.photoFileName`) with ImageIO at the size asked, always off the main thread.
enum RecipeCropLoader {
    static func load(_ want: RecipeCropWant) async -> UIImage? {
        let fileName = want.fileName
        let maxPixel = want.maxPixel
        let box = await Task.detached(priority: .userInitiated) { () -> RecipeCropBox in
            let url = ItemPhotoStore.shared.url(for: fileName)
            guard let data = try? Data(contentsOf: url) else { return RecipeCropBox(image: nil) }
            return RecipeCropBox(image: ImagePrep.thumbnail(data, maxPixel: maxPixel))
        }.value
        return box.image
    }
}

/// Carries a decoded crop out of the detached task.
private struct RecipeCropBox: @unchecked Sendable {
    let image: UIImage?
}

// MARK: - The facts block (3.2, for 8.1)

/// Tonight's 2-column facts block (3.2) for the recipe. Left: who can eat it, a button that brings the page's own
/// "Who can eat it" rows into view. Right: the kitchen's ingredients, the coverage line and the add button. Two
/// flexible columns, gap 12; one column at accessibility sizes. The kitchen fact reads the engine's whole coverage
/// sentence to VoiceOver (8.1).
struct RecipeFactsBlock: View {
    /// The dish as shown (its marks fresh from the kitchen).
    let dish: RecipeDraft
    let fit: TableFit
    let household: Household
    /// The kitchen rows the dish uses, recipe order (`RecipeScreenText.kitchenRows`).
    let thumbs: [RecipeKitchenItem]
    /// Decoded crops by `RecipeCropWant.key`.
    let crops: [String: UIImage]
    let kitchenIsEmpty: Bool
    /// The missing ingredients the list does not have yet, recipe order: what the add button adds.
    let toAdd: [String]
    let onWho: () -> Void
    let onAdd: () -> Void
    let onScan: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // A household with nobody in it has no "who" fact: the kitchen fact stands alone.
        let showsWho = !fit.members.isEmpty
        if typeSize.isAccessibilitySize || !showsWho {
            VStack(alignment: .leading, spacing: PilotLayout.gridGap) {
                if showsWho { factCard(who) }
                factCard(kitchen)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: PilotLayout.gridGap) {
                factCard(who).frame(maxWidth: .infinity, maxHeight: KBDesign.isYolk ? CGFloat.infinity : nil, alignment: .topLeading)
                factCard(kitchen).frame(maxWidth: .infinity, maxHeight: KBDesign.isYolk ? CGFloat.infinity : nil, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: KBDesign.isYolk)
        }
    }

    /// Yolk (26-recipe-top, yolk.css .fact): each fact is a white card (hair ring, --e1, radius 20), padding 16, the
    /// two the same height. Pilot: the column as it is.
    @ViewBuilder private func factCard<Content: View>(_ content: Content) -> some View {
        if KBDesign.isYolk {
            content
                .padding(PilotSpace.l)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .yolkCard()
        } else {
            content
        }
    }

    // MARK: Left: who can eat it

    private var who: some View {
        let summary = fit.summary(in: household)
        let second: String? = fit.everyoneCanEat
            ? TableText.rulesLine(household)
            : TableText.fitLines(fit, household: household).first
        return Button(action: onWho) {
            VStack(alignment: .leading, spacing: 0) {
                PilotSymbol(.people)
                    .foregroundStyle(PilotColor.ink)
                    .frame(height: 28)
                if !summary.isEmpty {
                    Text(summary)
                        .pilotText(KBDesign.isYolk ? .label : .meta)      // Yolk: the fact's head, 700
                        .foregroundStyle(PilotColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, PilotSpace.s)
                }
                if let second, !second.isEmpty {
                    Text(second)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityLabel(Text(Self.spoken([summary, second])))
        .accessibilityHint(Text(RecipeScreenText.whoHint))
    }

    // MARK: Right: what the kitchen has

    private var kitchen: some View {
        let coverage = dish.coverage
        let line = RecipeScreenText.coverageLabel(coverage, kitchenIsEmpty: kitchenIsEmpty)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                mediaRow(coverage)
                    .frame(height: 28, alignment: .leading)
                Text(line)
                    .pilotText(KBDesign.isYolk ? .label : .meta)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.s)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(kitchenIsEmpty ? Self.spoken([line]) : coverage.sentence))
            under(coverage)
        }
    }

    /// Up to three 28 pt thumbs, "+N" when more of the dish is in the kitchen, then the dashed slot with the first
    /// missing ingredient when something is missing; the camera alone when the kitchen is empty.
    @ViewBuilder private func mediaRow(_ coverage: KitchenCoverage) -> some View {
        if kitchenIsEmpty {
            PilotSymbol(.camera).foregroundStyle(PilotColor.ink)
        } else {
            let shown = Array(thumbs.prefix(3))
            let more = coverage.have - shown.count
            HStack(spacing: PilotSpace.xs) {
                ForEach(shown.indices, id: \.self) { index in
                    RecipeKitchenThumb(item: shown[index], crop: crop(for: shown[index]))
                }
                if more > 0 {
                    Text("+\(more)")
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .padding(.horizontal, PilotSpace.xxs)
                }
                if let first = coverage.missing.first {
                    RecipeMissingSlot(name: first)
                }
            }
        }
    }

    private func crop(for item: RecipeKitchenItem) -> UIImage? {
        guard let file = item.photoFileName, !file.isEmpty else { return nil }
        return crops[RecipeCropWant.thumb(file).key]
    }

    /// The add button, "Nothing to buy", "On your list" (everything missing is on it), or "Scan the fridge" when the
    /// kitchen is empty. A quiet button keeps its 44 pt target while the drawn row stays one meta line tall.
    @ViewBuilder private func under(_ coverage: KitchenCoverage) -> some View {
        let metaLine = PilotTextStyle.meta.lineHeight * PilotTextStyle.meta.scale(at: typeSize)
        let overhang = max(0, (PilotLayout.minTarget - metaLine) / 2)
        if kitchenIsEmpty {
            Button(RecipeScreenText.scanTheFridge, action: onScan)
                .buttonStyle(.pilotQuiet(.small))
                .padding(.leading, -PilotSpace.m)
                .padding(.vertical, -overhang)
        } else if let label = RecipeScreenText.factAddLabel(toAdd: toAdd) {
            // One line at default sizes: a long single name falls back to the count ("Add 1 to list").
            ViewThatFits(in: .horizontal) {
                addButton(label)
                addButton(RecipeScreenText.factAddCountLabel(toAdd.count))
            }
            .padding(.leading, -PilotSpace.m)
            .padding(.vertical, -overhang)
        } else {
            Text(coverage.missing.isEmpty ? RecipeScreenText.nothingToBuy : RecipeScreenText.allOnList)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
        }
    }

    /// A quiet small button with the small plus, gap 4, 600 15/20 ink (3.2).
    private func addButton(_ label: String) -> some View {
        Button(action: onAdd) {
            HStack(spacing: PilotSpace.xs) {
                PilotSymbol(.plusSmall)
                Text(label)
            }
        }
        .buttonStyle(.pilotQuiet(.small))
        .accessibilityLabel(Text(label))
    }

    /// Spoken lines as sentences: "Everyone can eat it. No meat or mushrooms."
    private static func spoken(_ parts: [String?]) -> String {
        parts.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { $0.hasSuffix(".") ? $0 : $0 + "." }
            .joined(separator: " ")
    }
}

/// A kitchen row as a 28 pt picture, radius 8 (3.2): its crop, else its motif tile, else the `.pantry` ground with its
/// category glyph at half the side (motif-map.md 6).
struct RecipeKitchenThumb: View {
    let item: RecipeKitchenItem
    let crop: UIImage?

    var body: some View {
        Group {
            if let crop {
                DishMediaView(.photo(crop), cornerRadius: PilotRadius.thumbSmall)
            } else if let motif = DishMotif.forItem(named: item.name) {
                DishTile(motif, cornerRadius: PilotRadius.thumbSmall)
            } else {
                ZStack {
                    PilotRadius.shape(PilotRadius.thumbSmall).fill(DishTint.pantry.background)
                    Image(systemName: item.category.symbol)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                        .foregroundStyle(PilotColor.ink2)
                }
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

/// The slot for what the kitchen lacks: 28 pt, radius 8, 1.5 pt `line` dashes 4/3 (3.2). Inside it, the missing
/// ingredient itself, as the 05 still draws the lemon: its motif's layers as one 18 pt silhouette in `clearGlyph`
/// (#B5B5B5). The small plus in ink 2 stands in when no motif matches the name, or no name is given.
struct RecipeMissingSlot: View {
    /// The first missing ingredient (`coverage.missing.first`); nil draws the plus.
    var name: String? = nil

    var body: some View {
        PilotRadius.shape(PilotRadius.thumbSmall)
            .strokeBorder(PilotColor.line, style: StrokeStyle(lineWidth: PilotLine.dash, dash: PilotLine.dashPattern))
            .overlay { glyph }
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var glyph: some View {
        if let name, let motif = DishMotif.forItem(named: name) {
            ZStack {
                ForEach(motif.layers, id: \.self) { layer in
                    Image(motif.assetName(layer))
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                }
            }
            .frame(width: 18, height: 18)
            .foregroundStyle(PilotColor.clearGlyph)
        } else {
            PilotSymbol(.plusSmall).foregroundStyle(PilotColor.ink2)
        }
    }
}

// MARK: - The day sheet ("Add to this week's plan", 8.1)

/// Seven `ChoiceCard`s, today first (title "Today", "Tomorrow" or the weekday; the date as the detail), two columns
/// (one at accessibility sizes), the dish's day selected; "Take it off the plan" under them when it is planned.
/// Detents medium and large. Choosing closes the sheet; the recipe saves the plan and shows the toast.
struct RecipeDaySheet: View {
    /// The dish's short title, under the head.
    let title: String
    /// The day the dish is planned for, if any.
    let planned: Date?
    let onChoose: (Date) -> Void
    let onUnplan: () -> Void
    /// Set for a member who is not the household admin: the head says "Suggest it to <admin>", choosing a day sends
    /// a suggestion, and "Take it off the plan" is not offered (only the admin changes the plan).
    var suggestTo: String? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var now = Date()
    @State private var chosen: Date? = nil

    var body: some View {
        let days = RecipeScreenText.weekDays(from: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(suggestTo.map(RecipeScreenText.suggestSheetHead) ?? RecipeScreenText.sheetHead)
                    .pilotText(.head)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(title)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .padding(.top, PilotSpace.xxs)
                LazyVGrid(columns: columns, alignment: .leading, spacing: PilotLayout.gridGap) {
                    ForEach(days, id: \.self) { day in
                        ChoiceCard(RecipeScreenText.dayTitle(day, now: now),
                                   detail: RecipeScreenText.dayDetail(day),
                                   isSelected: isSelected(day)) {
                            choose(day)
                        }
                    }
                }
                .padding(.top, PilotSpace.l)
                if isPlannedThisWeek && suggestTo == nil {
                    Button(RecipeScreenText.notThisWeek) {
                        onUnplan()
                        dismiss()
                    }
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.leading, -PilotSpace.m)
                    .padding(.top, PilotSpace.s)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.vertical, PilotSpace.xl)
        }
        .background(PilotColor.canvas)
        .presentationDetents([.medium, .large])
        .pilotSheet()
    }

    private var columns: [GridItem] {
        let item = GridItem(.flexible(), spacing: PilotLayout.gridGap, alignment: .top)
        return typeSize.isAccessibilitySize ? [item] : [item, item]
    }

    private var isPlannedThisWeek: Bool {
        guard let planned else { return false }
        return RecipeScreenText.dayOffset(planned, from: now) >= 0
    }

    private func isSelected(_ day: Date) -> Bool {
        if let chosen { return Calendar.current.isDate(chosen, inSameDayAs: day) }
        guard let planned else { return false }
        return Calendar.current.isDate(planned, inSameDayAs: day)
    }

    private func choose(_ day: Date) {
        chosen = day
        onChoose(day)
        dismiss()
    }
}
