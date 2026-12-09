import Foundation

/// The nine "Never include" classes the questionnaire offers.
enum Allergen: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case milk, egg, peanut, treeNut, fish, shellfish, wheatGluten, soy, sesame

    var id: String { rawValue }

    /// "Milk", "Eggs", "Peanuts", "Tree nuts", "Fish", "Shellfish", "Wheat and gluten", "Soy", "Sesame".
    var label: String {
        switch self {
        case .milk: return "Milk"
        case .egg: return "Eggs"
        case .peanut: return "Peanuts"
        case .treeNut: return "Tree nuts"
        case .fish: return "Fish"
        case .shellfish: return "Shellfish"
        case .wheatGluten: return "Wheat and gluten"
        case .soy: return "Soy"
        case .sesame: return "Sesame"
        }
    }

    /// For sentences: "milk", "eggs", "peanuts", "tree nuts", "fish", "shellfish", "wheat or gluten", "soy", "sesame".
    var noun: String {
        switch self {
        case .milk: return "milk"
        case .egg: return "eggs"
        case .peanut: return "peanuts"
        case .treeNut: return "tree nuts"
        case .fish: return "fish"
        case .shellfish: return "shellfish"
        case .wheatGluten: return "wheat or gluten"
        case .soy: return "soy"
        case .sesame: return "sesame"
        }
    }

    /// The cookbook's `contains` flag: "dairy", "egg", "peanuts", "nuts", "fish", "shellfish", "gluten", "soy", "sesame".
    var cookbookFlag: String {
        switch self {
        case .milk: return "dairy"
        case .egg: return "egg"
        case .peanut: return "peanuts"
        case .treeNut: return "nuts"
        case .fish: return "fish"
        case .shellfish: return "shellfish"
        case .wheatGluten: return "gluten"
        case .soy: return "soy"
        case .sesame: return "sesame"
        }
    }

    /// Inverse of `cookbookFlag`; nil for "pork", "alcohol" and anything else.
    init?(cookbookFlag: String) {
        switch cookbookFlag {
        case "dairy": self = .milk
        case "egg": self = .egg
        case "peanuts": self = .peanut
        case "nuts": self = .treeNut
        case "fish": self = .fish
        case "shellfish": self = .shellfish
        case "gluten": self = .wheatGluten
        case "soy": self = .soy
        case "sesame": self = .sesame
        default: return nil
        }
    }
}

/// Facts about food that are not allergen classes: proteins, stocks, alcohol and the "Doesn't eat" foods.
enum FoodTag: String, Codable, CaseIterable, Hashable, Sendable {
    case beef, lamb, pork, poultry, gameMeat, otherMeat, meatStock, redMeatStock, gelatin, honey, alcohol
    case spicy, mushrooms, onions, cilantro, olives, nonKosherFish

    /// beef, lamb, pork, gameMeat, redMeatStock.
    var isRedMeat: Bool {
        switch self {
        case .beef, .lamb, .pork, .gameMeat, .redMeatStock:
            return true
        case .poultry, .otherMeat, .meatStock, .gelatin, .honey, .alcohol, .spicy, .mushrooms, .onions, .cilantro, .olives, .nonKosherFish:
            return false
        }
    }

    /// beef, lamb, pork, poultry, gameMeat, otherMeat, meatStock, redMeatStock.
    var isMeat: Bool {
        switch self {
        case .beef, .lamb, .pork, .poultry, .gameMeat, .otherMeat, .meatStock, .redMeatStock:
            return true
        case .gelatin, .honey, .alcohol, .spicy, .mushrooms, .onions, .cilantro, .olives, .nonKosherFish:
            return false
        }
    }

    /// For sentences: "beef", "lamb", "pork", "poultry", "game", "meat", "meat stock", "beef or lamb stock",
    /// "gelatin", "honey", "alcohol", "spicy food", "mushrooms", "onions", "cilantro", "olives", "fish that isn't kosher".
    var noun: String {
        switch self {
        case .beef: return "beef"
        case .lamb: return "lamb"
        case .pork: return "pork"
        case .poultry: return "poultry"
        case .gameMeat: return "game"
        case .otherMeat: return "meat"
        case .meatStock: return "meat stock"
        case .redMeatStock: return "beef or lamb stock"
        case .gelatin: return "gelatin"
        case .honey: return "honey"
        case .alcohol: return "alcohol"
        case .spicy: return "spicy food"
        case .mushrooms: return "mushrooms"
        case .onions: return "onions"
        case .cilantro: return "cilantro"
        case .olives: return "olives"
        case .nonKosherFish: return "fish that isn't kosher"
        }
    }
}

/// What one piece of food text contains.
struct FoodScan: Hashable, Sendable {
    var allergens: Set<Allergen> = []
    var tags: Set<FoodTag> = []

    mutating func formUnion(_ other: FoodScan) {
        allergens.formUnion(other.allergens)
        tags.formUnion(other.tags)
    }
}

