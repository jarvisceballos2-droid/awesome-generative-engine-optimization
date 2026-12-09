// KitchenItems.swift
// Kitchen Brain, direction "Pilot": the items of the Kitchen tab, 07 (screens spec 6.1). Package V2.
//
// - KitchenEntry: what one row shows, worked out once per body; KitchenGroups: 07's groups in order (KitchenLayout).
// - The item buttons around V0's components: a use-first column (KitchenItemColumn), a fridge or freezer item
//   (FridgeItem), a cupboard tile (CupboardItem, always its tile), and from xxxLarge type a row for the use-first and
//   fridge items (KitchenItemRow: the 72 pt picture, then the name, the meter and the words), which V0 has no
//   component for.
// - Every item reads "Kale. Use today. Use first." or "Eggs, 12. 14 days left." with its hint, and has the context menu
//   "Add to groceries", "Edit", "Remove".
// - Crops come from KitchenCrops, read off the main thread. While one is read, a surface square covers the item's
//   tile, so no tile flashes before its photo.
// - Presses: the 0.98 squeeze with full motion (SqueezeOnPressStyle); otherwise a black 6% wash on the picture
//   (design-system 2.4). Never a lift. No haptics (2.11: presses have none).

import SwiftData
import SwiftUI
import UIKit

// MARK: - What the views show

/// One kitchen row as 07 shows it.
struct KitchenEntry: Identifiable {
    let item: PantryItem
    let id: ObjectIdentifier
    let name: String
    let photoFile: String?
    /// Whole days to its date, negative once past it; nil for no date.
    let days: Int?
    let freshness: Freshness
    /// The count tag ("12", "2 cans"), nil for none (KitchenText.countTag).
    let count: String?
    /// In the use-first block: a tap opens Ask on it.
    let useFirst: Bool
    /// The one lit item: the first use-first item, with 0 days left (6.1 DECISION).
    let lit: Bool

    init(_ item: PantryItem, days: Int?, useFirst: Bool, lit: Bool) {
        self.item = item
        self.id = ObjectIdentifier(item)
        self.name = item.name
        self.photoFile = item.photoFileName
        self.days = days
        self.freshness = Freshness(daysLeft: days)
        self.count = KitchenText.countTag(quantity: item.quantity, unit: item.unit, quantityText: item.quantityText)
        self.useFirst = useFirst
        self.lit = lit
    }

    /// "Kale. Use today. Use first." / "Eggs, 12. 14 days left." / "Rice." (6.1 Accessibility).
    var spoken: String {
        KitchenText.spoken(name: name, count: count, status: freshness.pilotStatus?.text, useFirst: useFirst)
    }
}

/// 07's groups, each in the order it shows (KitchenLayout): use first, past its date, the fridge, the freezer and the
/// cupboard.
struct KitchenGroups {
    var useFirst: [KitchenEntry] = []
    var pastDate: [KitchenEntry] = []
    var fridge: [KitchenEntry] = []
    var freezer: [KitchenEntry] = []
    var cupboard: [KitchenEntry] = []

    init(_ pantry: [PantryItem]) {
        // Each item's days once, so one body never puts an item in two places across midnight.
        let days = pantry.map(\.daysUntilExpiry)
        let sorting = pantry.indices.map { index in
            KitchenSortItem(name: pantry[index].name, days: days[index], shelf: KitchenShelf(pantry[index].location))
        }
        let layout = KitchenLayout.make(sorting)
        let entry: (Int, Bool) -> KitchenEntry = { index, useFirst in
            KitchenEntry(pantry[index], days: days[index], useFirst: useFirst, lit: index == layout.lit)
        }
        useFirst = layout.useFirst.map { entry($0, true) }
        pastDate = layout.pastDate.map { entry($0, false) }
        fridge = layout.fridge.map { entry($0, false) }
        freezer = layout.freezer.map { entry($0, false) }
        cupboard = layout.cupboard.map { entry($0, false) }
    }
}

