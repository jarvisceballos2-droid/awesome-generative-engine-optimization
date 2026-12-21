// SettingsHouseSection.swift
// Kitchen Brain, direction "Pilot": Settings → "At the table" and "House rules" (screens spec 11.1, spec (d7) "House",
// KB-02 warnings), package V6. The member editor is V4's `HouseholdEditorView()` (11.2), opened as a sheet.
//
// Both sections read and write the household through `@AppStorage(Household.storageKey)`, so a change made anywhere
// (the editor, "Add food and sample family") shows here at once. Switches write as they change; the two text fields
// write when they lose focus, on Return and when Settings closes, so Tonight is not asked to replan on every letter.
//
// CEO round (package Plan): "At the table" adds two rows, "Household" (Family or Roommates) and "Admin" (who runs the
// household: polls, the plan, members). Both save through `HouseholdSyncCenter.shared`. While the person using the
// phone (chosen on the Plan tab) is not the admin, the members, kind and admin can't be changed here, and a line says
// who can.

import SwiftUI

/// "At the table": the section head (600 22/28, like every Settings section), then the members as Who pills
/// (wrapping, gap 6) and a chevron, 56 tall at least, the pills 14 under the head. A tap opens the household editor.
/// VoiceOver reads the names, with the hint "Change who's at the table and what each person eats."
struct SettingsTableSection: View {
    @AppStorage(Household.storageKey) private var household = Household()
    @State private var tints: [UUID: PersonTint] = [:]
    @State private var showsEditor = false
    @State private var householdSheet: SettingsHouseholdSheet? = nil
    /// Who is using the phone (Plan tab), read when Settings appears.
    @State private var holderID: UUID? = nil

    private var canManage: Bool { HouseholdHolder.isAdmin(holderID, in: household) }

    var body: some View {
        let members = household.members
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(SettingsText.tableHead, kind: SettingsLook.head)
            Button { showsEditor = true } label: {
                HStack(spacing: 8) {
                    if KBDesign.isYolk {
                        // kbweb 08-settings: the people as large name tags, 10 apart, with room for their halo.
                        PilotFlowLayout(spacing: 10, lineSpacing: 10) {
                            ForEach(members) { member in
                                YolkNameTag(name: SetupText.yolkDisplayName(member.name),
                                            tint: tints[member.id] ?? .honey, size: .large)
                            }
                        }
                        .padding(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        PilotFlowLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(members) { member in
                                WhoPill(name: member.name, tint: tints[member.id] ?? .honey)
                            }
                        }
                    }
                    PilotSymbol(.chevronForwardSmall).foregroundStyle(PilotColor.ink2)
                }
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            }
            .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Rectangle()), rest: PilotColor.canvas,
                                           pressed: PilotColor.surface, outlined: false))
            .accessibilityLabel(Text(SettingsText.names(members.map(\.name))))
            .accessibilityHint(Text(SettingsText.tableHint))
            .disabled(!canManage)
            .padding(.horizontal, PilotLayout.margin)
            VStack(spacing: 0) {
                SettingsValueRow(title: HouseholdText.kindTitle, value: household.kind.label) {
                    householdSheet = .kind
                }
                .settingsLeadRow()
                SettingsValueRow(title: HouseholdText.adminTitle, value: household.admin?.name ?? "") {
                    householdSheet = .admin
                }
            }
            .disabled(!canManage)
            .padding(.horizontal, PilotLayout.margin)
            if !canManage {
                SettingsNoteLine(text: HouseholdText.onlyAdminMembers(HouseholdHolder.adminName(household)))
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.s)
            }
        }
        .onAppear { holderID = HouseholdSyncCenter.shared.currentMemberID }
        .sheet(item: $householdSheet) { which in
            switch which {
            case .kind:
                HouseholdKindSheet(kind: household.kind) { kind in HouseholdSaving.setKind(kind) }
            case .admin:
                HouseholdMemberPickSheet(head: HouseholdText.adminHead, detail: HouseholdText.adminDetail,
                                         household: household, selected: household.adminID) { id in
                    HouseholdSaving.makeAdmin(id)
                }
            }
        }
        // The person colours (1.5): the cook first, so a new household's cook gets honey.
        .task(id: members.map(\.id)) {
            let ids = members.map(\.id)
            tints = PersonTints.resolve(ids, cook: ids.first)
        }
        .sheet(isPresented: $showsEditor) {
            HouseholdEditorView()
                .presentationDetents([.large])
                .pilotSheet()
        }
    }
}

/// "House rules", one list under its head, every row with the hair line along its top: the kosher, halal and budget
/// switches; the four rows that open a picker (Weeknights, On repeat & spice night, Cuisines, Weekly budget); then the two fields, "Never
/// cook with" with one KB-02 warning per unmatched term and "Family tradition" with its note.
struct SettingsHouseSection: View {
    private enum Field: Hashable { case never, tradition }

    @AppStorage(Household.storageKey) private var household = Household()
    @State private var neverDraft: String
    @State private var traditionDraft: String
    @State private var unmatched: [String] = []
    @State private var sheet: SettingsHouseSheet?
    @FocusState private var focus: Field?