enum FoodRules {
    /// Scans one ingredient name or title against the phrase table (spec (g)).
    static func scan(_ text: String) -> FoodScan {
        var classes: UInt16 = 0
        var tags: UInt32 = 0
        // Spec (g2) step 2: phrases and negations never reach across , / ( ).
        for piece in text.split(whereSeparator: { $0 == "," || $0 == "/" || $0 == "(" || $0 == ")" }) {
            let found = scanPiece(FoodText.words(String(piece)))
            classes |= found.classes
            tags |= found.tags
        }
        return makeScan(classes: classes, tags: tags)
    }

    /// Same as `scan(_:)` for text already split by `FoodText.words`.
    static func scan(words: [String]) -> FoodScan {
        let found = scanPiece(words)
        return makeScan(classes: found.classes, tags: found.tags)
    }

    /// Foods that stand in for each other in a recipe, as `FoodText.words` phrases (spec (g) "Stand-ins").
    static let swapGroups: [[[String]]] = FoodRules.swapGroupNames.map { group in group.map { FoodText.words($0) } }

    /// Number of phrases parsed from `FoodRulesTable.text` (for tests).
    static var phraseCount: Int { table.rows.count }

    // MARK: - Private

    /// Spec (g7) "Stand-ins", one array per group.
    private static let swapGroupNames: [[String]] = [
        ["spinach", "baby spinach", "kale", "chard", "swiss chard", "collard green", "arugula"],
        ["lemon", "lime"],
        ["onion", "yellow onion", "white onion", "red onion", "shallot"],
        ["zucchini", "yellow squash", "summer squash"],
        ["butternut squash", "acorn squash", "kabocha", "pumpkin"],
        ["lettuce", "romaine", "iceberg lettuce", "little gem", "butter lettuce"],
        ["bell pepper", "red bell pepper", "green bell pepper", "yellow bell pepper", "orange bell pepper"],
        ["cabbage", "green cabbage", "red cabbage", "napa cabbage", "savoy cabbage"],
        ["black bean", "pinto bean", "kidney bean", "cannellini bean", "white bean", "navy bean", "great northern bean"],
        ["rice", "white rice", "jasmine rice", "basmati rice", "long grain rice"],
        ["penne", "rigatoni", "fusilli", "farfalle", "ziti", "macaroni", "rotini"],
        ["cheddar", "monterey jack", "mozzarella", "gouda", "fontina", "colby", "pepper jack"],
        ["yogurt", "greek yogurt", "plain yogurt"],
    ]

    /// One parsed line of `FoodRulesTable.text`. Classes and tags are bit sets in `allCases` order.
    private struct Row: Sendable {
        let words: [String]
        let classes: UInt16
        let tags: UInt32
    }

    private struct Table: Sendable {
        var rows: [Row] = []
        /// Row indices by the phrase's first stemmed word.
        var byFirstWord: [String: [Int]] = [:]
    }

    /// A phrase found in one piece of text: words `start..<end`.
    private struct Match {
        let start: Int
        let end: Int
        var classes: UInt16
        var tags: UInt32
    }

    /// A scoped negation: removes `classes` and `tags` from the matches that start at `start` or later, up to the
    /// end of the piece or the next "or" or "and".
    private struct Negation {
        let start: Int
        let classes: UInt16
        let tags: UInt32
    }

    private static let allergenOrder: [Allergen] = Allergen.allCases
    private static let tagOrder: [FoodTag] = FoodTag.allCases

    /// Parsed once, on first use, from any thread (spec (g2) step 1).
    private static let table: Table = parseTable(FoodRulesTable.text)

    private static let meatTags: UInt32 = tagMask([.beef, .lamb, .pork, .poultry, .gameMeat, .otherMeat, .meatStock, .redMeatStock])
    /// What "vegan" and "plant based" rule out.
    private static let animalClasses: UInt16 = classMask([.milk, .egg, .fish, .shellfish])
    private static let animalTags: UInt32 = meatTags | tagMask([.gelatin, .honey])
    private static let eggClass: UInt16 = classMask([.egg])
    /// "<w> free" for these stemmed words removes the class of w (spec (g2) step 3).
    private static let freeNegations: [String: UInt16] = [
        "gluten": classMask([.wheatGluten]),
        "dairy": classMask([.milk]),
        "milk": classMask([.milk]),
        "egg": classMask([.egg]),
        "nut": classMask([.treeNut, .peanut]),
        "peanut": classMask([.peanut]),
        "soy": classMask([.soy]),
        "sesame": classMask([.sesame]),
        "fish": classMask([.fish]),
        "shellfish": classMask([.shellfish]),
    ]

    private static func classMask(_ classes: [Allergen]) -> UInt16 {
        var mask: UInt16 = 0
        for allergen in classes {
            if let index = allergenOrder.firstIndex(of: allergen) { mask |= UInt16(1) << UInt16(index) }
        }
        return mask
    }

