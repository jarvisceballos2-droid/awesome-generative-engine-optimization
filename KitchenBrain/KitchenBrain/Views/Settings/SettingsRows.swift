// SettingsRows.swift
// Kitchen Brain, direction "Pilot": the small pieces Settings and "Check my kitchen brain" share (package V6).
// Views/Pilot has no equivalent of these, so they are built from the Pilot tokens only: a switch row in the frame of
// EffectsRow (screens spec 11.1), a value row whose value may wrap (11.1 and 11.4 "value rows wrap"), a row whose
// control is a text field under its title, the 52 pt text field (the search field's look) and a meta line.
//
// Every row of a Settings list carries the 1 pt hair line along its top (design-system 1.1: "top of a list row"), the
// switch rows too, so a section reads as one list: switches, value rows and field rows alike. Headers, chips, the
// people row and notes have none.

import SwiftUI

/// The 1 pt `hair` line along the top of a list row (design-system 1.1, 1.11). It fills the width it is given.
/// Yolk: the first row of a section has none (kbweb 08-settings: lines only between rows), see `settingsLeadRow()`.
struct SettingsHairline: View {
    @Environment(\.settingsLeadRow) private var leadRow

    var body: some View {
        Rectangle()
            .fill(leadRow ? Color.clear : PilotColor.hair)
            .frame(height: PilotLine.hairline)
            .accessibilityHidden(true)
    }
}

private struct SettingsLeadRowKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The row is the first of its section's list (Yolk draws no line above it).
    var settingsLeadRow: Bool {
        get { self[SettingsLeadRowKey.self] }
        set { self[SettingsLeadRowKey.self] = newValue }
    }
}

extension View {
    /// Marks the first row of a Settings section. Yolk then leaves out its top hair line; Pilot keeps every line.
    func settingsLeadRow() -> some View {
        environment(\.settingsLeadRow, KBDesign.isYolk)
    }

    /// The Settings switch: the system switch in ink for Pilot, Yolk's own switch (YolkSwitchStyle) for Yolk.
    @ViewBuilder func settingsSwitchStyle() -> some View {
        if KBDesign.isYolk {
            toggleStyle(YolkSwitchStyle())
        } else {
            tint(PilotColor.ink)
        }
    }

    /// The hair line along the top of a full-width row that draws its own 20 pt margins (the switch rows and
    /// `EffectsRow`), from margin to margin like the value rows' lines.
    func settingsRowLine() -> some View {
        overlay(alignment: .top) {
            SettingsHairline().padding(.horizontal, PilotLayout.margin)
        }
    }
}

/// A switch row in the frame of `EffectsRow` (design-system 3.24): the title, an optional meta line (also the
/// VoiceOver hint) and an ink Toggle; the margin at the sides, 12 above and below, 64 tall at least, and the hair line
/// along its top.
struct SettingsToggleRow: View {
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).pilotText(.label).foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityHidden(true)
                }
            }
        }
        .settingsSwitchStyle()
        .padding(.horizontal, PilotLayout.margin)
        .padding(.vertical, 12)
        .frame(minHeight: 64)
        .settingsRowLine()
        .accessibilityHint(Text(detail ?? ""))
    }
}

/// A list row whose control is a text field under its title ("Never cook with", "Family tradition"): the hair line,
/// the title (600 17/22) 12 below it, then `content` 12 below the title (the field, then any notes), and 12 under the
/// last line. The title is hidden from VoiceOver because the field carries it as its label. It adds the margins.
struct SettingsFieldRow<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).pilotText(.label).foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(.top, PilotSpace.m)
        }
        .padding(.vertical, PilotSpace.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { SettingsHairline() }
        .padding(.horizontal, PilotLayout.margin)
    }
}

/// The inside of a value row: the title, then the value in ink 2, and a trailing chevron when the row opens
/// something. The value sits beside the title when both fit on one line and under it when they do not, so long values
/// and large text wrap instead of truncating (11.1 "Large type"). The metrics are `PilotValueRow`'s: a 1 pt hair line
/// on top, 44 tall at least, 4 between the value and the chevron. It adds no margins.
struct SettingsRowContent: View {
    let title: String
    let value: String
    var chevron = false
    /// Ink instead of ink 2: an error's words (design-system 3.23, errors are words only, in ink).
    var strongValue = false
    /// 1: one line with a tail ellipsis (Cuisines); nil: as many lines as the value needs.
    var valueLines: Int? = nil

