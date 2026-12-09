import Foundation

/// What a person typed under "Something else" (Never include, Doesn't eat) or "Never cook with…".
struct FoodList: Hashable, Sendable {
    /// Whole classes the text names: "nuts" → [.treeNut, .peanut]; "seafood" → [.fish, .shellfish]; "mayo" → [.egg].
    var classes: Set<Allergen> = []
    /// Tags the text names: "pork" → [.pork]; "spicy food" → [.spicy]; "mushrooms" → [.mushrooms].
    var tags: Set<FoodTag> = []
    /// Every term as `FoodText.words`, for whole-word matching against ingredient names and titles.
    var terms: [[String]] = []
    /// Terms, as typed and trimmed, that named no class and no tag: they still block by name. Settings shows each
    /// under the text field (KB-02): `Kitchen Brain couldn't match "kiwi" to its food list. It still leaves out
    /// dishes that name it.`
    var unmatched: [String] = []

    var isEmpty: Bool { classes.isEmpty && tags.isEmpty && terms.isEmpty }
}

enum AllergyText {
    /// Spec (g) "Free text".
    static func parse(_ text: String) -> FoodList {
        var list = FoodList()
        var unmatchedWords: [[String]] = []
        for typed in typedTerms(text) {
            // Step 2: stemmed words without filler.
            let all = FoodText.words(typed)
            let words = all.filter { !filler.contains($0) }
            if words.isEmpty { continue }
            let named = classify(words, typed: typed)
            list.classes.formUnion(named.classes)
            list.tags.formUnion(named.tags)
            // Step 5. A term repeated with the same words ("kiwi, Kiwi") is listed once.
            if !list.terms.contains(words) { list.terms.append(words) }
            // A food name with a filler word inside ("corn on the cob", "cream of tartar") never occurs in a dish
            // without that word, so the name with only its outer filler trimmed is a term too. It still leaves out
            // the dishes that name it, as the KB-02 warning promises.
            if let first = all.firstIndex(where: { !filler.contains($0) }),
               let last = all.lastIndex(where: { !filler.contains($0) }) {
                let name = Array(all[first...last])
                if name != words, !list.terms.contains(name) { list.terms.append(name) }
            }
            if named.classes.isEmpty, named.tags.isEmpty, !unmatchedWords.contains(words) {
                unmatchedWords.append(words)
                list.unmatched.append(typed)
            }
        }
        return list
    }

    // MARK: - Private

    /// A class word or tag word of step 3, as `FoodText.words`.
    private struct Entry {
        let words: [String]
        let classes: Set<Allergen>
        let tags: Set<FoodTag>

        var isClassWord: Bool { !classes.isEmpty }
    }

    /// Words `start..<end` of a term.
    private struct WordRun {
        let start: Int
        let end: Int
    }

    /// Step 2.
    private static let filler: Set<String> = Set([
        "allergy", "allergie", "allergic", "to", "intolerance", "intolerant", "sensitivity", "sensitive", "no", "avoid",
        "severe", "mild", "all", "any", "kind", "of", "the", "a", "an", "product", "food", "containing", "contain",
        "anything", "with", "including", "eg", "etc", "please", "very", "bad", "really", "free", "trace",
    ].map { FoodText.stem($0) })

    /// A class word followed by one of these names another food: "peanut butter", "soy milk", "soy sauce".
    private static let productWords: Set<String> = Set(["plant", "butter", "milk", "oil", "sauce", "flour", "cream"].map { FoodText.stem($0) })

    /// "spice", "hot" and "heat" mean spicy food only when they are the whole term.
    private static let wholeTermSpicy: Set<String> = Set(["spice", "hot", "heat"].map { FoodText.stem($0) })

    /// Step 3's class and tag words, longest first. Entries of one length never overlap each other, so their order
    /// within a length does not matter.
    private static let entries: [Entry] = {
        let classWords: [(String, [Allergen])] = [
            ("tree nut", [.treeNut]), ("treenut", [.treeNut]), ("nut", [.treeNut, .peanut]),
            ("peanut", [.peanut]), ("groundnut", [.peanut]),
            ("dairy", [.milk]), ("milk", [.milk]), ("lactose", [.milk]), ("casein", [.milk]), ("whey", [.milk]),
            ("egg", [.egg]),
            ("fish", [.fish]), ("finfish", [.fish]),
            ("seafood", [.fish, .shellfish]),
            ("shellfish", [.shellfish]), ("shell fish", [.shellfish]), ("crustacean", [.shellfish]),
            ("mollusc", [.shellfish]), ("mollusk", [.shellfish]),
            ("gluten", [.wheatGluten]), ("wheat", [.wheatGluten]), ("celiac", [.wheatGluten]), ("coeliac", [.wheatGluten]),
            ("soy", [.soy]), ("soya", [.soy]), ("soybean", [.soy]),
            ("sesame", [.sesame]),
        ]
        let meat: [FoodTag] = [.beef, .lamb, .pork, .poultry, .gameMeat, .otherMeat, .meatStock, .redMeatStock]
        let tagWords: [(String, [FoodTag])] = [
            ("red meat", [.beef, .lamb, .pork, .gameMeat, .redMeatStock]),
            ("meat", meat),
            ("poultry", [.poultry]), ("fowl", [.poultry]),
            ("alcohol", [.alcohol]), ("alcoholic", [.alcohol]), ("booze", [.alcohol]), ("liquor", [.alcohol]),
            ("spicy", [.spicy]),
        ]
        var all: [Entry] = classWords.map { Entry(words: FoodText.words($0.0), classes: Set($0.1), tags: []) }
        all += tagWords.map { Entry(words: FoodText.words($0.0), classes: [], tags: Set($0.1)) }
        let longest = all.map { $0.words.count }.max() ?? 1
        var ordered: [Entry] = []
        for length in stride(from: longest, through: 1, by: -1) {
            ordered += all.filter { $0.words.count == length }
        }
        return ordered
    }()

