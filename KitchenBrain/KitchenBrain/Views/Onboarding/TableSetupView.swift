// TableSetupView.swift
// Kitchen Brain, direction "Pilot": 03 "Who's at the table?" (screens spec 2.2), as step 1 of the first run and as the
// household editor's root (11.2). Package V4.
//
//     TableSetupView(household: $household, mode: .firstRun(onSkip: finish, onContinue: { go(.diet) }))
//     TableSetupView(household: $household, mode: .editor(onClose: close, onNext: { showsDiet = true }))
//
// It changes the household it is handed, a local copy that its owner saves once (PERF-07). Tapping a resting card makes
// it ask "How old is <name>?" with the six life stages; one card asks at a time, and it settles back when another card,
// Add someone or the key is tapped. While the cook is still called "Me", their card opens "What should I call you?"
// instead. A long press offers Rename and Remove from the table (never for the cook, so the last person stays: KB-03).

import SwiftUI
import UIKit

struct TableSetupView: View {
    enum Mode {
        /// Step 1 of 3: the flow bar with Skip, "Everyone you cook for.", Continue.
        case firstRun(onSkip: () -> Void, onContinue: () -> Void)
        /// The household editor's root: back to Settings, "Tap someone to change their age.", "Who eats what".
        case editor(onClose: () -> Void, onNext: () -> Void)
    }

    @Binding var household: Household
    let mode: Mode

    @State private var asking: UUID?
    @State private var tints: [UUID: PersonTint]
    @State private var alert: TableAlert?
    @State private var showsAlert = false
    @State private var draft = ""
    @State private var scrollToAdd = 0
    /// Yolk: the person whose name tag was tapped (their menu is up).
    @State private var menuFor: UUID?
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let addAnchor = "table.addSomeone"

    /// `asking`: the card that asks when the screen opens (the 03 shot: Dad). Nobody asks by default.
    init(household: Binding<Household>, mode: Mode, asking: UUID? = nil) {
        _household = household
        self.mode = mode
        _asking = State(initialValue: asking)
        // Read only here: an initializer can run many times. `.onAppear` saves a new person's colour, once.
        let ids = household.wrappedValue.members.map(\.id)
        _tints = State(initialValue: PersonTints.peek(ids, cook: ids.first))
    }

    var body: some View {
        if KBDesign.isYolk {
            yolkBody
        } else {
            pilotBody
        }
    }

    private var pilotBody: some View {
        ScrollViewReader { proxy in
            SetupPage(bar: bar, key: keyTitle, onKey: next) {
                VStack(alignment: .leading, spacing: 0) {
                    SetupHeading(title: SetupText.tableTitle, subtitle: subtitle)
                    grid
                        .padding(.top, PilotSpace.xl)
                    PilotChip(SetupText.addSomeone, kind: .addLarge) { startAdd() }
                        .padding(.top, PilotSpace.l)
                        .padding(.horizontal, PilotLayout.margin)
                        .id(Self.addAnchor)
                }
            }
            .onChange(of: scrollToAdd) { _, _ in
                withAnimation(cardMotion) { proxy.scrollTo(Self.addAnchor, anchor: .bottom) }
            }
        }
        .alert(alertTitle, isPresented: $showsAlert) {
            alertActions
        } message: {
            if isAdding { Text(SetupText.addMessage) }
        }
        .onAppear {
            let fresh = SetupRules.tints(household)
            if fresh != tints { tints = fresh }
        }
        .onChange(of: household.members.map(\.id)) { _, _ in
            let fresh = SetupRules.tints(household)
            if fresh != tints { tints = fresh }
        }
    }

    // MARK: Yolk (design/c-yolk 03, kbweb js/screens/setup.js yolkTableStep)

