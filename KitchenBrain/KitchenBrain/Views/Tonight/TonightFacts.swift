// TonightFacts.swift
// Kitchen Brain, direction "Pilot": the two facts under tonight's dish (who can eat it, what the kitchen has) and the
// "Who can eat it" sheet (screens.md 3.2, 3.5, 3.9). Package V1. Built from V0 components and tokens. Local pieces,
// each made only of tokens: the 28 pt kitchen thumb's no-motif ground (motif-map.md 6, at the thumb's size; V0's
// cupboard tile is private) and the 28 pt dashed slot for what the kitchen lacks. `TonightFits` is a plain cache of
// `TableScreen` answers and `PantryTerm`s, not a view.

import SwiftData
import SwiftUI
import UIKit

// MARK: - Answers worked out once

/// The table's verdict for each dish on screen and the kitchen's names split for matching, each worked out once and
/// kept until what they depend on changes. `TableScreen` reads the table's rules once (spec (g)); a dish's verdict
/// depends only on its facts, which a kitchen refresh never changes. Not observed: it only remembers pure answers.
@MainActor
final class TonightFits {
    private var household: Household? = nil
    private var screen: TableScreen? = nil
    private var known: [DishFacts: TableFit] = [:]
    private var termNames: [String] = []
    private var termCache: [PantryTerm] = []

    init() {}

    /// `TableScreen(household).fit(draft.facts(for: household))` (3.2), remembered per dish.
    func fit(for draft: RecipeDraft, household: Household) -> TableFit {
        if self.household != household || screen == nil {
            self.household = household
            screen = TableScreen(household)
            known = [:]
        }
        let facts = draft.facts(for: household)
        if let fit = known[facts] { return fit }
        let fit = screen?.fit(facts) ?? TableFit(members: [])
        if known.count >= 256 { known.removeAll(keepingCapacity: true) }
        known[facts] = fit
        return fit
    }

    /// `PantryTerm` for every kitchen row, in the same order, remade only when a name changes.
    func terms(for pantry: [PantryItem]) -> [PantryTerm] {
        let names = pantry.map(\.name)
        if names != termNames {
            termNames = names
            termCache = names.map { PantryTerm($0) }
        }
        return termCache
    }
}

// MARK: - Which kitchen rows a dish uses (3.2, 3.6)

@MainActor
enum TonightKitchen {
    /// The kitchen rows behind the dish's in-kitchen, non-staple ingredients, in recipe order, each row once. An
    /// ingredient with a stand-in uses the stand-in's row (the kale for the spinach).
    static func rows(for draft: RecipeDraft, in pantry: [PantryItem], terms: [PantryTerm]) -> [PantryItem] {
        var seen = Set<Int>()
        var rows: [PantryItem] = []
        for ingredient in draft.ingredients where !ingredient.isStaple && ingredient.inPantry {
            guard let index = rowIndex(for: ingredient, in: terms), pantry.indices.contains(index),
                  seen.insert(index).inserted else { continue }
            rows.append(pantry[index])
        }
        return rows
    }

    /// The row whose crop rides on a tile hero: among the rows with a photo, the first named in `usesExpiring`, else
    /// the first in recipe order (3.6).
    static func fridgeRow(for draft: RecipeDraft, rows: [PantryItem]) -> PantryItem? {
        let withPhoto = rows.filter { !($0.photoFileName ?? "").isEmpty }
        guard !withPhoto.isEmpty else { return nil }
        for name in draft.usesExpiring {
            let key = Self.key(name)
            if let row = withPhoto.first(where: { Self.key($0.name) == key }) { return row }
        }
        return withPhoto.first
    }

