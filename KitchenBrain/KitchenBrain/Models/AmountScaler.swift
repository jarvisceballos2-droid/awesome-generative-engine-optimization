import Foundation

/// Scales recipe amounts for more or fewer plates (spec (g9), KB-23). Foundation only.
///
/// Every quantity in the text is scaled, not just the first: whole numbers, decimals, "1 1/2", "1/2", a number with a
/// fraction glyph ("1½", "1 ½") and lone glyphs (½ ¼ ¾ ⅓ ⅔ ⅛ ⅜ ⅝ ⅞). The fraction slash "⁄" (U+2044) counts as "/"
/// ("1⁄2", "1 1⁄2"). Fixed sizes keep their numbers: a parenthesised group
/// followed by a word ("2 (15-oz) cans"), a parenthesised group holding "-<letter>", "each" or "per" ("4 (6 oz each)"),
/// "<n> per …" ("2 tbsp per gallon") and "<n> inch thick/wide/long". Reference: `eng/proto/scaler.py`.
enum AmountScaler {
    /// Scales every quantity in an amount and leaves fixed sizes alone (spec (g) "Amounts" and its fixtures).
    static func scale(_ amount: String, by factor: Double) -> String {
        // Factor 1 returns the text unchanged; so does a factor that is not a positive number.
        guard factor.isFinite, factor > 0, abs(factor - 1) >= 0.001, !amount.isEmpty else { return amount }
        let text = Array(amount)
        let fixed = fixedSpans(in: text)
        var output = text
        // From the end, so the earlier ranges stay valid while replacing.
        for number in numberSpans(in: text).reversed() {
            if fixed.contains(where: { $0.overlaps(number.range) }) { continue }
            let scaled = number.value * factor
            guard number.value > 0, scaled < 1_000_000 else { continue }
            let kind = kind(after: number.range.upperBound, in: text)
            output.replaceSubrange(number.range, with: Array(format(scaled, kind: kind)))
        }
        return String(output)
    }

    /// Kitchen numbers: 3 → "3", 0.5 → "½", 1.25 → "1¼", 0.33 → "⅓", 2.7 → "2⅔", 1.96 → "2"; a nonzero amount is
    /// never shown smaller than "⅛" (0.06 → "⅛", never "0" or "0.1"). The fraction is the nearest of 0, ⅛, ¼, ⅓, ⅜,
    /// ½, ⅝, ⅔, ¾, ⅞ and 1 (spec (g9); the nearest to 2.7 is ⅔).
    static func format(_ value: Double) -> String {
        guard value.isFinite, value != 0 else { return "0" }
        if value < 0 { return "-" + format(-value) }
        if value >= 1e15 { return String(format: "%.0f", value) }
        let whole = value.rounded(.towardZero)
        let remainder = value - whole
        // The first of two equally near steps wins.
        var nearest = steps[0]
        for step in steps.dropFirst() where abs(step.value - remainder) < abs(nearest.value - remainder) {
            nearest = step
        }
        let wholeNumber = Int(whole)
        if nearest.value == 1 { return String(wholeNumber + 1) }
        if wholeNumber == 0 { return nearest.glyph.isEmpty ? "⅛" : nearest.glyph }
        return "\(wholeNumber)\(nearest.glyph)"
    }

    /// What a scaled number counts, read from the word after it.
    enum Kind {
        /// Cups, spoons, weights and volumes: simple kitchen fractions (¼ ⅓ ½ ⅔ ¾; ⅛ only under 1).
        case measure
        /// Cloves, slices, eggs, an onion: whole things. Under 2 it may be a half ("½ onion", "1½ lemons"); from 2 up
        /// it is a whole number ("8 cloves", never "7½ cloves").
        case count
    }

    /// The scaled number as a cook would read it for `kind`.
    static func format(_ value: Double, kind: Kind) -> String {
        guard value.isFinite, value > 0 else { return format(value) }
        switch kind {
        case .count:
            if value >= 2 { return String(Int(value.rounded())) }
            let halves = max(1, (value * 2).rounded())
            return format(halves / 2)
        case .measure:
            let whole = value.rounded(.towardZero)
            let remainder = value - whole
            let simple: [(value: Double, glyph: String)] = whole == 0
                ? [(0.125, "⅛"), (0.25, "¼"), (1.0 / 3, "⅓"), (0.5, "½"), (2.0 / 3, "⅔"), (0.75, "¾"), (1, "")]
                : [(0, ""), (0.25, "¼"), (1.0 / 3, "⅓"), (0.5, "½"), (2.0 / 3, "⅔"), (0.75, "¾"), (1, "")]
            var nearest = simple[0]
            for step in simple.dropFirst() where abs(step.value - remainder) < abs(nearest.value - remainder) {
                nearest = step
            }
            let wholeNumber = Int(whole)
            if nearest.value == 1 { return String(wholeNumber + 1) }
            if wholeNumber == 0 { return nearest.glyph }
            return "\(wholeNumber)\(nearest.glyph)"
        }
    }

