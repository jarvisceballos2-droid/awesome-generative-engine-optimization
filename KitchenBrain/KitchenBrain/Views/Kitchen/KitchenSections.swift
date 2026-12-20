// KitchenSections.swift
// Kitchen Brain, direction "Pilot": the parts of the Kitchen tab, 07 (screens spec 6.1) and x4 (6.2). Package V2.
//
// Top to bottom, under the root title row: the last-scan strip, "Use the kale today." with its items, "Past its date"
// (KB-11), the fridge and freezer rails and the cupboard grid; or, with nothing in the kitchen, x4. Each part takes
// its words and items ready-made from KitchenView and owns no state. Spacing: the first part 8 under the title row
// (`PilotLayout.rootContentTop`), 16 between parts, 24 after the last, plus the tab bar's inset.

import SwiftUI
import UIKit

// MARK: - The kitchen, top to bottom

/// The last-scan strip's photo (nil while it is read) and its words.
struct KitchenStripContent {
    let image: UIImage?
    let tag: String
}

/// The use-first head and its meta.
struct KitchenLead {
    let head: String
    let meta: String
}

/// 07 under the title row. Use-first and fridge items become rows from xxxLarge type (6.1 "Large type").
struct KitchenShelves: View {
    let groups: KitchenGroups
    let strip: KitchenStripContent?
    let lead: KitchenLead?
    /// The screen's width, for the use-first columns.
    let width: CGFloat
    let actions: KitchenItemActions
    let onStillGood: (PantryItem) -> Void
    let onToss: (PantryItem) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let rows = typeSize >= .xxxLarge
        VStack(alignment: .leading, spacing: PilotSpace.l) {
            if let strip {
                KitchenScanStrip(image: strip.image, tag: strip.tag)
                    .padding(.horizontal, PilotLayout.margin)
            }
            if let lead, !groups.useFirst.isEmpty {
                KitchenUseFirstBlock(entries: groups.useFirst, head: lead.head, meta: lead.meta,
                                     columnWidth: columnWidth, rows: rows, actions: actions)
            }
            if !groups.pastDate.isEmpty {
                KitchenPastDateSection(entries: groups.pastDate, actions: actions,
                                       onStillGood: onStillGood, onToss: onToss)
            }
            if !groups.fridge.isEmpty {
                KitchenShelfRail(title: fridgeTitle, entries: groups.fridge, rows: rows, actions: actions)
            }
            if !groups.freezer.isEmpty {
                KitchenShelfRail(title: KitchenText.inFreezer, entries: groups.freezer, rows: rows, actions: actions)
            }
            if !groups.cupboard.isEmpty {
                KitchenCupboardGrid(entries: groups.cupboard, actions: actions)
            }
        }
        .padding(.top, PilotLayout.rootContentTop)
        .padding(.bottom, PilotSpace.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Three columns and two 12 pt gaps across the content width: 109.67 on a 393 pt phone.
    private var columnWidth: CGFloat {
        max(72, (width - 2 * PilotLayout.margin - 2 * PilotLayout.railGap) / 3)
    }

    /// "Also" only when something shows above the rail (6.1 DECISION).
    private var fridgeTitle: String {
        groups.useFirst.isEmpty && groups.pastDate.isEmpty ? KitchenText.inFridge : KitchenText.alsoInFridge
    }
}

// MARK: - Title row

/// "Kitchen", then the gear (1.5) and, 8 after it, the small key "Scan" (camera, white). The empty kitchen (x4) has no
/// key; its gear is pulled 12 so the glyph ends at the margin. At accessibility sizes the key keeps only its camera,
/// so "Kitchen" keeps its room; it still reads "Scan".
struct KitchenTitleRow: View {
    let showsScan: Bool
    let onSettings: () -> Void
    let onScan: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PilotNavBar(.root(title: KitchenText.title)) {
            HStack(spacing: PilotSpace.s) {
                PilotIconButton(.settings, label: KitchenText.settings, action: onSettings)
                if showsScan {
                    scanKey
                }
            }
            .padding(.trailing, showsScan ? 0 : -PilotSpace.m)
        }
    }

    @ViewBuilder private var scanKey: some View {
        if typeSize.isAccessibilitySize {
            Button(action: onScan) { PilotSymbol(.cameraSmall) }
                .buttonStyle(.pilotKey(.small))
                .accessibilityLabel(Text(KitchenText.scan))
        } else {
            Button(action: onScan) {
                Label { Text(KitchenText.scan) } icon: { PilotSymbol(.cameraSmall) }
            }
            .buttonStyle(.pilotKey(.small))
        }
    }
}

