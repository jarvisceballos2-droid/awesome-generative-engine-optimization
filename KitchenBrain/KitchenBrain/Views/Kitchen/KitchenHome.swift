// KitchenHome.swift
// Kitchen Brain: the parts of the Kitchen home (CEO round). Kitchen is the first tab and the heart of the app.
//
// Top to bottom, under the "Kitchen" title row:
// - KitchenWelcomeHeader: the open-fridge photo, "Welcome to the home of your kitchen." and one status line
//   ("32 things · 3 to use soon"), then the black key "Scan the fridge".
// - KitchenConfirmRow: "Is this right? · 6 to check", one row for what a scan added and the cook has not checked
//   (`confirmed == false`); it opens KitchenConfirmSheet (KitchenConfirmSection's rows, "Fix" and "Yes").
// - The use-first block and "Past its date" (KitchenSections, unchanged).
// - Pinned while the list scrolls: the Fridge · Freezer · Pantry bar (PilotSegmentBar) and the "Type what's missing"
//   field (KitchenAddField), which adds on Return and searches the list while it is typed in.
// - KitchenPlaceList: the chosen place's items grouped by category; each row is its picture, the name, the brand and
//   type under it, the amount and the freshness words.
// Each part takes its words and items ready-made from KitchenView and owns no state of its own beyond focus.

import SwiftUI
import UIKit

// MARK: - Welcome header

struct KitchenWelcomeHeader: View {
    let status: String
    /// What is in the kitchen: the title says it ("15 things in your kitchen").
    var count: Int = 0
    /// A shorter band once the kitchen has items, so the Fridge · Freezer · Pantry list starts higher.
    var compact: Bool = false
    /// The cook's own last scan, when there is one; else the bundled fridge photo.
    var photo: UIImage? = nil
    let onScan: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.m) {
            photoBand
            Button(action: onScan) {
                Label { Text(KitchenHomeText.scanKey) } icon: { PilotSymbol(.camera) }
            }
            .buttonStyle(.pilotKey)
            .accessibilityHint(Text(KitchenHomeText.scanHint))
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// The open fridge (the last scan's photo when there is one), 184 tall for an empty kitchen and 112 once it has
    /// items (taller at large type, so the words keep their room), radius 16, with a soft dark fade at the bottom
    /// under the white words.
    private var bandHeight: CGFloat {
        let large = typeSize >= .xxxLarge
        return compact ? (large ? 168 : 112) : (large ? 240 : 184)
    }

    private var photoBand: some View {
        // A clear block sets the size; the photo fills it from the overlay, so its own size never pushes the layout.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: bandHeight)
            .overlay {
                Group {
                    if let photo {
                        Image(uiImage: photo)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(KitchenHomeText.photoAsset)
                            .resizable()
                            .scaledToFill()
                    }
                }
                .accessibilityHidden(true)
            }
            .clipped()
            .overlay {
                // A deeper scrim than before, so the white words read on a bright fridge.
                LinearGradient(colors: [Color.black.opacity(0.08), Color.black.opacity(0.74)],
                               startPoint: UnitPoint(x: 0.5, y: 0.05), endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: compact ? PilotSpace.xxs : PilotSpace.xs) {
                    welcomeTitle
                        .foregroundStyle(Color.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(status)
                        .pilotText(.meta)
                        .foregroundStyle(Color.white.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(compact ? PilotSpace.m : PilotSpace.l)
            }
            .clipShape(PilotRadius.shape(KitchenShape.welcome))
            .accessibilityElement(children: .combine)
    }

    /// "Welcome to the home of your kitchen.": the head, or the label once the band is compact. Yolk sets it 800 at
    /// both sizes (`.welcome-title`), so the compact line is the label's 17/22 in the 800 face.
    @ViewBuilder private var welcomeTitle: some View {
        if compact && KBDesign.isYolk {
            Text(KitchenHomeText.headline(count: count))
                .font(.pilot(.extraBold, size: 17, relativeTo: .headline))
                .tracking(-0.17)
        } else {
            Text(KitchenHomeText.headline(count: count))
                .pilotText(compact ? .label : .head)
        }
    }
}

// MARK: - Is this right? (the confirm step)

/// What a scan added and the cook has not checked: up to four rows, then "and 3 more". Each row has "Yes" (it is
/// right) and "Fix" (the item editor; saving there checks it). "All right" checks them all.
struct KitchenConfirmSection: View {
    let items: [PantryItem]
    let onYes: (PantryItem) -> Void
    let onFix: (PantryItem) -> Void
    let onAll: () -> Void
    /// Rows before "and 3 more".
    var shown = 4
    /// False in the review sheet, which has its own head and "All right" key.
    var showsHeader = true

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            if showsHeader {
                SectionHeader(KitchenHomeText.confirmTitle, detail: KitchenHomeText.confirmDetail) {
                    Button(KitchenHomeText.confirmAll, action: onAll)
                        .buttonStyle(.pilotQuiet(.small))
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(items.prefix(shown).enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Rectangle().fill(PilotColor.hair).frame(height: PilotLine.hairline)
                            .padding(.leading, 44 + PilotSpace.m)
                    }
                    row(item)
                }
                if items.count > shown {
                    Text(KitchenHomeText.confirmMore(items.count - shown))
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, PilotSpace.s)
                }
            }
            .padding(.horizontal, PilotLayout.margin)
        }
    }

    private func row(_ item: PantryItem) -> some View {
        let file = item.photoFileName
        let look = KitchenCrops.shared.look(file: file, pixels: KitchenCrops.rowPixels)
        return HStack(spacing: PilotSpace.m) {
            KitchenItemPicture(name: item.name, crop: look.crop, cornerRadius: KitchenShape.rowArt)
                .frame(width: 44, height: 44)
                .overlay { KitchenMediaCover(loading: look.isLoading, cornerRadius: KitchenShape.rowArt) }
                .accessibilityHidden(true)
                .task(id: KitchenCropRequest(file: file, waiting: look.isLoading)) {
                    await KitchenCrops.shared.load(file: file, pixels: KitchenCrops.rowPixels)
                }
            VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                Text(item.name)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .lineLimit(2)
                Text(KitchenRowWords.detail(item))
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            HStack(spacing: 0) {
                Button(KitchenHomeText.confirmFix) { onFix(item) }
                    .buttonStyle(.pilotQuiet(.small, weight: .regular))
                    .accessibilityLabel(Text(KitchenHomeText.spokenFix(item.name)))
                Button(KitchenHomeText.confirmYes) { onYes(item) }
                    .buttonStyle(.pilotKey(.small))
                    .accessibilityLabel(Text(KitchenHomeText.spokenConfirm(item.name)))
            }
        }
        .frame(minHeight: 60)
    }
}

