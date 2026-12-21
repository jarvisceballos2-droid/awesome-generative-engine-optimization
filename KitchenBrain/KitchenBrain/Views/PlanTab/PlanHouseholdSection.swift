// PlanHouseholdSection.swift
// Kitchen Brain, CEO round, package Plan: the top of the Plan tab, where the group lives. "Your household" with its
// kind line ("Family · 4 people"), everyone as a name tag with the admin marked, then three rows: who is using this
// phone (votes and suggestions go under that name), "Manage members" (admin only), and "Invite to household", which
// says plainly that sharing with other phones comes with iCloud and does nothing else.
//
// Also here, because Settings uses them too: the sheets that pick who is using the phone, who the admin is, and what
// kind of household it is. Each hands its choice back once; the caller saves through `HouseholdSyncCenter.shared`.

import SwiftUI

// MARK: - The section

struct PlanHouseholdSection: View {
    let household: Household
    let holder: HouseholdMember?
    let holderIsAdmin: Bool
    let onSwitch: () -> Void

    @State private var tints: [UUID: PersonTint] = [:]

    var body: some View {
        let members = household.members
        let adminID = household.adminID
        VStack(alignment: .leading, spacing: 0) {
            // Sous round: one compact block, so the week is on screen first. Who uses the phone is in the line, with
            // "Switch"; members are managed in Settings → At the table.
            SectionHeader(HouseholdText.householdHead, kind: .head,
                          detail: HouseholdText.compactLine(household, holder: holder?.name)) {
                if members.count > 1 {
                    Button(HouseholdText.switchPerson, action: onSwitch)
                        .buttonStyle(.pilotQuiet(.small))
                        .accessibilityLabel(Text(HouseholdText.usingPhone))
                        .accessibilityValue(Text(holder?.name ?? ""))
                }
            }
            PilotFlowLayout(spacing: KBDesign.isYolk ? 10 : 6, lineSpacing: KBDesign.isYolk ? 10 : 6) {
                ForEach(members) { member in
                    PlanMemberTag(name: member.name, tint: tints[member.id] ?? .honey, isAdmin: member.id == adminID)
                }
            }
            .padding(.horizontal, PilotLayout.margin + (KBDesign.isYolk ? 3 : 0))     // Yolk: room for the halo
            .padding(.top, KBDesign.isYolk ? PilotSpace.l : PilotSpace.m)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(members.map { HouseholdText.memberLabel($0, isAdmin: $0.id == adminID) }
                .joined(separator: ", ")))
            if !holderIsAdmin {
                Text(HouseholdText.onlyAdminMembers(HouseholdHolder.adminName(household)))
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.s)
            }
        }
        .task(id: members.map(\.id)) {
            let ids = members.map(\.id)
            tints = PersonTints.resolve(ids, cook: ids.first)
        }
    }
}

/// A member's name tag; the admin's carries a small "Admin" mark after the name.
struct PlanMemberTag: View {
    let name: String
    let tint: PersonTint
    let isAdmin: Bool

    var body: some View {
        if KBDesign.isYolk {
            yolkTag
        } else {
            pilotTag
        }
    }

    /// Yolk (31-plan-top, yolk.css .who-pill.who-lg): 40 tall, radius 8, the food colour with a white 700 17 name in
    /// a 2.5 pt canvas halo and a soft shadow; the admin's "Admin" is a small white-outlined tag after the name.
    private var yolkTag: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: 10) {
            Text(name).pilotText(.label).lineLimit(1)
            if isAdmin {
                Text(HouseholdText.admin)
                    .font(.pilot(.medium, size: 13, relativeTo: .footnote))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 1)
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.7), lineWidth: 1))
            }
        }
        .foregroundStyle(tint.deep)
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .background {
            shape.fill(tint.tint)
                .overlay {
                    RoundedRectangle(cornerRadius: 9.25, style: .continuous)
                        .stroke(PilotColor.canvas, lineWidth: 2.5).padding(-1.25)
                }
                .shadow(color: YolkPalette.shadowInk.opacity(0.08), radius: 3, x: 0, y: 2)
        }
    }

    private var pilotTag: some View {
        HStack(spacing: 6) {
            Text(name).pilotText(.tag).lineLimit(1)
            if isAdmin {
                Text(HouseholdText.admin)
                    .pilotText(.tagSmall)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .overlay(Capsule().strokeBorder(tint.deep.opacity(0.5), lineWidth: PilotLine.hairline))
            }
        }
        .foregroundStyle(tint.deep)
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
        .background(Capsule().fill(tint.tint))
    }
}

