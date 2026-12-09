import Foundation

/// Turns food text into comparable words. Shared by FoodRules, AllergyText, PantryMatch and CategoryGuesser.
enum FoodText {
    /// Lowercased; canonically decomposed with nonspacing marks dropped ("crème" → "creme"); apostrophes
    /// (' and ’) removed ("za'atar" → "zaatar"); split on every character that is not a letter or a digit;
    /// each word stemmed. "Red Bell Peppers" → ["red", "bell", "pepper"]; "peanut-free" → ["peanut", "free"].
    static func words(_ text: String) -> [String] {
        // Plain ASCII text (almost every cookbook line) needs no decomposition: its letters are A-Z and a-z, its
        // digits 0-9, and it holds no nonspacing marks and no typographic apostrophe. Same result as the general path.
        var isASCII = true
        for byte in text.utf8 where byte >= 0x80 {
            isASCII = false
            break
        }
        return isASCII ? asciiWords(text) : unicodeWords(text)
    }

    /// Singular form, spec (g) "Words".
    static func stem(_ word: String) -> String {
        if let known = irregular[word] { return known }
        let bytes = Array(word.utf8)
        let length = bytes.allSatisfy({ $0 < 0x80 }) ? bytes.count : word.count
        if length <= 3 { return word }
        if length > 4, ends(bytes, "ies") { return String(decoding: bytes.dropLast(3), as: UTF8.self) + "y" }
        if ends(bytes, "oes") { return String(decoding: bytes.dropLast(2), as: UTF8.self) }
        if ends(bytes, "shes") || ends(bytes, "ches") || ends(bytes, "xes") || ends(bytes, "sses") || ends(bytes, "zes") {
            return String(decoding: bytes.dropLast(2), as: UTF8.self)
        }
        if ends(bytes, "ss") || ends(bytes, "us") || ends(bytes, "is") { return word }
        if ends(bytes, "s") { return String(decoding: bytes.dropLast(1), as: UTF8.self) }
        return word
    }

    /// Start indices where `needle` occurs in `hay` as whole consecutive words. Empty for an empty needle.
    static func positions(of needle: [String], in hay: [String]) -> [Int] {
        let count = needle.count
        guard count > 0, count <= hay.count else { return [] }
        var found: [Int] = []
        for start in 0...(hay.count - count) where occurs(needle, in: hay, at: start) {
            found.append(start)
        }
        return found
    }

    /// True when `needle` occurs in `hay` as whole consecutive words; false for an empty needle.
    static func contains(_ needle: [String], in hay: [String]) -> Bool {
        let count = needle.count
        guard count > 0, count <= hay.count else { return false }
        for start in 0...(hay.count - count) where occurs(needle, in: hay, at: start) {
            return true
        }
        return false
    }

    // MARK: - Private

    /// Spec (g1) step 3, then the plurals of foods that end in "i". Step 2 keeps every word ending in "is" as it is
    /// (for "manis", "bilis", "pastis"), so without these "kiwis" would never meet "kiwi", nor "salamis" the pork line
    /// "salami", nor "rotis" the wheat line "roti".
    private static let irregular: [String: String] = [
        "leaves": "leaf", "loaves": "loaf", "halves": "half", "calves": "calf", "knives": "knife", "geese": "goose",
        "chilies": "chili", "chillies": "chili", "chilis": "chili", "chiles": "chili", "chile": "chili", "chilli": "chili",
        "cookies": "cookie", "brownies": "brownie", "molasses": "molasses", "hummus": "hummus", "couscous": "couscous",
        "asparagus": "asparagus", "citrus": "citrus", "swiss": "swiss", "grits": "grits", "anise": "anise",
        "species": "species", "series": "series", "lettuces": "lettuce", "octopuses": "octopus", "octopi": "octopus",
        "radishes": "radish", "dishes": "dish", "fishes": "fish", "shellfishes": "shellfish", "tomatoes": "tomato",
        "potatoes": "potato", "mangoes": "mango", "molluscs": "mollusc", "mollusks": "mollusk",
        "kiwis": "kiwi", "zucchinis": "zucchini", "salamis": "salami", "pepperonis": "pepperoni", "pastramis": "pastrami",
        "martinis": "martini", "paninis": "panini", "blinis": "blini", "rotis": "roti", "chapatis": "chapati",
        "puris": "puri", "raviolis": "ravioli", "pierogis": "pierogi", "cannolis": "cannoli", "calamaris": "calamari",
        "creminis": "cremini", "criminis": "crimini", "porcinis": "porcini", "enokis": "enoki", "lassis": "lassi",
    ]

    /// True when `needle` (not empty) starts at `start` in `hay`; the caller keeps `start + needle.count <= hay.count`.
    private static func occurs(_ needle: [String], in hay: [String], at start: Int) -> Bool {
        var offset = 0
        while offset < needle.count {
            if hay[start + offset] != needle[offset] { return false }
            offset += 1
        }
        return true
    }

    /// True when the UTF-8 bytes end with the ASCII `suffix`.
    private static func ends(_ bytes: [UInt8], _ suffix: StaticString) -> Bool {
        let count = suffix.utf8CodeUnitCount
        guard bytes.count >= count else { return false }
        return suffix.withUTF8Buffer { tail in
            var index = 0
            let offset = bytes.count - count
            while index < count {
                if bytes[offset + index] != tail[index] { return false }
                index += 1
            }
            return true
        }
    }

    /// `words(_:)` for text whose bytes are all ASCII.
    private static func asciiWords(_ text: String) -> [String] {
        var result: [String] = []
        var current: [UInt8] = []
        current.reserveCapacity(24)
        for byte in text.utf8 {
            switch byte {
            case 0x41...0x5A:                       // A-Z
                current.append(byte + 0x20)
            case 0x61...0x7A, 0x30...0x39:          // a-z, 0-9
                current.append(byte)
            case 0x27:                              // ' is removed, joining its neighbours
                continue
            default:
                if !current.isEmpty {
                    result.append(stem(String(decoding: current, as: UTF8.self)))
                    current.removeAll(keepingCapacity: true)
                }
            }
        }
        if !current.isEmpty {
            result.append(stem(String(decoding: current, as: UTF8.self)))
        }
        return result
    }

    /// `words(_:)` for any text: spec (g1) step 1, literally.
    private static func unicodeWords(_ text: String) -> [String] {
        let decomposed = text.lowercased().decomposedStringWithCanonicalMapping
        var kept = String.UnicodeScalarView()
        for scalar in decomposed.unicodeScalars {
            if scalar.properties.generalCategory == .nonspacingMark { continue }
            if scalar == "'" || scalar == "\u{2019}" { continue }
            kept.append(scalar)
        }
        var result: [String] = []
        var current = ""
        for character in String(kept) {
            if character.isLetter || character.isNumber {
                current.append(character)
            } else if !current.isEmpty {
                result.append(stem(current))
                current = ""
            }
        }
        if !current.isEmpty {
            result.append(stem(current))
        }
        return result
    }
}
