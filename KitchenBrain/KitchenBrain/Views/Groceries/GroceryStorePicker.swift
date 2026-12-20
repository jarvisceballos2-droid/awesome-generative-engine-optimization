// GroceryStorePicker.swift
// Kitchen Brain, CEO round, package Groceries: "Where do you shop?" as one block of controls, used by the first-run
// step (ShopsSetupView), Settings → Shopping and the trip's "Change" sheet, so all three look and behave the same.
//
//     GroceryStorePicker(prefs: $prefs, other: $other)                       // edits a copy; the caller saves it
//     .sheet(isPresented: $shows) { GroceryStoresSheet(prefs: prefs, other: other) { newPrefs, newOther in ... } }
//
// The store chips (every `GroceryStore`, the Aventura five first), a free-text "Other stores" field, then the area:
// city and state, and a five-digit ZIP. The sheet edits its own copy and hands it back once, when it closes, so a
// screen watching `ShoppingPrefs` (the trip's price check) runs once, not on every tap.

import SwiftUI

struct GroceryStorePicker: View {
    @Binding var prefs: ShoppingPrefs
    @Binding var other: String

    private enum Field: Hashable { case other, city, zip }
    @FocusState private var focus: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(StoresText.storesHead, kind: .label, detail: StoresText.storesDetail)
            PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                ForEach(GroceryStore.allCases) { store in
                    PilotChip(store.name, isOn: prefs.includes(store)) { prefs.toggle(store) }
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
            if prefs.stores.isEmpty {
                note(StoresText.noneNote).padding(.top, PilotSpace.s)
            }

            fieldTitle(StoresText.otherHead).padding(.top, PilotSpace.xl)
            GroceryPlainField(label: StoresText.otherHead, placeholder: StoresText.otherPlaceholder, text: $other)
                .focused($focus, equals: .other)
                .submitLabel(.done)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.s)
            note(StoresText.otherNote).padding(.top, PilotSpace.s)

            SectionHeader(StoresText.areaHead, kind: .label, detail: StoresText.areaDetail)
                .padding(.top, PilotSpace.xxl)
            HStack(spacing: PilotSpace.s) {
                GroceryPlainField(label: StoresText.cityLabel, placeholder: StoresText.cityPlaceholder, text: $prefs.area,
                                  caption: StoresText.cityLabel)
                    .focused($focus, equals: .city)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.next)
                    .onSubmit { focus = .zip }
                GroceryPlainField(label: StoresText.zipLabel, placeholder: StoresText.zipPlaceholder, text: zipBinding,
                                  caption: StoresText.zipLabel)
                    .focused($focus, equals: .zip)
                    .keyboardType(.numberPad)
                    .frame(width: 112)
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
        }
    }

    /// Digits only, five at most, as the cook types.
    private var zipBinding: Binding<String> {
        Binding(get: { prefs.zip }, set: { prefs.zip = StoresText.cleanZip($0) })
    }

    private func fieldTitle(_ text: String) -> some View {
        Text(text)
            .pilotText(.label)
            .foregroundStyle(PilotColor.ink)
            .accessibilityHidden(true)
            .padding(.horizontal, PilotLayout.margin)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .pilotText(.meta)
            .foregroundStyle(PilotColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
    }
}

/// The 52 pt surface field (radius 16, 14 at the sides, ink words and caret, an ink 2 placeholder), as the add field
/// and Settings draw theirs. It grows with large text.
/// Yolk (kbweb 07-setup-stores): radius 14, 16 at the sides; with `caption`, the field's name sits inside it in
/// 13 pt ink 2 above the words ("City and state", "ZIP").
struct GroceryPlainField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var caption: String? = nil

    var body: some View {
        let yolk = KBDesign.isYolk
        VStack(alignment: .leading, spacing: 2) {
            if yolk, let caption {
                Text(caption)
                    .font(.pilot(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(PilotColor.ink2)
                    .accessibilityHidden(true)
            }
            TextField(label, text: $text, prompt: Text(placeholder).foregroundStyle(PilotColor.ink2))
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .tint(PilotColor.ink)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, yolk ? PilotSpace.l : PilotSpace.s14)
        .padding(.vertical, yolk && caption != nil ? PilotSpace.m : PilotSpace.s14)
        .frame(maxWidth: .infinity, minHeight: yolk ? 56 : 52, alignment: .leading)
        .background(KBFieldFace())
    }
}

/// "Where do you shop?" as a sheet (Settings, the trip): the head with a quiet "Done", then the picker. It edits a
/// copy and hands it back once, when it closes (Done or a swipe down).
struct GroceryStoresSheet: View {
    private let onClose: (ShoppingPrefs, String) -> Void
    @State private var prefs: ShoppingPrefs
    @State private var other: String
    @Environment(\.dismiss) private var dismiss

    init(prefs: ShoppingPrefs, other: String, onClose: @escaping (ShoppingPrefs, String) -> Void) {
        self.onClose = onClose
        _prefs = State(initialValue: prefs)
        _other = State(initialValue: other)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(StoresText.setupTitle, kind: .head, detail: StoresText.setupSubtitle) {
                    Button(StoresText.done) { dismiss() }.buttonStyle(.pilotQuiet())
                }
                GroceryStorePicker(prefs: $prefs, other: $other)
                    .padding(.top, PilotSpace.xl)
            }
            .padding(.top, PilotSpace.xl)
            .padding(.bottom, PilotSpace.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(PilotColor.canvas.ignoresSafeArea())
        .onDisappear { onClose(StoresText.cleaned(prefs), StoresText.cleanOther(other)) }
        .presentationDetents([.large])
        .pilotSheet()
    }
}
