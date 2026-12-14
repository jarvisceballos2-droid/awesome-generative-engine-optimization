// ScanItemEditor.swift
// Kitchen Brain, direction "Pilot": the small editor for one found item (screens spec 7.4 bindings, KB-13). Package V2.
//
// A tap on a found row's name opens it over the scan. It looks like the item editor 10 (screens spec 6.3: the same
// labels, field, stepper and chips) and edits the session's copy of the item as the cook types. Nothing reaches the
// kitchen until "Add <n> to Kitchen".
//
// DECISION (V2): `[.medium, .large]` (`.large` only at accessibility sizes), so the keyboard and the category chips
// always have room; at `.medium` the name, the amount and "Good for" show above the key, the chips just below.
//
// CEO round (package SCAN): this is where the confirm step fixes an item. It adds the type and the brand (typed, or
// picked from common ones for the cook's stores: `itemOptions`, the demo's built-in answers without a key) and
// "Remove from this scan".

import SwiftUI
import UIKit

struct ScanItemEditor: View {
    /// The item as the editor found it: a blank name falls back to its name.
    let item: ScannedItem
    /// The item's crop, beside the name; nil shows its tile.
    let crop: UIImage?
    /// Every change, with the name and unit trimmed.
    let onUpdate: (ScannedItem) -> Void
    /// "Remove from this scan"; nil hides it.
    var onRemove: (() -> Void)? = nil

    @State private var draft: ScannedItem
    @State private var options: ScanOptionsState = .idle
    @FocusState private var focus: Field?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Field: Hashable {
        case name, type, brand, unit
    }

    init(item: ScannedItem, crop: UIImage?, onUpdate: @escaping (ScannedItem) -> Void,
         onRemove: (() -> Void)? = nil) {
        self.item = item
        self.crop = crop
        self.onUpdate = onUpdate
        self.onRemove = onRemove
        _draft = State(initialValue: item)
    }