    private static func rowIndex(for ingredient: RecipeIngredient, in terms: [PantryTerm]) -> Int? {
        // The local below is not named `key`: inside this function that name would hide the static key(_:) helper.
        if let use = ingredient.standIn, !Self.key(use).isEmpty {
            let wanted = Self.key(use)
            if let exact = terms.firstIndex(where: { Self.key($0.name) == wanted }) { return exact }
            let standIn = IngredientKey(keyword: nil, name: use)
            if let matched = terms.firstIndex(where: { PantryMatch.matches(standIn, $0) }) { return matched }
        }
        let ingredientKey = IngredientKey(keyword: ingredient.keyword, name: ingredient.name)
        return terms.firstIndex(where: { PantryMatch.matches(ingredientKey, $0) })
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

// MARK: - The facts block (3.2)

/// Two flexible columns, gap 12 (one column at accessibility sizes). Left: who can eat it, a Button that opens the
/// sheet. Right: the kitchen's ingredients, the coverage line and the add button.
struct TonightFacts: View {
    let hero: RecipeDraft
    let fit: TableFit
    let household: Household
    /// The kitchen rows the dish uses, recipe order (`TonightKitchen.rows`).
    let rows: [PantryItem]
    let kitchenIsEmpty: Bool
    let images: TonightImages
    let onWho: () -> Void
    let onAdd: () -> Void
    let onScan: () -> Void
    let onSettings: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PilotLayout.gridGap) {
                who
                kitchen
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: PilotLayout.gridGap) {
                who.frame(maxWidth: .infinity, alignment: .leading)
                kitchen.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: Left: who can eat it

    private var who: some View {
        let nobody = fit.members.isEmpty
        let summary = nobody ? TonightText.nobodyTitle : fit.summary(in: household)
        let second = nobody ? TonightText.nobodyDetail : TonightText.whoSecondLine(fit, household: household)
        return Button(action: nobody ? onSettings : onWho) {
            VStack(alignment: .leading, spacing: 0) {
                PilotSymbol(.people)
                    .foregroundStyle(PilotColor.ink)
                    .frame(height: 28)
                Text(summary)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.s)
                if let second {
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(TonightText.whoFactLabel(summary: summary, second: second)))
        .accessibilityHint(Text(nobody ? TonightText.nobodyHint : TonightText.whoHint))
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Right: what the kitchen has

    private var coverage: KitchenCoverage { hero.coverage }

    private var kitchen: some View {
        let line = TonightText.coverageLine(coverage, kitchenIsEmpty: kitchenIsEmpty)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                mediaRow.frame(height: 28, alignment: .leading)
                Text(line)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.s)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(TonightText.sentence(line)))
            under
        }
    }

    @ViewBuilder private var mediaRow: some View {
        if kitchenIsEmpty {
            PilotSymbol(.camera).foregroundStyle(PilotColor.ink)
        } else {
            let shown = Array(rows.prefix(3))
            let more = coverage.have - shown.count
            HStack(spacing: PilotSpace.xs) {
                ForEach(shown, id: \.persistentModelID) { row in
                    TonightItemThumb(item: row, crop: thumbCrop(row))
                }
                if more > 0 {
                    Text("+\(more)")
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .padding(.horizontal, PilotSpace.xxs)
                }
                if !coverage.missing.isEmpty {
                    TonightMissingSlot(missing: coverage.missing)
                }
            }
        }
    }

    /// A row with a photo shows its crop, the surface square while the crop is decoded, and its own art when the file
    /// is gone; a row without a photo shows its art (TonightItemThumb).
    private func thumbCrop(_ row: PantryItem) -> UIImage? {
        guard let file = row.photoFileName, !file.isEmpty else { return nil }
        return images.cropOrPlaceholder(.thumb(file))
    }

    @ViewBuilder private var under: some View {
        let overhang = TonightRows.overhang(for: .meta, typeSize: typeSize)
        if kitchenIsEmpty {
            Button(TonightText.scanTheFridge, action: onScan)
                .buttonStyle(.pilotQuiet(.small))
                .padding(.leading, -PilotSpace.m)
                .padding(.vertical, -overhang)
        } else if let label = TonightText.addLabel(coverage) {
            // One line at default sizes: a long single name falls back to the count ("Add 1 to list").
            ViewThatFits(in: .horizontal) {
                addButton(label)
                addButton(TonightText.addLabel(count: coverage.missing.count))
            }
            .padding(.leading, -PilotSpace.m)
            .padding(.vertical, -overhang)
        } else {
            Text(TonightText.nothingToBuy)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
        }
    }

    /// The add button: a quiet small button with the small plus, gap 4, 600 15/20 ink (3.2). Hit area 44 tall.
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
}

// MARK: - Shared row measures

enum TonightRows {
    /// How far a 44 pt quiet button hangs outside a text row of `style`, so the row keeps the text's own height while
    /// the button keeps its 44 pt target (3.2: "the drawn row stays 20"). 12 at the default size, 0 once the line is
    /// 44 tall.
    static func overhang(for style: PilotTextStyle, typeSize: DynamicTypeSize) -> CGFloat {
        max(0, (PilotLayout.minTarget - style.lineHeight * style.scale(at: typeSize)) / 2)
    }
}

// MARK: - Thumbs

/// A kitchen row as a 28 pt picture, radius 8 (3.2): its crop, else its motif tile, else the `.pantry` ground with
/// its category glyph at half the side (motif-map.md 6).
struct TonightItemThumb: View {
    let item: PantryItem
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

/// The dashed slot for what the kitchen lacks: 28 pt, radius 8, 1.5 pt `line` dashes 4/3 (3.2). Inside it, the grey
/// ghost of a missing food that has one drawn: 05's lemon (05-home.png and screens.html, which win over 3.2's plus);
/// any other food gets the small plus in ink 2. `TonightMissingSlot()` (no names) draws the plus.
struct TonightMissingSlot: View {
    /// What the kitchen lacks (`coverage.missing`), recipe order. The first one with a drawn ghost shows, found by the
    /// kitchen-item rule (`DishMotif.forItem(named:)`), so "Lemon juice" (a stop phrase) gets the plus.
    var missing: [String] = []