    /// Compact rows, one per person: their name tag in their food colour, and an inline Kid / Teen / Adult / 65+
    /// segment (the Kid slot shows Baby or Toddler for someone that young), a hair line under each row. A tap on a
    /// name offers Rename (or "Add your name" for the cook still called "Me"), A baby, A toddler and Remove. Then the
    /// small secondary key "Add someone".
    private var yolkBody: some View {
        ScrollViewReader { proxy in
            SetupPage(bar: bar, key: yolkKeyTitle, onKey: next) {
                VStack(alignment: .leading, spacing: 0) {
                    SetupHeading(title: SetupText.tableTitle, subtitle: yolkSubtitle)
                    VStack(spacing: 0) {
                        ForEach(household.members) { member in
                            YolkTableRow(member: member,
                                         isCook: member.id == household.members.first?.id,
                                         tint: tints[member.id] ?? .honey,
                                         onName: { menuFor = member.id },
                                         onStage: { stage in SetupRules.setStage(stage, of: member.id, in: &household) })
                                .transition(.opacity)
                        }
                    }
                    .padding(.top, PilotSpace.l)
                    .padding(.horizontal, PilotLayout.margin)
                    Button(SetupText.addSomeone) { startAdd() }
                        .buttonStyle(YolkSmallSecondaryStyle())
                        .padding(.top, PilotSpace.margin)
                        .padding(.horizontal, PilotLayout.margin)
                        .id(Self.addAnchor)
                }
            }
            .onChange(of: scrollToAdd) { _, _ in
                withAnimation(cardMotion) { proxy.scrollTo(Self.addAnchor, anchor: .bottom) }
            }
        }
        .alert(alertTitle, isPresented: $showsAlert) {
            alertActions
        } message: {
            if isAdding { Text(SetupText.addMessage) }
        }
        .confirmationDialog(menuTitle, isPresented: menuShown, titleVisibility: .visible) {
            yolkMenu
        } message: {
            Text(menuMessage)
        }
        .onAppear {
            let fresh = SetupRules.tints(household)
            if fresh != tints { tints = fresh }
        }
        .onChange(of: household.members.map(\.id)) { _, _ in
            let fresh = SetupRules.tints(household)
            if fresh != tints { tints = fresh }
        }
    }

    private var yolkSubtitle: String {
        switch mode {
        case .firstRun: return SetupText.yolkTableSubtitle
        case .editor: return SetupText.yolkTableEditSubtitle
        }
    }

    private var yolkKeyTitle: String {
        switch mode {
        case .firstRun: return SetupText.yolkTableKey
        case .editor: return SetupText.dietKey
        }
    }

    private var menuMember: HouseholdMember? {
        guard let menuFor else { return nil }
        return household.members.first { $0.id == menuFor }
    }

    private var menuShown: Binding<Bool> {
        Binding(get: { menuFor != nil }, set: { if !$0 { menuFor = nil } })
    }

    private var menuTitle: Text {
        Text(menuMember.map { SetupText.yolkDisplayName($0.name) } ?? "")
    }

    private var menuMessage: String {
        guard let member = menuMember else { return "" }
        return SetupRules.detail(for: member, isCook: member.id == household.members.first?.id)
    }

    /// The name tag's menu (setup.js personMenu): rename, the two youngest stages, remove.
    @ViewBuilder private var yolkMenu: some View {
        if let member = menuMember {
            let isCook = member.id == household.members.first?.id
            let unnamed = isCook && SetupRules.isUnnamedCook(member.name)
            Button(unnamed ? SetupText.addYourName : SetupText.rename) {
                startRename(member, isCook: isCook)
            }
            if member.stage != .baby {
                Button(SetupText.yolkBabyChoice) { SetupRules.setStage(.baby, of: member.id, in: &household) }
            }
            if member.stage != .toddler {
                Button(SetupText.yolkToddlerChoice) { SetupRules.setStage(.toddler, of: member.id, in: &household) }
            }
            if SetupRules.canRemove(member.id, from: household) {
                Button(SetupText.remove, role: .destructive) { remove(member.id) }
            }
            Button(SetupText.cancel, role: .cancel) {}
        }
    }

    // MARK: Mode

    private var bar: PilotNavVariant {
        switch mode {
        case .firstRun(let onSkip, _): return .flow(step: 1, of: FirstRunFlow.stepCount, onSkip: onSkip)
        case .editor(let onClose, _): return .back(SetupText.settingsBack, middle: nil, onBack: onClose)
        }
    }

