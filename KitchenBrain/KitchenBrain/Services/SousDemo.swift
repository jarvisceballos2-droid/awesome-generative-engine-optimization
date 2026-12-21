// SousDemo.swift
// Kitchen Brain: Sous with no AI key ("Sous" round, ask 4). Foundation only.
//
// Answers the sample prompts and their follow-ups from the cookbook on the phone, so the home works on first launch
// and in the demo: real dishes (with photos) that fit the table, real list adds, plans and polls. Anything else gets a
// friendly note that a key in Settings makes Sous answer everything. Runs off the main thread (the cookbook may load).

import Foundation

enum SousDemo {
    static func reply(to masked: String, history: [SousTurn], snapshot: SousSnapshot) -> SousReply {
        let text = masked.lowercased()
        let household = snapshot.household
        let spiceDay = household.rules.spiceDayName

        // "Add milk to my list", "add eggs and bread"
        if text.hasPrefix("add ") || (text.contains("add ") && text.contains("list")) {
            let items = listItems(in: text)
            if !items.isEmpty {
                return SousReply(
                    reply: "Done. \(SousText.list(items).capitalizedFirst) \(items.count == 1 ? "is" : "are") on your list.",
                    suggestions: ["What can I make tonight?", "Get it delivered"],
                    actions: [SousReply.Action(type: .addToList, items: items.map { SousReply.Item(name: $0) })]
                )
            }
        }

        // "Plan Tacos for tonight", "Plan it for Friday"
        if let planned = planRequest(in: masked, snapshot: snapshot, history: history) {
            return planned
        }

        // "Yes, plan it" after a proposed week
        if isYes(text), lastSousProposedWeek(history) {
            let week = weekIdeas(snapshot)
            let actions = week.enumerated().map { index, title in
                SousReply.Action(type: .planDinner, day: dayString(offset: index, from: snapshot.now), dish: title)
            }
            return SousReply(
                reply: "Your week is planned. I spread out the favourites and kept weeknights easy.",
                suggestions: ["Add what's missing to my list", "Start a family vote for tonight"],
                actions: actions
            )
        }

        if text.contains("plan my week") || text.contains("plan the week") || text.contains("plan our week") {
            let week = weekIdeas(snapshot)
            guard !week.isEmpty else { return noIdeas() }
            let names = week.prefix(5).joined(separator: ", ")
            return SousReply(
                reply: "How about this: \(names). Easy weeknights, and something new on your spice night. Want me to put these on the plan?",
                dishes: Array(week.prefix(3)),
                suggestions: ["Yes, plan it", "Make it all quick", "Something new for \(spiceDay ?? "Friday")"]
            )
        }

        if text.contains("vote") || text.contains("poll") {
            let ideas = snapshot.cookbookIdeas(count: 3).map(\.title)
            guard ideas.count >= 2 else { return noIdeas() }
            return SousReply(
                reply: "Let's ask the table. I picked three dinners everyone can eat.",
                dishes: ideas,
                actions: [SousReply.Action(type: .startPoll, dishes: ideas)]
            )
        }

        if text.contains("deliver") || text.contains("order") {
            return SousReply(
                reply: "Here's your list, ready to send. Pick a store and check it over before you pay.",
                actions: [SousReply.Action(type: .openDelivery)]
            )
        }

        if text.contains("groceries") {
            return SousReply(
                reply: "Here's your list. Tap \u{201C}Get it delivered\u{201D} to send it to a store.",
                actions: [SousReply.Action(type: .openGroceries)]
            )
        }

        if text.contains("scan") || text.contains("photo") || text.contains("picture") {
            return SousReply(
                reply: "Snap a photo of each shelf, the door, the freezer and the pantry. I'll read them all together.",
                actions: [SousReply.Action(type: .scanKitchen)]
            )
        }

        if let dish = recipeRequest(in: masked) {
            return SousReply(
                reply: "Here's \(dish). You've got this.",
                dishes: [dish],
                actions: [SousReply.Action(type: .openRecipe, dish: dish)]
            )
        }

        if text.contains("new") || text.contains("spice") || text.contains("different") {
            let ideas = snapshot.cookbookIdeas(count: 3, mood: .explore).map(\.title)
            guard !ideas.isEmpty else { return noIdeas() }
            return SousReply(
                reply: "Let's try something new that's still easy. \(ideas[0]) is a good first step.",
                dishes: ideas,
                suggestions: ["Plan \(ideas[0]) for \(spiceDay ?? "tonight")", "Show me \(ideas[0])", "Something more familiar"]
            )
        }

        if text.contains("20 min") || text.contains("quick") || text.contains("fast") || text.contains("kid") {
            let ideas = snapshot.cookbookIdeas(count: 3, mood: .familiar, maxMinutes: 25).map(\.title)
            guard !ideas.isEmpty else { return noIdeas() }
            return SousReply(
                reply: "Quick and friendly for everyone at the table. \(ideas[0]) is on the table in about 20 minutes.",
                dishes: ideas,
                suggestions: ["Plan \(ideas[0]) for tonight", "Show me \(ideas[0])", "Start a family vote"]
            )
        }

        if text.contains("tonight") || text.contains("fridge") || text.contains("make") || text.contains("dinner")
            || text.contains("familiar")
            || text.contains("cook") || text.contains("hungry") {
            let ideas = snapshot.cookbookIdeas(count: 3).map(\.title)
            guard !ideas.isEmpty else { return noIdeas() }
            return SousReply(
                reply: "Here are three that work for everyone tonight. \(ideas[0]) uses the most of what you have.",
                dishes: ideas,
                suggestions: ["Plan \(ideas[0]) for tonight", "Start a family vote", "Something quicker"]
            )
        }

        return SousReply(
            reply: "I can't answer that one yet. I can find dinners from your kitchen, plan your week, add things to your list and start a family vote.",
            suggestions: ["What can I make tonight?", "Plan my week", "Add milk to my list"]
        )
    }

