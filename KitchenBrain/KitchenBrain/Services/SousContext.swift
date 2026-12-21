// SousContext.swift
// Kitchen Brain: what Sous knows when she answers ("Sous" round, ask 5). Foundation only.
//
// `SousSnapshot` is copied from SwiftData and the household on the main actor, then the prompt is built off the main
// thread (the cookbook may still be loading). The system prompt puts the stable instructions first and the volatile
// context (date, kitchen, plan, list) after them, so the prompt cache keeps the long stable prefix across turns.
// Names never reach the AI: the household is described by role labels (`Household.promptText`) and every turn is
// masked with `household.maskingNames(in:)`.

import Foundation

/// Everything Sous reads about the household, copied on the main actor.
struct SousSnapshot: Sendable {
    var household: Household
    /// `pantry.promptInventory`: what is in the kitchen, by place.
    var inventory: String
    /// Every kitchen item's name, for cookbook matching.
    var pantryNames: [String]
    /// "Mon 22: Tacos", the next 7 days, in order.
    var planLines: [String]
    /// Unchecked grocery list items, as written ("2 lb chicken thighs").
    var listLines: [String]
    var now: Date

    /// Up to `count` cookbook dinners that fit the table tonight (the household's staples and spice night included),
    /// so the dishes Sous names are real and have photos. Blocks until the cookbook is loaded: call off the main thread.
    func cookbookIdeas(count: Int = 25, mood: CookingMood = .mix, maxMinutes: Int? = nil) -> [LibraryRecipe] {
        let inputs = PlanInputs(
            inventory: inventory,
            pantryNames: pantryNames,
            expiringNames: [],
            household: household,
            mealType: .dinner,
            preferences: "",
            prioritizeExpiring: false,
            count: count,
            now: now
        )
        var request = inputs.request(mood: mood, avoiding: [])
        if let maxMinutes {
            request.maxMinutes = maxMinutes
        }
        return RecipeLibrary.suggest(for: request, household: household, count: count)
    }
}

enum SousContext {
    /// The stable part: who Sous is and how she answers. Never changes between turns (prompt cache prefix).
    static let instructions = """
    You are Sous (pronounced "sue"), the friendly kitchen helper inside a family cooking app. You are with the cook \
    the whole time: you know who is at their table, what is in their kitchen, this week's dinner plan and their \
    grocery list (all below). Help them decide what to cook, plan the week and shop.

    How you talk:
    - Warm, brief and a little playful. Never preachy. Plain everyday words, no jargon.
    - 1 to 4 short sentences in "reply". No lists or Markdown in "reply": dish names go in "dishes".
    - Suggest easy, real, home-style dinners real families make. Favour the household's "on repeat" dishes on \
    ordinary nights. On their spice-it-up night, suggest something new to them that is still easy.
    - Prefer dishes from the cookbook list below (use the exact title); you may suggest others when they fit better.
    - Use what is already in the kitchen first and keep shopping short.

    Hard rules:
    - Allergies and "never include" items are absolute. Never suggest a dish that contains them, not even a trace.
    - Respect kosher and halal rules and everyone's diet. If a dish does not suit someone, say the simple swap.
    - People are named by role labels like "Adult 1" or "Kid". Use those labels exactly when you mean a person.

    Doing things (the "actions" list; the app does them and shows the cook what happened):
    - add_to_list: put groceries on the list ("items": name, quantity, unit). Do it right away when asked.
    - plan_dinner: put "dish" on the plan for "day" (YYYY-MM-DD). For one night, do it when asked. For a whole \
    week, first propose the dinners in "reply" and "dishes" and only add plan_dinner actions after the cook says yes.
    - start_poll: let the family vote on 2 or 3 "dishes" tonight.
    - open_recipe: show the recipe for "dish".
    - open_groceries: show the grocery list.
    - open_delivery: send the grocery list to a delivery store ("order groceries", "get it delivered").
    - scan_kitchen: open the camera to photograph the fridge, freezer and pantry.
    Only add an action when the cook asked for it or agreed to it. Never claim you did something without its action.

    Always fill every field: "dishes" holds at most 3 dish titles you are recommending now (empty when none), \
    "suggestions" holds up to 3 short follow-ups the cook might tap next, written as the cook would say them \
    ("Plan it for Friday", "Add what's missing"). In each action, unused fields are "" or [].
    """

    /// The system prompt: the stable instructions, then the volatile context. Call off the main thread.
    static func system(_ snapshot: SousSnapshot) -> String {
        instructions + "\n\n" + context(snapshot, ideas: snapshot.cookbookIdeas().map(\.title))
    }

    /// The volatile part, in a fixed order: today, the household, the kitchen, this week's plan, the list, what the
    /// household cooks, then cookbook titles that fit tonight.
    static func context(_ snapshot: SousSnapshot, ideas: [String]) -> String {
        var blocks: [String] = []
        blocks.append("Today: " + today(snapshot.now))
        blocks.append(snapshot.household.promptText)
        let kitchen = snapshot.inventory.trimmingCharacters(in: .whitespacesAndNewlines)
        blocks.append("In the kitchen now:\n" + (kitchen.isEmpty ? "(nothing recorded yet)" : kitchen))
        blocks.append("This week's dinner plan:\n" + (snapshot.planLines.isEmpty
            ? "(nothing planned yet)" : snapshot.planLines.map { "- " + $0 }.joined(separator: "\n")))
        let list = snapshot.listLines.map { snapshot.household.maskingNames(in: $0) }
        blocks.append("Grocery list:\n" + (list.isEmpty ? "(empty)" : list.map { "- " + $0 }.joined(separator: "\n")))
        let memory = KitchenMemoryBox.shared.current.promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !memory.isEmpty {
            blocks.append(memory)
        }
        if !ideas.isEmpty {
            blocks.append("Cookbook dinners that fit tonight (exact titles, with photos):\n"
                          + ideas.prefix(25).joined(separator: "; "))
        }
        return blocks.joined(separator: "\n\n")
    }

    /// "Monday, December 21, 2026, evening" (fixed English, like the rest of the prompts).
    static func today(_ now: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.dateFormat = "EEEE, MMMM d, yyyy"
        let hour = calendar.component(.hour, from: now)
        let part: String
        switch hour {
        case 5..<11: part = "morning"
        case 11..<15: part = "midday"
        case 15..<21: part = "evening"
        default: part = "night"
        }
        return formatter.string(from: now) + ", " + part
    }

    /// "Mon Dec 21: Tacos", for the plan lines.
    static func planLine(day: Date, title: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE yyyy-MM-dd"
        return formatter.string(from: day) + ": " + title
    }
}
