import Foundation

// Ask with smart shortcuts (spec (f8)). Foundation-only: the planner runs the cookbook answers off the main thread.

struct ExpiringItem: Hashable, Sendable {
    var name: String
    /// 0 = today; never negative (expired food is never offered to use up).
    var daysLeft: Int
}

struct AskContext: Sendable {
    var now: Date
    /// Close to their date (0–3 days left), soonest first.
    var expiring: [ExpiringItem]
    var household: Household
    var kitchenIsEmpty: Bool
    /// Names of everything in the kitchen, past-date items included (KB-11), for "with the salmon" -> `mustUse`.
    var kitchenNames: [String]

    init(now: Date = Date(), expiring: [ExpiringItem] = [], household: Household, kitchenIsEmpty: Bool = false,
         kitchenNames: [String] = []) {
        self.now = now
        self.expiring = expiring
        self.household = household
        self.kitchenIsEmpty = kitchenIsEmpty
        self.kitchenNames = kitchenNames
    }
}

enum AskShortcut: Hashable, Identifiable, Sendable {
    case useUp(String)
    case readyBy(Date)
    case everyoneCanEat
    case somethingNew
    case askTheTable

    /// "useUp:<name>", "readyBy:<HHmm>", "everyone", "new", "table".
    var id: String {
        switch self {
        case .useUp(let name): return "useUp:\(name)"
        case .readyBy(let time): return "readyBy:\(AskClock.hoursAndMinutes(time))"
        case .everyoneCanEat: return "everyone"
        case .somethingNew: return "new"
        case .askTheTable: return "table"
        }
    }

    /// "Use the kale before it turns", "Ready by 6:15", "Everyone can eat it", "Something new", "Ask the table".
    var title: String {
        switch self {
        case .useUp(let name): return "Use the \(name.lowercased()) before it turns"
        case .readyBy(let time): return "Ready by \(AskClock.clockTime(time))"
        case .everyoneCanEat: return "Everyone can eat it"
        case .somethingNew: return "Something new"
        case .askTheTable: return "Ask the table"
        }
    }
}

struct AskQuery: Hashable, Sendable {
    /// What the cook typed, trimmed ("" for a shortcut).
    var text = ""
    /// `FoodText.words` of the text without filler, matched against title, cuisine, summary and ingredients.
    var words: [String] = []
    var mustUse: [String] = []
    var maxMinutes: Int? = nil
    var everyoneUnchanged = false
    var mood: CookingMood? = nil
    /// "Ask the table": open the poll instead of searching.
    var wantsTable = false
}

enum AskEngine {
    /// Up to 5 shortcuts for this moment, most useful first (spec (f) "Ask").
    static func shortcuts(_ context: AskContext) -> [AskShortcut] {
        var result: [AskShortcut] = []
        if !context.kitchenIsEmpty, let item = soonestExpiring(context.expiring) {
            result.append(.useUp(item.name))
        }
        let hour = Calendar.current.component(.hour, from: context.now)
        if (14...20).contains(hour) {
            let minutes = context.household.rules.weeknightMinutes ?? 45
            result.append(.readyBy(AskClock.roundedUpToQuarterHour(context.now.addingTimeInterval(Double(minutes) * 60))))
        }
        let members = context.household.members
        if members.count >= 2, members.contains(where: hasRule) {
            result.append(.everyoneCanEat)
        }
        result.append(.somethingNew)
        if members.count >= 2 {
            result.append(.askTheTable)
        }
        return Array(result.prefix(5))
    }

    static func query(for shortcut: AskShortcut, context: AskContext) -> AskQuery {
        var query = AskQuery()
        switch shortcut {
        case .useUp(let name):
            query.mustUse = [name]
        case .readyBy(let time):
            // Whole minutes until the time, at least 15.
            let minutes = (time.timeIntervalSince(context.now) / 60).rounded(.down)
            query.maxMinutes = minutes < 15 ? 15 : Int(min(minutes, 100_000))
        case .everyoneCanEat:
            query.everyoneUnchanged = true
        case .somethingNew:
            query.mood = .explore
        case .askTheTable:
            query.wantsTable = true
        }
        return query
    }