    /// From xxxLarge the amount row puts the unit field under the stepper (6.3 "Large type").
    private var stacked: Bool { typeSize >= .xxxLarge }
    private var nameIsBlank: Bool { ScanEditSteps.trimmed(draft.name).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScanEditorSection(label: ScanText.nameLabel, labelIsSpoken: false) { nameRow }
                ScanEditorSection(label: ScanText.typeLabel, labelIsSpoken: false) { typeField }
                    .padding(.top, PilotSpace.margin)
                ScanEditorSection(label: ScanText.brandLabel, labelIsSpoken: false) { brandField }
                    .padding(.top, PilotSpace.margin)
                ScanItemOptionsView(state: options, name: ScanEditSteps.trimmed(draft.name),
                                    variety: draft.variety ?? "", brand: draft.brand ?? "",
                                    onLoad: { loadOptions() },
                                    onVariety: { pick($0) },
                                    onBrand: { draft.brand = $0 })
                    .padding(.top, PilotSpace.m)
                ScanEditorSection(label: ScanText.amountLabel, labelIsSpoken: false) { amountRow }
                    .padding(.top, PilotSpace.margin)
                ScanEditorSection(label: ScanText.goodForLabel, labelIsSpoken: false) { daysStepper }
                    .padding(.top, PilotSpace.margin)
                ScanEditorSection(label: ScanText.categoryLabel, labelIsSpoken: true) { categoryChips }
                    .padding(.top, PilotSpace.margin)
                if let onRemove {
                    Button(role: .destructive) {
                        onRemove()
                        dismiss()
                    } label: {
                        Text(ScanText.removeItem)
                    }
                    .buttonStyle(.pilotQuiet(tone: .secondary))
                    .padding(.leading, -ScanMetrics.quietInset)
                    .padding(.top, PilotSpace.xl)
                }
            }
            .padding(.top, PilotSpace.xl)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedFooter {
                Button(ScanText.done) { dismiss() }
                    .buttonStyle(.pilotKey)
                    .disabled(nameIsBlank)
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .onChange(of: draft) { _, changed in
            onUpdate(ScanItemEditor.cleaned(changed, fallbackName: item.name))
        }
        .onChange(of: draft.name) { _, name in
            // Suggestions belong to the name they were asked for.
            if case .loaded(_, let asked) = options, asked != ScanEditSteps.trimmed(name) {
                options = .idle
            }
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .pilotSheet()
    }

    // MARK: Rows

    /// The crop (or tile) beside the name field, both 52 tall.
    private var nameRow: some View {
        HStack(spacing: PilotSpace.m) {
            ScanItemMedia(name: item.name, category: draft.foodCategory, crop: crop)
                .frame(width: ScanEditorField.height, height: ScanEditorField.height)
            ScanEditorField(title: ScanText.nameLabel, prompt: ScanText.namePlaceholder, text: $draft.name)
                .focused($focus, equals: .name)
                .submitLabel(.next)
                .onSubmit { focus = .type }
        }
    }

    private var typeField: some View {
        ScanEditorField(title: ScanText.typeLabel, prompt: ScanText.typePlaceholder,
                        text: Binding(get: { draft.variety ?? "" }, set: { draft.variety = $0 }))
            .focused($focus, equals: .type)
            .submitLabel(.next)
            .onSubmit { focus = .brand }
    }

    private var brandField: some View {
        ScanEditorField(title: ScanText.brandLabel, prompt: ScanText.brandPlaceholder,
                        text: Binding(get: { draft.brand ?? "" }, set: { draft.brand = $0 }))
            .textInputAutocapitalization(.words)
            .focused($focus, equals: .brand)
            .submitLabel(.next)
            .onSubmit { focus = .unit }
    }

    /// A type chip: the type, and its category and place when the item has none yet.
    private func pick(_ option: ItemVarietyOption) {
        draft.variety = option.name
        if FoodCategory(rawValue: draft.category) == nil, option.foodCategory != .other {
            draft.category = option.foodCategory.rawValue
        }
        if StorageLocation(rawValue: draft.location) == nil {
            draft.location = option.storage.rawValue
        }
    }

    /// Common types and brands for this name, from the AI (or the demo's built-in answers), off main.
    private func loadOptions() {
        let name = ScanEditSteps.trimmed(draft.name)
        guard !name.isEmpty, options != .loading else { return }
        options = .loading
        let prefs = ShoppingPrefs.current()
        Task { @MainActor in
            let found = await Task.detached(priority: .userInitiated) { () -> ItemOptions? in
                try? await KitchenAI.make().itemOptions(for: name, shopping: prefs)
            }.value
            options = found.map { .loaded($0, for: name) } ?? .failed
        }
    }

    @ViewBuilder private var amountRow: some View {
        if stacked {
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
            label: ScanText.amountLabel,
            value: Quantity.format(draft.quantity, unit: ""),
            spokenValue: Quantity.format(draft.quantity, unit: ScanEditSteps.trimmed(draft.unit)),
            canLess: draft.quantity > 0.25,
            canMore: draft.quantity < 999,
            less: { draft.quantity = ScanEditSteps.amount(draft.quantity, up: false) },
            more: { draft.quantity = ScanEditSteps.amount(draft.quantity, up: true) }
        )
    }

    private var unitField: some View {
        ScanEditorField(title: ScanText.unitLabel, prompt: ScanText.unitPlaceholder, text: $draft.unit)
            .focused($focus, equals: .unit)
            .submitLabel(.done)
            .onSubmit { focus = nil }
    }

    private var daysStepper: some View {
        ScanEditorStepper(
            label: ScanText.goodForLabel,
            value: ScanText.goodFor(days: draft.shelfLifeDays),
            spokenValue: ScanText.goodFor(days: draft.shelfLifeDays),
            canLess: draft.shelfLifeDays > 0,
            canMore: draft.shelfLifeDays < 999,
            less: { draft.shelfLifeDays = ScanEditSteps.days(draft.shelfLifeDays, up: false) },
            more: { draft.shelfLifeDays = ScanEditSteps.days(draft.shelfLifeDays, up: true) }
        )
    }

    /// Single select, like the item editor's category chips (6.3).
    private var categoryChips: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(FoodCategory.allCases) { category in
                PilotChip(category.label, isOn: draft.foodCategory == category) {
                    draft.category = category.rawValue
                }
            }
        }
    }

    // MARK: Helpers

    /// The name and unit trimmed; a blank name keeps `fallbackName`, so a row never loses its name.
    static func cleaned(_ item: ScannedItem, fallbackName: String) -> ScannedItem {
        var out = item
        out.name = ScanEditSteps.name(item.name, fallback: fallbackName)
        out.unit = ScanEditSteps.trimmed(item.unit)
        out.brand = item.brand.map { ScanEditSteps.trimmed($0) }
        out.variety = item.variety.map { ScanEditSteps.trimmed($0) }
        return out
    }
}

// MARK: - Types and brands (CEO round, package SCAN)

/// Where the editor's suggestions are.
enum ScanOptionsState: Equatable {
    case idle
    case loading
    case loaded(ItemOptions, for: String)
    case failed
}

/// "Show common types and brands", then the type chips and the brand chips (single select each, the chosen one
/// on). The demo's answers say they are samples.
private struct ScanItemOptionsView: View {
    let state: ScanOptionsState
    let name: String
    let variety: String
    let brand: String
    let onLoad: () -> Void
    let onVariety: (ItemVarietyOption) -> Void
    let onBrand: (String) -> Void

