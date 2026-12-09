// DishMotifRules.swift
// Kitchen Brain, direction "Pilot": which motif and tint a dish's tile gets. Package V0a.
// The rule is handoff/pilot/motifs-extra's (motifs-extra.md section 5, reference motif_map.py), with motif-map.md's
// style guard (3.6) on top in `DishArt.of` and its fallback tint (3.7) for the cocotte:
//   1. Words: the text and the phrases both go through FoodText.words (lowercase, accents and apostrophes dropped,
//      plurals stemmed), so a phrase matches a run of whole words: "pea" never matches "peanut", nor "rice" "licorice".
//   2. Stop phrases are replaced first, longest first: most by a gap no phrase can match across ("chicken stock"), some
//      by other words ("egg noodle" becomes "noodle", "cauliflower steak" becomes "cauliflower").
//   3. The title, then the first 3 non-staple ingredient names in recipe order. In each text the table is read from the
//      top and the first row with a phrase anywhere in the text wins. The title and the first ingredient read every
//      row; the second and third only the rows marked laterIngredients (the main proteins).
//   4. The guard (`DishArt.of` only): a row whose motif the dish's style rules out is skipped and reading goes on.
//   5. No match: `DishArt.of` gives the cocotte in the dish's tint (3.7), `forDish` the cocotte in its own squash, and
//      `match` and `forItem` nil.
// motif-map.md names this file DishArt.swift; the V0a brief names it DishMotifRules.swift.
//
// The word tables at the end, between the BEGIN GENERATED and END GENERATED lines, are
// handoff/pilot/motifs-extra/motif_keywords.json word for word. Do not edit them by hand: edit the JSON, then run
//   python3 -I -B eng/tests/V0a/motifs/tools/gen_keywords.py handoff/pilot/motifs-extra/motif_keywords.json \
//       stage/KitchenBrain/KitchenBrain/Views/Pilot/DishMotifRules.swift
// (with --check it only says whether they are up to date; eng/tests/V0a/run.sh motifs runs that check).
//
// Foundation only: the Linux suite (eng/tests/V0a/run.sh motifs) compiles it with PilotDishMotif.swift,
// Engine/FoodText.swift and the model files, and checks every cookbook dish against motif_map.py's output.

import Foundation

/// The tile a dish gets: its motif, its tint, and where the motif came from. Pure and deterministic: the same dish gets
/// the same tile on every device and after every launch.
struct DishArt: Hashable, Sendable {
    /// Where the motif came from. `otherIngredient` and `seasoning` were passes of motif-map.md's six-pass rule; they
    /// are kept so code that names them still compiles, but the motifs-extra rule never gives them.
    enum Pass: Int, Sendable {
        /// A named dish or dish form in the title: rows 1 to 14 of the table ("Chicken lo mein": noodles).
        case titleDish = 1
        /// A food in the title: rows 15 to 34 ("Lemon garlic chicken with spinach rice": chicken).
        case titleFood
        /// One of the first three non-staple ingredients, by name.
        case mainIngredient
        /// Not given by this rule.
        case otherIngredient
        /// Not given by this rule.
        case seasoning
        /// Nothing matched: the cocotte.
        case fallback
    }
    let motif: DishMotif
    let tint: DishTint
    let pass: Pass

    /// One ingredient as the rule reads it.
    struct Ingredient: Hashable, Sendable {
        var name: String
        var keyword: String?
        var isStaple: Bool
    }

    /// The rule with the guard: the title, then the first three non-staple ingredient names; no match gives the cocotte
    /// in the dish's tint (motif-map.md 3.7). `style` is trimmed and lowercased here; a style the guard does not name
    /// (an AI dish's free text, or "") allows only the unguarded motifs (3.6). Memoized, so a list can call it per row;
    /// still, compute it once per row model, not in `body`.
    static func of(title: String, style: String, ingredients: [Ingredient]) -> DishArt {
        let style = style.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // Only non-staple ingredients are read: the first three by name (the motif), the first four by keyword or name
        // (the sweet test of the fallback tint).
        let read = Array(ingredients.lazy.filter { !$0.isStaple }.prefix(Rule.ingredientsRead))
        let key = MemoKey(title: title, style: style, ingredients: read)
        if let known = memo.value(for: key) { return known }
        let art = Rule.art(title: title, style: style, ingredients: read)
        memo.store(art, for: key)
        return art
    }