    // MARK: - Private

    /// Units that are measured, not counted (lower case, singular and plural, with and without a full stop).
    private static let measureUnits: Set<String> = [
        "cup", "cups", "c", "tbsp", "tbs", "tablespoon", "tablespoons", "tsp", "teaspoon", "teaspoons",
        "oz", "ounce", "ounces", "lb", "lbs", "pound", "pounds", "g", "gram", "grams", "kg", "kilogram", "kilograms",
        "ml", "milliliter", "milliliters", "millilitre", "millilitres", "l", "liter", "liters", "litre", "litres",
        "pint", "pints", "quart", "quarts", "gallon", "gallons", "stick", "sticks", "can", "cans", "pinch", "pinches",
        "dash", "dashes", "handful", "handfuls", "bunch", "bunches",
    ]

    /// `.measure` when the first word after the number (letters only, right after it or after spaces or a hyphen)
    /// is a unit; else `.count`.
    private static func kind(after end: Int, in text: [Character]) -> Kind {
        var index = end
        while index < text.count, text[index].isWhitespace || text[index] == "-" { index += 1 }
        var word = ""
        while index < text.count, text[index].isLetter {
            word.append(text[index])
            index += 1
        }
        return measureUnits.contains(word.lowercased()) ? .measure : .count
    }

    private static let steps: [(value: Double, glyph: String)] = [
        (0, ""), (0.125, "⅛"), (0.25, "¼"), (1.0 / 3, "⅓"), (0.375, "⅜"), (0.5, "½"),
        (0.625, "⅝"), (2.0 / 3, "⅔"), (0.75, "¾"), (0.875, "⅞"), (1, ""),
    ]

    private static let glyphValues: [Character: Double] = [
        "½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "⅛": 0.125, "⅜": 0.375, "⅝": 0.625, "⅞": 0.875,
    ]

    private struct NumberSpan {
        var range: Range<Int>
        /// 0 when the text is not a usable number ("3/0"), so it is left alone.
        var value: Double
    }

    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    private static func isGlyph(_ character: Character) -> Bool {
        glyphValues[character] != nil
    }

    /// "/" or the fraction slash "⁄" (U+2044) of typeset fractions ("1⁄2").
    private static func isFractionSlash(_ character: Character) -> Bool {
        character == "/" || character == "\u{2044}"
    }

    /// A word character for "whole word" checks: letters, digits, fraction glyphs and "_".
    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    private static func isASCIILetter(_ character: Character) -> Bool {
        character.isASCII && character.isLetter
    }

    /// End of the run of ASCII digits starting at `start` (== start when there is none).
    private static func digitRunEnd(_ text: [Character], from start: Int) -> Int {
        var index = start
        while index < text.count, isDigit(text[index]) { index += 1 }
        return index
    }

    private static func number(_ text: [Character], _ range: Range<Int>) -> Double {
        Double(String(text[range])) ?? 0
    }

