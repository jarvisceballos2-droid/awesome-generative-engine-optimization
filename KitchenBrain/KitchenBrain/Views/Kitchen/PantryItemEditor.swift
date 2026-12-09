// PantryItemEditor.swift
// Kitchen Brain, direction "Pilot": the item editor 10 (screens spec 6.3, KB-13). Package V2.
//
// Adds an item by hand (x4 "Type it in") or fixes one (a kitchen item, or its "Edit"). The fields are `@State` copies
// (`KitchenItemDraft`), so nothing is written before the key:
// - "Add to kitchen": `KitchenStore.stock(_:mode: .add, in:)`, one fetch and one save, which merges a row of the same
//   name and unit (KB-13).
// - "Save": the fields go onto the row, then one save.
// - Close with changes asks "Discard changes?"; a swipe down is held while there are changes.
// - "Remove from kitchen" asks "Remove <name>?". The row goes once the sheet has closed: Kitchen removes it with its
//   Undo toast (`onRemove`); without Kitchen the editor deletes it and its photo itself.
//
// Presented by its caller as a `.sheet` (6.3): `[.large]` and `.pilotSheet()` are applied here.
// The same section, field and stepper as the scan's item editor (ScanItemEditor.swift).

import SwiftData
import SwiftUI
import UIKit

struct PantryItemEditor: View {
    /// nil adds a new item; an item edits that row.
    let item: PantryItem?
    private let onAdded: ((String) -> Void)?
    private let onRemove: ((PantryItem) -> Void)?
    /// The row's photo when the editor opened: the 96 pt crop at the top (edit mode only).
    private let photoFile: String?

    @State private var draft: KitchenItemDraft
    @State private var start: KitchenItemDraft
    @State private var confirmingDiscard = false
    @State private var confirmingRemove = false
    @State private var removing = false
    @FocusState private var focus: KitchenEditorField?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The contract (6.3): nil adds, an item edits.
    init(item: PantryItem?) {
        self.init(item: item, onAdded: nil, onRemove: nil)
    }

    /// Kitchen's: `onAdded` gets the added item's name (Kitchen toasts "Added kale to your kitchen."); `onRemove` gets
    /// the row once the sheet has closed, for Kitchen's own removal with Undo.
    init(item: PantryItem?, onAdded: ((String) -> Void)?, onRemove: ((PantryItem) -> Void)?) {
        self.item = item
        self.onAdded = onAdded
        self.onRemove = onRemove
        self.photoFile = item?.photoFileName
        let now = Date()
        let first: KitchenItemDraft
        if let item {
            first = KitchenItemDraft(name: item.name, quantity: item.quantity, unit: item.unit, category: item.category,
                                     location: item.location, expiresOn: item.expiresOn, notes: item.notes, now: now)
        } else {
            first = KitchenItemDraft.new(now: now)
        }
        _draft = State(initialValue: first)
        _start = State(initialValue: first)
    }

    private var isNew: Bool { item == nil }
    private var hasChanges: Bool { draft.hasChanges(from: start) }
    private var title: String {
        isNew ? KitchenText.addTitle : (start.trimmedName.isEmpty ? KitchenText.addTitle : start.trimmedName)
    }

    var body: some View {
        VStack(spacing: 0) {
            KitchenEditorTitleRow(title: title, onClose: close)
                .confirmationDialog(KitchenText.discardTitle, isPresented: $confirmingDiscard, titleVisibility: .visible) {
                    Button(KitchenText.discard, role: .destructive) { dismiss() }
                    Button(KitchenText.keepEditing, role: .cancel) {}
                }
            ScrollView {
                fields
                    .padding(.top, PilotSpace.l)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.bottom, PilotSpace.xl)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedFooter {
                Button(isNew ? KitchenText.addKey : KitchenText.saveKey, action: commit)
                    .buttonStyle(.pilotKey)
                    .disabled(!draft.canSave)
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .interactiveDismissDisabled(hasChanges)
        .task { @MainActor in
            if isNew { focus = .name }
        }
        .onDisappear {
            if removing { finishRemoval() }
        }
        .presentationDetents([.large])
        .pilotSheet()
    }

    // MARK: Fields (6.3 layout)

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photoFile {
                KitchenEditorPhoto(file: photoFile, name: start.name)
                    .padding(.bottom, PilotSpace.l)
            }
            ScanEditorSection(label: KitchenText.nameLabel, labelIsSpoken: false) { nameField }
            ScanEditorSection(label: KitchenText.amountLabel, labelIsSpoken: false) { amountRow }
                .padding(.top, PilotSpace.margin)
            ScanEditorSection(label: KitchenText.categoryLabel, labelIsSpoken: true) { categoryChips }
                .padding(.top, PilotSpace.margin)
            ScanEditorSection(label: KitchenText.storedInLabel, labelIsSpoken: true) { placeChips }
                .padding(.top, PilotSpace.margin)
            ScanEditorSection(label: KitchenText.goodUntilLabel, labelIsSpoken: false) { dateRow }
                .padding(.top, PilotSpace.margin)
            ScanEditorSection(label: KitchenText.notesLabel, labelIsSpoken: false) {
                KitchenNotesField(title: KitchenText.notesLabel, prompt: KitchenText.notesPlaceholder, text: $draft.notes)
                    .focused($focus, equals: .notes)
            }
            .padding(.top, PilotSpace.margin)
            if !isNew {
                removeButton.padding(.top, PilotSpace.xl)
            }
        }
    }