    /// A dish as the app holds it. Cookbook drafts carry the cookbook's staple marks.
    static func of(_ draft: RecipeDraft) -> DishArt {
        of(title: draft.title, style: draft.style,
           ingredients: draft.ingredients.map { Ingredient(name: $0.name, keyword: $0.keyword, isStaple: $0.isStaple) })
    }

    /// A cookbook recipe (RecipeLibrary.json).
    static func of(_ recipe: LibraryRecipe) -> DishArt {
        of(title: recipe.title, style: recipe.style,
           ingredients: recipe.ingredients.map { Ingredient(name: $0.name, keyword: $0.keyword, isStaple: $0.isStaple) })
    }

    // MARK: Memo

    /// Keyed on everything the rule reads, so a memoized answer is always the one the rule would give.
    private struct MemoKey: Hashable {
        let title: String
        let style: String
        let ingredients: [Ingredient]
    }

    private final class Memo: @unchecked Sendable {
        private let lock = NSLock()
        private var table: [MemoKey: DishArt] = [:]

        func value(for key: MemoKey) -> DishArt? {
            lock.lock()
            defer { lock.unlock() }
            return table[key]
        }

        func store(_ art: DishArt, for key: MemoKey) {
            lock.lock()
            defer { lock.unlock() }
            // The cookbook has 1,509 dishes; AI dishes and kitchen screens add a few more. Past this, start again.
            if table.count >= 4_096 { table.removeAll(keepingCapacity: true) }
            table[key] = art
        }
    }

    private static let memo = Memo()
}

extension DishMotif {
    /// motifs-extra.md section 6's `forDish`: the rule without the guard (there is no style here), and the cocotte, in
    /// its own squash, when nothing matches. Pass the dish's non-staple ingredient names in recipe order
    /// (`draft.ingredients.filter { !$0.isStaple }.map(\.name)`). A caller that has the dish's style should use
    /// `DishArt.of`, whose guard keeps a typed-in "Vegan chicken nuggets" off the drumstick.
    static func forDish(title: String, ingredients: [String] = []) -> DishMotif {
        match(title: title, ingredients: ingredients) ?? DishArt.Tables.fallback
    }

    /// motifs-extra.md section 6's `match`: the same rule, nil instead of the cocotte when no row matches.
    static func match(title: String, ingredients: [String] = []) -> DishMotif? {
        DishArt.Rule.find(title: title, ingredientNames: ingredients, allowed: { _ in true })?.motif
    }

    /// Kitchen items (07, motif-map.md 6, motifs-extra.md 7 item 1): the item's name read as a title, with no guard,
    /// because the item is the food itself. nil when no row matches (never the cocotte): the item then gets the
    /// `.pantry` ground with its category glyph, so "Pickles" never draws a food it is not.
    static func forItem(named name: String) -> DishMotif? {
        match(title: name)
    }
}

extension RecipeDraft {
    /// The dish's motif as one emoji, for the 06b vote burst (screens part 3).
    var pilotEmoji: String { DishArt.of(self).motif.pilotEmoji }
}

// MARK: - The rule

extension DishArt {
    enum Rule {
        /// What an empty stop phrase becomes. FoodText.words never makes it: it keeps letters and digits only.
        static let gap = "|"

        /// The first row that is a food rather than a dish (0-based): row 15 of motifs-extra.md 5.1, the prawn, first
        /// of the main proteins. Rows 1 to 14 are named dishes and dish forms. Only `find` reads it, to tell a title's
        /// `.titleDish` from its `.titleFood`.
        static let firstFoodRow = 14

        /// Non-staple ingredients the rule reads: the motif reads the first `Tables.ingredientCount` (3), the sweet
        /// test of the fallback tint the first four (motif-map.md 3.7).
        static let ingredientsRead = max(Tables.ingredientCount, 4)

