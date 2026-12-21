// SousText.swift
// Kitchen Brain: every word Sous's screens say ("Sous" round, ask 4). Foundation only.
// Copy rules: plain words, sentence case, one idea per line, no jargon.

import Foundation

enum SousText {
    static let name = "Sous"
    /// For VoiceOver, so "Sous" is read as "sue".
    static let spokenName = "Sue"

    // MARK: The fresh home

    /// "Hi Elena. What are we cooking?" With no real name: "Hi there. What are we cooking?"
    static func greeting(name: String?) -> String {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let who = trimmed.isEmpty || trimmed == "Me" ? "there" : trimmed
        return "Hi \(who). What are we cooking?"
    }

    /// "I'm Sous. I know Rosa, Mateo, Lucy and Dad, and what's in your kitchen." `others` is everyone at the table
    /// but the cook; with nobody else: "I'm Sous. I know your kitchen and your week."
    static func intro(others: [String]) -> String {
        let names = list(others)
        guard !names.isEmpty else { return "I\u{2019}m Sous. I know your kitchen and your week." }
        return "I\u{2019}m Sous. I know \(names), and what\u{2019}s in your kitchen."
    }

    /// The household line's spice-it-up chip: "Spice night: Friday".
    static func spiceNight(_ day: String) -> String { "Spice night: \(day)" }
    static let placeholder = "Ask Sous anything\u{2026}"
    static let send = "Send"
    static let stop = "Stop"
    static let newChat = "New chat"
    static let settings = "Settings"
    static let thinking = "Sous is thinking\u{2026}"
    static let tryAgain = "Try again"
    static let undo = "Undo"
    static let undone = "Undone"
    static let close = "Close"
    static let askSous = "Ask Sous"
    static let tryThese = "Try one of these"
    static let stopped = "Stopped."

    // MARK: Sample prompts

    struct Prompt: Identifiable, Equatable {
        enum Icon: Equatable { case tonight, week, fridge, list, spice, quick }
        let icon: Icon
        let title: String
        var id: String { title }
    }

    /// The six prompts on the fresh home. The spice-it-up one names the household's day; the quick one says
    /// kid-friendly only when a child is at the table.
    static func prompts(spiceDay: String?, hasKids: Bool) -> [Prompt] {
        [
            Prompt(icon: .tonight, title: "What can I make tonight?"),
            Prompt(icon: .week, title: "Plan my week"),
            Prompt(icon: .fridge, title: "Dinner from what\u{2019}s in my fridge"),
            Prompt(icon: .list, title: "Add milk to my list"),
            Prompt(icon: .spice, title: spiceDay.map { "Something new for \($0)" } ?? "Something new this week"),
            Prompt(icon: .quick, title: hasKids ? "Kid-friendly in 20 min" : "Quick dinner in 20 min"),
        ]
    }

    // MARK: Receipts (what Sous did, said in the chat)

    static func added(_ names: [String]) -> String {
        "Added \(list(names)) to your list"
    }

    static func alreadyOnList(_ names: [String]) -> String {
        names.count == 1 ? "\(names[0]) is already on your list" : "\(list(names)) are already on your list"
    }

    static func planned(_ dish: String, day: String) -> String {
        "Planned \(dish) for \(day)"
    }

    static func pollStarted(_ count: Int) -> String {
        "Started a poll with \(count) dinners"
    }

    static let pollNeedsPeople = "A poll needs at least two people at your table"
    static let pollNeedsDishes = "A poll needs at least two different dinners"
    static let openedGroceries = "Opened your grocery list"
    static let openedScan = "Opened the camera"
    /// "Opened delivery for 7 things"
    static func openedDelivery(_ count: Int) -> String {
        count == 1 ? "Opened delivery for 1 thing" : "Opened delivery for \(count) things"
    }
    static let nothingToDeliver = "Your list is empty, so there\u{2019}s nothing to send yet"
    /// A planned dish the cookbook doesn't have, while the AI writes it.
    static let writingRecipe = "Sous is writing this recipe\u{2026}"
    static func openedRecipe(_ dish: String) -> String { "Opened \(dish)" }

    /// "Today", "Tomorrow", or the weekday ("Friday").
    static func dayName(_ day: Date, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(day, inSameDayAs: tomorrow) {
            return "tomorrow"
        }
        return HouseRules.weekdayName(calendar.component(.weekday, from: day))
    }

    /// "milk", "milk and eggs", "milk, eggs and bread".
    static func list(_ names: [String]) -> String {
        let words = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        switch words.count {
        case 0: return ""
        case 1: return words[0]
        default: return words.dropLast().joined(separator: ", ") + " and " + words[words.count - 1]
        }
    }

    // MARK: VoiceOver

    static func spoken(isUser: Bool, text: String) -> String {
        (isUser ? "You: " : "\(spokenName): ") + text
    }
}