/// What Kitchen does with an item. The views only call these.
struct KitchenItemActions {
    /// A tap: a use-first item opens Ask on it, any other item the editor (6.1).
    var open: (KitchenEntry) -> Void
    var addToList: (PantryItem) -> Void
    var edit: (PantryItem) -> Void
    var remove: (PantryItem) -> Void
    /// False without the router: a use-first tap then edits the item, and says so.
    var opensAsk: Bool
}

// MARK: - Item buttons

/// A use-first column (6.1): V0's KitchenItemColumn, lit for the one item to use today.
struct KitchenColumnCell: View {
    let entry: KitchenEntry
    let actions: KitchenItemActions

    private let crops = KitchenCrops.shared

    var body: some View {
        let look = crops.look(file: entry.photoFile, pixels: KitchenCrops.largePixels)
        Button { actions.open(entry) } label: {
            KitchenItemColumn(name: entry.name, media: look.media(name: entry.name), freshness: entry.freshness,
                              useFirst: entry.lit)
                .overlay(alignment: .top) {
                    KitchenMediaCover(loading: look.isLoading, cornerRadius: PilotRadius.card)
                        .frame(height: 96)
                }
                .contentShape(Rectangle())
        }
        .modifier(KitchenItemTraits(entry: entry, actions: actions, pixels: KitchenCrops.largePixels))
    }
}

/// A fridge or freezer item in its rail (6.1): V0's FridgeItem, 80 x 64, with its count tag.
struct KitchenFridgeCell: View {
    let entry: KitchenEntry
    let actions: KitchenItemActions

    private let crops = KitchenCrops.shared

    var body: some View {
        let look = crops.look(file: entry.photoFile, pixels: KitchenCrops.largePixels)
        Button { actions.open(entry) } label: {
            FridgeItem(name: entry.name, media: look.media(name: entry.name), count: entry.count)
                .overlay(alignment: .top) {
                    KitchenMediaCover(loading: look.isLoading, cornerRadius: PilotRadius.small)
                        .frame(width: 80, height: 64)
                }
                .contentShape(Rectangle())
        }
        .modifier(KitchenItemTraits(entry: entry, actions: actions, pixels: KitchenCrops.largePixels))
    }
}

/// A cupboard tile (6.1): V0's CupboardItem, 80 x 80. Always the item's tile, never a crop ("as drawn").
struct KitchenCupboardCell: View {
    let entry: KitchenEntry
    let actions: KitchenItemActions

    var body: some View {
        Button { actions.open(entry) } label: {
            CupboardItem(name: entry.name, count: entry.count)
                .overlay(alignment: .top) {
                    KitchenMediaCover(cornerRadius: PilotRadius.small)
                        .frame(width: 80, height: 80)
                }
                .contentShape(Rectangle())
        }
        .modifier(KitchenItemTraits(entry: entry, actions: actions, pixels: nil))
    }
}

/// A use-first or fridge item from xxxLarge type (6.1 "Large type").
struct KitchenRowCell: View {
    let entry: KitchenEntry
    let actions: KitchenItemActions

    private let crops = KitchenCrops.shared

    var body: some View {
        let look = crops.look(file: entry.photoFile, pixels: KitchenCrops.largePixels)
        Button { actions.open(entry) } label: {
            KitchenItemRow(entry: entry, crop: look.crop, loading: look.isLoading)
        }
        .modifier(KitchenItemTraits(entry: entry, actions: actions, pixels: KitchenCrops.largePixels))
    }
}

/// The large-type item (6.1): the 72 pt picture (radius 12, lit, the count tag on a fridge item), then at 12 the name
/// (600 17/22), the meter at +8 and the words at +4. V0 has no such row, so it is built here from V0's picture, meter
/// and tag.
struct KitchenItemRow: View {
    let entry: KitchenEntry
    let crop: UIImage
    let loading: Bool