        static func art(title: String, style: String, ingredients: [Ingredient]) -> DishArt {
            let names = ingredients.prefix(Tables.ingredientCount).map(\.name)
            if let hit = find(title: title, ingredientNames: names, allowed: { allows($0, style: style) }) {
                return DishArt(motif: hit.motif, tint: hit.motif.tint, pass: hit.pass)
            }
            let fallback = Tables.fallback
            let firstFour = ingredients.prefix(4).map { ingredient -> [String] in
                if let keyword = ingredient.keyword, !keyword.isEmpty { return FoodText.words(keyword) }
                return FoodText.words(ingredient.name)
            }
            return DishArt(motif: fallback, tint: fallbackTint(style: style, firstFour: firstFour, own: fallback.tint),
                           pass: .fallback)
        }

        /// The rule without its fallback: the title, then the ingredient names in order (only the first
        /// `Tables.ingredientCount` are read); nil when no row matches. `allowed` is the guard (`{ _ in true }`: none).
        static func find(title: String, ingredientNames: [String],
                         allowed: (DishMotif) -> Bool) -> (motif: DishMotif, pass: Pass)? {
            let matcher = Matcher.shared
            if let row = matcher.firstRow(in: title, laterIngredient: false, allowed: allowed) {
                return (matcher.rows[row].motif, row < firstFoodRow ? .titleDish : .titleFood)
            }
            for (index, name) in ingredientNames.prefix(Tables.ingredientCount).enumerated() {
                if let row = matcher.firstRow(in: name, laterIngredient: index > 0, allowed: allowed) {
                    return (matcher.rows[row].motif, .mainIngredient)
                }
            }
            return nil
        }

        /// The guard (motif-map.md 3.6): the styles a motif's food fits. A style not named here (an AI dish's free
        /// text, or "") allows only the motifs that fit every style.
        /// DECISION (V0a): "pareve", the sixth style KitchenAI writes (neither meat nor dairy), also allows fish, egg
        /// and shakshuka, the animal foods a pareve dish can have; 3.6 does not name it, which would rule them out.
        static func allows(_ motif: DishMotif, style: String) -> Bool {
            switch motif {
            case .bandeja, .steak, .chicken:
                return style == "meat"
            case .fish:
                return ["meat", "fish", "pareve"].contains(style)
            case .shrimp:
                return ["meat", "fish"].contains(style)
            case .shakshuka, .egg:
                return ["meat", "fish", "vegetarian", "dairy", "pareve"].contains(style)
            case .kaddo, .cheese:
                return ["meat", "fish", "vegetarian", "dairy"].contains(style)
            case .beans, .chickpeas, .rice, .tomato, .pumpkin, .noodles, .dumplings, .garlic, .mushroom, .avocado,
                 .lemon, .potato, .bread, .pancakes, .greens, .pasta, .corn, .cocotte:
                return true
            }
        }

        /// The fallback tint (3.7): meat bean, fish salmon; then a sweet food among the first four non-staple
        /// ingredients squash; then dairy squash, vegetarian and vegan herb; anything else the motif's own tint.
        static func fallbackTint(style: String, firstFour: [[String]], own: DishTint) -> DishTint {
            switch style {
            case "meat": return .bean
            case "fish": return .salmon
            default: break
            }
            for words in firstFour where Tables.sweet.contains(where: { FoodText.contains($0, in: words) }) {
                return .squash
            }
            switch style {
            case "dairy": return .squash
            case "vegetarian", "vegan": return .herb
            default: return own
            }
        }
    }

    /// The generated tables, compiled once on first use: every phrase through FoodText.words, the stop phrases longest
    /// first (a stable sort, so the file order decides among phrases of one length), and an index from a phrase's first
    /// word to the rows that have it, so a text is read in one pass over its words.
    struct Matcher: Sendable {
        struct Stop: Sendable {
            let phrase: [String]
            let becomes: [String]
        }

        struct Row: Sendable {
            let motif: DishMotif
            let laterIngredients: Bool
            let phrases: [[String]]
        }

        struct Candidate: Sendable {
            let row: Int
            let phrase: [String]
        }

        static let shared = Matcher()

        let stops: [Stop]
        let rows: [Row]
        /// Each list is in table order.
        let byFirstWord: [String: [Candidate]]

