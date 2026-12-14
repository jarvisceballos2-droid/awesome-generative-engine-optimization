// DietSetupView.swift
// Kitchen Brain, direction "Pilot": 04 "Who eats what?" (screens spec 2.3), as step 2 of the first run and as the
// household editor's second page (11.2). Package V4.
//
//     DietSetupView(household: $household, mode: .firstRun(onSkip: finish, onContinue: { go(.weeknights) }))
//     DietSetupView(household: $household, mode: .editor(onBack: { showsDiet = false }, onDone: close))
//
// One person at a time: the pills choose who, and everything under them is that person's eating style, kosher, halal,
// no pork, no beef, what they don't eat and their allergies (the two sheets are in DietSheets.swift). It changes the
// household it is handed, a local copy that its owner saves once (PERF-07). The screen opens on the cook.

import SwiftUI

struct DietSetupView: View {
    enum Mode {
        /// Step 2 of 3: the flow bar with Skip, then Continue.
        case firstRun(onSkip: () -> Void, onContinue: () -> Void)
        /// The household editor's second page: back to "Who's at the table", then Done.
        case editor(onBack: () -> Void, onDone: () -> Void)
    }

    @Binding var household: Household
    let mode: Mode

    @State private var selected: UUID?
    @State private var tints: [UUID: PersonTint]
    /// People whose "More" chip has been opened into "No beef" on this visit.
    @State private var revealedBeef: Set<UUID> = []
    /// Bumped by "Same as <cook>", so the copied answers cross-fade in like another person's.
    @State private var copies = 0
    @State private var sheet: DietSheet?
    @Namespace private var ring
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `selected`: the person the screen opens on when they are at the table (the 04 shot: Lucy); else the cook.
    init(household: Binding<Household>, mode: Mode, selected: UUID? = nil) {
        _household = household
        self.mode = mode
        _selected = State(initialValue: SetupRules.initialSelection(selected, in: household.wrappedValue))
        // Read only here: an initializer can run many times. `.onAppear` saves a new person's colour, once.
        let ids = household.wrappedValue.members.map(\.id)
        _tints = State(initialValue: PersonTints.peek(ids, cook: ids.first))
    }