// MARK: - Last scan

/// The last fridge photo across the content width, 96 tall, radius 16, filled, with `PhotoTag("Scanned at 4:12 PM")`
/// at leading 8, bottom 8 (6.1). Not a button. A surface block while the photo is read. At accessibility sizes the
/// words go under the photo as meta, where they can wrap.
struct KitchenScanStrip: View {
    /// nil while the photo is read.
    let image: UIImage?
    let tag: String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PilotSpace.s) {
                picture
                Text(tag)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            picture
                .overlay(alignment: .bottomLeading) {
                    PhotoTag(tag).padding(PilotSpace.s)
                }
        }
    }

    private var picture: some View {
        Group {
            if let image {
                DishMediaView(.photo(image, focus: UnitPoint(x: 0.5, y: 0.5)), cornerRadius: PilotRadius.card)
            } else {
                PilotRadius.shape(PilotRadius.card).fill(PilotColor.surface)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 96)
        .accessibilityHidden(true)
    }
}

// MARK: - Use first

/// "Use the kale today." (head 22/28), its meta at +2, then at +12 the use-first items: up to three columns, gap 12; a
/// rail of the same columns from four; rows from xxxLarge type.
struct KitchenUseFirstBlock: View {
    let entries: [KitchenEntry]
    let head: String
    let meta: String
    /// A third of the content width less the gaps: 109.67 on a 393 pt phone.
    let columnWidth: CGFloat
    let rows: Bool
    let actions: KitchenItemActions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(head)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, PilotLayout.margin)
            // DECISION (V2): ink 2, as the still draws it (the spec's table says "meta ink").
            Text(meta)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, PilotSpace.xxs)
                .padding(.horizontal, PilotLayout.margin)
            items
                .padding(.top, PilotSpace.m)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var items: some View {
        if rows {
            VStack(alignment: .leading, spacing: PilotSpace.l) {
                ForEach(entries) { entry in
                    KitchenRowCell(entry: entry, actions: actions)
                }
            }
            .padding(.horizontal, PilotLayout.margin)
        } else if entries.count <= 3 {
            HStack(alignment: .top, spacing: PilotLayout.railGap) {
                ForEach(entries) { entry in
                    KitchenColumnCell(entry: entry, actions: actions)
                        .frame(width: columnWidth)
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // The lit ring stands 4 pt outside the picture: room for it inside the rail's clip, taken back outside.
            PilotRail(spacing: PilotLayout.railGap) {
                ForEach(entries) { entry in
                    KitchenColumnCell(entry: entry, actions: actions)
                        .frame(width: columnWidth)
                        .padding(.vertical, PilotSpace.xs)
                }
            }
            .padding(.vertical, -PilotSpace.xs)
        }
    }
}

// MARK: - Past its date (KB-11)

/// `SectionHeader("Past its date", kind: .label)`, then at +8 one row per item, 8 apart.
struct KitchenPastDateSection: View {
    let entries: [KitchenEntry]
    let actions: KitchenItemActions
    let onStillGood: (PantryItem) -> Void
    let onToss: (PantryItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(KitchenText.pastDate, kind: .label)
            VStack(alignment: .leading, spacing: PilotSpace.s) {
                ForEach(entries) { entry in
                    KitchenPastRow(entry: entry, actions: actions,
                                   onStillGood: { onStillGood(entry.item) },
                                   onToss: { onToss(entry.item) })
                }
            }
            .padding(.top, PilotSpace.s)
            .padding(.horizontal, PilotLayout.margin)
        }
    }
}