        // Plain loops with declared types: one chained map, filter and sort over tuples took the type checker four
        // seconds here (swiftc -warn-long-expression-type-checking).
        private init() {
            var numbered: [NumberedStop] = []
            for (number, pair) in Tables.stopPhrases.enumerated() {
                let phrase: [String] = FoodText.words(pair.0)
                if phrase.isEmpty { continue }
                let becomes: [String] = FoodText.words(pair.1)
                numbered.append(NumberedStop(number: number,
                                             stop: Stop(phrase: phrase, becomes: becomes.isEmpty ? [Rule.gap] : becomes)))
            }
            numbered.sort(by: NumberedStop.longestFirst)
            var stops: [Stop] = []
            for item in numbered { stops.append(item.stop) }
            self.stops = stops

            var rows: [Row] = []
            for (motif, laterIngredients, texts) in Tables.rows {
                var phrases: [[String]] = []
                for text in texts {
                    let words: [String] = FoodText.words(text)
                    if !words.isEmpty { phrases.append(words) }
                }
                rows.append(Row(motif: motif, laterIngredients: laterIngredients, phrases: phrases))
            }
            self.rows = rows

            var index: [String: [Candidate]] = [:]
            for (number, row) in rows.enumerated() {
                for phrase in row.phrases {
                    index[phrase[0], default: []].append(Candidate(row: number, phrase: phrase))
                }
            }
            byFirstWord = index
        }

        /// A stop phrase and its place in the file, for the stable longest-first sort.
        private struct NumberedStop {
            let number: Int
            let stop: Stop

            static func longestFirst(_ a: NumberedStop, _ b: NumberedStop) -> Bool {
                let countA = a.stop.phrase.count, countB = b.stop.phrase.count
                if countA != countB { return countA > countB }
                return a.number < b.number
            }
        }

        /// The first row, in table order, with a phrase anywhere in `text` once the stop phrases are replaced.
        /// `laterIngredient` reads only the rows marked laterIngredients; `allowed` skips the rows whose motif it rules
        /// out. The same row as reading the table from the top (motif_map.py's `find`), in one pass over the words.
        func firstRow(in text: String, laterIngredient: Bool, allowed: (DishMotif) -> Bool) -> Int? {
            let words = gapped(FoodText.words(text))
            var best: Int?
            for start in words.indices {
                guard let candidates = byFirstWord[words[start]] else { continue }
                for candidate in candidates {
                    if let best, candidate.row >= best { break }
                    let row = rows[candidate.row]
                    guard row.laterIngredients || !laterIngredient, allowed(row.motif),
                          Self.matches(candidate.phrase, in: words, at: start) else { continue }
                    best = candidate.row
                    break
                }
            }
            return best
        }

        /// Every stop phrase, longest first, replaced by its words, or by a gap the words on either side cannot join
        /// across (motifs-extra.md 5, item 2).
        func gapped(_ words: [String]) -> [String] {
            var out = words
            for stop in stops {
                var start = 0
                while start + stop.phrase.count <= out.count {
                    if Self.matches(stop.phrase, in: out, at: start) {
                        out.replaceSubrange(start..<(start + stop.phrase.count), with: stop.becomes)
                        start += stop.becomes.count
                    } else {
                        start += 1
                    }
                }
            }
            return out
        }

        static func matches(_ phrase: [String], in words: [String], at start: Int) -> Bool {
            guard start + phrase.count <= words.count else { return false }
            for offset in phrase.indices where words[start + offset] != phrase[offset] { return false }
            return true
        }
    }
}

// MARK: - The tables

extension DishArt {
    /// The rule's words. The motif tables are generated (the extension at the end of the file). The sweet foods are
    /// motif-map.md 3.7's, which motif_keywords.json does not have.
    enum Tables {
        /// Sweet foods (3.7): a fallback dish with one among its first four non-staple ingredients is squash.
        static let sweet: [[String]] = sweetPhrases.map { FoodText.words($0) }.filter { !$0.isEmpty }

        static let sweetPhrases: [String] = [
            "sugar", "brown sugar", "powdered sugar", "confectioners sugar", "honey", "maple syrup", "chocolate",
            "cocoa", "condensed milk", "dulce de leche", "jaggery", "palm sugar", "piloncillo", "panela", "molasses",
            "golden syrup", "date syrup", "vanilla", "caramel", "marshmallow", "jam",
        ]
    }
}

