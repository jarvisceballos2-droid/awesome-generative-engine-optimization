// RecipeScreenText.swift
// Kitchen Brain, direction "Pilot": the words of the recipe (08), cooking mode (08b) and "We cooked this" (08c),
// screens spec section 8. Package V3 part a.
//
// Foundation only, so every rule here is tested on Linux (eng/tests/V3a) against the real engine files.

import Foundation

/// Copy and small rules for 08, 08b and 08c. Labels have no full stop; sentences (toasts, lines) have one.
enum RecipeScreenText {
    // MARK: - Fixed copy (8.1, 8.2)

    static let back = "Back"
    static let recipeByApp = "Recipe written for Kitchen Brain."
    static let recipeByAI = "Recipe written by AI for your kitchen."
    static let pictureByAI = "Picture made with AI."
    static let more = "More"
    static let shareRecipe = "Share recipe"
    static let saveRecipe = "Save recipe"
    static let removeFromSaved = "Remove from saved"
    static let startCooking = "Start cooking"
    static let servingsHead = "Servings"
    static let fewerServings = "Fewer servings"
    static let moreServings = "More servings"
    static let ingredientsHead = "Ingredients"
    static let whoHead = "Who can eat it"
    static let whoHint = "Shows who can eat it"
    static let methodHead = "Method"
    static let tipHead = "Tip"
    static let thisWeek = "This week"
    /// The row that opens Sous over the recipe (she is reachable from every screen).
    static let askSous = "Ask Sous"
    static let askSousValue = "Swaps, sides, timing"

    /// What Sous is asked when she opens over a dish: "Help me with Chicken tikka masala".
    static func askSousPrompt(_ title: String) -> String {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Help me with this dish" : "Help me with \(name)"
    }
    static let scanTheFridge = "Scan the fridge"
    /// A missing row's VoiceOver action (the row is one element; its "Add" button is this action).
    static let addSpoken = "Add to the list"
    /// Cooking mode's back button names the screen it goes back to.
    static let recipeBack = "Recipe"
    /// Planning the seventh day of the week (spec (f6), as Plan does it, 9.1).
    static let weekPlannedToast = "Your week is planned."
    /// The tag on an AI dish's hero (DECISION 8.1, as in 4.2).
    static let newTag = "New"

    // MARK: - Names in sentences