    var body: some View {
        PilotRadius.shape(PilotRadius.thumbSmall)
            .strokeBorder(PilotColor.line, style: StrokeStyle(lineWidth: PilotLine.dash, dash: PilotLine.dashPattern))
            .overlay { glyph }
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var glyph: some View {
        if missing.contains(where: { DishMotif.forItem(named: $0) == DishMotif.lemon }) {
            TonightLemonGhost()
        } else {
            PilotSymbol(.plusSmall).foregroundStyle(PilotColor.ink2)
        }
    }
}

/// 05's ghost of a missing lemon, as screens.html draws it: an 18 pt glyph on a 24-unit grid, turned -28 degrees, the
/// fruit in `clearGlyph` (#B5B5B5) with a canvas highlight 1.3 units wide and round-capped.
private struct TonightLemonGhost: View {
    /// The glyph's side and the design grid it is drawn on (screens.html: `viewBox="0 0 24 24"`, 18 x 18).
    private static let side: CGFloat = 18
    private static let grid: CGFloat = 24

    var body: some View {
        ZStack {
            TonightLemonShape(part: .fruit)
                .fill(PilotColor.clearGlyph)
            TonightLemonShape(part: .highlight)
                .stroke(PilotColor.canvas,
                        style: StrokeStyle(lineWidth: 1.3 * Self.side / Self.grid, lineCap: .round))
        }
        .frame(width: Self.side, height: Self.side)
        .rotationEffect(.degrees(-28))
    }
}

/// The lemon's two paths from screens.html, in 24-unit grid coordinates scaled to the rect.
private struct TonightLemonShape: Shape {
    enum Part { case fruit, highlight }
    let part: Part

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24
        let sy = rect.height / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        switch part {
        case .fruit:
            path.move(to: p(2.6, 12))
            path.addCurve(to: p(4.3, 10.2), control1: p(2.6, 11), control2: p(3.4, 10.4))
            path.addCurve(to: p(12, 5.6), control1: p(5.6, 7.4), control2: p(8.6, 5.6))
            path.addCurve(to: p(19.7, 10.2), control1: p(15.4, 5.6), control2: p(18.4, 7.4))
            path.addCurve(to: p(21.4, 12), control1: p(20.6, 10.4), control2: p(21.4, 11))
            path.addCurve(to: p(19.7, 13.8), control1: p(21.4, 13), control2: p(20.6, 13.6))
            path.addCurve(to: p(12, 18.4), control1: p(18.4, 16.6), control2: p(15.4, 18.4))
            path.addCurve(to: p(4.3, 13.8), control1: p(8.6, 18.4), control2: p(5.6, 16.6))
            path.addCurve(to: p(2.6, 12), control1: p(3.4, 13.6), control2: p(2.6, 13))
            path.closeSubpath()
        case .highlight:
            path.move(to: p(7.5, 10.2))
            path.addCurve(to: p(12, 8.1), control1: p(8.6, 8.8), control2: p(10.2, 8.1))
        }
        return path
    }
}

// MARK: - "Who can eat it" sheet (3.5)

/// Head, the dish's short title, one `PollFact` row per person in household order (babies are not in `fit.members`),
/// then the labels footnote. Detents medium and large.
struct TonightWhoSheet: View {
    let title: String
    let fit: TableFit
    let household: Household
    let tints: [UUID: PersonTint]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(TonightText.whoTitle)
                    .pilotText(.head)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(title)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .padding(.top, PilotSpace.xxs)
                VStack(alignment: .leading, spacing: PilotSpace.s) {
                    ForEach(fit.members) { member in
                        PollFact(name: TonightText.displayName(member.memberID, in: household),
                                 tint: tints[member.memberID] ?? .honey,
                                 text: TonightText.whoLine(member))
                    }
                }
                .padding(.top, PilotSpace.l)
                Text(TableText.footnote(household))
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.l)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.vertical, PilotSpace.xl)
        }
        .background(PilotColor.canvas)
        .presentationDetents([.medium, .large])
        .pilotSheet()
    }
}