    // MARK: - Reading the cook's words

    /// "add milk, eggs and bread to my list" -> ["milk", "eggs", "bread"].
    static func listItems(in text: String) -> [String] {
        guard let addRange = text.range(of: "add ") else { return [] }
        var body = String(text[addRange.upperBound...])
        for ending in [" to my shopping list", " to my grocery list", " to the list", " to my list", " to list", " on my list", " please"] {
            if let range = body.range(of: ending) {
                body = String(body[..<range.lowerBound])
            }
        }
        body = body.trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        let pieces = body
            .replacingOccurrences(of: " and ", with: ",")
            .replacingOccurrences(of: "&", with: ",")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { $0.hasPrefix("some ") ? String($0.dropFirst(5)) : $0 }
            .filter { !$0.isEmpty && $0 != "what's missing" && $0 != "what is missing" }
        return Array(pieces.prefix(8))
    }

    /// "Plan Tacos for tonight" / "Plan it for Friday": one plan_dinner, when the dish is known.
    private static func planRequest(in masked: String, snapshot: SousSnapshot, history: [SousTurn]) -> SousReply? {
        let lower = masked.lowercased()
        guard lower.hasPrefix("plan "), let forRange = lower.range(of: " for ", options: .backwards) else { return nil }
        let dishPart = String(masked[masked.index(masked.startIndex, offsetBy: 5)..<forRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let dayPart = String(lower[forRange.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        guard let offset = dayOffset(dayPart, now: snapshot.now) else { return nil }
        let dish: String
        if dishPart.lowercased() == "it" || dishPart.lowercased() == "that" {
            guard let first = snapshot.cookbookIdeas(count: 1).first?.title else { return nil }
            dish = first
        } else {
            dish = RecipeLibrary.recipe(titled: dishPart)?.title ?? dishPart
        }
        let day = dayString(offset: offset, from: snapshot.now)
        return SousReply(
            reply: "Done. \(dish) is on the plan.",
            suggestions: ["Add what's missing to my list", "Show me \(dish)"],
            actions: [SousReply.Action(type: .planDinner, day: day, dish: dish)]
        )
    }

    /// "Show me Tacos", "recipe for Tacos", "how do I make Tacos": a cookbook title.
    private static func recipeRequest(in masked: String) -> String? {
        let lower = masked.lowercased()
        for prefix in ["show me ", "recipe for ", "how do i make ", "open "] where lower.hasPrefix(prefix) {
            let name = String(masked.dropFirst(prefix.count)).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
            if let recipe = RecipeLibrary.recipe(titled: name) { return recipe.title }
        }
        return nil
    }

    private static func isYes(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        return trimmed.hasPrefix("yes") || trimmed.hasPrefix("yep") || trimmed.hasPrefix("sure")
            || trimmed == "plan it" || trimmed == "do it" || trimmed == "ok" || trimmed == "okay"
    }

    private static func lastSousProposedWeek(_ history: [SousTurn]) -> Bool {
        guard let answer = history.last(where: { !$0.isUser }) else { return false }
        return answer.text.contains("put these on the plan")
    }

    /// Five dinners for the next five days: the cookbook's picks for the table, staples first.
    private static func weekIdeas(_ snapshot: SousSnapshot) -> [String] {
        let familiar = snapshot.cookbookIdeas(count: 4, mood: .familiar).map(\.title)
        let new = snapshot.cookbookIdeas(count: 2, mood: .explore).map(\.title).filter { !familiar.contains($0) }
        return Array((familiar + new.prefix(1)).prefix(5))
    }

    /// 0 for tonight/today, 1 for tomorrow, else days until the named weekday (0...6).
    static func dayOffset(_ words: String, now: Date, calendar: Calendar = .current) -> Int? {
        if words.hasPrefix("tonight") || words.hasPrefix("today") { return 0 }
        if words.hasPrefix("tomorrow") { return 1 }
        let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        guard let index = names.firstIndex(where: { words.hasPrefix($0) }) else { return nil }
        let today = calendar.component(.weekday, from: now) - 1
        return (index - today + 7) % 7
    }

    static func dayString(offset: Int, from now: Date, calendar: Calendar = .current) -> String {
        let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: day)
    }

    private static func noIdeas() -> SousReply {
        SousReply(reply: "I couldn't find a dinner that fits everyone just now. Try telling me what you're in the mood for.")
    }
}

private extension String {
    /// "milk and eggs" -> "Milk and eggs".
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