    private var subtitle: String {
        switch mode {
        case .firstRun: return SetupText.tableSubtitle
        case .editor: return SetupText.tableEditSubtitle
        }
    }

    private var keyTitle: String {
        switch mode {
        case .firstRun: return SetupText.continueKey
        case .editor: return SetupText.dietKey
        }
    }

    /// The asking card grows on `select` with full motion, in 150 ms under Reduce Motion, at once with Effects off.
    private var cardMotion: Animation? {
        PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    // MARK: The grid

    private var grid: some View {
        let members = household.members
        let cookID = members.first?.id
        return TableGridLayout(columns: typeSize.isAccessibilitySize ? 1 : 2, spacing: PilotLayout.gridGap) {
            ForEach(members) { member in
                TableCard(member: member,
                          isCook: member.id == cookID,
                          tint: tints[member.id] ?? .honey,
                          isAsking: member.id == asking,
                          canRemove: SetupRules.canRemove(member.id, from: household),
                          onTap: { tap(member, isCook: member.id == cookID) },
                          onStage: { stage in SetupRules.setStage(stage, of: member.id, in: &household) },
                          onRename: { startRename(member, isCook: member.id == cookID) },
                          onRemove: { remove(member.id) })
                    .layoutValue(key: TableCardWide.self, value: member.id == asking)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    // MARK: Actions

    private func tap(_ member: HouseholdMember, isCook: Bool) {
        if isCook && SetupRules.isUnnamedCook(member.name) {
            present(.cookName(member.id), draft: "")
            return
        }
        guard asking != member.id else { return }
        withAnimation(cardMotion) { asking = member.id }
    }

    private func startAdd() {
        if asking != nil {
            withAnimation(cardMotion) { asking = nil }
        }
        present(.add, draft: "")
    }

    private func startRename(_ member: HouseholdMember, isCook: Bool) {
        if isCook && SetupRules.isUnnamedCook(member.name) {
            present(.cookName(member.id), draft: "")
        } else {
            present(.rename(member.id, member.name), draft: member.name)
        }
    }

    private func present(_ kind: TableAlert, draft text: String) {
        alert = kind
        draft = text
        showsAlert = true
    }

    /// The new person (an adult) is added at the end and asks at once; the page scrolls so their card and Add someone
    /// are in view, and VoiceOver hears the question.
    private func finishAdd() {
        var next = household
        let id = SetupRules.add(named: draft, to: &next)
        let nextTints = SetupRules.tints(next)
        withAnimation(cardMotion) {
            tints = nextTints
            household = next
            asking = id
        }
        let question = SetupText.question(next.members.last?.name ?? "")
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 80_000_000)
            scrollToAdd += 1
            guard UIAccessibility.isVoiceOverRunning else { return }
            try? await Task.sleep(nanoseconds: 500_000_000)
            UIAccessibility.post(notification: .announcement, argument: question)
        }
    }

    private func finishRename(_ id: UUID) {
        var next = household
        SetupRules.rename(id, to: draft, in: &next)
        guard next != household else { return }
        withAnimation(cardMotion) { household = next }
    }

    private func remove(_ id: UUID) {
        var next = household
        guard SetupRules.remove(id, from: &next) else { return }
        let nextTints = SetupRules.tints(next)
        withAnimation(cardMotion) {
            tints = nextTints
            household = next
            if asking == id { asking = nil }
        }
    }

    /// Continue (or "Who eats what"): the asking card settles back first.
    private func next() {
        asking = nil
        switch mode {
        case .firstRun(_, let onContinue): onContinue()
        case .editor(_, let onNext): onNext()
        }
    }

    // MARK: The alerts (one system alert with a field, screens spec 2.2)

    private var isAdding: Bool {
        if case .add? = alert { return true }
        return false
    }

    private var alertTitle: Text {
        switch alert {
        case .add?: return Text(SetupText.addTitle)
        case .cookName?: return Text(SetupText.cookNameTitle)
        case .rename(_, let name)?: return Text(SetupText.renameTitle(name))
        case nil: return Text(verbatim: "")
        }
    }

    @ViewBuilder private var alertActions: some View {
        switch alert {
        case .add?:
            TextField(SetupText.namePlaceholder, text: $draft)
                .textInputAutocapitalization(.words)
            Button(SetupText.cancel, role: .cancel) {}
            Button(SetupText.addButton) { finishAdd() }
        case .cookName(let id)?:
            TextField(SetupText.cookNamePlaceholder, text: $draft)
                .textInputAutocapitalization(.words)
            Button(SetupText.notNow, role: .cancel) {}
            Button(SetupText.save) { finishRename(id) }
        case .rename(let id, _)?:
            TextField(SetupText.namePlaceholder, text: $draft)
                .textInputAutocapitalization(.words)
            Button(SetupText.cancel, role: .cancel) {}
            Button(SetupText.save) { finishRename(id) }
        case nil:
            Button(SetupText.cancel, role: .cancel) {}
        }
    }
}

/// Which of 03's alerts is up. The rename title keeps the name the alert opened with.
private enum TableAlert: Equatable {
    case add
    case cookName(UUID)
    case rename(UUID, String)
}

// MARK: - The person card

/// 03's person card, drawn with PersonCard's tokens (design-system 3.4) so that it can stretch to its row's height and
/// grow into the asking card in place. Rest: min height 92, padding 16 (32 on the trailing side, the chevron's column),
/// radius 16, the person's tint; the name in head and the detail 4 below in meta, both in the tint's deep colour; the
/// chevron at top 20, trailing 12; one Button, with a black 6% wash while pressed. Asking: the detail becomes the
/// question, the chevron goes, and the life-stage chips (on the tint) come in 12 below; a container whose chips are
/// the buttons, the name its header.
private struct TableCard: View {
    let member: HouseholdMember
    let isCook: Bool
    let tint: PersonTint
    let isAsking: Bool
    let canRemove: Bool
    let onTap: () -> Void
    let onStage: (LifeStage) -> Void
    let onRename: () -> Void
    let onRemove: () -> Void

    /// PersonCard's resting height (design-system 3.4): 16 + a 60 pt body + 16.
    private static let restingHeight: CGFloat = 92

    var body: some View {
        content
            .frame(maxWidth: .infinity, minHeight: isAsking ? nil : Self.restingHeight - 2 * PilotSpace.l,
                   maxHeight: .infinity, alignment: .topLeading)
            .padding(PilotSpace.l)
            .padding(.trailing, isAsking ? 0 : PilotSpace.l)
            .foregroundStyle(tint.deep)
            .background(PilotRadius.shape(PilotRadius.card).fill(tint.tint))
            .overlay {
                if !isAsking {
                    restButton.transition(.opacity)
                }
            }
            .contentShape(.contextMenuPreview, PilotRadius.shape(PilotRadius.card))
            .contextMenu { menu }
    }

    /// The name, the detail or question, and the chips while asking. Hidden from VoiceOver at rest, where the button
    /// reads the card.
    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(member.name)
                .pilotText(.head)
                .accessibilityAddTraits(.isHeader)
                .accessibilityActions { actions }
            Text(isAsking ? SetupText.question(member.name) : SetupRules.detail(for: member, isCook: isCook))
                .pilotText(.meta)
                .padding(.top, PilotSpace.xs)
            if isAsking {
                stageChips
                    .padding(.top, PilotSpace.m)
                    .transition(.opacity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityHidden(!isAsking)
    }

    private var stageChips: some View {
        PilotFlowLayout {
            ForEach(SetupRules.stageOrder) { stage in
                PilotChip(stage.label, isOn: member.stage == stage, onTint: true) { onStage(stage) }
            }
        }
    }

    /// The resting card's button: the whole card, with the chevron in its corner.
    private var restButton: some View {
        let spoken = SetupRules.spoken(for: member, isCook: isCook)
        return Button(action: onTap) {
            PilotSymbol(.chevronForward)
                .foregroundStyle(tint.deep)
                .padding(.top, PilotSpace.margin)
                .padding(.trailing, PilotSpace.m)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .buttonStyle(TintPressStyle())
        .accessibilityLabel(Text(spoken.label))
        .accessibilityHint(Text(spoken.hint))
        .accessibilityActions { actions }
    }

    @ViewBuilder private var actions: some View {
        Button(SetupText.rename, action: onRename)
        if canRemove {
            Button(SetupText.remove, action: onRemove)
        }
    }

    @ViewBuilder private var menu: some View {
        Button(action: onRename) {
            Label(SetupText.rename, systemImage: PilotIcon.pencil.name)
        }
        if canRemove {
            Button(role: .destructive, action: onRemove) {
                Label(SetupText.remove, systemImage: PilotIcon.delete.name)
            }
        }
    }
}

// MARK: - The grid layout

/// Marks 03's asking card for TableGridLayout.
private struct TableCardWide: LayoutValueKey {
    static let defaultValue = false
}

/// 03's grid (screens spec 2.2, design-system 3.4): two columns `spacing` apart, in household order
/// (`SetupRules.rows`). The asking card has a row of its own at full width; two resting cards share a row and the
/// taller one's height; a resting card alone stays half width, leading. One column at accessibility sizes. Every card
/// is a direct child with its own identity, so when someone else asks the cards move and grow instead of being rebuilt.
private struct TableGridLayout: Layout {
    var columns: Int
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = Self.width(proposal, subviews: subviews, spacing: spacing)
        let frames = Self.frames(subviews, width: width, columns: columns, spacing: spacing)
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = Self.frames(subviews, width: bounds.width, columns: columns, spacing: spacing)
        for (index, frame) in frames.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                                  anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private static func width(_ proposal: ProposedViewSize, subviews: Subviews, spacing: CGFloat) -> CGFloat {
        if let width = proposal.width, width.isFinite { return width }
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return widest * 2 + spacing
    }

    private static func frames(_ subviews: Subviews, width: CGFloat, columns: Int, spacing: CGFloat) -> [CGRect] {
        let asking = subviews.firstIndex { $0[TableCardWide.self] }
        let rows = SetupRules.rows(count: subviews.count, asking: asking, columns: columns)
        let half = columns > 1 ? max(0, (width - spacing) / 2) : width
        var frames = Array(repeating: CGRect.zero, count: subviews.count)
        var y: CGFloat = 0
        for (number, row) in rows.enumerated() {
            if number > 0 { y += spacing }
            let wide = columns <= 1 || (row.count == 1 && row.first == asking)
            let cellWidth = wide ? width : half
            let height = row.map { subviews[$0].sizeThatFits(ProposedViewSize(width: cellWidth, height: nil)).height }
                .max() ?? 0
            for (column, index) in row.enumerated() {
                frames[index] = CGRect(x: CGFloat(column) * (half + spacing), y: y, width: cellWidth, height: height)
            }
            y += height
        }
        return frames
    }
}

// MARK: - Yolk's person row

/// One person on Yolk's 03 (yolk.css .yk-person-row): at least 76 tall, a hair line under it; the name tag (large,
/// at most 40% of the row, the name cut with an ellipsis) leading, the life-stage segment trailing. The cook still
/// called "Me" shows as "You".
private struct YolkTableRow: View {
    let member: HouseholdMember
    let isCook: Bool
    let tint: PersonTint
    let onName: () -> Void
    let onStage: (LifeStage) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PilotSpace.m))
            : AnyLayout(HStackLayout(alignment: .center, spacing: PilotSpace.m))
        layout {
            Button(action: onName) {
                YolkNameTag(name: SetupText.yolkDisplayName(member.name), tint: tint, size: .large)
            }
            .buttonStyle(TintPressStyle(shape: AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous))))
            .accessibilityLabel(Text(SetupText.yolkDisplayName(member.name)))
            .accessibilityHint(Text(SetupText.yolkNameHint))
            .layoutPriority(0)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            YolkSegments(items: SetupText.yolkStages(for: member.stage), selected: member.stage,
                         title: { $0.label },
                         accessibilityLabel: SetupText.question(SetupText.yolkDisplayName(member.name)),
                         onPick: onStage)
                .fixedSize()
                .layoutPriority(1)
        }
        .padding(.vertical, PilotSpace.m)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle().fill(PilotColor.hair).frame(height: PilotLine.hairline).accessibilityHidden(true)
        }
    }
}