    /// The quantities, left to right, without overlaps: "1 1/2", "1 ½", "1/2", "1⁄2", "1.5", "2½", "½".
    private static func numberSpans(in text: [Character]) -> [NumberSpan] {
        var spans: [NumberSpan] = []
        var index = 0
        while index < text.count {
            let character = text[index]
            if let glyph = glyphValues[character] {
                spans.append(NumberSpan(range: index..<index + 1, value: glyph))
                index += 1
                continue
            }
            guard isDigit(character) else {
                index += 1
                continue
            }
            let wholeEnd = digitRunEnd(text, from: index)
            // "1 1/2" (digits, whitespace, digits, "/", digits) and "1 ½" (digits, whitespace, a glyph) are one
            // quantity each, as `CookTimes` reads them.
            var cursor = wholeEnd
            while cursor < text.count, text[cursor].isWhitespace { cursor += 1 }
            if cursor > wholeEnd, cursor < text.count {
                if let glyph = glyphValues[text[cursor]] {
                    spans.append(NumberSpan(range: index..<cursor + 1, value: number(text, index..<wholeEnd) + glyph))
                    index = cursor + 1
                    continue
                }
                let numeratorEnd = digitRunEnd(text, from: cursor)
                if numeratorEnd > cursor, numeratorEnd < text.count, isFractionSlash(text[numeratorEnd]) {
                    let denominatorEnd = digitRunEnd(text, from: numeratorEnd + 1)
                    if denominatorEnd > numeratorEnd + 1 {
                        let denominator = number(text, numeratorEnd + 1..<denominatorEnd)
                        let value = denominator > 0
                            ? number(text, index..<wholeEnd) + number(text, cursor..<numeratorEnd) / denominator
                            : 0
                        spans.append(NumberSpan(range: index..<denominatorEnd, value: value))
                        index = denominatorEnd
                        continue
                    }
                }
            }
            // "1/2", "1⁄2".
            if wholeEnd < text.count, isFractionSlash(text[wholeEnd]) {
                let denominatorEnd = digitRunEnd(text, from: wholeEnd + 1)
                if denominatorEnd > wholeEnd + 1 {
                    let denominator = number(text, wholeEnd + 1..<denominatorEnd)
                    let value = denominator > 0 ? number(text, index..<wholeEnd) / denominator : 0
                    spans.append(NumberSpan(range: index..<denominatorEnd, value: value))
                    index = denominatorEnd
                    continue
                }
            }
            // "2", "1.5", "2½".
            var end = wholeEnd
            if end + 1 < text.count, text[end] == ".", isDigit(text[end + 1]) {
                end = digitRunEnd(text, from: end + 1)
            }
            var value = number(text, index..<end)
            if end < text.count, let glyph = glyphValues[text[end]] {
                value += glyph
                end += 1
            }
            spans.append(NumberSpan(range: index..<end, value: value))
            index = end
        }
        return spans
    }

    /// The fixed sizes, left to right, without overlaps (the first rule that matches at a position wins).
    private static func fixedSpans(in text: [Character]) -> [Range<Int>] {
        var spans: [Range<Int>] = []
        var index = 0
        while index < text.count {
            if let end = parenthesisedSize(text, at: index)
                ?? perRate(text, at: index)
                ?? inchSize(text, at: index) {
                spans.append(index..<end)
                index = end
            } else {
                index += 1
            }
        }
        return spans
    }

    /// "(15-oz)" before a word, or a parenthesised group holding "-<letter>", "each" or "per": end after ")".
    private static func parenthesisedSize(_ text: [Character], at start: Int) -> Int? {
        guard text[start] == "(", let close = text[(start + 1)...].firstIndex(of: ")") else { return nil }
        var after = close + 1
        while after < text.count, text[after].isWhitespace { after += 1 }
        if after < text.count, isASCIILetter(text[after]) { return close + 1 }
        for position in (start + 1)..<close {
            if text[position] == "-", position + 1 < close, isASCIILetter(text[position + 1]) { return close + 1 }
            if isWord("each", in: text, at: position) || isWord("per", in: text, at: position) { return close + 1 }
        }
        return nil
    }

    /// "<n> … per": a number, then anything up to a comma or "(" that ends in the word "per" (the last one).
    private static func perRate(_ text: [Character], at start: Int) -> Int? {
        guard isDigit(text[start]) || isGlyph(text[start]) else { return nil }
        var limit = start + 1
        while limit < text.count, text[limit] != ",", text[limit] != "(" { limit += 1 }
        var position = limit - 3
        while position > start {
            if isWord("per", in: text, at: position) { return position + 3 }
            position -= 1
        }
        return nil
    }

    /// "1 inch thick", "½-inch-wide", "2 inches long": end after the last word.
    private static func inchSize(_ text: [Character], at start: Int) -> Int? {
        var index = start
        while index < text.count, isDigit(text[index]) || isGlyph(text[index]) || text[index] == "." || isFractionSlash(text[index]) {
            index += 1
        }
        guard index > start else { return nil }
        while index < text.count, text[index].isWhitespace || text[index] == "-" { index += 1 }
        guard matches("inch", in: text, at: index) else { return nil }
        index += 4
        if matches("es", in: text, at: index) { index += 2 }
        let gapStart = index
        while index < text.count, text[index].isWhitespace || text[index] == "-" { index += 1 }
        guard index > gapStart else { return nil }
        for word in ["thick", "wide", "long"] where matches(word, in: text, at: index) {
            let end = index + word.count
            if end == text.count || !isWordCharacter(text[end]) { return end }
        }
        return nil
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

    /// `word` at `position` as a whole word, ignoring case.
    private static func isWord(_ word: String, in text: [Character], at position: Int) -> Bool {
        guard matches(word, in: text, at: position) else { return false }
        let end = position + word.count
        let startsWord = position == 0 || !isWordCharacter(text[position - 1])
        let endsWord = end == text.count || !isWordCharacter(text[end])
        return startsWord && endsWord
    }
}