/// On the Kitchen home, "Is this right?" is one row ("6 to check" and a chevron); a tap opens KitchenConfirmSheet, so
/// a fresh scan never pushes the Fridge · Freezer · Pantry list down the screen.
struct KitchenConfirmRow: View {
    let count: Int
    let onOpen: () -> Void

    var body: some View {
        Group {
            if KBDesign.isYolk {
                // Yolk: a white card with the yolk tag "6 to check" (css/yolk.css .confirm-row, .tag-soon).
                KitchenYolkConfirmRow(title: KitchenHomeText.confirmTitle, value: KitchenHomeText.toCheckCount(count),
                                      action: onOpen)
            } else {
                PilotValueRow(title: KitchenHomeText.confirmTitle, value: KitchenHomeText.toCheckCount(count),
                              action: onOpen)
            }
        }
        .accessibilityHint(Text(KitchenHomeText.confirmDetail))
        .padding(.horizontal, PilotLayout.margin)
    }
}

/// "Is this right?" as a sheet: the head and why, the last scan's photo, every unchecked item with "Fix" and "Yes",
/// and the key "All right" pinned at the bottom.
struct KitchenConfirmSheet: View {
    let items: [PantryItem]
    let strip: KitchenStripContent?
    let onYes: (PantryItem) -> Void
    let onFix: (PantryItem) -> Void
    let onAll: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Text(KitchenHomeText.confirmTitle)
                .pilotText(KitchenSheetTitle.style)
                .foregroundStyle(PilotColor.ink)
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
            ScrollView {
                VStack(alignment: .leading, spacing: PilotSpace.l) {
                    Text(KitchenHomeText.confirmDetail)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, PilotLayout.margin)
                    if let strip {
                        KitchenScanStrip(image: strip.image, tag: strip.tag)
                            .padding(.horizontal, PilotLayout.margin)
                    }
                    KitchenConfirmSection(items: items, onYes: onYes, onFix: onFix, onAll: onAll,
                                          shown: max(items.count, 1), showsHeader: false)
                }
                .padding(.top, PilotSpace.s)
                .padding(.bottom, PilotSpace.xl)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedFooter {
                Button(KitchenHomeText.confirmAll, action: onAll)
                    .buttonStyle(.pilotKey)
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .pilotSheet()
    }
}

// MARK: - The pinned bar: places and the field