// MARK: - The words: handoff/pilot/motifs-extra/motif_keywords.json (generated; see the file header)

extension DishArt.Tables {
    // BEGIN GENERATED: motif_keywords.json (gen_keywords.py). Do not edit by hand.
    /// What a dish draws when no row matches (motif_keywords.json "fallback").
    static let fallback: DishMotif = .cocotte
    /// How many non-staple ingredients are read after the title ("ingredients").
    static let ingredientCount = 3

    /// Stop phrases ("stop"), in file order: (phrase, what it becomes; "" becomes a gap).
    static let stopPhrases: [(String, String)] = [
        ("chicken broth", ""), ("chicken stock", ""), ("chicken bouillon", ""), ("chicken fat", ""), ("beef broth", ""),
            ("beef stock", ""), ("beef bouillon", ""), ("bone broth", ""), ("fish sauce", ""), ("fish stock", ""),
            ("oyster sauce", ""), ("shrimp paste", ""), ("dried shrimp", ""), ("anchovy paste", ""),
            ("bonito flake", ""), ("vanilla bean", ""), ("coffee bean", ""), ("cocoa bean", ""),
            ("egg noodle", "noodle"), ("egg wash", ""), ("egg yolk", ""), ("egg white", ""),
            ("beefsteak tomato", "tomato"), ("beef tomato", "tomato"), ("cream cheese", ""), ("bread crumb", ""),
            ("breadcrumb", ""), ("panko", ""), ("potato starch", ""), ("potato bun", ""), ("hamburger bun", ""),
            ("hot dog bun", ""), ("burger bun", ""), ("lemon juice", ""), ("lemon zest", ""), ("garlic powder", ""),
            ("onion powder", ""), ("rice vinegar", ""), ("rice wine", ""), ("rice flour", ""), ("rice paper", ""),
            ("rice noodle", "noodle"), ("chickpea flour", ""), ("chili flake", ""), ("chili powder", ""),
            ("chili oil", ""), ("chili sauce", ""), ("chili paste", ""), ("goat cheese", "cheese"),
            ("sheep cheese", "cheese"), ("oyster mushroom", "mushroom"), ("lamb lettuce", "lettuce"),
            ("tortilla chip", ""), ("semolina gnocchi", "semolina"), ("gnocchi alla romana", "semolina"),
            ("tuna sauce", ""), ("pasta z makreli", ""), ("gazpacho moreliano", ""), ("gai lan", "broccoli"),
            ("duck egg", "egg"), ("quail egg", "egg"), ("jelly bean", ""), ("bean sprout", ""), ("bean thread", ""),
            ("bean curd", ""), ("black bean sauce", ""), ("black bean paste", ""), ("fermented black bean", ""),
            ("bean paste", ""), ("chili bean paste", ""), ("broad bean paste", ""), ("doubanjiang", ""),
            ("soybean paste", ""), ("soy bean", ""), ("pumpkin seed", ""), ("pumpkin pie spice", ""),
            ("pumpkin spice", ""), ("squash seed", ""), ("squash blossom", ""), ("avocado oil", ""),
            ("garlic salt", ""), ("granulated garlic", ""), ("garlic chive", ""), ("garlic oil", ""),
            ("lemon pepper", ""), ("lemon grass", ""), ("lemon balm", ""), ("lemon verbena", ""), ("lemon thyme", ""),
            ("rice bran", ""), ("rice krispie", ""), ("rice syrup", ""), ("rice milk", ""), ("mushroom soy sauce", ""),
            ("mushroom powder", ""), ("mushroom stock", ""), ("mushroom broth", ""), ("tomato powder", ""),
            ("tomato juice", ""), ("noodle soup base", ""), ("bread flour", ""), ("pea flour", ""), ("bean flour", ""),
            ("cauliflower rice", "cauliflower"), ("riced cauliflower", "cauliflower"),
            ("cauliflower steak", "cauliflower"), ("cabbage steak", "cabbage"), ("broccoli steak", "broccoli"),
            ("romanesco steak", "romanesco"), ("mushroom steak", "mushroom"), ("portobello steak", "portobello"),
            ("celeriac steak", "celeriac"), ("eggplant steak", "eggplant"), ("aubergine steak", "aubergine"),
            ("tofu steak", "tofu"), ("seitan steak", "seitan"), ("tempeh steak", "tempeh"),
            ("watermelon steak", "watermelon"), ("beet steak", "beet"), ("beetroot steak", "beetroot"),
            ("squash steak", "squash"), ("kohlrabi steak", "kohlrabi"), ("turnip steak", "turnip"),
            ("zucchini steak", "zucchini"), ("courgette steak", "courgette"), ("jackfruit steak", "jackfruit"),
            ("cauliflower schnitzel", "cauliflower"), ("celeriac schnitzel", "celeriac"),
            ("eggplant schnitzel", "eggplant"), ("aubergine schnitzel", "aubergine"), ("tofu schnitzel", "tofu"),
            ("seitan schnitzel", "seitan"), ("seafood chowder", "fish"), ("conch meat", "conch"),
            ("coconut meat", "coconut"), ("meat tenderizer", ""), ("salt pork", ""), ("fava bean falafel", "fava bean"),
            ("pumpkin rice porridge", "pumpkin"),
    ]