    private static func tagMask(_ tags: [FoodTag]) -> UInt32 {
        var mask: UInt32 = 0
        for tag in tags {
            if let index = tagOrder.firstIndex(of: tag) { mask |= UInt32(1) << UInt32(index) }
        }
        return mask
    }

    private static func makeScan(classes: UInt16, tags: UInt32) -> FoodScan {
        var result = FoodScan()
        if classes != 0 {
            for (index, allergen) in allergenOrder.enumerated() where (classes & (UInt16(1) << UInt16(index))) != 0 {
                result.allergens.insert(allergen)
            }
        }
        if tags != 0 {
            for (index, tag) in tagOrder.enumerated() where (tags & (UInt32(1) << UInt32(index))) != 0 {
                result.tags.insert(tag)
            }
        }
        return result
    }

    private static func parseTable(_ text: String) -> Table {
        var table = Table()
        for line in text.split(whereSeparator: { $0.isNewline }) {
            if line.allSatisfy({ $0.isWhitespace }) { continue }
            let fields = line.split(separator: "|", omittingEmptySubsequences: false)
            let words = FoodText.words(String(fields[0]))
            guard !words.isEmpty else {
                assertionFailure("FoodRulesTable: a line without a phrase: \(line)")
                continue
            }
            var classes: UInt16 = 0
            if fields.count > 1 {
                for raw in fields[1].split(whereSeparator: { $0.isWhitespace }) {
                    if let allergen = Allergen(rawValue: String(raw)) {
                        classes |= classMask([allergen])
                    } else {
                        assertionFailure("FoodRulesTable: unknown allergen \(raw)")
                    }
                }
            }
            var tags: UInt32 = 0
            if fields.count > 2 {
                for raw in fields[2].split(whereSeparator: { $0.isWhitespace }) {
                    if let tag = FoodTag(rawValue: String(raw)) {
                        tags |= tagMask([tag])
                    } else {
                        assertionFailure("FoodRulesTable: unknown tag \(raw)")
                    }
                }
            }
            table.byFirstWord[words[0], default: []].append(table.rows.count)
            table.rows.append(Row(words: words, classes: classes, tags: tags))
        }
        return table
    }

    /// Spec (g2) steps 2 and 3 for one piece of text, as `FoodText.words`.
    private static func scanPiece(_ words: [String]) -> (classes: UInt16, tags: UInt32) {
        let count = words.count
        guard count > 0 else { return (0, 0) }
        let table = self.table

        // Every phrase that occurs as whole consecutive words. "or" and "and" do not stop a phrase.
        var found: [Match] = []
        for start in 0..<count {
            guard let candidates = table.byFirstWord[words[start]] else { continue }
            for rowIndex in candidates {
                let row = table.rows[rowIndex]
                let end = start + row.words.count
                if end > count { continue }
                var same = true
                var offset = 1
                while offset < row.words.count {
                    if words[start + offset] != row.words[offset] {
                        same = false
                        break
                    }
                    offset += 1
                }
                if same { found.append(Match(start: start, end: end, classes: row.classes, tags: row.tags)) }
            }
        }
        if found.isEmpty { return (0, 0) }

        // Drop a match that lies inside a longer match ("peanut butter" beats "butter").
        var kept: [Match] = []
        kept.reserveCapacity(found.count)
        for match in found {
            let length = match.end - match.start
            let isInside = found.contains { other in
                other.start <= match.start && other.end >= match.end && other.end - other.start > length
            }
            if !isInside { kept.append(match) }
        }

        // Scoped negations, on stemmed words.
        var negations: [Negation] = []
        var negatedWords: [Int] = []   // w in "<w> free": its own one-word match is dropped
        for index in 0..<count {
            let word = words[index]
            if index + 1 < count {
                let next = words[index + 1]
                if next == "free", let classes = freeNegations[word] {
                    negations.append(Negation(start: index + 2, classes: classes, tags: 0))
                    negatedWords.append(index)
                }
                if word == "plant", next == "based" {
                    negations.append(Negation(start: index + 2, classes: animalClasses, tags: animalTags))
                }
            }
            switch word {
            case "vegan":
                negations.append(Negation(start: index + 1, classes: animalClasses, tags: animalTags))
            case "eggless":
                negations.append(Negation(start: index + 1, classes: eggClass, tags: 0))
            case "meatless":
                negations.append(Negation(start: index + 1, classes: 0, tags: meatTags))
            default:
                break
            }
        }
        for negation in negations {
            var end = count
            var index = negation.start
            while index < count {
                if words[index] == "or" || words[index] == "and" {
                    end = index
                    break
                }
                index += 1
            }
            for position in kept.indices where kept[position].start >= negation.start && kept[position].start < end {
                kept[position].classes &= ~negation.classes
                kept[position].tags &= ~negation.tags
            }
        }

        var classes: UInt16 = 0
        var tags: UInt32 = 0
        for match in kept {
            if match.end - match.start == 1, negatedWords.contains(match.start) { continue }
            classes |= match.classes
            tags |= match.tags
        }
        return (classes, tags)
    }
}