    var body: some View {
        switch state {
        case .idle:
            Button {
                onLoad()
            } label: {
                Label {
                    Text(ScanText.showOptions)
                } icon: {
                    PilotSymbol(.search)
                }
            }
            .buttonStyle(.pilotQuiet(.small))
            .padding(.leading, -ScanMetrics.quietInset)
            .disabled(name.isEmpty)
        case .loading:
            HStack(spacing: PilotSpace.s) {
                ProgressView().tint(PilotColor.ink2)
                Text(ScanText.loadingOptions)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
            }
            .frame(minHeight: PilotLayout.minTarget)
            .accessibilityElement(children: .combine)
        case .failed:
            VStack(alignment: .leading, spacing: 0) {
                Text(ScanText.optionsFailed)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                Button(ScanText.tryAgain, action: onLoad)
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.leading, -ScanMetrics.quietInset)
            }
        case .loaded(let options, _):
            loaded(options)
        }
    }

    @ViewBuilder private func loaded(_ options: ItemOptions) -> some View {
        VStack(alignment: .leading, spacing: PilotSpace.m) {
            if options.varieties.isEmpty && options.brands.isEmpty {
                Text(ScanText.noOptions)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
            }
            if !options.varieties.isEmpty {
                ScanEditorSection(label: ScanText.typeLabel, labelIsSpoken: true) {
                    PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                        ForEach(options.varieties) { option in
                            PilotChip(option.name, isOn: option.name == variety) { onVariety(option) }
                        }
                    }
                }
            }
            if !options.brands.isEmpty {
                ScanEditorSection(label: ScanText.brandLabel, labelIsSpoken: true) {
                    PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                        ForEach(options.brands) { option in
                            PilotChip(option.name, isOn: option.name == brand) { onBrand(option.name) }
                        }
                    }
                }
            }
            if options.isSample {
                Text(ScanText.optionsSample)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Pieces (from tokens, as 6.3 describes them; V0 has no field or stepper)
// Internal, not private: the kitchen's item editor (PantryItemEditor, 6.3) uses the same section, field and stepper.

/// A label (600 15/20, ink) and its control 8 below. The name, amount and "Good for" controls carry the label
/// themselves, so VoiceOver hears it once; "Category" is read as a header over its chips.
struct ScanEditorSection<Content: View>: View {
    let label: String
    let labelIsSpoken: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            Text(label)
                .pilotText(.metaStrong)
                .foregroundStyle(PilotColor.ink)
                .accessibilityHidden(!labelIsSpoken)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 6.3's field: surface, 52 tall, radius 16, padding 0 14, body 17/24 in ink, the prompt in ink 2.
struct ScanEditorField: View {
    let title: String
    let prompt: String
    @Binding var text: String

    static let height: CGFloat = 52

    var body: some View {
        TextField(title, text: $text, prompt: Text(prompt).foregroundStyle(PilotColor.ink2))
            .pilotText(.body)
            .foregroundStyle(PilotColor.ink)
            .tint(PilotColor.ink)
            .textInputAutocapitalization(.sentences)
            .padding(.horizontal, PilotSpace.s14)
            .frame(maxWidth: .infinity, minHeight: ScanEditorField.height, alignment: .leading)
            .background(PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface))
    }
}

/// 6.3's stepper: minus, the value (600 17/22, tabular, at least 44 wide, centred), plus. One adjustable element for
/// VoiceOver ("Amount, 2 lb"). A button at its end dims to 40%, as a disabled chip does. One selection haptic a step.
struct ScanEditorStepper: View {
    let label: String
    let value: String
    let spokenValue: String
    let canLess: Bool
    let canMore: Bool
    let less: () -> Void
    let more: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var motion: Animation? {
        PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    var body: some View {
        HStack(spacing: 0) {
            PilotIconButton(.minus, label: ScanText.less) { step(less) }
                .disabled(!canLess)
                .opacity(canLess ? 1 : 0.4)
            Text(value)
                .pilotText(.label)
                .monospacedDigit()
                .foregroundStyle(PilotColor.ink)
                .lineLimit(1)
                .contentTransition(.numericText())
                .frame(minWidth: PilotLayout.minTarget)
            PilotIconButton(.plusLarge, label: ScanText.more) { step(more) }
                .disabled(!canMore)
                .opacity(canMore ? 1 : 0.4)
        }
        .sensoryFeedback(trigger: value) { _, _ in Effects.feedback(.selection) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(spokenValue))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                if canMore { step(more) }
            case .decrement:
                if canLess { step(less) }
            @unknown default:
                break
            }
        }
    }

    private func step(_ change: () -> Void) {
        withAnimation(motion) { change() }
    }
}