    /// The table ("table"), top to bottom: (motif, whether the 2nd and 3rd ingredients may match it, phrases).
    static let rows: [(DishMotif, Bool, [String])] = [
        (.kaddo, false, ["kaddo", "bourani"]),
        (.shakshuka, false, ["shakshuka", "menemen", "eggs in purgatory", "chakchouka", "huevos rancheros"]),
        (.bandeja, false, ["bandeja paisa", "bandeja"]),
        (.chicken, true, ["peking duck", "chicken and waffle", "chicken paprikash"]),
        (.steak, true, ["chicken fried steak", "guo bao rou", "jagerschnitzel"]),
        (.greens, false, ["collard greens", "cassava leaves"]),
        (.bread, false, ["french toast", "pain perdu", "garlic bread", "garlic knot", "pan con tomate", "thepla",
            "garlic naan", "roti canai", "kepta duona", "pampushky"]),
        (.potato, false, ["potato pancake", "potato cake", "latke", "rosti", "deruny", "kartoffelpuffer", "boxty",
            "hash brown", "potato dumpling", "cepelinai", "causa"]),
        (.dumplings, false, ["dumpling", "gyoza", "potsticker", "jiaozi", "wonton", "momo", "mandu", "manti", "mantu",
            "pierogi", "pelmeni", "vareniki", "khinkali", "shumai", "siu mai", "har gow", "xiaolongbao", "bao", "buuz",
            "ravioli", "tortellini", "tortelloni", "tortelli", "pansoti", "culurgiones", "dim sum", "empanada", "pasty",
            "pastie", "khuushuur", "chebureki", "panzerotti", "kibinai", "samosa", "knedliky", "knedlo", "mantı"]),
        (.pasta, false, ["pasta", "spaghetti", "penne", "linguine", "fettuccine", "tagliatelle", "pappardelle",
            "bucatini", "rigatoni", "orecchiette", "macaroni", "mac and cheese", "lasagne", "lasagna", "ziti", "trofie",
            "fregola", "malloreddus", "pizzoccheri", "cacio e pepe", "carbonara", "orzo", "farfalle", "fusilli",
            "paccheri", "cannelloni", "manicotti", "spaetzle", "spatzle", "kasespatzle", "makaronilaatikko",
            "alplermagronen", "pastitsio", "nokedli", "csusza", "halusky"]),
        (.noodles, false, ["noodle", "ramen", "udon", "soba", "pho", "lo mein", "chow mein", "chow fun", "pad thai",
            "pad see ew", "laksa", "japchae", "pancit", "yakisoba", "thukpa", "jjajangmyeon", "zhajiangmian", "mee",
            "mie", "bun bo", "bun cha", "khao soi", "vermicelli", "mohinga", "tsuivan", "lagman", "kugel", "kongguksu",
            "naengmyeon", "fideo", "fideua"]),
        (.rice, false, ["fried rice", "risotto", "rizot", "biryani", "pilaf", "pilau", "plov", "pulao", "polo",
            "paella", "congee", "jook", "jollof", "arroz", "jambalaya", "kedgeree", "onigiri", "sushi", "chirashi",
            "bibimbap", "donburi", "oyakodon", "katsudon", "gyudon", "kimbap", "gimbap", "rice bowl", "rice pudding",
            "kheer", "payesh", "nasi", "com tam", "lu rou fan", "gohan", "kiribath", "kitchri", "khichdi", "tahdig",
            "maqluba", "kabsa", "machboos", "arancini", "risi", "clay pot rice", "rice porridge"]),
        (.pancakes, false, ["pancake", "crepe", "blini", "blintz", "hotcake", "flapjack", "palacsinta", "pfannkuchen",
            "poffertjes", "aebleskiver", "kaiserschmarrn", "syrnyky", "dutch baby", "jianbing", "dosa", "hotteok",
            "pajeon", "okonomiyaki", "galette", "waffle", "crumpet", "appam", "hopper", "uttapam", "cachapa",
            "banh xeo", "dan bing", "æbleskiver"]),
        (.egg, false, ["omelet", "omelette", "frittata", "quiche", "tamagoyaki", "tortilla espanola", "egg salad",
            "eggs benedict", "deviled egg", "scotch egg", "egg foo young", "chawanmushi", "gyeran", "oeuf", "huevo",
            "kuku", "eggah", "ijeh", "tortang", "omurice", "matzo brei", "egg custard", "tea egg", "yumurta", "migas",
            "breakfast burrito", "l'oeuf"]),
        (.shrimp, true, ["shrimp", "prawn", "crawfish", "crayfish", "langoustine", "scampi", "gamba", "camaron",
            "lobster", "crab", "seafood", "marisco", "shellfish", "jaiba", "siri", "haemul"]),
        (.fish, true, ["fish", "salmon", "cod", "tuna", "trout", "snapper", "mackerel", "sardine", "herring", "haddock",
            "halibut", "sole", "branzino", "catfish", "tilapia", "swordfish", "anchovy", "bass", "carp", "hilsa",
            "ilish", "whitefish", "pollock", "lox", "bacalao", "bacalhau", "saltfish", "ceviche", "sprat", "eel",
            "monkfish", "hake", "mahi", "grouper", "pomfret", "sashimi", "ahi", "gefilte", "bouillabaisse", "cioppino",
            "bream", "dorade", "perch", "pike", "zander", "kingfish", "barramundi", "macher", "machh", "meen", "samaki",
            "pescado", "peixe", "poisson", "ryba", "ikan", "unagi", "turbot", "flounder", "mullet", "kipper", "balık"]),
        (.chicken, true, ["chicken", "turkey", "duck", "hen", "poussin", "quail", "goose", "pollo", "poulet", "pui",
            "backhendl", "dakgalbi", "jjimdak", "murgh", "murg", "dajaj", "djaj", "tavuk", "ayam", "yakitori",
            "karaage", "wing"]),
        (.steak, true, ["steak", "beef", "pork", "lamb", "veal", "mutton", "goat", "brisket", "rib", "ribeye", "oxtail",
            "meatball", "meatloaf", "banger", "bratwurst", "brat", "hot dog", "frankfurter", "wurst", "kebab", "kabob",
            "kabab", "souvlaki", "gyro", "shawarma", "schnitzel", "carnitas", "barbacoa", "bulgogi", "galbi", "kalbi",
            "venison", "bison", "rabbit", "boar", "liver", "meat", "carne", "mince", "cevapi", "pljeskavica", "mici",
            "frikadeller", "kotlety", "rouladen", "roulade", "goulash", "gulyas", "stroganoff", "bourguignon",
            "sirloin", "tenderloin", "char siu", "chashu", "tonkatsu", "lechon", "sisig", "asado", "churrasco",
            "picanha", "suya", "nyama", "boerewors", "merguez", "cochinita", "pastor", "kleftiko", "stifado",
            "keftedes", "soutzoukakia", "mansaf", "kibbeh"]),
        (.egg, false, ["egg"]),
        (.potato, false, ["potato", "sweet potato", "yam", "cassava", "yuca", "taro", "french fry", "home fry", "frite",
            "mash", "colcannon", "kartoffel", "aloo", "patata", "papa", "krumpli", "gnocchi"]),
        (.greens, false, ["broccoli", "broccolini", "spinach", "kale", "chard", "collard", "mustard greens",
            "turnip greens", "dandelion greens", "beet greens", "chrysanthemum greens", "amaranth greens",
            "mixed greens", "spring greens", "salad greens", "leafy greens", "bitter greens", "green bean",
            "string bean", "runner bean", "wax bean", "flat bean", "long bean", "couve", "cicoria", "chicory",
            "molokhia", "matapa", "gumbo z'herbes", "cabbage", "lettuce", "romaine", "arugula", "watercress",
            "bok choy", "pak choi", "choy sum", "water spinach", "sorrel", "saag", "palak", "methi", "callaloo", "efo",
            "sukuma", "gomen", "haak", "brussels sprout", "cauliflower", "romanesco", "endive", "frisee", "escarole",
            "radicchio"]),
        (.cheese, false, ["cheese", "fondue", "raclette", "paneer", "halloumi", "feta", "ricotta", "mozzarella",
            "burrata", "parmigiana", "parmesan", "parmigiano", "pecorino", "queso", "quesadilla", "cheddar", "gruyere",
            "emmental", "brie", "camembert", "gouda", "gougere", "rarebit", "khachapuri", "tiropita", "cheesecake",
            "syr", "brynza", "bryndza", "datshi", "saganaki", "provoleta", "labneh", "rollatini"]),
        (.mushroom, false, ["mushroom", "shiitake", "porcini", "chanterelle", "morel", "cremini", "portobello", "enoki",
            "funghi", "champignon", "kinoko", "hongo", "seta"]),
        (.avocado, false, ["avocado", "guacamole", "palta"]),
        (.pumpkin, false, ["pumpkin", "squash", "butternut", "kabocha", "calabaza", "zucca"]),
        (.chickpeas, false, ["chickpea", "garbanzo", "chana", "chole", "hummus", "falafel", "leblebi"]),
        (.beans, false, ["bean", "frijole", "feijoada", "feijao", "lentil", "dal", "dhal", "daal", "dahl",
            "black eyed pea", "split pea", "yellow pea", "grey pea", "pigeon pea", "gungo pea", "cowpea", "fasolada",
            "fasole", "fagioli", "lobio", "rajma", "ful", "foul", "misir", "mujaddara", "koshari", "edamame", "soybean",
            "minestrone", "soupe au pistou"]),
        (.tomato, false, ["tomato", "gazpacho", "salmorejo", "marinara", "pomodoro"]),
        (.lemon, false, ["lemon"]),
        (.garlic, false, ["garlic", "aglio", "ajo", "toum"]),
        (.corn, false, ["corn", "maize", "elote", "esquites", "humita", "uchepo", "tamale", "tamal", "chuchito",
            "arepa", "cachapa", "pupusa", "sope", "gordita", "masa", "masarepa", "polenta", "grits", "cornmeal", "fuba",
            "mamaliga", "ugali", "sadza", "nshima", "banku", "kenkey", "champurrado", "atole", "chileatole",
            "succotash", "popcorn", "hominy", "jagung", "choclo", "makki", "corn tortilla"]),
        (.rice, false, ["rice", "oriz", "oat", "oatmeal", "porridge", "granola", "muesli", "quinoa", "bulgur",
            "couscous", "millet", "semolina", "farina", "upma", "kasha", "buckwheat", "barley", "freekeh", "farro",
            "grain bowl"]),
        (.bread, false, ["bread", "loaf", "flatbread", "naan", "pita", "pitta", "roti", "paratha", "focaccia", "toast",
            "bagel", "bun", "pretzel", "challah", "babka", "brioche", "biscuit", "scone", "cornbread", "baguette",
            "croissant", "lavash", "pide", "chapati", "puri", "bhatura", "kulcha", "lahoh", "msemen", "khobz", "concha",
            "kolach", "kolache", "english muffin", "langos", "injera", "breadstick", "grissini", "smørrebrød",
            "rugbrød", "pizza"]),
        (.steak, false, ["bacon", "ham", "pancetta", "prosciutto", "chorizo", "sausage", "salami", "lardon",
            "guanciale", "nduja", "kielbasa", "pastrami", "burger", "hamburger", "cheeseburger", "patty"]),
    ]
    // END GENERATED
}
