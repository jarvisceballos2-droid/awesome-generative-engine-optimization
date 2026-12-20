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
        Group {
            if KBDesign.isYolk {
                yolkPage
            } else {
                pilotPage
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

    private var pilotPage: some View {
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
    }

    // MARK: Yolk (design/c-yolk 04, kbweb js/screens/setup.js yolkDietStep)

    /// One person at a time: the names on a grey switcher, "How does <name tag> eat?", then chips for how they eat,
    /// their allergies and what they won't eat. The key moves on to the next person ("Next: <name tag>"); on the last
    /// person it is the step's own key.
    private var yolkPage: some View {
        let members = household.members
        let shown = shownID.flatMap { id in members.first { $0.id == id } }
        let index = shown.flatMap { m in members.firstIndex { $0.id == m.id } }
        let upcoming: HouseholdMember? = index.flatMap { i in i + 1 < members.count ? members[i + 1] : nil }
        return SetupPage(bar: bar,
                         key: upcoming.map { SetupText.yolkNextLabel(SetupText.yolkDisplayName($0.name)) } ?? keyTitle,
                         onKey: { yolkKey(upcoming) },
                         keyLabel: upcoming.map { AnyView(yolkNextKey($0)) }) {
            VStack(alignment: .leading, spacing: 0) {
                if members.count > 1 {
                    yolkSwitcher(members)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.bottom, PilotSpace.margin)
                }
                if let shown {
                    let key = "\(shown.id.uuidString)-\(copies)"
                    ZStack(alignment: .top) {
                        yolkForm(for: shown)
                            .id(key)
                            .transition(.opacity)
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    .animation(fadeMotion, value: key)
                }
            }
        }
    }

    /// The names on Yolk's grey capsule across the content width, the shown person on the yolk face (04-diet); past
    /// five people it scrolls.
    @ViewBuilder private func yolkSwitcher(_ members: [HouseholdMember]) -> some View {
        let ids = members.map(\.id)
        let fits = members.count <= 5 && !typeSize.isAccessibilitySize
        let switcher = YolkSegments(items: ids, selected: shownID,
                                    title: { id in SetupText.yolkDisplayName(members.first { $0.id == id }?.name ?? "") },
                                    fills: fits,
                                    accessibilityLabel: SetupText.pillsLabel) { id in
            selected = id
        }
        if fits {
            switcher
        } else {
            ScrollView(.horizontal, showsIndicators: false) { switcher }
                .scrollClipDisabled()
        }
    }

    private func yolkForm(for member: HouseholdMember) -> some View {
        let cook = household.members.first
        let id = member.id
        return YolkDietForm(member: memberBinding(id),
                            tint: tints[id] ?? .honey,
                            cook: cook.flatMap { $0.id == id ? nil : $0 },
                            cookTint: cook.flatMap { tints[$0.id] } ?? .honey,
                            onSameAs: { sameAsCook(id) },
                            onAllergies: { sheet = .allergies(id) })
    }

    /// "Next:" and the next person's small name tag, white-haloed on the graphite key.
    private func yolkNextKey(_ member: HouseholdMember) -> some View {
        HStack(spacing: 10) {
            Text(SetupText.yolkNext)
            YolkNameTag(name: SetupText.yolkDisplayName(member.name), tint: tints[member.id] ?? .honey,
                        size: .small, halo: .white)
        }
    }

    private func yolkKey(_ upcoming: HouseholdMember?) {
        guard let upcoming else {
            next()
            return
        }
        withAnimation(selectMotion) { selected = upcoming.id }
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

// MARK: - Yolk: one person's answers

/// Yolk's 04 under the switcher: the title with the person's name tag, "Same as <cook>" (not for the cook), then
/// "<name> eats" (the six styles, Kosher, Halal, No pork as chips), "Allergies" (Nuts, Shellfish, Gluten, Dairy, any
/// other allergy as an on chip, More) and "Won't eat" (the avoids and typed foods as removable chips, then a white
/// field that adds what is typed).
private struct YolkDietForm: View {
    @Binding var member: HouseholdMember
    let tint: PersonTint
    /// The cook, when this person is not the cook ("Same as").
    let cook: HouseholdMember?
    let cookTint: PersonTint
    let onSameAs: () -> Void
    let onAllergies: () -> Void

    @State private var skipDraft = ""
    @FocusState private var skipFocused: Bool
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var name: String { SetupText.yolkDisplayName(member.name) }
    private var isYou: Bool { name == "You" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            if let cook {
                sameAs(cook)
                    .padding(.top, PilotSpace.l)
            }
            head(SetupText.eats(member.name, isYou: isYou))
            eatsChips
            head(SetupText.allergies)
            allergyChips
            head(SetupText.yolkWontEat)
            if !skips.isEmpty {
                PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                    ForEach(skips, id: \.key) { skip in
                        PilotChip(skip.label, kind: .removable) { withAnimation(chipMotion) { skip.remove() } }
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.bottom, PilotSpace.s10)
            }
            skipField
        }
    }

    /// "How does <tag> eat?" in the display style, wrapping around the 48 pt name tag; one header for VoiceOver.
    private var title: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.xs) {
            Text(SetupText.yolkHowDoes).pilotText(.display).frame(minHeight: 52)
            YolkNameTag(name: name, tint: tint, size: .title).frame(minHeight: 52)
            Text(SetupText.yolkEatQuestion).pilotText(.display).frame(minHeight: 52)
        }
        .foregroundStyle(PilotColor.ink)
        .padding(.horizontal, PilotLayout.margin)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SetupText.yolkDietTitle(name)))
        .accessibilityAddTraits(.isHeader)
    }

    /// "Same as <cook's tag>": a white card key, 48 tall (yolk.css .yk-same).
    private func sameAs(_ cook: HouseholdMember) -> some View {
        let cookName = SetupText.yolkDisplayName(cook.name)
        return Button(action: onSameAs) {
            HStack(spacing: 10) {
                PilotSymbol(.copy).foregroundStyle(PilotColor.ink)
                Text(SetupText.yolkSameAs).pilotText(.chip).foregroundStyle(PilotColor.ink)
                YolkNameTag(name: cookName, tint: cookTint, size: .small)
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .frame(minHeight: 48)
            .yolkCard(cornerRadius: PilotRadius.small)
            .contentShape(PilotRadius.shape(PilotRadius.small))
        }
        .buttonStyle(DimOnPressStyle())
        .padding(.horizontal, PilotLayout.margin)
        .accessibilityLabel(Text(SetupText.sameAs(cook.name, isYou: cookName == "You")))
        .accessibilityHint(Text(SetupText.sameAsHint(cook.name, isYou: cookName == "You")))
    }

    private func head(_ text: String) -> some View {
        Text(text)
            .pilotText(.label)
            .foregroundStyle(PilotColor.ink)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.xl)
            .padding(.bottom, PilotSpace.m)
    }

    private var eatsChips: some View {
        PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(EatingStyle.allCases) { style in
                PilotChip(SetupText.yolkStyleChip(style), isOn: member.eating == style) { member.eating = style }
            }
            PilotChip(SetupText.kosher, isOn: member.keepsKosher) { member.keepsKosher.toggle() }
            PilotChip(SetupText.halal, isOn: member.keepsHalal) { member.keepsHalal.toggle() }
            PilotChip(SetupText.noPork, isOn: member.avoids.contains(.pork)) { toggle(.pork) }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    private var allergyChips: some View {
        let extras = SetupRules.yolkOtherAllergies(member)
        return PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
            ForEach(SetupRules.yolkAllergyGroups, id: \.label) { group in
                let on = group.allergens.contains { member.neverInclude.contains($0) }
                PilotChip(group.label, isOn: on) {
                    if on {
                        member.neverInclude.subtract(group.allergens)
                    } else {
                        member.neverInclude.formUnion(group.allergens)
                    }
                }
            }
            ForEach(Array(extras.enumerated()), id: \.offset) { _, label in
                PilotChip(label, isOn: true, action: onAllergies)
            }
            PilotChip(SetupText.more, kind: .add, action: onAllergies)   // "+ More" (04-diet)
                .accessibilityHint(Text(SetupText.yolkMoreAllergiesHint))
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    private struct Skip {
        let key: String
        let label: String
        let remove: () -> Void
    }

    /// The avoids (but pork, a chip above) in `Avoid.allCases` order, then each typed food.
    private var skips: [Skip] {
        let avoids = Avoid.allCases.filter { member.avoids.contains($0) && $0 != .pork }.map { avoid in
            Skip(key: "avoid-\(avoid.rawValue)", label: avoid.label, remove: { _ = member.avoids.remove(avoid) })
        }
        let terms = SetupRules.typedTerms(member.dislikes)
        let keys = SetupRules.termKeys(terms)
        let typed = terms.indices.map { index in
            Skip(key: keys[index], label: terms[index], remove: {
                member.dislikes = SetupRules.removingTerm(at: index, from: member.dislikes)
            })
        }
        return avoids + typed
    }

    /// "Add a food <name> skips": white, a hair ring, radius 14; Return adds the food and keeps the field open.
    private var skipField: some View {
        TextField(SetupText.yolkSkipLabel(name), text: $skipDraft,
                  prompt: Text(SetupText.yolkSkipPrompt(name)).foregroundStyle(PilotColor.ink2))
            .pilotText(.body)
            .foregroundStyle(PilotColor.ink)
            .tint(PilotColor.ink)
            .focused($skipFocused)
            .submitLabel(.done)
            .onSubmit(addSkip)
            .padding(.horizontal, PilotSpace.l)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(YolkWhiteFieldFace())
            .padding(.horizontal, PilotLayout.margin)
            .onChange(of: skipFocused) { _, focused in
                if !focused { addSkip() }
            }
    }

    private var chipMotion: Animation? {
        PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    private func addSkip() {
        let typed = skipDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        skipDraft = ""
        let current = member.dislikes.trimmingCharacters(in: .whitespacesAndNewlines)
        withAnimation(chipMotion) {
            member.dislikes = current.isEmpty ? typed : "\(current), \(typed)"
        }
    }

    private func toggle(_ avoid: Avoid) {
        if member.avoids.contains(avoid) {
            member.avoids.remove(avoid)
        } else {
            member.avoids.insert(avoid)
        }
    }
}