    /// The table's phrases of two or more words, by first word (for step 3's longest-match rule).
    private static let multiWordPhrases: [String: [[String]]] = {
        var index: [String: [[String]]] = [:]
        for line in FoodRulesTable.text.split(whereSeparator: { $0.isNewline }) {
            let phrase = line.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)[0]
            let words = FoodText.words(String(phrase))
            if words.count >= 2 { index[words[0], default: []].append(words) }
        }
        return index
    }()

    /// Step 1, keeping each term as typed (trimmed) so `unmatched` can show it: `;` `/` `&` newline `.` `+` `(` `)`
    /// and `,` end a term, and so do the whole words "and" and "or" in any case.
    private static func typedTerms(_ text: String) -> [String] {
        var terms: [String] = []
        let pieces = text.split(whereSeparator: { character in
            character == "," || character == ";" || character == "/" || character == "&" || character == "."
                || character == "+" || character == "(" || character == ")" || character.isNewline
        })
        for piece in pieces {
            for part in splitAtJoinWords(piece) {
                let term = part.trimmingCharacters(in: .whitespacesAndNewlines)
                if !term.isEmpty { terms.append(term) }
            }
        }
        return terms
    }

    /// Cuts a piece at every whole word "and" or "or" (a run of letters, digits and "_", as a regex `\b` sees it).
    private static func splitAtJoinWords(_ piece: Substring) -> [Substring] {
        var parts: [Substring] = []
        var partStart = piece.startIndex
        var index = piece.startIndex
        while index < piece.endIndex {
            guard isWordCharacter(piece[index]) else {
                index = piece.index(after: index)
                continue
            }
            let wordStart = index
            while index < piece.endIndex, isWordCharacter(piece[index]) {
                index = piece.index(after: index)
            }
            let word = piece[wordStart..<index].lowercased()
            if word == "and" || word == "or" {
                parts.append(piece[partStart..<wordStart])
                partStart = index
            }
        }
        parts.append(piece[partStart..<piece.endIndex])
        return parts
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    /// Step 3's table matches of two or more words, without a match that lies inside a longer one.
    private static func multiWordMatches(_ words: [String]) -> [WordRun] {
        var found: [WordRun] = []
        for start in words.indices {
            guard let candidates = multiWordPhrases[words[start]] else { continue }
            for phrase in candidates where start + phrase.count <= words.count {
                var same = true
                for offset in 1..<phrase.count where words[start + offset] != phrase[offset] {
                    same = false
                    break
                }
                if same { found.append(WordRun(start: start, end: start + phrase.count)) }
            }
        }
        return found.filter { span in
            !found.contains { other in
                other.start <= span.start && other.end >= span.end && other.end - other.start > span.end - span.start
            }
        }
    }

    /// Steps 3 and 4 for one term: `words` are its words without filler, `typed` the term as step 1 cut it.
    private static func classify(_ words: [String], typed: String) -> (classes: Set<Allergen>, tags: Set<FoodTag>) {
        if words.count == 1, wholeTermSpicy.contains(words[0]) {
            return ([], [.spicy])
        }
        let phrases = multiWordMatches(words)
        var classes = Set<Allergen>()
        var tags = Set<FoodTag>()
        var used = [Bool](repeating: false, count: words.count)
        var skipped: [Int] = []
        var applied = false

        for entry in entries {
            let length = entry.words.count
            for start in FoodText.positions(of: entry.words, in: words) {
                let end = start + length
                // Overlaps words already used ("nut" in an applied "tree nut").
                let overlapsUsed = used[start..<end].contains(true)
                // Inside a longer phrase without being its first word: "almond milk", "pine nuts", "crab meat".
                let isInsidePhrase = phrases.contains { $0.start < start && end <= $0.end }
                // A class word before a product word: "peanut butter", "soy milk", "soy sauce".
                var namesProduct = false
                if entry.isClassWord, end < words.count, productWords.contains(words[end]) {
                    namesProduct = true
                }
                if overlapsUsed || isInsidePhrase || namesProduct {
                    skipped.append(start)
                    continue
                }
                classes.formUnion(entry.classes)
                tags.formUnion(entry.tags)
                applied = true
                for position in start..<end { used[position] = true }
            }
        }

        // A phrase that holds a skipped word stands for itself: "almond milk" → tree nuts, "coconut milk" → nothing.
        for phrase in phrases where skipped.contains(where: { phrase.start <= $0 && $0 < phrase.end }) {
            let scan = FoodRules.scan(words: Array(words[phrase.start..<phrase.end]))
            classes.formUnion(scan.allergens)
            tags.formUnion(scan.tags)
            applied = true
        }

        // Step 4: `FoodRules.scan(term)` of the term itself, filler words and all, so a neutral phrase that holds one
        // stays neutral ("cream of tartar" adds nothing; without "of" it would read as "cream", milk).
        if !applied {
            let scan = FoodRules.scan(typed)
            classes.formUnion(scan.allergens)
            tags.formUnion(scan.tags)
        }
        return (classes, tags)
    }
}