    var body: some View {
        HStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    titleText
                    Spacer(minLength: 8)
                    valueText
                }
                VStack(alignment: .leading, spacing: 2) {
                    titleText
                    valueText
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if chevron {
                PilotSymbol(.chevronForwardSmall).foregroundStyle(PilotColor.ink2)
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: PilotLayout.minTarget, alignment: .leading)
        .overlay(alignment: .top) { SettingsHairline() }
        .contentShape(Rectangle())
    }

    private var titleText: some View {
        Text(title).pilotText(.label).foregroundStyle(PilotColor.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var valueText: some View {
        if !value.isEmpty {
            Text(value).pilotText(.body)
                .foregroundStyle(strongValue ? PilotColor.ink : PilotColor.ink2)
                .lineLimit(valueLines)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// `PilotValueRow` whose value wraps under the title when it does not fit beside it (Weeknights, Cuisines, Weekly
/// budget). The same press (shades to surface), the same reading ("Cuisines, Italian, Mexican"). Place it in the
/// content column.
struct SettingsValueRow: View {
    let title: String
    let value: String
    var valueLines: Int? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SettingsRowContent(title: title, value: value, chevron: true, valueLines: valueLines)
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Rectangle()), rest: PilotColor.canvas, pressed: PilotColor.surface,
                                       outlined: false))
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(value))
    }
}

/// A read-only value row ("Version", "Cookbook", each timing). Place it in the content column.
struct SettingsInfoRow: View {
    let title: String
    let value: String

    var body: some View {
        SettingsRowContent(title: title, value: value)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(value))
    }
}

/// The 52 pt text field (the search field's look, design-system 3.14): surface, radius 16, 14 at the sides, ink
/// words and caret. It grows with large text.
struct SettingsFieldBox<Field: View>: View {
    @ViewBuilder let field: () -> Field

    var body: some View {
        field()
            .pilotText(.body)
            .foregroundStyle(PilotColor.ink)
            .tint(PilotColor.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(KBFieldFace())
    }
}

/// A meta line (regular 15/20): ink 2 for notes, ink for outcomes and warnings. It adds no margins.
struct SettingsNoteLine: View {
    let text: String
    var ink = false

    var body: some View {
        Text(text).pilotText(.meta)
            .foregroundStyle(ink ? PilotColor.ink : PilotColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The look of Settings that differs by design.
enum SettingsLook {
    /// Section heads: 22/28 in Pilot (design-system 1.8); 17/22 700 in Yolk (kbweb 08-settings, .section-title).
    static var head: SectionHeader<EmptyView>.Kind { KBDesign.isYolk ? .label : .head }
}

/// A row that only opens something ("Add food and sample family", "Check my kitchen brain"): `PilotValueRow` in
/// Pilot, as before; in Yolk the Settings value row, so the first row of a section can leave out its line.
struct SettingsLinkRow: View {
    let title: String
    let action: () -> Void

    var body: some View {
        if KBDesign.isYolk {
            SettingsValueRow(title: title, value: "", action: action)
        } else {
            PilotValueRow(title: title, value: "", action: action)
        }
    }
}

/// Yolk's switch (yolk.css .switch): a 51 x 31 track, surface 2 when off; on, the yolk with a 1 pt ink ring inside;
/// a white 27 pt knob with a soft shadow that slides 20 pt. The whole row toggles it, as the system switch does.
struct YolkSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        YolkSwitchBody(configuration: configuration)
    }

    private struct YolkSwitchBody: View {
        let configuration: ToggleStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled
        @AppStorage(Effects.settingKey) private var effectsOn = true
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let on = configuration.isOn
            Button {
                configuration.isOn.toggle()
            } label: {
                HStack(spacing: PilotSpace.m) {
                    configuration.label
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ZStack(alignment: on ? .trailing : .leading) {
                        Capsule()
                            .fill(on ? YolkPalette.yolk : PilotColor.surface2)
                            .overlay { if on { Capsule().strokeBorder(YolkPalette.onYolk, lineWidth: 1) } }
                        Circle()
                            .fill(Color.white)
                            .shadow(color: YolkPalette.shadowInk.opacity(0.15), radius: 4, x: 0, y: 3)
                            .shadow(color: YolkPalette.shadowInk.opacity(0.06), radius: 0.5, x: 0, y: 0)
                            .frame(width: 27, height: 27)
                            .padding(2)
                    }
                    .frame(width: 51, height: 31)
                    .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(PilotMotion.gated(.spring(duration: 0.25, bounce: 0.1), effectsOn: effectsOn,
                                         reduceMotion: reduceMotion), value: on)
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
            }
        }
    }
}
