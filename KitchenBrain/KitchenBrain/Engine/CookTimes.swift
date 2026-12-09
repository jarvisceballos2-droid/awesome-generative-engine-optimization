import Foundation

/// Cooking times in a recipe step (spec (g9), KB-14). Replaces `StepTimer`. Foundation only.
///
/// A duration is a number ("20", "2.5"), a fraction ("1 1/2", "1/2", "1½", "1 ½", "½"; the fraction slash "⁄" counts as
/// "/", so "1⁄2" and "1 1⁄2" too) or a range ("10-12", "10 to 12", the
/// upper end counts) followed by a unit word: seconds/second/secs/sec/s, minutes/minute/mins/min/m, hours/hour/hrs/hr/h,
/// as whole words in any case ("10-minute" counts too). "<h> hour(s) <m> minute(s)" (also "1 hr and 15 min") is one
/// duration. Words like "overnight" or "an hour" are not durations.
enum CookTimes {
    /// Minutes for the step's timer: the longest duration in the step; a range uses its upper end; hours and minutes
    /// written together add up. "Simmer 20 minutes" → 20; "10-12 min" → 12; "1 hour" → 60; "1 1/2 hours" → 90;
    /// "1 hour 15 minutes" → 75; "2 minced garlic cloves" → nil; "30 seconds" → nil; over 12 hours → nil.
    static func minutes(in step: String) -> Int? {
        let durations = scan(step)
        // Seconds alone never start a timer.
        guard durations.contains(where: { !$0.isSeconds }), let longest = durations.map(\.minutes).max() else { return nil }
        return longest <= maxTimerMinutes ? longest : nil
    }

    /// Every duration in the step in order, in whole minutes (seconds round up to 1).
    static func allMinutes(in step: String) -> [Int] {
        scan(step).map(\.minutes)
    }

    // MARK: - Private

    private static let maxTimerMinutes = 720

    private enum Unit {
        case seconds, minutes, hours
    }

    private struct Duration {
        var minutes: Int
        var isSeconds: Bool
    }

    /// Longest first within each unit; each must stand as a whole word.
    private static let unitWords: [(word: String, unit: Unit)] = [
        ("seconds", .seconds), ("second", .seconds), ("secs", .seconds), ("sec", .seconds), ("s", .seconds),
        ("minutes", .minutes), ("minute", .minutes), ("mins", .minutes), ("min", .minutes), ("m", .minutes),
        ("hours", .hours), ("hour", .hours), ("hrs", .hours), ("hr", .hours), ("h", .hours),
    ]

    private static let glyphValues: [Character: Double] = [
        "½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "⅛": 0.125, "⅜": 0.375, "⅝": 0.625, "⅞": 0.875,
    ]

    private static func scan(_ step: String) -> [Duration] {
        let text = Array(step)
        var durations: [Duration] = []
        var index = 0
        while index < text.count {
            guard startsNumber(text, at: index), let found = duration(text, at: index) else {
                index += 1
                continue
            }
            if found.minutes > 0 {
                durations.append(Duration(minutes: wholeMinutes(found.minutes), isSeconds: found.unit == .seconds))
            }
            index = found.end
        }
        return durations
    }

    /// A number can start here: a digit or glyph that does not continue a word, a number or a time of day.
    private static func startsNumber(_ text: [Character], at index: Int) -> Bool {
        guard isDigit(text[index]) || glyphValues[text[index]] != nil else { return false }
        guard index > 0 else { return true }
        let before = text[index - 1]
        return !(before.isLetter || before.isNumber || before == "." || isFractionSlash(before) || before == ":")
    }

    /// One duration starting at `start`, in minutes (not yet rounded), with its unit and where it ends.
    private static func duration(_ text: [Character], at start: Int) -> (minutes: Double, unit: Unit, end: Int)? {
        guard let amount = quantity(text, at: start), let unit = unit(text, at: amount.end) else { return nil }
        switch unit.unit {
        case .seconds:
            return (amount.value / 60, .seconds, unit.end)
        case .minutes:
            return (amount.value, .minutes, unit.end)
        case .hours:
            var total = amount.value * 60
            var end = unit.end
            // "1 hour 15 minutes", "1 hr and 15 min".
            var cursor = unit.end
            while cursor < text.count, isSpace(text[cursor]) { cursor += 1 }
            if cursor > unit.end, isWord("and", in: text, at: cursor) {
                cursor += 3
                let afterAnd = cursor
                while cursor < text.count, isSpace(text[cursor]) { cursor += 1 }
                if cursor == afterAnd { cursor = text.count }
            }
            if cursor > unit.end, cursor < text.count, startsNumber(text, at: cursor),
               let extra = quantity(text, at: cursor), let extraUnit = self.unit(text, at: extra.end),
               extraUnit.unit == .minutes {
                total += extra.value
                end = extraUnit.end
            }
            return (total, .hours, end)
        }
    }

    /// A number or a range at `start`; a range gives its upper end.
    private static func quantity(_ text: [Character], at start: Int) -> (value: Double, end: Int)? {
        guard let first = number(text, at: start) else { return nil }
        guard let separatorEnd = rangeSeparator(text, at: first.end),
              separatorEnd < text.count, startsAfterSeparator(text, at: separatorEnd),
              let second = number(text, at: separatorEnd) else {
            return first
        }
        return (max(first.value, second.value), second.end)
    }