/// One item past its date, at least 56 tall: its 44 pt picture (radius 10) and its name (600 17/22), which open the
/// editor, then the quiet small "Still good" and "Toss", the last one's words ending at the margin. At accessibility
/// sizes the two go under the name.
struct KitchenPastRow: View {
    let entry: KitchenEntry
    let actions: KitchenItemActions
    let onStillGood: () -> Void
    let onToss: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    private let crops = KitchenCrops.shared

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
        layout {
            item
            HStack(spacing: 0) {
                Button(KitchenText.stillGood, action: onStillGood)
                    .buttonStyle(.pilotQuiet(.small))
                    .accessibilityLabel(Text(KitchenText.spokenAction(KitchenText.stillGood, name: entry.name)))
                Button(KitchenText.toss, action: onToss)
                    .buttonStyle(.pilotQuiet(.small))
                    .accessibilityLabel(Text(KitchenText.spokenAction(KitchenText.toss, name: entry.name)))
            }
            .padding(stacked ? Edge.Set.leading : Edge.Set.trailing, -PilotSpace.m)
        }
        .frame(minHeight: 56)
        .modifier(KitchenPastRowGround())
    }

    private var item: some View {
        let look = crops.look(file: entry.photoFile, pixels: KitchenCrops.rowPixels)
        return Button { actions.open(entry) } label: {
            HStack(spacing: PilotSpace.m) {
                KitchenItemPicture(name: entry.name, crop: look.crop, cornerRadius: KitchenShape.rowArt)
                    .frame(width: 44, height: 44)
                    .overlay { KitchenMediaCover(loading: look.isLoading, cornerRadius: KitchenShape.rowArt) }
                Text(entry.name)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .modifier(KitchenItemTraits(entry: entry, actions: actions, pixels: KitchenCrops.rowPixels))
    }
}

/// Yolk sets each item past its date on its own white card (`.past-row`: hair ring, e1, radius 20, 10 x 12 inside;
/// the quiet keys' own padding ends the row). Pilot keeps the bare row.
private struct KitchenPastRowGround: ViewModifier {
    func body(content: Content) -> some View {
        if KBDesign.isYolk {
            content
                .padding(.leading, PilotSpace.m)
                .padding(.trailing, PilotSpace.m)
                .padding(.vertical, PilotSpace.xs)
                .yolkCard()
        } else {
            content
        }
    }
}

// MARK: - Fridge and freezer

/// "Also in the fridge" (or "In the freezer"): `SectionHeader`, then at +8 a `PilotRail(spacing: 10.75)` of fridge
/// items; rows from xxxLarge type.
struct KitchenShelfRail: View {
    let title: String
    let entries: [KitchenEntry]
    let rows: Bool
    let actions: KitchenItemActions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title)
            Group {
                if rows {
                    VStack(alignment: .leading, spacing: PilotSpace.l) {
                        ForEach(entries) { entry in
                            KitchenRowCell(entry: entry, actions: actions)
                        }
                    }
                    .padding(.horizontal, PilotLayout.margin)
                } else {
                    PilotRail(spacing: PilotLayout.fridgeRailGap) {
                        ForEach(entries) { entry in
                            KitchenFridgeCell(entry: entry, actions: actions)
                        }
                    }
                }
            }
            .padding(.top, PilotSpace.s)
        }
    }
}

// MARK: - Cupboard

/// "In the cupboard": `SectionHeader`, then at +8 a grid of 80 pt tiles, 11 apart in rows 16 apart: four columns
/// (three on a 375 pt phone, where four do not fit), three from xxxLarge type and two at accessibility sizes, 24 apart
/// there so the longer names keep clear of each other (6.1 "Large type").
struct KitchenCupboardGrid: View {
    let entries: [KitchenEntry]
    let actions: KitchenItemActions

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(KitchenText.inCupboard)
            LazyVGrid(columns: columns, alignment: .leading, spacing: PilotSpace.l) {
                ForEach(entries) { entry in
                    KitchenCupboardCell(entry: entry, actions: actions)
                }
            }
            .padding(.top, PilotSpace.s)
            .padding(.horizontal, PilotLayout.margin)
        }
    }

    private var columns: [GridItem] {
        if typeSize.isAccessibilitySize {
            return Array(repeating: GridItem(.fixed(80), spacing: PilotSpace.xl), count: 2)
        }
        if typeSize >= .xxxLarge {
            return Array(repeating: GridItem(.fixed(80), spacing: PilotSpace.xl), count: 3)
        }
        return [GridItem(.adaptive(minimum: 80, maximum: 80), spacing: PilotLayout.cupboardGap)]
    }
}

// MARK: - The empty kitchen (x4, 6.2)

/// The x4 outline (a 4 x 2 slot grid; 2 x 2 from xxxLarge type), "Nothing here yet.", the key "Scan the fridge" and
/// "Type it in", and nothing under them, as the x4 still. The 6.2 DECISION line "Or add the sample kitchen in
/// Settings to look around." is left out to match the still (`KitchenText.sampleNote` stays for it); the sample
/// kitchen is in Settings behind the title row's gear, and the scan offers the sample fridge. `onSettings` is kept for
/// the callers and is not used here.
struct KitchenEmptyState: View {
    let onScan: () -> Void
    let onType: () -> Void
    let onSettings: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            PilotEmptyState(
                title: KitchenText.emptyTitle,
                message: KitchenText.emptyMessage,
                primary: .init(KitchenText.scanTheFridge, icon: .camera, action: onScan),
                secondary: .init(KitchenText.typeItIn, icon: .pencil, action: onType)
            ) {
                SlotGrid(columns: typeSize >= .xxxLarge ? 2 : 4, rows: 2)
            }
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