    var body: some View {
        SetupPage(bar: bar, key: keyTitle, onKey: next) {
            VStack(alignment: .leading, spacing: 0) {
                SetupHeading(title: SetupText.dietTitle)
                pills
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(SetupText.pillsLabel))
                    .padding(.top, PilotSpace.l)
                personForm
                    .padding(.top, PilotSpace.l)
            }
        }
        .sheet(item: $sheet) { which in
            sheetView(which)
        }
        .onAppear {
            let fresh = SetupRules.tints(household)
            if fresh != tints { tints = fresh }
        }
        .onChange(of: household.members.map(\.id)) { _, ids in
            let fresh = SetupRules.tints(household)
            if fresh != tints { tints = fresh }
            if let current = selected, ids.contains(current) { return }
            selected = ids.first
        }
    }

    // MARK: Mode

    private var bar: PilotNavVariant {
        switch mode {
        case .firstRun(let onSkip, _): return .flow(step: 2, of: FirstRunFlow.stepCount, onSkip: onSkip)
        case .editor(let onBack, _): return .back(SetupText.tableBack, middle: nil, onBack: onBack)
        }
    }

    private var keyTitle: String {
        switch mode {
        case .firstRun: return SetupText.continueKey
        case .editor: return SetupText.doneKey
        }
    }

    private func next() {
        switch mode {
        case .firstRun(_, let onContinue): onContinue()
        case .editor(_, let onDone): onDone()
        }
    }

    /// The pill ring rides `select`; the content under it cross-fades in 150 ms (design-system 2.9). With Effects off
    /// the ring jumps and the content swaps at once; under Reduce Motion both are 150 ms fades.
    private var selectMotion: Animation? {
        PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    private var fadeMotion: Animation? {
        PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    // MARK: The person pills

    /// Up to five pills spread across the content width; with six or more, at accessibility sizes, or when the names
    /// are too long to spread, a row that scrolls, 8 apart from the margin. Only one of ViewThatFits' two rows carries
    /// the ring's matched geometry (one source per group), so in the rare fallback to scrolling the ring jumps.
    @ViewBuilder private var pills: some View {
        if SetupRules.pillsScroll(count: household.members.count, accessibilitySize: typeSize.isAccessibilitySize) {
            pillScroller(movesRing: true)
        } else {
            ViewThatFits(in: .horizontal) {
                pillSpread
                pillScroller(movesRing: false)
            }
        }
    }

    private var pillSpread: some View {
        HStack(spacing: 0) {
            ForEach(Array(household.members.enumerated()), id: \.element.id) { index, member in
                if index > 0 {
                    Spacer(minLength: PilotSpace.s)
                }
                pill(member, movesRing: true)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    private func pillScroller(movesRing: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PilotSpace.s) {
                    ForEach(household.members) { member in
                        pill(member, movesRing: movesRing)
                            .id(member.id)
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
            }
            .scrollClipDisabled()
            .onAppear {
                if let selected, selected != household.members.first?.id {
                    proxy.scrollTo(selected, anchor: .center)
                }
            }
            .onChange(of: selected) { _, id in
                guard let id else { return }
                withAnimation(selectMotion) { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    private func pill(_ member: HouseholdMember, movesRing: Bool) -> some View {
        PersonPill(name: member.name, tint: tints[member.id] ?? .honey, isSelected: member.id == selected,
                   ringNamespace: movesRing ? ring : nil) {
            guard selected != member.id else { return }
            withAnimation(selectMotion) { selected = member.id }
        }
    }

    // MARK: The selected person

    /// The person under the pills; the cook when `selected` has gone.
    private var shownID: UUID? {
        if let selected, household.members.contains(where: { $0.id == selected }) { return selected }
        return household.members.first?.id
    }

    @ViewBuilder private var personForm: some View {
        if let id = shownID, let member = household.members.first(where: { $0.id == id }) {
            let key = "\(id.uuidString)-\(copies)"
            ZStack(alignment: .top) {
                form(for: member)
                    .id(key)
                    .transition(.opacity)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .animation(fadeMotion, value: key)
        }
    }

    private func form(for member: HouseholdMember) -> some View {
        let cook = household.members.first
        let id = member.id
        return DietPersonForm(member: memberBinding(id),
                              isCook: id == cook?.id,
                              isYou: SetupRules.isYou(member, in: household),
                              cookName: cook?.name ?? "",
                              cookIsYou: cook.map { SetupRules.isYou($0, in: household) } ?? false,
                              showsBeef: SetupRules.showsNoBeef(member, revealed: revealedBeef.contains(id)),
                              onMore: { reveal(id) },
                              onSameAs: { sameAsCook(id) },
                              onDislikes: { sheet = .dislikes(id) },
                              onAllergies: { sheet = .allergies(id) })
    }

    /// A binding to one person by id, so it stays on them whatever happens to the order of the list.
    private func memberBinding(_ id: UUID) -> Binding<HouseholdMember> {
        Binding(
            get: { household.members.first(where: { $0.id == id }) ?? Self.nobody },
            set: { new in
                guard let index = household.members.firstIndex(where: { $0.id == id }) else { return }
                household.members[index] = new
            }
        )
    }

    /// Only read while a sheet outlives its person, which the editor never allows.
    private static let nobody = HouseholdMember(name: "")

    // MARK: Actions

    /// "More" opens into "No beef" for this person, for this visit (and from then on whenever beef is avoided).
    private func reveal(_ id: UUID) {
        withAnimation(fadeMotion) { _ = revealedBeef.insert(id) }
    }

    /// "Same as <cook>": style, kosher, halal, avoids, dislikes and allergies, copied in one step; the answers
    /// cross-fade in, with one `.selection` haptic.
    private func sameAsCook(_ id: UUID) {
        var next = household
        guard SetupRules.copyCook(to: id, in: &next) else { return }
        withAnimation(fadeMotion) {
            household = next
            copies += 1
        }
        Effects.play(.selection)
    }

    // MARK: Sheets

    @ViewBuilder private func sheetView(_ which: DietSheet) -> some View {
        switch which {
        case .dislikes(let id):
            DislikesSheet(member: memberBinding(id),
                          isYou: household.members.first(where: { $0.id == id })
                              .map { SetupRules.isYou($0, in: household) } ?? false)
                .presentationDetents([.medium, .large])
                .pilotSheet()
        case .allergies(let id):
            AllergiesSheet(member: memberBinding(id))
                .presentationDetents([.large])
                .pilotSheet()
        }
    }
}

/// 04's two sheets, for one person each.
private enum DietSheet: Identifiable {
    case dislikes(UUID)
    case allergies(UUID)

    var id: String {
        switch self {
        case .dislikes(let member): return "dislikes-\(member.uuidString)"
        case .allergies(let member): return "allergies-\(member.uuidString)"
        }
    }
}

// MARK: - One person's answers

/// Everything 04 shows under the pills for one person: "<name> eats" with "Same as <cook>", the six style cards, the
/// rule chips, "<name> doesn't eat" with its chips, and the Allergies row.
private struct DietPersonForm: View {
    @Binding var member: HouseholdMember
    let isCook: Bool
    /// This person is the cook, still called "Me": "You eat", "You don't eat".
    let isYou: Bool
    let cookName: String
    /// The cook is still called "Me": "Same as you".
    let cookIsYou: Bool
    let showsBeef: Bool
    let onMore: () -> Void
    let onSameAs: () -> Void
    let onDislikes: () -> Void
    let onAllergies: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            styleGrid
                .padding(.top, PilotSpace.s)
            ruleChips
                .padding(.top, PilotSpace.m)
            SectionHeader(SetupText.doesntEat(member.name, isYou: isYou), kind: .label)
                .padding(.top, PilotSpace.margin)
            dislikeChips
                .padding(.top, PilotSpace.m)
            PilotValueRow(title: SetupText.allergies, value: SetupRules.allergiesValue(member), action: onAllergies)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.m)
        }
    }

    /// "<name> eats", 44 tall whether or not "Same as <cook>" is there, so nothing under it moves between people.
    @ViewBuilder private var header: some View {
        let title = SetupText.eats(member.name, isYou: isYou)
        Group {
            if isCook {
                SectionHeader(title, kind: .head)
            } else {
                SectionHeader(title, kind: .head) {
                    Button(action: onSameAs) {
                        Label {
                            Text(SetupText.sameAs(cookName, isYou: cookIsYou))
                        } icon: {
                            PilotSymbol(.copy)
                        }
                    }
                    .buttonStyle(.pilotQuiet(.small))
                    .accessibilityHint(Text(SetupText.sameAsHint(cookName, isYou: cookIsYou)))
                }
            }
        }
        .frame(minHeight: PilotLayout.minTarget)
    }

    /// Six ChoiceCards, two to a row 12 apart (one column at accessibility sizes), in `EatingStyle` order.
    private var styleGrid: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : 2
        let styles = EatingStyle.allCases
        let rows = stride(from: 0, to: styles.count, by: columns).map { start in
            Array(styles[start..<min(start + columns, styles.count)])
        }
        return VStack(spacing: PilotLayout.gridGap) {
            ForEach(rows, id: \.self) { row in
                HStack(alignment: .top, spacing: PilotLayout.gridGap) {
                    ForEach(row) { style in
                        ChoiceCard(style.pilotCard.title, detail: style.pilotCard.detail,
                                   isSelected: member.eating == style) {
                            member.eating = style
                        }
                    }
                }
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// Kosher, Halal, No pork, then More, which opens into No beef.
    private var ruleChips: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            PilotChip(SetupText.kosher, isOn: member.keepsKosher) { member.keepsKosher.toggle() }
            PilotChip(SetupText.halal, isOn: member.keepsHalal) { member.keepsHalal.toggle() }
            PilotChip(SetupText.noPork, isOn: member.avoids.contains(.pork)) { toggle(.pork) }
            if showsBeef {
                PilotChip(SetupText.noBeef, isOn: member.avoids.contains(.beef)) { toggle(.beef) }
            } else {
                PilotChip(SetupText.more, kind: .more, action: onMore)
                    .accessibilityHint(Text(SetupText.moreHint))
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// The avoids (but pork and beef), then each typed term, as removable chips; then Add.
    private var dislikeChips: some View {
        let terms = SetupRules.typedTerms(member.dislikes)
        let keys = SetupRules.termKeys(terms)
        let typed = terms.indices.map { DietTerm(id: keys[$0], index: $0, text: terms[$0]) }
        return PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(SetupRules.dislikeChips(member.avoids)) { avoid in
                PilotChip(avoid.label, kind: .removable) { removeAvoid(avoid) }
            }
            ForEach(typed) { term in
                PilotChip(term.text, kind: .removable) { removeTerm(at: term.index) }
            }
            PilotChip(SetupText.addChip, kind: .add, action: onDislikes)
                .accessibilityLabel(Text(SetupText.addDislikeLabel(member.name, isYou: isYou)))
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    private var chipMotion: Animation? {
        PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    private func toggle(_ avoid: Avoid) {
        if member.avoids.contains(avoid) {
            member.avoids.remove(avoid)
        } else {
            member.avoids.insert(avoid)
        }
    }

    private func removeAvoid(_ avoid: Avoid) {
        withAnimation(chipMotion) { _ = member.avoids.remove(avoid) }
    }

    private func removeTerm(at index: Int) {
        let text = SetupRules.removingTerm(at: index, from: member.dislikes)
        withAnimation(chipMotion) { member.dislikes = text }
    }
}

/// One typed "doesn't eat" term as a chip: its stable key, its place in the text, and its words.
private struct DietTerm: Identifiable {
    let id: String
    let index: Int
    let text: String
}