    /// Reads typed text: "quick" / "fast" / "in 20 minutes", "with the salmon" (a kitchen item), "something new",
    /// "everyone", cuisine names, any other food words.
    static func query(parsing text: String, context: AskContext) -> AskQuery {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Hour phrases are read from the text as typed ("1.5 hours" would split into "1", "5", "hour").
        var reader = AskReader(FoodText.words(AskTime.rewritten(trimmed)))
        var query = AskQuery(text: trimmed)
        query.maxMinutes = reader.readMinutes()
        query.mood = reader.readMood()
        query.everyoneUnchanged = reader.readEveryone()
        query.wantsTable = reader.readTable()
        query.mustUse = reader.readKitchenItems(context.kitchenNames)
        // A member's name ("something Lucy likes") is not a food word to search for. A name that is also a food
        // ("Olive", "Ginger") is dropped only where it is written exactly as the name, as `maskingNames` does.
        let written = Set(trimmed.components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty })
        let names = Set(context.household.members.compactMap { member -> String? in
            let name = member.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let words = FoodText.words(name)
            return words.count == 1 && name.count >= 2 && name != "Me" && written.contains(name) ? words[0] : nil
        })
        query.words = reader.remainingWords().filter { !names.contains($0) }
        return query
    }

    // MARK: - Private

    /// The soonest item with 0–3 days left (a negative `daysLeft` is past its date and never offered, KB-11);
    /// the first one listed wins a tie.
    private static func soonestExpiring(_ items: [ExpiringItem]) -> ExpiringItem? {
        var best: ExpiringItem? = nil
        for item in items where (0...3).contains(item.daysLeft) {
            guard !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            if best.map({ item.daysLeft < $0.daysLeft }) ?? true {
                best = item
            }
        }
        return best
    }

    /// A member with any food rule. Babies are left out: they eat their own food and are not part of
    /// "Everyone can eat it" (`TableFit.members`), so a baby's rules alone don't make the shortcut useful.
    private static func hasRule(_ member: HouseholdMember) -> Bool {
        guard member.stage != .baby else { return false }
        return member.eating != .everything
            || !member.neverInclude.isEmpty
            || !member.avoids.isEmpty
            || !member.allergies.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !member.dislikes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || member.keepsKosher
            || member.keepsHalal
    }
}

/// Times for the "Ready by" shortcut, in the phone's time zone.
private enum AskClock {
    /// "1815".
    static func hoursAndMinutes(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        return (hour < 10 ? "0" : "") + String(hour) + (minute < 10 ? "0" : "") + String(minute)
    }

    /// "6:15": 12-hour clock without am or pm.
    static func clockTime(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = (parts.hour ?? 0) % 12
        let minute = parts.minute ?? 0
        return String(hour == 0 ? 12 : hour) + ":" + (minute < 10 ? "0" : "") + String(minute)
    }

    /// The next quarter hour at or after `date` (18:05 → 18:15; 18:15:00 stays).
    static func roundedUpToQuarterHour(_ date: Date) -> Date {
        guard let hourStart = Calendar.current.dateInterval(of: .hour, for: date)?.start else { return date }
        let quarters = (date.timeIntervalSince(hourStart) / 900).rounded(.up)
        return hourStart.addingTimeInterval(quarters * 900)
    }
}

/// Reads typed ask text, one kind of phrase at a time. Every word that a phrase uses is marked, so what is left at the
/// end, without filler, becomes the query's `words`. All word lists are `FoodText` words (lowercased, singular).
private struct AskReader {
    let tokens: [String]
    private var used: [Bool]

    init(_ tokens: [String]) {
        self.tokens = tokens
        self.used = Array(repeating: false, count: tokens.count)
    }

    // MARK: Time

    /// "in 45 minutes", "under 20 min", "30-minute", "an hour", "half an hour", "2 hours" win over quick, fast, easy
    /// and weeknight (30 minutes). The first phrase in the text counts. Hour phrases with a decimal, a fraction or
    /// "and a half" reach the reader already rewritten as minutes (`AskTime`).
    mutating func readMinutes() -> Int? {
        var minutes: Int? = nil
        for index in tokens.indices {
            if let found = timePhrase(at: index) {
                mark(found.range)
                markAround(found.range)
                minutes = found.minutes
                break
            }
        }
        var quick = false
        for index in tokens.indices where AskWords.quick.contains(tokens[index]) {
            used[index] = true
            quick = true
        }
        return minutes ?? (quick ? 30 : nil)
    }