    /// The second number of a range must start right after the separator ("10-12", "10 to 12").
    private static func startsAfterSeparator(_ text: [Character], at index: Int) -> Bool {
        isDigit(text[index]) || glyphValues[text[index]] != nil
    }

    /// "-", "–" or "—" (spaces allowed around it), or " to ": the index after it.
    private static func rangeSeparator(_ text: [Character], at start: Int) -> Int? {
        var index = start
        while index < text.count, isSpace(text[index]) { index += 1 }
        guard index < text.count else { return nil }
        if text[index] == "-" || text[index] == "–" || text[index] == "—" {
            index += 1
        } else if index > start, isWord("to", in: text, at: index) {
            index += 2
            guard index < text.count, isSpace(text[index]) else { return nil }
        } else {
            return nil
        }
        while index < text.count, isSpace(text[index]) { index += 1 }
        return index
    }

    /// "20", "2.5", "1 1/2", "1 1⁄2", "1/2", "1⁄2", "1½", "1 ½", "½".
    private static func number(_ text: [Character], at start: Int) -> (value: Double, end: Int)? {
        guard start < text.count else { return nil }
        if let glyph = glyphValues[text[start]] { return (glyph, start + 1) }
        guard isDigit(text[start]) else { return nil }
        let wholeEnd = digitRunEnd(text, from: start)
        let whole = value(text, start..<wholeEnd)
        // "1 1/2" or "1 ½".
        var cursor = wholeEnd
        while cursor < text.count, isSpace(text[cursor]) { cursor += 1 }
        if cursor > wholeEnd, cursor < text.count {
            if let glyph = glyphValues[text[cursor]] { return (whole + glyph, cursor + 1) }
            if let fraction = fraction(text, at: cursor) { return (whole + fraction.value, fraction.end) }
        }
        // "1/2".
        if let fraction = fraction(text, at: start) { return fraction }
        // "2.5", "1½".
        var end = wholeEnd
        var amount = whole
        if end + 1 < text.count, text[end] == ".", isDigit(text[end + 1]) {
            end = digitRunEnd(text, from: end + 1)
            amount = value(text, start..<end)
        }
        if end < text.count, let glyph = glyphValues[text[end]] {
            amount += glyph
            end += 1
        }
        return (amount, end)
    }

    /// "1/2" or "1⁄2" at `start` (digits, a fraction slash, digits, nonzero denominator).
    private static func fraction(_ text: [Character], at start: Int) -> (value: Double, end: Int)? {
        let numeratorEnd = digitRunEnd(text, from: start)
        guard numeratorEnd > start, numeratorEnd < text.count, isFractionSlash(text[numeratorEnd]) else { return nil }
        let denominatorEnd = digitRunEnd(text, from: numeratorEnd + 1)
        guard denominatorEnd > numeratorEnd + 1 else { return nil }
        let denominator = value(text, (numeratorEnd + 1)..<denominatorEnd)
        guard denominator > 0 else { return nil }
        return (value(text, start..<numeratorEnd) / denominator, denominatorEnd)
    }

    /// A unit word after a number: optional spaces or one hyphen ("10-minute"), then the word.
    private static func unit(_ text: [Character], at start: Int) -> (unit: Unit, end: Int)? {
        var index = start
        while index < text.count, isSpace(text[index]) { index += 1 }
        if index == start, index < text.count, text[index] == "-" { index += 1 }
        for candidate in unitWords where matches(candidate.word, in: text, at: index) {
            let end = index + candidate.word.count
            if end == text.count || !(text[end].isLetter || text[end].isNumber) {
                return (candidate.unit, end)
            }
        }
        return nil
    }

    private static func wholeMinutes(_ minutes: Double) -> Int {
        // Round away float noise first ("1/3 hour" is 20 minutes, not 21), then up to a whole minute.
        let capped = min(minutes, 1_000_000)
        let cleaned = (capped * 1000).rounded() / 1000
        return max(Int(cleaned.rounded(.up)), 1)
    }

    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    /// "/" or the fraction slash "⁄" (U+2044) of typeset fractions ("1⁄2").
    private static func isFractionSlash(_ character: Character) -> Bool {
        character == "/" || character == "\u{2044}"
    }

    /// A space inside one line (a no-break space counts; a line break does not).
    private static func isSpace(_ character: Character) -> Bool {
        character.isWhitespace && !character.isNewline
    }

    private static func digitRunEnd(_ text: [Character], from start: Int) -> Int {
        var index = start
        while index < text.count, isDigit(text[index]) { index += 1 }
        return index
    }

    private static func value(_ text: [Character], _ range: Range<Int>) -> Double {
        Double(String(text[range])) ?? 0
    }

    /// `word` (lower case) at `position`, ignoring case.
    private static func matches(_ word: String, in text: [Character], at position: Int) -> Bool {
        let letters = Array(word)
        guard position >= 0, position + letters.count <= text.count else { return false }
        for (offset, letter) in letters.enumerated() where text[position + offset].lowercased() != String(letter) {
            return false
        }
        return true
    }

    /// `word` at `position`, followed by something that is not a letter or digit.
    private static func isWord(_ word: String, in text: [Character], at position: Int) -> Bool {
        guard matches(word, in: text, at: position) else { return false }
        let end = position + word.count
        return end == text.count || !(text[end].isLetter || text[end].isNumber)
    }
}