/// A 56 pt row with a title, a meta line under it and a chevron, under a hair line (the value row's press).
struct PlanDetailRow: View {
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).pilotText(.label).foregroundStyle(PilotColor.ink)
                    Text(detail).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PilotSymbol(.chevronForwardSmall).foregroundStyle(PilotColor.ink2)
            }
            .padding(.vertical, PilotSpace.s10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .overlay(alignment: .top) { Rectangle().fill(PilotColor.hair).frame(height: PilotLine.hairline) }
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Rectangle()), rest: PilotColor.canvas, pressed: PilotColor.surface,
                                       outlined: false))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Sheets

/// One choice per member, as choice cards, full width. Used for "Who's using the phone?" and "Who runs the household?".
struct HouseholdMemberPickSheet: View {
    let head: String
    let detail: String
    let household: Household
    let onPick: (UUID) -> Void

    @State private var chosen: UUID?
    @Environment(\.dismiss) private var dismiss

    init(head: String, detail: String, household: Household, selected: UUID?, onPick: @escaping (UUID) -> Void) {
        self.head = head
        self.detail = detail
        self.household = household
        self.onPick = onPick
        _chosen = State(initialValue: selected)
    }

    var body: some View {
        let adminID = household.adminID
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(head, kind: .head, detail: detail) {
                    Button(HouseholdText.done) { dismiss() }.buttonStyle(.pilotQuiet())
                }
                VStack(spacing: PilotSpace.s) {
                    ForEach(household.members) { member in
                        ChoiceCard(member.name, detail: memberDetail(member, adminID: adminID),
                                   isSelected: chosen == member.id) {
                            chosen = member.id
                            onPick(member.id)
                        }
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 20)
            }
            .padding(.vertical, 24)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .pilotSheet()
    }

    /// "Admin · Family", "Member · Roommate".
    private func memberDetail(_ member: HouseholdMember, adminID: UUID?) -> String {
        let role = member.id == adminID ? HouseholdRole.admin.label : HouseholdRole.member.label
        return "\(role) \u{00B7} \(member.kind.label)"
    }
}

/// "Who lives here?": Family or Roommates.
struct HouseholdKindSheet: View {
    let onPick: (HouseholdKind) -> Void
    @State private var chosen: HouseholdKind
    @Environment(\.dismiss) private var dismiss

    init(kind: HouseholdKind, onPick: @escaping (HouseholdKind) -> Void) {
        self.onPick = onPick
        _chosen = State(initialValue: kind)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(HouseholdText.kindHead, kind: .head, detail: HouseholdText.kindDetail) {
                    Button(HouseholdText.done) { dismiss() }.buttonStyle(.pilotQuiet())
                }
                VStack(spacing: PilotSpace.s) {
                    ForEach(HouseholdKind.allCases) { kind in
                        ChoiceCard(kind.label, detail: Self.detail(kind), isSelected: chosen == kind) {
                            chosen = kind
                            onPick(kind)
                        }
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 20)
            }
            .padding(.vertical, 24)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .presentationDetents([.medium])
        .pilotSheet()
    }

    private static func detail(_ kind: HouseholdKind) -> String {
        HouseholdText.kindChoice(kind)
    }
}

/// "Invite to household": what sharing will do, and that it is not on yet. No fake invite, no link.
struct HouseholdInviteSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(HouseholdText.inviteHead)
                    .pilotText(.title)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(HouseholdText.inviteBody)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.m)
                Text(HouseholdText.inviteUntil)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.m)
                Button(HouseholdText.inviteClose) { dismiss() }
                    .buttonStyle(.pilotKey)
                    .padding(.top, PilotSpace.xl)
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.vertical, 28)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .presentationDetents([.medium])
        .pilotSheet()
    }
}

// MARK: - Saving

@MainActor
enum HouseholdSaving {
    /// Saves through the household store (this phone today, iCloud later). `@AppStorage(Household.storageKey)` reads
    /// the same key, so every screen sees the change.
    static func save(_ household: Household) {
        Task { @MainActor in
            try? await HouseholdSyncCenter.shared.save(household)
        }
    }

    static func makeAdmin(_ id: UUID) {
        var household = HouseholdSyncCenter.shared.load()
        household.makeAdmin(id)
        save(household)
    }

    static func setKind(_ kind: HouseholdKind) {
        var household = HouseholdSyncCenter.shared.load()
        guard household.kind != kind else { return }
        household.setKind(kind)
        save(household)
    }
}