    var body: some View {
        HStack(alignment: .top, spacing: PilotSpace.m) {
            picture
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.name)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                FreshnessMeter(freshness: entry.freshness)
                    .padding(.top, PilotSpace.s)
                if let status = entry.freshness.pilotStatus {
                    Text(status.text)
                        .pilotText(status.strong ? .metaStrong : .meta)
                        .foregroundStyle(status.strong ? PilotColor.ink : PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, PilotSpace.xs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    private var picture: some View {
        KitchenItemPicture(name: entry.name, crop: crop, cornerRadius: PilotRadius.small)
            .frame(width: 72, height: 72)
            .overlay { KitchenMediaCover(loading: loading, cornerRadius: PilotRadius.small) }
            .overlay(alignment: .bottomLeading) {
                if let count = entry.count, !entry.useFirst {
                    PhotoTag(count, size: .small).padding(PilotSpace.xs)
                }
            }
            .pilotLit(entry.lit, cornerRadius: PilotRadius.small)
    }
}

// MARK: - Shared parts

private extension KitchenCrops.Look {
    /// The media of V0's use-first column and fridge item (screens spec 14.3): the crop; with no photo (or while it is
    /// read, under KitchenMediaCover) the item's tile, `.tile` with the motif `DishMotif.forItem(named:)` finds. With
    /// no motif, an empty crop, which V0 draws as the `.pantry` ground with the item's category glyph (motif-map.md 6):
    /// `.tile` has no glyph.
    func media(name: String) -> DishMedia {
        if case let .photo(image) = self { return .photo(image) }
        if let motif = DishMotif.forItem(named: name) { return .tile(motif) }
        return .photo(UIImage())
    }
}

/// Over an item's picture: the surface square while its crop is read, and the black 6% wash while it is pressed
/// without full motion (design-system 2.4: with full motion the item squeezes instead). It reads the press from
/// `\.pilotPressed`, which SqueezeOnPressStyle sets.
struct KitchenMediaCover: View {
    var loading: Bool = false
    let cornerRadius: CGFloat

    @Environment(\.pilotPressed) private var pressed
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = PilotRadius.shape(cornerRadius)
        let washed = pressed && !PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
        ZStack {
            if loading {
                shape.fill(PilotColor.surface)
            }
            if washed {
                shape.fill(Color.black.opacity(0.06))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Every kitchen item's button: the press style, the spoken label and hint, the context menu (6.1 DECISION), and the
/// off-main read of its crop (`pixels` nil: the item has no crop to read).
struct KitchenItemTraits: ViewModifier {
    let entry: KitchenEntry
    let actions: KitchenItemActions
    let pixels: Int?

    func body(content: Content) -> some View {
        let file = entry.photoFile
        let size = pixels
        let item = entry.item
        let opensAsk = entry.useFirst && actions.opensAsk
        // A crop dropped from the cache while the item is on screen changes the id, so it is read again.
        let request = KitchenCropRequest(
            file: file,
            waiting: size.map { KitchenCrops.shared.look(file: file, pixels: $0).isLoading } ?? false
        )
        content
            .buttonStyle(SqueezeOnPressStyle())
            .accessibilityLabel(Text(entry.spoken))
            .accessibilityHint(Text(opensAsk ? KitchenText.useFirstHint : KitchenText.editHint))
            .contextMenu {
                Button { actions.addToList(item) } label: {
                    Label(KitchenText.addToGroceries, systemImage: PilotIcon.tabGroceries.name)
                }
                Button { actions.edit(item) } label: {
                    Label(KitchenText.edit, systemImage: PilotIcon.pencil.name)
                }
                Button(role: .destructive) { actions.remove(item) } label: {
                    Label(KitchenText.remove, systemImage: PilotIcon.delete.name)
                }
            }
            .task(id: request) {
                guard let size else { return }
                await KitchenCrops.shared.load(file: file, pixels: size)
            }
    }
}