    /// Spec (g5): an ingredient name as a sentence uses it. Cut at the first comma or opening parenthesis, trimmed, the
    /// first letter lower-cased unless the second is upper-case ("Beef stock" → "beef stock", "BBQ sauce" stays). The
    /// same rule as the engine's DraftText.sentenceName, which is private to RecipeDraft.swift.
    static func sentenceName(_ name: String) -> String {
        let cut = name.prefix { $0 != "," && $0 != "(" }
        let trimmed = cut.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return trimmed }
        let rest = trimmed.dropFirst()
        if let second = rest.first, second.isUppercase {
            return trimmed
        }
        return first.lowercased() + rest
    }

    // MARK: - 08 Kitchen fact (screens spec 3.2, used by 8.1)

    /// The line under the kitchen fact's pictures: "Your kitchen is empty", "Only pantry staples",
    /// "All 6 in your kitchen" or "8 of 9 in your kitchen". A label, so no full stop.
    static func coverageLabel(_ coverage: KitchenCoverage, kitchenIsEmpty: Bool) -> String {
        if kitchenIsEmpty { return "Your kitchen is empty" }
        if coverage.total == 0 { return "Only pantry staples" }
        if coverage.missing.isEmpty { return "All \(coverage.total) in your kitchen" }
        return "\(coverage.have) of \(coverage.total) in your kitchen"
    }

    /// The kitchen fact's add button for the missing ingredients that are not on the list yet:
    /// "Add lemon to list", "Add 3 to list". nil when there is nothing to add.
    static func factAddLabel(toAdd names: [String]) -> String? {
        switch names.count {
        case 0: return nil
        case 1: return "Add \(sentenceName(names[0])) to list"
        default: return factAddCountLabel(names.count)
        }
    }

    /// "Add 3 to list": also the one-line fallback when a single long name does not fit its column.
    static func factAddCountLabel(_ count: Int) -> String { "Add \(count) to list" }

    /// The hero's time tag: "35 min", "1 h 10 min"; a dish without a time says what kind of dish it is.
    static func heroTime(_ dish: RecipeDraft) -> String {
        dish.minutes > 0 ? PollMessages.duration(minutes: dish.minutes) : dish.kindLabel
    }

    /// The kitchen rows behind the dish's in-kitchen, non-staple ingredients (3.2), as indices into `names`: recipe
    /// order, each row once. An ingredient with a stand-in uses the stand-in's row (the kale for the spinach), else the
    /// first row `PantryMatch` matches, as `RecipeDraft.refreshed` made the marks.
    static func kitchenRows(for dish: RecipeDraft, kitchen names: [String]) -> [Int] {
        guard !names.isEmpty else { return [] }
        let terms = names.map { PantryTerm($0) }
        var seen = Set<Int>()
        var rows: [Int] = []
        for ingredient in dish.ingredients where ingredient.inPantry && !ingredient.isStaple {
            guard let index = kitchenIndex(for: ingredient, names: names, terms: terms), seen.insert(index).inserted else {
                continue
            }
            rows.append(index)
        }
        return rows
    }

    /// The row whose crop rides on a tile hero (3.6): among `rows` with a photo, the first named in `usesExpiring`,
    /// else the first in recipe order. nil when none of them has a photo.
    static func fridgeRow(for dish: RecipeDraft, rows: [Int], names: [String], hasPhoto: [Bool]) -> Int? {
        let withPhoto = rows.filter { names.indices.contains($0) && hasPhoto.indices.contains($0) && hasPhoto[$0] }
        guard !withPhoto.isEmpty else { return nil }
        for name in dish.usesExpiring {
            let key = folded(name)
            if let row = withPhoto.first(where: { folded(names[$0]) == key }) { return row }
        }
        return withPhoto.first
    }

    /// Under the kitchen fact when nothing is missing.
    static let nothingToBuy = "Nothing to buy"
    /// Under the kitchen fact when everything missing is already on the list (DECISION: "Nothing to buy" would be
    /// untrue there).
    static let allOnList = "On your list"
    /// A missing ingredient row whose ingredient the list already has.
    static let onList = "On list"
    /// A missing ingredient row's own add button.
    static let addOne = "Add"

    // MARK: - 08 Add missing

    /// The line after the ingredients: "Add the missing 3 to the list", or "Add lemon to the list" for one.
    /// nil when every missing ingredient is already on the list (or nothing is missing).
    static func addMissingLabel(toAdd names: [String]) -> String? {
        switch names.count {
        case 0: return nil
        case 1: return "Add \(sentenceName(names[0])) to the list"
        default: return "Add the missing \(names.count) to the list"
        }
    }

    /// The toast after adding to the list: "Added lemon to your list." when one named item went on,
    /// "Added 3 to your list.", or "Already on your list." when nothing was added.
    static func addedToast(added: Int, name: String?) -> String {
        if added <= 0 { return "Already on your list." }
        if added == 1, let name, !sentenceName(name).isEmpty {
            return "Added \(sentenceName(name)) to your list."
        }
        return "Added \(added) to your list."
    }

    // MARK: - 08 Servings (KB-19)

    /// What shows under the servings row.
    enum ServingsNote: Equatable {
        /// Nothing (an AI dish, or the cookbook's own amounts).
        case none
        /// "Scaled for 5 (recipe serves 4)".
        case line(String)
        /// The quiet button "Make it for 5"; a tap sets the servings to the table's plates.
        case makeItFor(Int)
    }

    /// The stepper's range (screens spec 8.1).
    static let servingsRange: ClosedRange<Int> = 1...24

    /// `serves` is the cookbook's own count (nil for an AI dish, which shows nothing). When the cookbook serves more
    /// than the table eats and the dish is not already sized for the table, the button shows in place of the line
    /// (KB-19: never shrink without asking). Otherwise a dish sized away from the cookbook's count says so.
    static func servingsNote(servings: Int, serves: Int?, plates: Int) -> ServingsNote {
        guard let serves, serves >= 1 else { return .none }
        let table = max(plates, 1)
        if serves > table && servings != table {
            return .makeItFor(table)
        }
        if servings != serves {
            return .line("Scaled for \(servings) (recipe serves \(serves))")
        }
        return .none
    }

    static func makeItForLabel(_ plates: Int) -> String { "Make it for \(plates)" }

    /// Clamps a stepper value into `servingsRange`.
    static func clampedServings(_ value: Int) -> Int {
        min(max(value, servingsRange.lowerBound), servingsRange.upperBound)
    }

    // MARK: - 08 Ingredient rows

    /// The line under a row's name when a kitchen item stands in: "Use your kale".
    static func standInLine(_ use: String) -> String {
        "Use your " + use.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// A row's amount as the row draws it (8.1, DECISION of the screenshot round): `trailing` on the name's first
    /// line, one line of meta ink 2, and `note` under the name in meta ink 2. The cookbook's note after the first
    /// comma goes under the name ("2 (15-oz) cans, drained" → "2 (15-oz) cans" and "Drained"). A quantity still longer
    /// than `limit` gives its tail to the note: a closing "(…)", else from " plus " or " for " ("1 tsp plus more for the
    /// water" → "1 tsp" and "Plus more for the water"). One that stays too long goes under the name whole, with nothing
    /// trailing. Commas inside parentheses ("1 cup (¾ cup boiling, ¼ cup cold)") and in numbers ("1,000 g") never cut.
    /// VoiceOver and the share text keep the amount whole.
    struct AmountParts: Equatable, Sendable {
        var trailing: String
        var note: String?
    }

    /// The longest quantity that trails the name at the default text size: 18 characters of meta, about 126 pt, so the
    /// name keeps more than half of the row.
    static let trailingAmountLimit = 18

    static func amountParts(_ amount: String, limit: Int = trailingAmountLimit) -> AmountParts {
        let whole = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !whole.isEmpty else { return AmountParts(trailing: "", note: nil) }
        var quantity = whole
        var notes: [String] = []
        if let comma = topLevelRange(of: ", ", in: whole) {
            let head = whole[..<comma.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            let tail = whole[comma.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if !head.isEmpty && !tail.isEmpty {
                quantity = head
                notes.append(tail)
            }
        }
        if quantity.count > limit, let cut = quantityTail(quantity, limit: limit) {
            quantity = cut.head
            notes.insert(cut.tail, at: 0)
        }
        guard quantity.count <= limit else {
            return AmountParts(trailing: "", note: firstUppercased(whole))
        }
        let note = notes.joined(separator: ", ")
        return AmountParts(trailing: quantity, note: note.isEmpty ? nil : firstUppercased(note))
    }

    /// VoiceOver for one ingredient row (screens spec 8.1): "Lemon, 1. Not in your kitchen. On your list." or
    /// "Spinach, 2 cups. In your kitchen. Use your kale."
    static func ingredientSpoken(name: String, amount: String, inKitchen: Bool, standIn: String?, onList: Bool) -> String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAmount = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = []
        parts.append(trimmedAmount.isEmpty ? sentence(trimmedName) : sentence("\(trimmedName), \(trimmedAmount)"))
        parts.append(inKitchen ? "In your kitchen." : "Not in your kitchen.")
        if inKitchen, let standIn, !standIn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(standInLine(standIn) + ".")
        }
        if !inKitchen && onList {
            parts.append("On your list.")
        }
        return parts.joined(separator: " ")
    }

    // MARK: - 08 Who can eat it (screens spec 3.5)

    /// The words after a person's pill: "Can eat it", their swap ("Leave out the eggs."), or "Not for them: has pork.".
    /// A "Not for them" with no reason is a label, so it has no full stop (as Tonight's sheet writes it).
    static func fitWords(_ fit: MemberFit) -> String {
        switch fit.verdict {
        case .fits:
            return "Can eat it"
        case .fitsWithSwap:
            let swap = fit.swap.trimmingCharacters(in: .whitespacesAndNewlines)
            return swap.isEmpty ? "Can eat it, with a swap" : swap
        case .doesNotFit:
            let reason = withoutFullStop(fit.reason)
            return reason.isEmpty ? "Not for them" : "Not for them: \(reason)."
        }
    }

    // MARK: - 08 This week, the day sheet and saving

    /// The seven days the day sheet offers: today first, each at the start of its day.
    static func weekDays(from now: Date, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    /// Whole days from today to `day` (0 today, 1 tomorrow, negative in the past).
    static func dayOffset(_ day: Date, from now: Date, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: now)
        let target = calendar.startOfDay(for: day)
        return calendar.dateComponents([.day], from: start, to: target).day ?? 0
    }

    /// A day's name: "Today", "Tomorrow", else the weekday ("Thursday").
    static func dayTitle(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        switch dayOffset(day, from: now, calendar: calendar) {
        case 0: return "Today"
        case 1: return "Tomorrow"
        default: return formatted(day, template: "EEEE", calendar: calendar, locale: locale)
        }
    }

    /// A day's date for the day sheet: "Thursday, Dec 11" (screens spec 9.1).
    static func dayDetail(_ day: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        formatted(day, template: "EEEEMMMd", calendar: calendar, locale: locale)
    }

    /// The "This week" value: "Not planned", "Today", "Tomorrow" or the weekday. A day already past is not planned
    /// (the launch sweep clears it, KB-17).
    static func weekValue(planned: Date?, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        guard let planned, dayOffset(planned, from: now, calendar: calendar) >= 0 else { return "Not planned" }
        return dayTitle(planned, now: now, calendar: calendar, locale: locale)
    }

    /// "Planned for today.", "Planned for tomorrow.", "Planned for Thursday."
    static func plannedToast(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        switch dayOffset(day, from: now, calendar: calendar) {
        case 0: return "Planned for today."
        case 1: return "Planned for tomorrow."
        default: return "Planned for \(formatted(day, template: "EEEE", calendar: calendar, locale: locale))."
        }
    }

    /// "Unplanned Bandeja paisa.": the short title, as Plan's own toast writes it (screens spec 9.1).
    static func unplannedToast(title: String) -> String {
        "Unplanned \(PollMessages.shortTitle(title))."
    }

    static let savedToast = "Saved to your recipes."
    static let removedToast = "Removed from your recipes."
    static let sheetHead = "Add to this week\u{2019}s plan"
    static let notThisWeek = "Take it off the plan"

    /// The day sheet's head for a member who is not the admin: "Suggest it to Mom for".
    static func suggestSheetHead(_ adminName: String) -> String { "Suggest it to \(adminName) for" }

    // MARK: - 08 Share text ("as today")

    /// The title, "35 min · serves 5", "Ingredients" with amounts, "Method" with numbered steps, then
    /// "Planned with Kitchen Brain". `dish` is the dish as shown (already scaled).
    static func shareText(_ dish: RecipeDraft) -> String {
        var lines = [dish.title, ""]
        lines.append("\(PollMessages.duration(minutes: dish.minutes)) · serves \(dish.servings)")
        lines.append("")
        lines.append("Ingredients")
        for ingredient in dish.ingredients {
            let amount = ingredient.amount.trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("• \(ingredient.name)" + (amount.isEmpty ? "" : " — \(amount)"))
        }
        let steps = cookSteps(dish.steps)
        if !steps.isEmpty {
            lines.append("")
            lines.append("Method")
            for (index, step) in steps.enumerated() {
                lines.append("\(index + 1). \(step)")
            }
        }
        lines.append("")
        lines.append("Planned with Kitchen Brain")
        return lines.joined(separator: "\n")
    }

    // MARK: - 08b Cooking mode

    /// The steps as the method and cooking mode number them: trimmed, blank ones left out.
    static func cookSteps(_ steps: [String]) -> [String] {
        steps.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Pages: 0 is "Ingredients", then one page per step.
    static func pageCount(stepCount: Int) -> Int { max(stepCount, 0) + 1 }

    /// The bar's middle title: "Ingredients", "Step 2 of 6".
    static func pageTitle(page: Int, stepCount: Int) -> String {
        page <= 0 ? "Ingredients" : "Step \(min(page, max(stepCount, 1))) of \(max(stepCount, 1))"
    }

    /// The footer key: "Next step", or "We cooked this" on the last page.
    static func nextLabel(page: Int, stepCount: Int) -> String {
        page >= pageCount(stepCount: stepCount) - 1 ? "We cooked this" : "Next step"
    }

    static let previousStep = "Previous step"

    /// "Start a 20 min timer".
    static func timerButton(minutes: Int) -> String { "Start a \(minutes) min timer" }

    /// Seconds as "m:ss": "4:07", "20:00", "0:09", "90:00". Negative counts as 0.
    static func clock(seconds: Int) -> String {
        let total = max(seconds, 0)
        let rest = total % 60
        return "\(total / 60):" + (rest < 10 ? "0\(rest)" : "\(rest)")
    }

    /// "4:07 left".
    static func timerLeft(seconds: Int) -> String { clock(seconds: seconds) + " left" }

    static let timesUp = "Time\u{2019}s up"
    static let stopTimer = "Stop"
    /// The timer bar as one VoiceOver element: "Timer, 4:07 left"; once it has rung, a tap clears it.
    static let timerSpoken = "Timer"
    static let clearTimerHint = "Clears the timer"

    /// The notification's body: "Spinach & chickpea stew: step 3."
    static func notificationBody(title: String, step: Int) -> String {
        "\(PollMessages.shortTitle(title)): step \(step)."
    }

    /// Asked before a second timer replaces the first (DECISION 8.2): "Replace the 4:07 timer?"
    static func replaceQuestion(seconds: Int) -> String { "Replace the \(clock(seconds: seconds)) timer?" }

    static let replace = "Replace"
    static let keepIt = "Keep it"

    /// Whole seconds left at `now` for a timer ending at `endsAt`, rounded up so "0:00" shows only at the end.
    static func secondsLeft(until endsAt: Date, now: Date) -> Int {
        let left = endsAt.timeIntervalSince(now)
        guard left > 0 else { return 0 }
        return Int(left.rounded(.up))
    }

    // MARK: - 08c We cooked this

    static let cookedHead = "Dinner\u{2019}s done."
    static let cookedMeta = "I\u{2019}ll take what you used out of the kitchen."
    static let usedUpHead = "Used up"
    static let leftoversHead = "Any leftovers?"
    static let ratingHead = "How was it?"
    static let nothingToTakeOut = "Nothing to take out of the kitchen."
    static let done = "Done"
    static let undo = "Undo"

    /// "Any leftovers?" chips: No (0 plates), One plate (1), More (2, KB-14).
    static let leftoverChoices: [(title: String, plates: Int)] = [("No", 0), ("One plate", 1), ("More", 2)]

    /// "How was it?" chips, none on at first.
    static let ratingChoices: [(title: String, rating: MealRating)] = [
        ("Loved it", .loved), ("Fine", .fine), ("Not again", .notAgain),
    ]

    /// The toast where the recipe was opened: "Took 3 things out of your kitchen.", "Took 1 thing out of your
    /// kitchen.", or "Saved to your meal history." when nothing was taken out.
    static func cookedToast(removed: Int) -> String {
        switch removed {
        case ..<1: return "Saved to your meal history."
        case 1: return "Took 1 thing out of your kitchen."
        default: return "Took \(removed) things out of your kitchen."
        }
    }

    /// One "Used up" row: a kitchen item and the dish's ingredients that came from it.
    struct UsedRow: Equatable, Sendable {
        /// Index into the kitchen list the rows were made from.
        var kitchen: Int
        /// Indices into the dish's ingredients, in recipe order.
        var ingredients: [Int]
    }

    /// The rows of "Used up", in kitchen order: exactly the items `CookedRule.usedUp(dish.ingredients, kitchen:)`
    /// picks, each with the ingredients that picked it. `CookedRule` matches each ingredient on its own (the stand-in
    /// first), so asking it one ingredient at a time gives each ingredient's item.
    static func usedRows(_ ingredients: [RecipeIngredient], kitchen: [(name: String, category: FoodCategory)]) -> [UsedRow] {
        guard !ingredients.isEmpty, !kitchen.isEmpty else { return [] }
        var byItem: [Int: [Int]] = [:]
        for (index, ingredient) in ingredients.enumerated() {
            guard let item = CookedRule.usedUp([ingredient], kitchen: kitchen).first else { continue }
            byItem[item, default: []].append(index)
        }
        return byItem.keys.sorted().map { UsedRow(kitchen: $0, ingredients: byItem[$0] ?? []) }
    }

    /// The dish to hand to `KitchenStore.cooked`: only the ingredients of ticked rows stay marked in the kitchen, each
    /// pinned to its row by name (as a stand-in), so the store removes exactly the ticked items whatever order its own
    /// fetch returns them in. Every other ingredient is marked missing, so nothing else is taken out.
    static func usedDish(_ dish: RecipeDraft, rows: [UsedRow], ticked: Set<Int>, kitchenNames: [String]) -> RecipeDraft {
        var pinned: [Int: String] = [:]
        for row in rows where ticked.contains(row.kitchen) && kitchenNames.indices.contains(row.kitchen) {
            for index in row.ingredients {
                pinned[index] = kitchenNames[row.kitchen]
            }
        }
        var used = dish
        for index in used.ingredients.indices {
            if let name = pinned[index] {
                used.ingredients[index].inPantry = true
                used.ingredients[index].standIn = name
            } else {
                used.ingredients[index].inPantry = false
                used.ingredients[index].standIn = nil
            }
        }
        return used
    }

    // MARK: - Private

    /// The kitchen row an in-kitchen ingredient came from: its stand-in's row (exact name first), else the first row
    /// `PantryMatch` matches.
    private static func kitchenIndex(for ingredient: RecipeIngredient, names: [String], terms: [PantryTerm]) -> Int? {
        if let use = ingredient.standIn, !folded(use).isEmpty {
            let wanted = folded(use)
            if let exact = names.firstIndex(where: { folded($0) == wanted }) { return exact }
            let standIn = IngredientKey(keyword: nil, name: use)
            if let matched = terms.firstIndex(where: { PantryMatch.matches(standIn, $0) }) { return matched }
        }
        let key = IngredientKey(keyword: ingredient.keyword, name: ingredient.name)
        return terms.firstIndex { PantryMatch.matches(key, $0) }
    }

    private static func folded(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// `text` ending in one full stop.
    private static func sentence(_ text: String) -> String {
        let trimmed = withoutFullStop(text)
        return trimmed.isEmpty ? trimmed : trimmed + "."
    }

    private static func withoutFullStop(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix(".") {
            trimmed.removeLast()
            trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    /// Where `separator` first stands outside parentheses in `text`.
    private static func topLevelRange(of separator: String, in text: String) -> Range<String.Index>? {
        var depth = 0
        var position = text.startIndex
        while position < text.endIndex {
            switch text[position] {
            case "(":
                depth += 1
            case ")":
                depth = max(0, depth - 1)
            default:
                if depth == 0, text[position...].hasPrefix(separator),
                   let end = text.index(position, offsetBy: separator.count, limitedBy: text.endIndex) {
                    return position..<end
                }
            }
            position = text.index(after: position)
        }
        return nil
    }

    /// A long quantity cut for the note, the first cut whose head is at most `limit` long: before a closing "(…)" and
    /// what it holds ("2 (about 1½ lb each)" → "2", "about 1½ lb each"), else before " plus " or " for " and the rest
    /// ("1 tsp plus more for the water" → "1 tsp", "plus more for the water"). Both sides keep words.
    private static func quantityTail(_ quantity: String, limit: Int) -> (head: String, tail: String)? {
        var cuts: [(head: String, tail: String)] = []
        if let group = closingGroup(in: quantity) {
            cuts.append((quantity[..<group.open].trimmingCharacters(in: .whitespacesAndNewlines),
                         group.inner.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        for word in [" plus ", " for "] {
            guard let range = topLevelRange(of: word, in: quantity) else { continue }
            cuts.append((quantity[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines),
                         quantity[range.lowerBound...].trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        return cuts.first { !$0.head.isEmpty && !$0.tail.isEmpty && $0.head.count <= limit }
    }

    /// The parenthesis group that ends `text`: where it opens and what it holds. nil when `text` does not end in ")"
    /// or its parentheses do not pair.
    private static func closingGroup(in text: String) -> (open: String.Index, inner: Substring)? {
        guard text.hasSuffix(")") else { return nil }
        let close = text.index(before: text.endIndex)
        var depth = 0
        for position in text.indices.reversed() {
            switch text[position] {
            case ")":
                depth += 1
            case "(":
                depth -= 1
                if depth == 0 { return (position, text[text.index(after: position)..<close]) }
            default:
                break
            }
        }
        return nil
    }

    /// `text` with its first letter upper-cased ("drained" → "Drained"); a number or fraction first stays as it is.
    private static func firstUppercased(_ text: String) -> String {
        guard let first = text.first, first.isLowercase else { return text }
        return first.uppercased() + text.dropFirst()
    }

    private static func formatted(_ date: Date, template: String, calendar: Calendar, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}