    private var nameField: some View {
        ScanEditorField(title: KitchenText.nameLabel, prompt: KitchenText.namePlaceholder, text: nameBinding)
            .focused($focus, equals: .name)
            .submitLabel(.next)
            .onSubmit { focus = .unit }
    }

    /// From xxxLarge the unit field sits under the stepper (6.3 "Large type").
    @ViewBuilder private var amountRow: some View {
        if typeSize >= .xxxLarge {
            VStack(alignment: .leading, spacing: PilotSpace.s) {
                amountStepper
                unitField
            }
        } else {
            HStack(spacing: PilotSpace.m) {
                amountStepper
                unitField
            }
        }
    }

    private var amountStepper: some View {
        ScanEditorStepper(
            label: KitchenText.amountLabel,
            value: Quantity.format(draft.quantity, unit: ""),
            spokenValue: Quantity.format(draft.quantity, unit: ScanEditSteps.trimmed(draft.unit)),
            canLess: draft.quantity > 0.25,
            canMore: draft.quantity < 999,
            less: { draft.quantity = ScanEditSteps.amount(draft.quantity, up: false) },
            more: { draft.quantity = ScanEditSteps.amount(draft.quantity, up: true) }
        )
    }

    private var unitField: some View {
        ScanEditorField(title: KitchenText.unitLabel, prompt: KitchenText.unitPlaceholder, text: $draft.unit)
            .focused($focus, equals: .unit)
            .submitLabel(.done)
            .onSubmit { focus = nil }
    }