    private func timePhrase(at index: Int) -> (range: ClosedRange<Int>, minutes: Int)? {
        let word = tokens[index]
        if word == "half", index + 2 < tokens.count, tokens[index + 1] == "an" || tokens[index + 1] == "a",
           AskWords.hour.contains(tokens[index + 2]) {
            return (index...index + 2, 30)
        }
        if word == "an" || word == "a" || word == "one", index + 1 < tokens.count, AskWords.hour.contains(tokens[index + 1]) {
            return (index...index + 1, 60)
        }
        guard index + 1 < tokens.count, let number = AskWords.number(word), number > 0, number <= 600 else { return nil }
        let unit = tokens[index + 1]
        if AskWords.minute.contains(unit) {
            return (index...index + 1, number)
        }
        // Hours mostly arrive as minutes already (`AskTime`). A number of hours right after another number is the end
        // of a decimal or fraction that the words split apart ("11/2 hours" reads "11", "2", "hour"), not 2 hours.
        if AskWords.hour.contains(unit), number <= 10, index == 0 || AskWords.number(tokens[index - 1]) == nil {
            return (index...index + 1, number * 60)
        }
        return nil
    }

    /// Marks the words around a time phrase ("ready in", "under", "less than", "at most" before it; "or less", "or so",
    /// "max", "tops" after it), so they don't end up as search words.
    private mutating func markAround(_ range: ClosedRange<Int>) {
        var before = range.lowerBound - 1
        while before >= 0, !used[before], AskWords.timeLead.contains(tokens[before]) {
            used[before] = true
            before -= 1
        }
        var after = range.upperBound + 1
        while after < tokens.count, !used[after], AskWords.timeTail.contains(tokens[after]) {
            used[after] = true
            after += 1
        }
    }

    // MARK: Mood, everyone, table

    /// new, different, surprise → explore; comfort, familiar, classic → familiar; fancy, special, impress → gourmet.
    /// The first mood word in the text counts; every mood word is used up.
    mutating func readMood() -> CookingMood? {
        var mood: CookingMood? = nil
        for index in tokens.indices {
            let word = tokens[index]
            let found: CookingMood?
            if AskWords.explore.contains(word) {
                // "New Mexican" and "New England" are places, not a mood.
                if word == "new", index + 1 < tokens.count, AskWords.placesAfterNew.contains(tokens[index + 1]) { continue }
                found = .explore
            } else if AskWords.familiar.contains(word) {
                found = .familiar
            } else if AskWords.gourmet.contains(word) {
                found = .gourmet
            } else {
                found = nil
            }
            if let found {
                used[index] = true
                if mood == nil { mood = found }
            }
        }
        return mood
    }

    /// everyone, everybody, "all of us", "whole family".
    mutating func readEveryone() -> Bool {
        var found = false
        for index in tokens.indices {
            if AskWords.everyone.contains(tokens[index]) {
                used[index] = true
                found = true
            }
            for phrase in AskWords.everyonePhrases where matches(phrase, at: index) {
                mark(index...index + phrase.count - 1)
                found = true
            }
        }
        return found
    }

    /// ask, vote or poll together with table or family.
    mutating func readTable() -> Bool {
        let verbs = tokens.indices.filter { AskWords.tableVerbs.contains(tokens[$0]) }
        let nouns = tokens.indices.filter { AskWords.tableNouns.contains(tokens[$0]) }
        guard !verbs.isEmpty, !nouns.isEmpty else { return false }
        for index in verbs + nouns {
            used[index] = true
        }
        return true
    }

    // MARK: Kitchen items

