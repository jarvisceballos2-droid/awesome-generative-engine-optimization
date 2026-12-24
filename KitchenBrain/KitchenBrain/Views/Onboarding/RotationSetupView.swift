// RotationSetupView.swift
// Kitchen Brain, "Sous" round: "What's on repeat at your house?" The first run's step 4 (after the weeknight step,
// before the shops) and a page in Settings. Words in RotationText.swift, the dishes in Models/RotationStaples.swift.
//
//     RotationSetupView(rules: $household.rules, mode: .firstRun(onSkip: finish, onContinue: { go(.shops) }))
//     RotationSetupView(rules: $household.rules, mode: .settings)      // pushed in Settings' NavigationStack
//
// Plain everyday dinners as big photo tiles, two across: a tap picks one (an ink ring and a check), a tap again lets
// it go. Under them, "Spice it up?": one night of the week (or "No thanks") when Sous and the plan suggest something
// new. Both are `HouseRules` fields (`rotation`, `spiceDay`), saved with the household.

import SwiftUI

struct RotationSetupView: View {
    enum Mode {
        /// Step 4 of 5: the flow bar with Skip, then Continue.
        case firstRun(onSkip: () -> Void, onContinue: () -> Void)
        /// Settings: back to Settings, then Done. The binding is the saved household's, so every tap is kept.
        case settings
    }

    @Binding var rules: HouseRules
    let mode: Mode

    @Environment(\.dismiss) private var dismiss
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let columns = [
        GridItem(.flexible(), spacing: PilotLayout.gridGap),
        GridItem(.flexible(), spacing: PilotLayout.gridGap),
    ]

    #if DEBUG
    /// The "setup-rotation-spice" shot: open scrolled to "Spice it up?".
    @MainActor static var shotStartsAtSpice = false
    #endif

    var body: some View {
        ScrollViewReader { proxy in
            page
                .task {
                    #if DEBUG
                    // The grid's photos settle its height after the first frame, so scroll again once they have.
                    guard Self.shotStartsAtSpice else { return }
                    for wait in [150, 600, 1_200] {
                        try? await Task.sleep(for: .milliseconds(wait))
                        proxy.scrollTo(Self.spiceID, anchor: .top)
                    }
                    #endif
                }
        }
    }

    private static let spiceID = "rotation.spice"

    private var page: some View {
        SetupPage(bar: bar, key: key, onKey: onKey) {
            VStack(alignment: .leading, spacing: 0) {
                SetupHeading(title: RotationText.title, subtitle: RotationText.subtitle)
                grid
                    .padding(.top, PilotSpace.xl)
                if let line = RotationText.pickedLine(rules.rotation.count) {
                    Text(line)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.top, PilotSpace.m)
                        .transition(.opacity)
                }
                SectionHeader(RotationText.spiceHead, kind: .head, detail: RotationText.spiceDetail)
                    .padding(.top, PilotSpace.xxl)
                    .id(Self.spiceID)
                dayChips
                    .padding(.top, PilotSpace.m)
                if let day = rules.spiceDayName {
                    Text(RotationText.spiceLine(day))
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.top, PilotSpace.m)
                        .transition(.opacity)
                }
            }
            .animation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion),
                       value: rules.rotation.count)
            .animation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion),
                       value: rules.spiceDay)
        }
    }

    // MARK: Pieces

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: PilotSpace.l) {
            ForEach(RotationStaples.all) { staple in
                RotationTile(staple: staple, isOn: rules.rotation.contains(staple.id)) {
                    toggle(staple)
                }
            }
        }
        .padding(.horizontal, PilotLayout.margin)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(RotationText.gridLabel))
    }

    /// "No thanks" first (the default), then Mon to Sun. Single select.
    private var dayChips: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            PilotChip(RotationText.noThanks, isOn: rules.spiceDay == nil) {
                rules.spiceDay = nil
            }
            ForEach(RotationText.dayChoices, id: \.weekday) { day in
                PilotChip(day.label, isOn: rules.spiceDay == day.weekday) {
                    rules.spiceDay = rules.spiceDay == day.weekday ? nil : day.weekday
                }
                .accessibilityLabel(Text(HouseRules.weekdayName(day.weekday)))
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    private func toggle(_ staple: RotationStaple) {
        Effects.play(.selection)
        if let index = rules.rotation.firstIndex(of: staple.id) {
            rules.rotation.remove(at: index)
        } else {
            rules.rotation.append(staple.id)
        }
    }

    // MARK: Mode

    private var bar: PilotNavVariant {
        switch mode {
        case .firstRun(let onSkip, _):
            return .flow(step: 4, of: FirstRunFlow.stepCount, onSkip: onSkip)
        case .settings:
            return .back(RotationText.settingsBack, middle: RotationText.settingsTitle, onBack: { dismiss() })
        }
    }

    private var key: String {
        switch mode {
        case .firstRun: return RotationText.continueKey
        case .settings: return RotationText.doneKey
        }
    }

    private func onKey() {
        switch mode {
        case .firstRun(_, let onContinue): onContinue()
        case .settings: dismiss()
        }
    }
}

// MARK: - The tile

/// One everyday dinner: its photo (or its Pilot dish tile when there is none), 4:3 with the card radius, and its name
/// under it in label type. Picked: a 2 pt ink ring 3 pt outside the picture and a 28 pt ink disc with a white check
/// on its top-trailing corner. The whole tile is one button, at least 44 pt tall.
private struct RotationTile: View {
    let staple: RotationStaple
    let isOn: Bool
    let action: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: PilotSpace.s) {
                picture
                    .aspectRatio(4.0 / 3.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(PilotRadius.shape(PilotRadius.card))
                    .overlay {
                        PilotRadius.shape(PilotRadius.card)
                            .strokeBorder(PilotColor.hair, lineWidth: PilotLine.hairline)
                            .opacity(isOn ? 0 : 1)
                    }
                    .padding(3)
                    .overlay {
                        PilotRadius.shape(PilotRadius.card + 3)
                            .strokeBorder(PilotColor.ink, lineWidth: PilotLine.ring)
                            .opacity(isOn ? 1 : 0)
                    }
                    .overlay(alignment: .topTrailing) {
                        check
                            .padding(PilotSpace.s14)
                            .opacity(isOn ? 1 : 0)
                            .scaleEffect(isOn ? 1 : 0.6)
                    }
                Text(staple.label)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 3)
            }
            .contentShape(Rectangle())
            .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion),
                       value: isOn)
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(staple.label))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(Text(isOn ? RotationText.pickedHint : RotationText.unpickedHint))
    }

    @ViewBuilder private var picture: some View {
        let title = staple.cookbookTitles.first ?? staple.label
        let motif = DishMotif.forDish(title: title)
        if let name = staple.photo, DishPhotos.photoAssets.contains(name) {
            Color.clear
                .overlay { DishPhotoFill(source: .asset(name), placeholder: motif.tint.background) }
                .accessibilityIgnoresInvertColors()
        } else if let name = WebPhotos.asset(for: title) {
            DishMediaView(.named(name, motif: motif), cornerRadius: 0)
        } else {
            DishTile(motif, tint: motif.tint, cornerRadius: 0)
        }
    }

    private var check: some View {
        ZStack {
            Circle().fill(PilotColor.ink)
            Circle().strokeBorder(PilotColor.canvas, lineWidth: 2)
            PilotSymbol(.check)
                .foregroundStyle(PilotColor.onInk)
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}
