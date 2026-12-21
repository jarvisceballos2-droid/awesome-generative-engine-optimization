// HouseholdText.swift
// Kitchen Brain, CEO round, package Plan: the words and small rules of the group half of the Plan tab (the household,
// who is using the phone, admin-only actions, suggestions, dinner polls, and "already in your kitchen" for the week).
// Foundation only, so the rules can be checked on Linux. Settings' household rows use the same words.

import Foundation

enum HouseholdText {
    // MARK: - Household card

    static let householdHead = "Your household"
    static let admin = ShoppingText.admin
    static let usingPhone = "Using this phone"
    static let switchPerson = "Switch"
    static let manageMembers = "Manage members"
    static let invite = "Invite to household"
    static let inviteDetail = "Sharing with other phones is coming soon."

    /// "Family · 4 people", from the shared words.
    static func kindLine(_ household: Household) -> String { ShoppingText.householdLine(household) }

    /// The Plan tab's one household line: "Family · 5 people · On Elena's phone".
    static func compactLine(_ household: Household, holder: String?) -> String {
        guard let holder, !holder.isEmpty, household.members.count > 1 else { return kindLine(household) }
        return kindLine(household) + " \u{00B7} On \(holder)\u{2019}s phone"
    }

    /// "Mom, admin" for VoiceOver; "Lucy" for everyone else.
    static func memberLabel(_ member: HouseholdMember, isAdmin: Bool) -> String {
        isAdmin ? "\(member.name), \(admin.lowercased())" : member.name
    }

    /// "Only Mom can change who's in the household."
    static func onlyAdminMembers(_ adminName: String) -> String {
        "Only \(adminName) can change who\u{2019}s in the household."
    }

    // MARK: - Who is using the phone

    static let holderHead = "Who\u{2019}s using the phone?"
    static let holderDetail = "Votes and suggestions are saved under this name. Pass the phone and switch."
    static let done = "Done"

    static func holderToast(_ name: String) -> String { "\(name) is using the phone." }

    // MARK: - Invite (iCloud later)

    static let inviteHead = "Sharing is coming soon"
    static let inviteBody = "Soon everyone in your household can join from their own iPhone with iCloud and see the same plan, polls and shopping list."
    static let inviteUntil = "Until then, everyone uses this phone: choose who\u{2019}s using it, then pass it round."
    static let inviteClose = "Got it"

    // MARK: - Settings rows

    static let kindTitle = "Household"
    static let kindHead = "Who lives here?"
    static let kindDetail = "Family shares one dinner. Roommates often cook for themselves and split the groceries."
    static func kindChoice(_ kind: HouseholdKind) -> String {
        switch kind {
        case .family: return "One dinner for everyone"
        case .roommates: return "Everyone votes, groceries are split"
        }
    }

    static let adminTitle = "Admin"
    static let adminHead = "Who runs the household?"
    static let adminDetail = "The admin starts and closes polls, changes the plan and manages members. Everyone else votes and suggests."

    // MARK: - The week

    static let weekHead = "This week"

    /// Under the week for anyone but the admin.
    static func memberWeekNote(_ adminName: String) -> String {
        "\(adminName) sets the plan. Tap a day to suggest a dinner."
    }

    static let suggestAnother = "Suggest another dinner"

    // MARK: - Suggestions

    static let suggestionsHead = "Suggestions"
    static let planIt = "Plan it"
    static let notThisTime = "Not this time"
    static let withdraw = "Take back"

    /// "Lucy suggested it for Thursday" / "Lucy suggested it for today".
    static func suggestedBy(_ name: String, dayWords: String?) -> String {
        guard let dayWords else { return "\(name) suggested it" }
        return "\(name) suggested it for \(dayWords)"
    }

    /// "today", "tomorrow", else "Thursday, Dec 11".
    static func dayWords(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        switch RecipeScreenText.dayOffset(day, from: now, calendar: calendar) {
        case 0: return "today"
        case 1: return "tomorrow"
        default: return RecipeScreenText.dayDetail(day, calendar: calendar, locale: locale)
        }
    }

    /// For the person who suggested: "Waiting for Mom".
    static func waitingFor(_ adminName: String) -> String { "Waiting for \(adminName)" }

    static func suggestedToast(_ adminName: String) -> String { "Sent to \(adminName) as a suggestion." }
    static let dismissedToast = "Suggestion removed."

    // MARK: - Polls

    static let pollsHead = "Dinner polls"
    static let startPoll = "Start a dinner poll"

    static func startPollDetail(_ adminName: String) -> String {
        "Pick two or three dinners. Everyone votes, then \(adminName) closes it."
    }

    static func onlyAdminPolls(_ adminName: String) -> String {
        "\(adminName) starts the polls. Suggest a dinner and it can go to a vote."
    }