    /// Kitchen items the text names, in text order. Each run of words that are not filler and not used yet (split at
    /// "and", "or" and filler) is read as an ingredient and matched with `PantryMatch` ("salmon" is the kitchen's
    /// "Salmon fillets"; "chicken" is not its "Chicken broth"), the first kitchen item that matches winning. Only that
    /// item's words and the run's descriptors are used up: the run's other food words stay search words ("chicken
    /// tacos" with Chicken in the kitchen: Chicken, and "taco" to search for) and are read again for another kitchen
    /// item ("chicken kale": Chicken and Kale).
    mutating func readKitchenItems(_ kitchenNames: [String]) -> [String] {
        var items: [PantryTerm] = []
        var seen = Set<String>()
        for name in kitchenNames {
            let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            let term = PantryTerm(name)
            if !term.words.isEmpty { items.append(term) }
        }
        guard !items.isEmpty else { return [] }

        /// Each kitchen item found, with the index of its first word in the text.
        var found: [(name: String, at: Int)] = []
        var reading = true
        while reading {
            // Every pass uses up at least one word, so this ends.
            reading = false
            for run in runs() {
                let food = run.filter { !AskWords.descriptors.contains(tokens[$0]) }
                guard !food.isEmpty else { continue }
                let key = IngredientKey(keyword: nil, name: food.map { tokens[$0] }.joined(separator: " "))
                guard let item = items.first(where: { PantryMatch.matches(key, $0) }) else { continue }
                let itemWords = Set(item.words)
                let named = food.filter { itemWords.contains(tokens[$0]) || itemWords.contains(FoodText.stem(tokens[$0])) }
                guard let first = named.first else { continue }
                for index in run where AskWords.descriptors.contains(tokens[index]) {
                    used[index] = true
                }
                for index in named {
                    used[index] = true
                }
                reading = true
                if !found.contains(where: { $0.name == item.name }) {
                    found.append((item.name, first))
                }
            }
        }
        return found.sorted { $0.at < $1.at }.map { $0.name }
    }

