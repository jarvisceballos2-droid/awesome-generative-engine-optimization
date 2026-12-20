// SettingsDesignSection.swift
// Kitchen Brain, Yolk round: Settings → "Design". Two cards side by side, Yolk and Pilot, each with its icon, its name
// and one line. The selected card wears the design's own selected treatment (`.pilotSelected`). A tap writes
// `kb.design` through `KBDesign.set`, and the whole app re-renders in the other design at once (KBDesignRoot); the
// tab and this sheet come back where they were. The app icon on the home screen stays Yolk.

import SwiftUI

struct SettingsDesignSection: View {
    @AppStorage(KBDesign.defaultsKey) private var saved = KBDesign.yolk.rawValue

    static let head = "Design"
    static let note = "Changes the whole app right away. Your kitchen, people and votes stay as they are."

    var body: some View {
        let current = KBDesign.current
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(Self.head, kind: SettingsLook.head)
            HStack(alignment: .top, spacing: PilotSpace.m) {
                ForEach(KBDesign.allCases) { design in
                    SettingsDesignCard(design: design, isSelected: design == current) {
                        guard design != KBDesign.current else { return }
                        KBDesign.set(design)
                    }
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.m)
            SettingsNoteLine(text: Self.note)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.s)
        }
        .id(saved)
    }
}

/// One design: its 48 pt icon, the name (label) and one line (meta). Half the row, 12 inside, the card radius.
private struct SettingsDesignCard: View {
    let design: KBDesign
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image("design-\(design.rawValue)")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .accessibilityHidden(true)
                Text(design.title)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .padding(.top, 10)
                Text(design.detail)
                    .pilotText(.meta)
                    .foregroundStyle(isSelected && KBDesign.isYolk ? YolkPalette.onYolkDetail : PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(12)
            .overlay(alignment: .topTrailing) {
                if isSelected { SelectionCheck().padding(10) }
            }
        }
        .buttonStyle(SettingsDesignCardStyle(isSelected: isSelected))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(design.title) design. \(design.detail)"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(isSelected ? Text("") : Text("Double-tap to switch the app to \(design.title)."))
    }
}

private struct SettingsDesignCardStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .pilotSelected(isSelected, rest: configuration.isPressed ? PilotColor.surface2 : PilotColor.surface)
            .contentShape(PilotRadius.shape(PilotRadius.card))
    }
}