    static let nobodyToAsk = "Add the people you cook for in Manage members, then start a poll."
    static let recentPolls = "Recent"

    /// "Dec 12 · Chicken stew won", "Dec 11 · Cancelled".
    static func pastPollLine(_ poll: DinnerPoll, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        let day = formatter.string(from: poll.createdAt)
        switch poll.status {
        case .cancelled:
            return "\(day) \u{00B7} Cancelled"
        case .open:
            return "\(day) \u{00B7} Still open"
        case .decided, .cooked:
            guard let winner = poll.winner else { return "\(day) \u{00B7} Closed" }
            return "\(day) \u{00B7} \(PollMessages.shortTitle(winner.dish.title)) won"
        }
    }

    /// The flow's back button when it opens from Plan.
    static let backToPlan = "Plan"

    /// Under the poll's footer for anyone but the admin: "Only Mom can close the poll."
    static func onlyAdminCloses(_ adminName: String) -> String { "Only \(adminName) can close the poll." }

    // MARK: - Pick dishes for a poll

    static let pickHead = "Put to a vote"
    static let pickDetail = "Pick two or three dinners."
    static let pickPlanned = "Planned this week"
    static let pickSuggested = "Suggested"
    static let pickSaved = "Saved"
    static let pickEmpty = "Plan, save or suggest a few dinners first, then put them to a vote."
    static let cancel = "Cancel"

    static func pickButton(_ count: Int) -> String {
        count < 2 ? "Pick at least two" : "Start the poll with \(count)"
    }

    static let pickMax = 3

    // MARK: - This week's ingredients

    static let needsHead = "For this week\u{2019}s dinners"
    static let haveHead = "Already in your kitchen"
    static let onListHead = "Already on your list"
    static let buyHead = "To buy"
    static let allSet = "Everything for this week is in your kitchen or on your list."

    static func addButton(_ count: Int) -> String {
        count == 1 ? "Add 1 to groceries" : "Add \(count) to groceries"
    }

    static func addedToast(_ count: Int) -> String {
        count == 1 ? "Added 1 to groceries." : "Added \(count) to groceries."
    }

    /// "Eggs (Large brown eggs)": what the kitchen has, when its name differs from the ingredient.
    static func haveLine(ingredient: String, kitchenName: String) -> String {
        let a = ingredient.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = kitchenName.trimmingCharacters(in: .whitespacesAndNewlines)
        if b.isEmpty || a.caseInsensitiveCompare(b) == .orderedSame { return a }
        return "\(a) (\(b))"
    }
}

// MARK: - Who is using the phone

enum HouseholdHolder {
    /// The member holding the phone: `id` while it is still in the household, else the admin.
    static func member(_ id: UUID?, in household: Household) -> HouseholdMember? {
        if let id, let member = household.members.first(where: { $0.id == id }) { return member }
        return household.admin
    }

    static func isAdmin(_ id: UUID?, in household: Household) -> Bool {
        household.isAdmin(member(id, in: household)?.id)
    }

    /// The admin's name, "The admin" when there is none.
    static func adminName(_ household: Household) -> String {
        household.admin?.name ?? "The admin"
    }
}

// MARK: - Already in the kitchen (the week's ingredients)

/// The week's ingredients split three ways, with `KitchenHave` (the same matching Groceries uses).
struct WeekNeeds: Equatable {
    struct Have: Equatable, Identifiable {
        var ingredient: String
        var kitchenName: String
        var id: String { ingredient.lowercased() }
    }

    var have: [Have] = []
    var onList: [String] = []
    var toBuy: [String] = []

    var isEmpty: Bool { have.isEmpty && onList.isEmpty && toBuy.isEmpty }

    /// `ingredients`: every planned dish's ingredients in order; staples (salt, oil…) are left out. Each name is
    /// counted once (any case). A kitchen row at quantity 0 never counts (KitchenHave).
    static func make(ingredients: [(name: String, isStaple: Bool)], kitchen: [KitchenHave.Candidate],
                     list: [String]) -> WeekNeeds {
        var needs = WeekNeeds()
        var seen = Set<String>()
        let listed = list.map { KitchenHave.Candidate(name: $0) }
        for ingredient in ingredients where !ingredient.isStaple {
            let name = ingredient.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, seen.insert(name.lowercased()).inserted else { continue }
            if let index = KitchenHave.matchIndex(for: name, in: kitchen) {
                needs.have.append(Have(ingredient: name, kitchenName: kitchen[index].name))
            } else if KitchenHave.matchIndex(for: name, in: listed) != nil {
                needs.onList.append(name)
            } else {
                needs.toBuy.append(name)
            }
        }
        return needs
    }
}