    /// Single select (6.3). The chip plays its own selection haptic.
    private var categoryChips: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(FoodCategory.allCases) { category in
                PilotChip(category.label, isOn: draft.category == category) {
                    draft.pickCategory(category, now: Date())
                }
            }
        }
    }

    /// Fridge, Freezer, Pantry, Counter.
    private var placeChips: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(StorageLocation.allCases) { place in
                PilotChip(place.label, isOn: draft.location == place) {
                    draft.pickPlace(place)
                }
            }
        }
    }

    /// The compact date picker with "No date" after it (under it at accessibility sizes), and the estimated line at
    /// +6 while the date is the kind of food's guess.
    private var dateRow: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PilotSpace.s))
            : AnyLayout(HStackLayout(spacing: PilotSpace.m))
        return VStack(alignment: .leading, spacing: PilotSpace.s6) {
            layout {
                DatePicker(KitchenText.goodUntilLabel, selection: dateBinding, displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .labelsHidden()
                    .tint(PilotColor.ink)
                    .disabled(!draft.hasDate)
                    .opacity(draft.hasDate ? 1 : 0.4)
                PilotChip(KitchenText.noDate, isOn: !draft.hasDate) {
                    draft.setNoDate(draft.hasDate)
                }
            }
            if draft.isEstimated {
                Text(KitchenText.estimated)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Quiet small, ink; its words start at the margin.
    private var removeButton: some View {
        Button(KitchenText.removeFromKitchen) { confirmingRemove = true }
            .buttonStyle(.pilotQuiet(.small))
            .padding(.leading, -PilotSpace.m)
            .confirmationDialog(KitchenText.removeTitle(start.trimmedName), isPresented: $confirmingRemove,
                                titleVisibility: .visible) {
                Button(KitchenText.remove, role: .destructive) {
                    removing = true
                    dismiss()
                }
                Button(KitchenText.cancel, role: .cancel) {}
            }
    }

    // MARK: Bindings

    private var nameBinding: Binding<String> {
        Binding(get: { draft.name }, set: { draft.setName($0, now: Date()) })
    }

    private var dateBinding: Binding<Date> {
        Binding(get: { draft.date }, set: { draft.pickDate($0) })
    }

    // MARK: Actions

    private func close() {
        if hasChanges {
            confirmingDiscard = true
        } else {
            dismiss()
        }
    }

    /// One write, then the sheet closes. Nothing was written before this (KB-13).
    private func commit() {
        guard draft.canSave else { return }
        if let item {
            item.name = draft.trimmedName
            item.quantity = draft.quantity
            item.unit = ScanEditSteps.trimmed(draft.unit)
            item.category = draft.category
            item.location = draft.location
            item.expiresOn = draft.expiresOn
            item.notes = ScanEditSteps.trimmed(draft.notes)
            try? context.save()
        } else {
            let now = Date()
            let incoming = draft.incoming(now: now)
            // stock fetches once and saves once (PERF-12), merging a row of the same name and unit (KB-13).
            KitchenStore.stock([incoming], mode: .add, in: context)
            if let day = draft.dateAfterStock(now: now) {
                putDate(day, onRowFor: incoming)
            }
            onAdded?(incoming.name)
        }
        dismiss()
    }

    /// A date of today or earlier, which `StockIncoming` cannot carry: the earlier of the row's date and this one.
    private func putDate(_ day: Date, onRowFor incoming: StockIncoming) {
        let name = KitchenText.folded(incoming.name)
        let unit = KitchenText.folded(incoming.unit)
        guard let rows = try? context.fetch(FetchDescriptor<PantryItem>()),
              let row = rows.first(where: { KitchenText.folded($0.name) == name && KitchenText.folded($0.unit) == unit })
        else { return }
        row.expiresOn = row.expiresOn.map { min($0, day) } ?? day
        try? context.save()
    }

    /// Runs once the sheet has gone, so nothing on screen reads the deleted row.
    private func finishRemoval() {
        removing = false
        guard let item else { return }
        if let onRemove {
            onRemove(item)
            return
        }
        let photo = item.photoFileName
        context.delete(item)
        let saved = (try? context.save()) != nil
        if saved, let photo {
            KitchenCrops.shared.forget(photo)
            Task.detached(priority: .utility) { ItemPhotoStore.shared.delete(photo) }
        }
    }
}

/// The editor's text fields, in order.
enum KitchenEditorField: Hashable {
    case name, unit, notes
}

// MARK: - Pieces

/// The head (600 22/28) at y 24 and the close button on its line, 8 from the sheet's edge, as on the chat sheet.
private struct KitchenEditorTitleRow: View {
    let title: String
    let onClose: () -> Void

    var body: some View {
        Text(title)
            .pilotText(.head)
            .foregroundStyle(PilotColor.ink)
            .lineLimit(2)
            .accessibilityAddTraits(.isHeader)
            // Clear of the close button: its 44 pt plus 8 at the edge, less the 20 pt margin, plus an 8 pt gap.
            .padding(.trailing, PilotLayout.minTarget + PilotSpace.s - PilotLayout.margin + PilotSpace.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.xl)
            .overlay(alignment: .topTrailing) {
                PilotIconButton(.close, label: KitchenText.close, action: onClose)
                    .padding(.trailing, PilotSpace.s)
                    // The button's 44 pt centred on the title's 28 pt line.
                    .padding(.top, PilotSpace.xl - (PilotLayout.minTarget - 28) / 2)
            }
    }
}

/// The row's crop, 96 x 96, radius 16: read off the main thread like Kitchen's (a surface square until it is read);
/// the item's art when the file cannot be read. Hidden from VoiceOver: the title names the item.
private struct KitchenEditorPhoto: View {
    let file: String
    let name: String

    private let crops = KitchenCrops.shared

    var body: some View {
        let look = crops.look(file: file, pixels: KitchenCrops.largePixels)
        Group {
            switch look {
            case let .photo(image):
                KitchenItemPicture(name: name, crop: image, cornerRadius: PilotRadius.card)
            case .loading:
                PilotRadius.shape(PilotRadius.card).fill(PilotColor.surface)
            case .tile:
                KitchenItemPicture(name: name, crop: nil, cornerRadius: PilotRadius.card)
            }
        }
        .frame(width: 96, height: 96)
        .accessibilityHidden(true)
        // Read again if the crop drops out of the cache while the editor is open.
        .task(id: KitchenCropRequest(file: file, waiting: look.isLoading)) {
            await crops.load(file: file, pixels: KitchenCrops.largePixels)
        }
    }
}

/// 6.3's notes field: the name field's look (surface, at least 52 tall, radius 16, body 17/24), growing to 6 lines.
private struct KitchenNotesField: View {
    let title: String
    let prompt: String
    @Binding var text: String

    var body: some View {
        TextField(title, text: $text, prompt: Text(prompt).foregroundStyle(PilotColor.ink2), axis: .vertical)
            .lineLimit(1...6)
            .pilotText(.body)
            .foregroundStyle(PilotColor.ink)
            .tint(PilotColor.ink)
            .textInputAutocapitalization(.sentences)
            .padding(.vertical, PilotSpace.s14)
            .padding(.horizontal, PilotSpace.s14)
            .frame(maxWidth: .infinity, minHeight: ScanEditorField.height, alignment: .leading)
            .background(PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface))
    }
}