/// The Fridge · Freezer · Pantry bar and, 12 under it, the "Type what's missing" field; then, while something is typed,
/// the add row ("Add “2 lb chicken thighs”"). On canvas, so the list scrolls under it cleanly.
struct KitchenListBar: View {
    let segments: [PilotSegmentBar<StorageLocation>.Segment]
    @Binding var place: StorageLocation
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    /// The add row's words, nil when nothing is typed.
    let addTitle: String?
    let addDetail: String
    let onAdd: () -> Void
    /// Return in the field; nil adds, like the add row. The kitchen passes "just close the keyboard" while what is
    /// typed already matches items, so looking something up never adds it by accident.
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.m) {
            PilotSegmentBar(segments: segments, selection: $place)
            KitchenAddField(text: $text, focus: focus, onSubmit: onSubmit ?? onAdd)
            if let addTitle {
                KitchenAddRow(title: addTitle, detail: addDetail, action: onAdd)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, PilotSpace.s)
        .padding(.bottom, PilotSpace.m)
        .background(PilotColor.canvas)
    }
}

/// The field: surface, 52 tall, radius 16, a plus at its start; the clear glyph once something is typed. Return adds.
struct KitchenAddField: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    let onSubmit: () -> Void

    var body: some View {
        HStack(spacing: PilotSpace.s) {
            PilotSymbol(.plus)
                .foregroundStyle(PilotColor.ink)
                .allowsHitTesting(false)
            TextField(KitchenHomeText.fieldTitle, text: $text,
                      prompt: Text(KitchenHomeText.fieldPrompt).foregroundStyle(PilotColor.ink2))
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .tint(PilotColor.ink)
                .textInputAutocapitalization(.sentences)
                .autocorrectionDisabled(false)
                .submitLabel(.done)
                .focused(focus)
                .onSubmit(onSubmit)
                .accessibilityHint(Text(KitchenHomeText.fieldHint))
            if !text.isEmpty {
                PilotIconButton(.clear, label: KitchenHomeText.clearField, color: PilotColor.clearGlyph) { text = "" }
            }
        }
        .padding(.leading, PilotSpace.s14)
        .padding(.trailing, text.isEmpty ? PilotSpace.s14 : 0)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background {
            ground.onTapGesture { focus.wrappedValue = true }
        }
    }

    /// Surface, radius 16 in Pilot. Yolk: radius 14; while typing, the field turns white with a 1.5 pt ink ring
    /// (`.field:focus-within`).
    @ViewBuilder private var ground: some View {
        let shape = PilotRadius.shape(KitchenShape.field)
        if KBDesign.isYolk && focus.wrappedValue {
            shape.fill(PilotColor.canvas)
                .overlay { shape.strokeBorder(PilotColor.ink, lineWidth: 1.5) }
        } else {
            PilotSurface(shape: AnyShape(shape), color: PilotColor.surface)
        }
    }
}

/// "Add “2 lb chicken thighs”" with where it goes under it, and a plus in an ink circle at its end. One button.
struct KitchenAddRow: View {
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PilotSpace.m) {
                VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                    Text(title)
                        .pilotText(.label)
                        .foregroundStyle(PilotColor.ink)
                        .lineLimit(2)
                    Text(detail)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                KitchenAddPlus()
            }
            .padding(.vertical, PilotSpace.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(SqueezeOnPressStyle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - "The scan missed something?"

/// Under the list: a quiet line that puts the caret in the field, so a missed item is typed in at once.
struct KitchenMissedCard: View {
    let onType: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: PilotSpace.m) {
            VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                Text(KitchenHomeText.missedTitle)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                Text(KitchenHomeText.missedDetail)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            missedKey
        }
        .padding(PilotSpace.l)
        .kitchenBlockGround()
        .padding(.horizontal, PilotLayout.margin)
    }

    /// Pilot: the secondary key. Yolk: the quiet small key on its white card (`.missed-card .key-quiet`), so the
    /// card does not carry a second lipped key under the list.
    @ViewBuilder private var missedKey: some View {
        if KBDesign.isYolk {
            Button(KitchenHomeText.missedKey, action: onType)
                .buttonStyle(.pilotQuiet(.small))
                .fixedSize()
                .padding(.trailing, -PilotSpace.s)
        } else {
            Button(KitchenHomeText.missedKey, action: onType)
                .buttonStyle(.pilotSecondary)
                .fixedSize()
        }
    }
}

// MARK: - The list

/// One category of a place: `SectionHeader` (label) with its count, then rows 1 pt hair apart.
struct KitchenCategoryGroup: View {
    let category: FoodCategory
    let entries: [KitchenEntry]
    let actions: KitchenItemActions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(category.label, kind: .label) {
                Text("\(entries.count)")
                    .pilotText(.meta)
                    .monospacedDigit()
                    .foregroundStyle(PilotColor.ink2)
                    .padding(.trailing, PilotSpace.m)
                    .accessibilityHidden(true)
            }
            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 {
                        Rectangle().fill(PilotColor.hair).frame(height: PilotLine.hairline)
                            .padding(.leading, 48 + PilotSpace.m)
                            .accessibilityHidden(true)
                    }
                    KitchenListCell(entry: entry, actions: actions)
                }
            }
            .padding(.top, PilotSpace.xs)
            .padding(.horizontal, PilotLayout.margin)
        }
    }
}