    init() {
        let rules = Household.current().rules
        _neverDraft = State(initialValue: rules.dislikes)
        _traditionDraft = State(initialValue: rules.traditionNote)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(SettingsText.houseHead, kind: SettingsLook.head)
            switches.padding(.top, PilotSpace.m)        // rows start 12 under a head (design-system 3.19, 3.25)
            valueRows
            neverField
            traditionField
        }
        .sheet(item: $sheet) { which in sheetView(which) }
        .onChange(of: focus) { old, new in
            if old == .never && new != .never { commitNever() }
            if old == .tradition && new != .tradition { commitTradition() }
        }
        .onChange(of: household.rules.dislikes) { _, stored in
            if focus != .never { neverDraft = stored }
        }
        .onChange(of: household.rules.traditionNote) { _, stored in
            if focus != .tradition { traditionDraft = stored }
        }
        .onDisappear {
            commitNever()
            commitTradition()
        }
        // KB-02: the warnings follow the typing after a short pause; the parse runs off the main thread.
        .task(id: neverDraft) {
            let text = neverDraft
            if !unmatched.isEmpty || !text.isEmpty {
                try? await Task.sleep(for: .milliseconds(350))
            }
            guard !Task.isCancelled else { return }
            let found = await Task.detached(priority: .userInitiated) { AllergyText.parse(text).unmatched }.value
            guard !Task.isCancelled else { return }
            unmatched = found
        }
    }

    // MARK: Rows

    /// The three switches, each with a meta line, so they share one height (68).
    private var switches: some View {
        VStack(spacing: 0) {
            SettingsToggleRow(title: SettingsText.kosher, detail: SettingsText.kosherDetail, isOn: $household.rules.kosher)
                .settingsLeadRow()
            SettingsToggleRow(title: SettingsText.halal, detail: SettingsText.halalDetail, isOn: $household.rules.halal)
            SettingsToggleRow(title: SettingsText.budget, detail: SettingsText.budgetDetail, isOn: $household.rules.budget)
        }
    }

    /// Weeknights, On repeat & spice night, Cuisines and Weekly budget together: the rows that open a picker. The budget reads in the Groceries
    /// screen's words (`GroceriesText.dollars`), so both screens show the same amount for the same number.
    private var valueRows: some View {
        VStack(spacing: 0) {
            SettingsValueRow(title: SettingsText.weeknights,
                             value: SettingsText.weeknightLabel(household.rules.weeknightMinutes)) {
                sheet = .weeknights
            }
            SettingsValueRow(title: SettingsText.rotation,
                             value: SettingsText.rotationValue(household.rules.rotationStaples.map(\.label),
                                                               spiceDay: household.rules.spiceDayName),
                             valueLines: 2) {
                sheet = .rotation
            }
            SettingsValueRow(title: SettingsText.cuisines, value: SettingsText.cuisineValue(household.rules.cuisines),
                             valueLines: 1) {
                sheet = .cuisines
            }
            SettingsValueRow(title: SettingsText.weeklyBudget, value: GroceriesText.dollars(household.rules.weeklyBudget)) {
                sheet = .budget
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// "Never cook with": the field under its title, then one warning per unmatched term, 8 apart.
    private var neverField: some View {
        SettingsFieldRow(title: SettingsText.neverHead) {
            SettingsFieldBox {
                TextField(SettingsText.neverHead, text: $neverDraft,
                          prompt: Text(SettingsText.neverPrompt).foregroundStyle(PilotColor.ink2))
                    .focused($focus, equals: .never)
                    .submitLabel(.done)
                    .onSubmit { commitNever() }
            }
            ForEach(unmatched, id: \.self) { term in
                SettingsNoteLine(text: SettingsText.unmatchedWarning(term), ink: true).padding(.top, PilotSpace.s)
            }
        }
    }

    /// "Family tradition": the field under its title, then its note in ink 2, 8 below.
    private var traditionField: some View {
        SettingsFieldRow(title: SettingsText.traditionHead) {
            SettingsFieldBox {
                TextField(SettingsText.traditionHead, text: $traditionDraft,
                          prompt: Text(SettingsText.traditionPrompt).foregroundStyle(PilotColor.ink2))
                    .focused($focus, equals: .tradition)
                    .submitLabel(.done)
                    .onSubmit { commitTradition() }
            }
            SettingsNoteLine(text: SettingsText.traditionDetail).padding(.top, PilotSpace.s)
        }
    }

    // MARK: Sheets

    @ViewBuilder private func sheetView(_ which: SettingsHouseSheet) -> some View {
        switch which {
        case .weeknights:
            SettingsWeeknightSheet(minutes: household.rules.weeknightMinutes) { minutes in
                if minutes != household.rules.weeknightMinutes { household.rules.weeknightMinutes = minutes }
            }
        case .rotation:
            SettingsRotationSheet(rules: household.rules) { rules in
                if rules.rotation != household.rules.rotation { household.rules.rotation = rules.rotation }
                if rules.spiceDay != household.rules.spiceDay { household.rules.spiceDay = rules.spiceDay }
            }
        case .cuisines:
            SettingsCuisineSheet(cuisines: household.rules.cuisines) { picked in
                if picked != household.rules.cuisines { household.rules.cuisines = picked }
            }
        case .budget:
            // The Groceries budget sheet (screens spec 11.1 "opens the Groceries budget sheet (10)"): the same words,
            // decimal pad and range, and it keeps cents ($92.50 stays 92.5). It brings its own detent and .pilotSheet().
            GroceryBudgetSheet(budget: household.rules.weeklyBudget) { budget in
                if budget != household.rules.weeklyBudget { household.rules.weeklyBudget = budget }
            }
        }
    }

    // MARK: Saving the fields

    private func commitNever() {
        let text = neverDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if text != household.rules.dislikes { household.rules.dislikes = text }
    }

    private func commitTradition() {
        let text = traditionDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if text != household.rules.traditionNote { household.rules.traditionNote = text }
    }
}

/// Which household sheet "At the table" has open (CEO round).
enum SettingsHouseholdSheet: String, Identifiable {
    case kind, admin

    var id: String { rawValue }
}

/// Which House rules sheet is open.
enum SettingsHouseSheet: String, Identifiable {
    case weeknights, rotation, cuisines, budget

    var id: String { rawValue }
}