    /// Runs of consecutive indices that are not used, not filler and not "and"/"or".
    private func runs() -> [[Int]] {
        var result: [[Int]] = []
        var current: [Int] = []
        for index in tokens.indices {
            let word = tokens[index]
            if used[index] || AskWords.filler.contains(word) || AskWords.runBreaks.contains(word) {
                if !current.isEmpty { result.append(current) }
                current = []
            } else {
                current.append(index)
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    // MARK: What is left

    /// The words no phrase used, without filler, in text order.
    func remainingWords() -> [String] {
        tokens.indices.filter { !used[$0] && !AskWords.filler.contains(tokens[$0]) }.map { tokens[$0] }
    }

    // MARK: Helpers

    private func matches(_ phrase: [String], at index: Int) -> Bool {
        guard index + phrase.count <= tokens.count else { return false }
        for offset in phrase.indices where tokens[index + offset] != phrase[offset] {
            return false
        }
        return true
    }

    private mutating func mark(_ range: ClosedRange<Int>) {
        for index in range where index < used.count {
            used[index] = true
        }
    }
}

/// The word lists of (f8), as `FoodText` words so they compare with the typed text after stemming ("goes" → "go").
private enum AskWords {
    static let quick = words("quick fast easy weeknight")
    static let minute = words("min minute mins minutes")
    static let hour = words("hour hours hr hrs")
    static let timeLead = words("in under within about around less than at most no more ready done takes taking just only max maximum")
    static let timeTail = words("or less so under max maximum tops at most")
    static let explore = words("new different surprise")
    static let familiar = words("comfort familiar classic")
    static let gourmet = words("fancy special impress")
    static let placesAfterNew = words("mexican mexico england york orleans zealand")
    static let everyone = words("everyone everybody")
    static let everyonePhrases: [[String]] = [FoodText.words("all of us"), FoodText.words("whole family")]
    static let tableVerbs = words("ask vote poll")
    static let tableNouns = words("table family")
    static let filler = words("something anything with the a an for dinner tonight make cook want need can i we me us some use up before it goes bad please eat food")
    static let runBreaks = words("and or plus")
    /// The (g7) descriptors: "the leftover rice" is the kitchen's rice.
    static let descriptors = words("fresh large small medium boneless skinless chopped diced minced sliced ripe raw whole organic finely roughly peeled shredded grated crushed cooked leftover leftovers")

    /// A number written in digits ("45").
    static func number(_ word: String) -> Int? {
        guard !word.isEmpty, word.count <= 4, word.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(word)
    }

    private static func words(_ list: String) -> Set<String> {
        Set(FoodText.words(list))
    }
}

/// Time phrases that `FoodText.words` would break apart or read only in part ("1.5 hours" becomes "1", "5", "hour"),
/// rewritten as "<n> minutes" in the text as typed, before it is split, so the reader sees each one whole and uses up
/// all of its words. Hours: "1.5 hours", "1,5 hrs", ".5 hour", "1 1/2 hours", "1-1/2 hours", "1/2 hour", "1½ hours", "one and a
/// half hours", "an hour and a half", "half an hour", "a half-hour", "two hours", "2h"; with minutes: "1 hour 30
/// minutes", "an hour and 15 minutes", "1h30". Minutes in words or joined to their digits: "thirty minutes", "a
/// twenty-minute dinner", "30min". A range keeps its upper end: "20-30 minutes" is 30, "1 to 2 hours" is 2 hours. A
/// phrase over 600 minutes, the reader's limit, is left as typed, so "24-hour marinade" stays a description and is no
/// time cap; a phrase that comes to 0 minutes is dropped.
private enum AskTime {
    static func rewritten(_ text: String) -> String {
        let upperEnds = dropRangeStarts(text)
        let hours = rewrite(upperEnds, hourPattern, minutes: hourMinutes)
        return rewrite(hours, minutePattern, minutes: plainMinutes)
    }

    /// "20-30 minutes" becomes " 30 minutes": the start of a range and its dash or "to" are dropped when the end is a
    /// number with a time unit. "1-1/2 hours" is not a range (its end, "1/2", is no number with a unit), and neither
    /// is "4-6 people".
    private static func dropRangeStarts(_ text: String) -> String {
        guard let rangePattern, !text.isEmpty else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return rangePattern.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: " ")
    }

    // MARK: Patterns

    /// The start of a range and its separator, when the end that follows is a number with a time unit: "20-" in
    /// "20-30 minutes", "1 to " in "1 to 1.5 hours", "1 1/2-" in "1 1/2-2 hours". Every space run is atomic.
    private static let rangePattern = try? NSRegularExpression(
        pattern: [
            #"(?<![\w.,/])(?:\d+(?:[.,]\d+)?|\d+(?>\s+)\d\s*/\s*\d|\d\s*/\s*\d|\d*[½¼¾])"#,
            #"(?:(?>\s*)[-–—](?>\s*)|(?>\s+)to(?>\s+))"#,
            #"(?=(?:\d+(?:[.,]\d+)?|\d+[½¼¾])(?>\s*-?\s*)(?:hours?|hrs?|h|minutes?|mins?|m)(?![a-z]))"#,
        ].joined(),
        options: [.caseInsensitive]
    )

    /// Capture groups: 1 "one and a half" (its number); 2, 3, 4 "1 1/2" or "1-1/2"; 5, 6 "1/2"; 7, 8 "1½"; 9 "½"; 10 "2", "1.5",
    /// "1,5", ".5"; 11 "half an", "a half", "half"; 12 "an", "a", "one" to "five"; 13 "and a half" after the unit; 14 the
    /// minutes after it ("30 minutes", "15 min", "30m"); 15 the minutes right after an "h" ("1h30"). Every alternative
    /// starts with a digit, a letter or a fraction sign, and the spaces before a unit are atomic (`(?>…)`), so a long
    /// run of spaces can't make the search slow.
    private static let hourPattern = try? NSRegularExpression(
        pattern: [
            #"(?<![\w.,/])(?:"#,
            #"(\d+|an?|one|two|three|four|five)\s+and\s+(?:a\s+)?half"#,
            #"|(\d+)(?:(?>\s+)|(?>\s*)-(?>\s*))(\d)\s*/\s*(\d)"#,
            #"|(\d)\s*/\s*(\d)"#,
            #"|(\d+)\s*([½¼¾])"#,
            #"|([½¼¾])"#,
            #"|(\d*[.,]\d+|\d+)"#,
            #"|((?:a\s+)?half(?:\s+an?)?)"#,
            #"|(an?|one|two|three|four|five)"#,
            #")(?>\s*-?\s*)(?:hours?|hrs?|h)(?![a-z])"#,
            #"(\s+and\s+(?:a\s+)?half)?"#,
            #"(?:(?>\s*,?\s*)(?:and\s+)?(\d{1,2})\s*(?:minutes?|mins?|m)(?![a-z])|(?<=h)(\d{2})(?![a-z0-9]))?"#,
        ].joined(),
        options: [.caseInsensitive]
    )

    /// Minutes the reader can't see: in words ("thirty minutes", "forty-five min", "a twenty-minute dinner"; group 1)
    /// and digits joined to the unit ("30min", "45mins"; group 2), which `FoodText` keeps as one word.
    private static let minutePattern = try? NSRegularExpression(
        pattern: [
            #"(?:(?<![\w-])(twenty[\s-]?five|thirty[\s-]?five|forty[\s-]?five|ten|fifteen|twenty|thirty|forty|fifty|sixty|ninety)"#,
            #"(?>\s*-?\s*)(?:minutes?|mins?)"#,
            #"|(?<![\w.,/])(\d{1,3})(?:minutes?|mins?|m))(?![a-z])"#,
        ].joined(),
        options: [.caseInsensitive]
    )

    private static let fractions: [String: Double] = ["½": 0.5, "¼": 0.25, "¾": 0.75]

    private static let wordNumbers: [String: Int] = [
        "ten": 10, "fifteen": 15, "twenty": 20, "twentyfive": 25, "thirty": 30, "thirtyfive": 35, "forty": 40,
        "fortyfive": 45, "fifty": 50, "sixty": 60, "ninety": 90,
    ]

    // MARK: Reading a match

    /// Each match becomes " <n> minutes " (nothing when it comes to 0); a match it can't read, or one over 600 minutes,
    /// is left as typed.
    private static func rewrite(_ text: String, _ pattern: NSRegularExpression?,
                                minutes: (NSTextCheckingResult, String) -> Int?) -> String {
        guard let pattern, !text.isEmpty else { return text }
        let matches = pattern.matches(in: text, options: [], range: NSRange(text.startIndex..., in: text))
        guard !matches.isEmpty else { return text }
        var result = ""
        var cursor = text.startIndex
        for match in matches {
            guard let range = Range(match.range, in: text), range.lowerBound >= cursor,
                  let value = minutes(match, text), value <= 600 else { continue }
            result += text[cursor..<range.lowerBound]
            result += value > 0 ? " \(value) minutes " : " "
            cursor = range.upperBound
        }
        result += text[cursor...]
        return result
    }

    private static func hourMinutes(_ match: NSTextCheckingResult, in text: String) -> Int? {
        func group(_ index: Int) -> String? {
            AskTime.capture(index, of: match, in: text)
        }
        var hours: Double
        if let number = group(1) {
            guard let whole = amount(number) else { return nil }
            hours = whole + 0.5
        } else if let whole = group(2).flatMap(Double.init), let top = group(3).flatMap(Double.init),
                  let bottom = group(4).flatMap(Double.init) {
            guard bottom > 0 else { return nil }
            hours = whole + top / bottom
        } else if let top = group(5).flatMap(Double.init), let bottom = group(6).flatMap(Double.init) {
            guard bottom > 0 else { return nil }
            hours = top / bottom
        } else if let whole = group(7).flatMap(Double.init), let symbol = group(8), let part = fractions[symbol] {
            hours = whole + part
        } else if let symbol = group(9), let part = fractions[symbol] {
            hours = part
        } else if let number = group(10) {
            guard let value = Double(number.replacingOccurrences(of: ",", with: ".")) else { return nil }
            hours = value
        } else if group(11) != nil {
            hours = 0.5
        } else if let word = group(12), let value = amount(word) {
            hours = value
        } else {
            return nil
        }
        if group(13) != nil {
            hours += 0.5
        }
        var minutes = hours * 60
        if let extra = (group(14) ?? group(15)).flatMap(Double.init) {
            minutes += extra
        }
        guard minutes.isFinite, minutes >= 0 else { return nil }
        return Int(min(minutes, 100_000).rounded())
    }

    private static func plainMinutes(_ match: NSTextCheckingResult, in text: String) -> Int? {
        if let word = capture(1, of: match, in: text) {
            return wordNumbers[word.lowercased().filter { $0.isLetter }]
        }
        return capture(2, of: match, in: text).flatMap { Int($0) }
    }

    /// The text of capture group `index`; nil when the group took no part in the match.
    private static func capture(_ index: Int, of match: NSTextCheckingResult, in text: String) -> String? {
        guard index < match.numberOfRanges else { return nil }
        let range = match.range(at: index)
        guard range.location != NSNotFound, let bounds = Range(range, in: text) else { return nil }
        return String(text[bounds])
    }

    /// 1 for "a", "an" and "one", up to 5 for "five"; digits as written.
    private static func amount(_ word: String) -> Double? {
        switch word.lowercased() {
        case "a", "an", "one": return 1
        case "two": return 2
        case "three": return 3
        case "four": return 4
        case "five": return 5
        default: return Double(word)
        }
    }
}