/// A list row: the 48 pt picture (its scan crop, else its drawn food), the name (600 17/22) and under it the brand and
/// type ("Tillamook · Medium cheddar"), and at the end the amount over the freshness words. A tap opens Ask for a
/// use-first item or the editor; the long-press menu is every kitchen item's (KitchenItemTraits).
struct KitchenListCell: View {
    let entry: KitchenEntry
    let actions: KitchenItemActions

    private let crops = KitchenCrops.shared

    var body: some View {
        let look = crops.look(file: entry.photoFile, pixels: KitchenCrops.rowPixels)
        let item = entry.item
        let detail = KitchenRowWords.extras(item)
        Button { actions.open(entry) } label: {
            HStack(alignment: .center, spacing: PilotSpace.m) {
                KitchenItemPicture(name: entry.name, crop: look.crop, cornerRadius: KitchenShape.rowArt)
                    .frame(width: 48, height: 48)
                    .overlay { KitchenMediaCover(loading: look.isLoading, cornerRadius: KitchenShape.rowArt) }
                VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                    HStack(spacing: PilotSpace.s6) {
                        Text(entry.name)
                            .pilotText(.label)
                            .foregroundStyle(PilotColor.ink)
                            .lineLimit(2)
                        if !item.confirmed {
                            KitchenCheckTag()
                        }
                    }
                    if !detail.isEmpty {
                        Text(detail)
                            .pilotText(.meta)
                            .foregroundStyle(PilotColor.ink2)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: PilotSpace.xxs) {
                    Text(item.quantityText)
                        .pilotText(.meta)
                        .monospacedDigit()
                        .foregroundStyle(PilotColor.ink)
                        .lineLimit(1)
                    FreshnessWords(freshness: entry.freshness)
                }
                .fixedSize()
            }
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .modifier(KitchenItemTraits(entry: entry, actions: actions, pixels: KitchenCrops.rowPixels))
        .accessibilityLabel(Text(KitchenRowWords.spoken(entry)))
    }
}

/// An empty place, or a search with no match: one meta line, centred in a surface block.
struct KitchenListNote: View {
    let text: String

    var body: some View {
        Text(text)
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink2)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, PilotSpace.xl)
            .padding(.horizontal, PilotSpace.l)
            .kitchenBlockGround()
            .padding(.horizontal, PilotLayout.margin)
    }
}

/// "Check": a small amber-tinted capsule after the name of an item a scan added and nobody has checked yet.
struct KitchenCheckTag: View {
    var body: some View {
        Group {
            if KBDesign.isYolk {
                KitchenYolkTag(text: KitchenHomeText.toCheckTag)
            } else {
                Text(KitchenHomeText.toCheckTag)
                    .pilotText(.tagSmall)
                    .foregroundStyle(PilotColor.ink)
                    .padding(.horizontal, PilotSpace.s6)
                    .padding(.vertical, PilotSpace.xxs)
                    .background(Capsule().fill(PilotColor.soon.opacity(0.22)))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Row words

enum KitchenRowWords {
    /// The list row's second line: brand and type, calories and the last price seen, when known.
    static func extras(_ item: PantryItem) -> String {
        KitchenHomeText.rowDetail(brandLine: item.brandLine,
                                  calories: KitchenHomeText.calories(perUnit: item.caloriesPerUnit,
                                                                     per100g: item.caloriesPer100g),
                                  price: KitchenHomeText.lastPrice(item.lastPrice, store: item.lastPriceStore))
    }

    /// The confirm row's second line: "Vital Farms · Large brown eggs · 12", or just the amount.
    static func detail(_ item: PantryItem) -> String {
        [item.brandLine, item.quantityText]
            .filter { !$0.isEmpty }
            .joined(separator: " \u{00B7} ")
    }

    /// "Cheese, Tillamook · Medium cheddar, 8 oz. 3 days left. Use first."
    static func spoken(_ entry: KitchenEntry) -> String {
        let item = entry.item
        var head = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let more = extras(item)
        if !more.isEmpty { head += ", " + more }
        head += ", " + item.quantityText
        let parts = [head, entry.freshness.pilotStatus?.text, entry.useFirst ? KitchenText.useFirst : nil,
                     item.confirmed ? nil : KitchenHomeText.toCheckTag]
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.map(KitchenText.sentence).joined(separator: " ")
    }
}
