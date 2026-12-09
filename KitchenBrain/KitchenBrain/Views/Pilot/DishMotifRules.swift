// DishMotifRules.swift
// Kitchen Brain, direction "Pilot": which motif and tint a dish's tile gets. Package V0a.
// Spec: handoff/pilot/motif-map.md (rule v2, sections 2, 3, 6); reference: motif-map-tools/motif_map.py, whose
// tables are copied here word for word (eng/tests/V0a/motifs/tools/gen_tables.py prints them from a copy of it).
// motif-map.md names this file DishArt.swift; the V0a brief names it DishMotifRules.swift.
//
// Foundation only: the Linux suite (eng/tests/V0a/run.sh motifs) compiles it with PilotDishMotif.swift,
// Engine/FoodText.swift and the model files, and checks every cookbook dish against the script's output.
//
// Words are compared with FoodText.words on both sides (lowercase, accents and apostrophes dropped, plurals stemmed),
// so matching is by whole words: "pea" never matches "peanut", "rice" never matches "licorice".

import Foundation

/// The tile a dish gets (motif-map.md 2): its motif, its tint, and the pass that chose them. Pure and deterministic:
/// the same dish gets the same tile on every device and after every launch.
struct DishArt: Hashable, Sendable {
    enum Pass: Int, Sendable { case titleDish = 1, titleFood, mainIngredient, otherIngredient, seasoning, fallback }
    let motif: DishMotif
    let tint: DishTint
    let pass: Pass

    /// One ingredient as the rule reads it.
    struct Ingredient: Hashable, Sendable {
        var name: String
        var keyword: String?
        var isStaple: Bool
    }

    /// The rule (motif-map.md 2). `style` is trimmed and lowercased here; an unknown style allows only the unguarded
    /// motifs (3.6). Memoized, so a list can call it per row; still, compute it once per row model, not in `body`.
    static func of(title: String, style: String, ingredients: [Ingredient]) -> DishArt {
        let style = style.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // Only non-staple ingredients are read, each by its keyword (or its name when the keyword is nil or empty).
        let texts = ingredients.filter { !$0.isStaple }.map { ingredient -> String in
            if let keyword = ingredient.keyword, !keyword.isEmpty { return keyword }
            return ingredient.name
        }
        let key = MemoKey(title: title, style: style, texts: texts)
        if let known = memo.value(for: key) { return known }
        let art = Rule.art(title: title, style: style, ingredientTexts: texts)
        memo.store(art, for: key)
        return art
    }

    /// A dish as the app holds it. Cookbook drafts carry the cookbook's keywords and staple marks.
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
        let texts: [String]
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
    /// Kept for design-system.md 1.6 call sites: `DishArt.of(title:style: "", ingredients:)`.motif, with the
    /// ingredient strings read as names. With style "" the guarded motifs (bandeja, shakshuka, kaddo) never match.
    static func forDish(title: String, ingredients: [String] = []) -> DishMotif {
        DishArt.of(title: title, style: "",
                   ingredients: ingredients.map { DishArt.Ingredient(name: $0, keyword: nil, isStaple: false) }).motif
    }

    /// Kitchen items (07, motif-map.md 6): pass 1, then pass 2, on the item's name after the stop phrases are gapped
    /// out. No guard, because the item is the food itself. No seasoning pass and no fallback: nil means "no motif",
    /// and the item gets the `.pantry` ground with its category glyph.
    static func forItem(named name: String) -> DishMotif? {
        let words = DishArt.Rule.gapOut(FoodText.words(name), DishArt.Tables.stop)
        return DishArt.Rule.leftmost(in: words, rows: DishArt.Tables.dish, style: nil)
            ?? DishArt.Rule.leftmost(in: words, rows: DishArt.Tables.food, style: nil)
    }
}

extension RecipeDraft {
    /// The dish's motif as one emoji, for the 06b vote burst (screens part 3).
    var pilotEmoji: String { DishArt.of(self).motif.pilotEmoji }
}

// MARK: - The rule

extension DishArt {
    enum Rule {
        /// A gapped-out word. FoodText.words never makes it: it keeps letters and digits only.
        static let gap = "|"

        static func art(title: String, style: String, ingredientTexts: [String]) -> DishArt {
            let titleWords = gapOut(FoodText.words(title), Tables.stop)
            // 1. A dish word in the title.
            if let motif = leftmost(in: titleWords, rows: Tables.dish, style: style) {
                return DishArt(motif: motif, tint: motif.tint, pass: .titleDish)
            }
            // 2. A food word in the title.
            if let motif = leftmost(in: titleWords, rows: Tables.food, style: style) {
                return DishArt(motif: motif, tint: motif.tint, pass: .titleFood)
            }
            let ingredientWords = ingredientTexts.map { gapOut(FoodText.words($0), Tables.stop) }
            // 3 and 4. The first non-staple ingredient, in list order, whose leftmost food is not seasoning grade.
            // Seasoning phrases are gapped out. Within the first three it is the main ingredient (3), after them (4).
            for (index, words) in ingredientWords.enumerated() {
                let bulk = gapOut(words, Tables.seasoning)
                if let motif = leftmost(in: bulk, rows: Tables.food, style: style), !seasoningGrade.contains(motif) {
                    return DishArt(motif: motif, tint: motif.tint, pass: index < mainIngredients ? .mainIngredient : .otherIngredient)
                }
            }
            // 5. The seasoning-grade foods the dish has (seasoning phrases count), in the order lemon, tomato, garlic;
            //    the stable hash of the title picks one, so a rail of garlic dishes is not all garlic.
            var found: [DishMotif] = []
            for words in ingredientWords {
                if let motif = leftmost(in: words, rows: Tables.food, style: style),
                   pass5Order.contains(motif), !found.contains(motif) {
                    found.append(motif)
                }
            }
            if !found.isEmpty {
                found.sort { (pass5Order.firstIndex(of: $0) ?? 0) < (pass5Order.firstIndex(of: $1) ?? 0) }
                let motif = found[stableIndex(title, count: found.count)]
                return DishArt(motif: motif, tint: motif.tint, pass: .seasoning)
            }
            // 6. Fallback (motif-map.md 5): one of four plain motifs by the stable hash, in the dish's tint (3.7).
            let motif = fallbackMotifs[stableIndex(title, count: fallbackMotifs.count)]
            let firstFour = ingredientTexts.prefix(4).map { FoodText.words($0) }
            return DishArt(motif: motif, tint: fallbackTint(style: style, firstFour: firstFour, own: motif.tint), pass: .fallback)
        }

        /// Pass 3 reads this many non-staple ingredients.
        static let mainIngredients = 3
        /// Skipped in passes 3 and 4, counted in pass 5 (3.4).
        static let seasoningGrade: Set<DishMotif> = [.garlic, .lemon]
        /// Pass 5's foods, in its order (3.5).
        static let pass5Order: [DishMotif] = [.lemon, .tomato, .garlic]
        /// The interim fallback (design-system.md 1.6, motif-map.md 5), until the planned fallback motif ships.
        static let fallbackMotifs: [DishMotif] = [.rice, .beans, .chickpeas, .noodles]

        /// The guard (3.6): the styles a motif's food fits. Motifs not listed are plant foods and fit every style.
        static func allows(_ motif: DishMotif, style: String) -> Bool {
            switch motif {
            case .bandeja: return style == "meat"
            case .shakshuka, .kaddo: return ["meat", "fish", "vegetarian", "dairy"].contains(style)
            default: return true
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

        /// The leftmost match in `words` (3: at the same start the longer phrase wins, then the earlier table row).
        /// With a style, a match the guard does not allow is skipped and matching goes on; nil style means no guard.
        static func leftmost(in words: [String], rows: [Row], style: String?) -> DishMotif? {
            guard !words.isEmpty else { return nil }
            for start in words.indices where words[start] != gap {
                for row in rows where row.words.count <= words.count - start && row.words[0] == words[start] {
                    guard matches(row.words, in: words, at: start) else { continue }
                    if let style, !allows(row.motif, style: style) { continue }
                    return row.motif
                }
            }
            return nil
        }

        /// Every occurrence of each phrase becomes gaps, longest phrase first, so its words match nothing and the
        /// words on either side do not join up across it.
        static func gapOut(_ words: [String], _ phrases: [[String]]) -> [String] {
            var out = words
            for phrase in phrases where !phrase.isEmpty && phrase.count <= out.count {
                var start = 0
                while start + phrase.count <= out.count {
                    if matches(phrase, in: out, at: start) {
                        for index in start..<(start + phrase.count) { out[index] = gap }
                        start += phrase.count
                    } else {
                        start += 1
                    }
                }
            }
            return out
        }

        /// The stable hash (3.8): FNV-1a 64 over the UTF-8 of FoodText.words(title) joined by spaces.
        static func stableIndex(_ title: String, count: Int) -> Int {
            var hash: UInt64 = 0xcbf2_9ce4_8422_2325
            for byte in FoodText.words(title).joined(separator: " ").utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x0000_0100_0000_01b3
            }
            return Int(hash % UInt64(max(count, 1)))
        }

        private static func matches(_ phrase: [String], in words: [String], at start: Int) -> Bool {
            guard start + phrase.count <= words.count else { return false }
            for offset in phrase.indices where words[start + offset] != phrase[offset] { return false }
            return true
        }
    }

    /// One phrase of a table, as FoodText words, and the motif it draws.
    struct Row: Sendable {
        let words: [String]
        let motif: DishMotif
    }
}

// MARK: - The tables (motif-map.md 3)

extension DishArt {
    /// Built once, on first use: every phrase through FoodText.words ("chickpeas" and "chickpea" are one entry),
    /// longest first; a stable sort keeps the table order among phrases of the same length.
    enum Tables {
        static let stop: [[String]] = phrases(stopPhrases)
        static let seasoning: [[String]] = phrases(seasoningPhrases)
        static let sweet: [[String]] = phrases(sweetPhrases)
        static let dish: [Row] = rows(dishWords)
        static let food: [Row] = rows(foodWords)

        private static func phrases(_ list: [String]) -> [[String]] {
            var seen = Set<[String]>()
            var out: [[String]] = []
            for text in list {
                let words = FoodText.words(text)
                if !words.isEmpty, seen.insert(words).inserted { out.append(words) }
            }
            return stableLongestFirst(out) { $0.count }
        }

        private static func rows(_ table: [(DishMotif, [String])]) -> [Row] {
            var out: [Row] = []
            for (motif, list) in table {
                for text in list {
                    let words = FoodText.words(text)
                    if !words.isEmpty { out.append(Row(words: words, motif: motif)) }
                }
            }
            return stableLongestFirst(out) { $0.words.count }
        }

        private static func stableLongestFirst<T>(_ items: [T], length: (T) -> Int) -> [T] {
            items.enumerated()
                .sorted { a, b in
                    let la = length(a.element), lb = length(b.element)
                    return la != lb ? la > lb : a.offset < b.offset
                }
                .map(\.element)
        }

        /// Stop phrases (3.1): gapped out of every word list before matching.
        static let stopPhrases: [String] = [
            "green bean", "string bean", "runner bean", "wax bean", "flat bean", "long bean", "yard long bean",
            "vanilla bean", "coffee bean", "cocoa bean", "jelly bean", "bean sprout", "bean thread", "bean curd",
            "black bean sauce", "black bean paste", "fermented black bean", "bean paste", "chili bean paste",
            "broad bean paste", "doubanjiang", "soybean paste", "soybean oil", "soy bean", "pumpkin seed",
            "pumpkin pie spice", "pumpkin spice", "squash seed", "squash blossom", "avocado oil", "garlic powder",
            "garlic salt", "granulated garlic", "garlic chive", "garlic oil", "lemon pepper", "lemongrass",
            "lemon grass", "lemon balm", "lemon verbena", "lemon thyme", "rice vinegar", "rice wine",
            "rice wine vinegar", "rice flour", "glutinous rice flour", "sweet rice flour", "rice paper", "rice bran",
            "rice cake", "puffed rice", "rice krispie", "rice syrup", "rice milk", "cauliflower rice",
            "riced cauliflower", "mushroom soy sauce", "mushroom powder", "mushroom stock", "mushroom broth",
            "tomato powder", "tomato juice", "ketchup", "chickpea flour", "gram flour", "besan", "noodle soup base",
        ]

        /// Pass 1 (3.2): dish words in the title. Noodles end with the pasta words, which draw the noodle bowl until
        /// the pasta motif ships (DECISION 3.2).
        static let dishWords: [(DishMotif, [String])] = [
            (.kaddo, [
                "kaddo", "bourani",
            ]),
            (.shakshuka, [
                "shakshuka", "menemen", "eggs in purgatory", "chakchouka", "chakchuka",
            ]),
            (.bandeja, [
                "bandeja paisa", "bandeja",
            ]),
            (.dumplings, [
                "dumpling", "gyoza", "potsticker", "pot sticker", "jiaozi", "wonton", "momo", "mandu", "manti", "mantu",
                "pierogi", "pierogy", "pelmeni", "vareniki", "khinkali", "shumai", "siu mai", "siomai", "har gow",
                "xiaolongbao", "xiao long bao", "soup dumpling", "buuz", "khuushuur", "dim sum", "kreplach",
                "maultaschen", "ravioli", "tortellini", "tortelloni", "tortelli", "agnolotti", "culurgiones", "pansoti",
                "cappelletti", "empanada", "samosa", "knish", "pastel", "tamale", "bao", "baozi", "mandoo",
            ]),
            (.noodles, [
                "noodle", "ramen", "udon", "soba", "pho", "lo mein", "chow mein", "chow fun", "pad thai", "pad see ew",
                "pad kee mao", "drunken noodle", "laksa", "japchae", "chapchae", "pancit", "yakisoba", "thukpa",
                "jjajangmyeon", "jajangmyeon", "zhajiangmian", "dan dan", "biang biang", "mee goreng", "mie goreng",
                "bun cha", "bun bo", "khao soi", "vermicelli", "mohinga", "lagman", "laghman", "naengmyeon", "kalguksu",
                "kongguksu", "japchae", "glass noodle", "cellophane noodle", "sotanghon", "bihon", "mi quang",
                "hu tieu", "kuy teav", "rice stick", "fideo", "fideua", "spaetzle", "spatzle", "kesme", "reshteh",
                "pasta", "spaghetti", "penne", "linguine", "fettuccine", "fettucine", "tagliatelle", "pappardelle",
                "bucatini", "rigatoni", "orecchiette", "macaroni", "mac and cheese", "lasagne", "lasagna", "ziti",
                "trofie", "fregola", "malloreddus", "pizzoccheri", "cacio e pepe", "carbonara", "orzo", "farfalle",
                "fusilli", "paccheri", "gnocchi", "cavatelli", "pici", "strozzapreti", "conchiglie", "rotini",
                "manicotti", "cannelloni", "tortiglioni", "pastitsio", "kushari", "koshari",
            ]),
        ]

        /// Pass 2 (3.3): food words in the title; passes 3 to 5 use them on the ingredients.
        static let foodWords: [(DishMotif, [String])] = [
            (.chickpeas, [
                "chickpea", "garbanzo", "chana", "chole", "chhole", "hummus", "falafel", "leblebi",
                "cecina de garbanzo", "ceci", "shiro", "socca", "farinata", "panisse", "garbanzo bean",
            ]),
            (.beans, [
                "bean", "frijole", "feijoada", "feijao", "lentil", "dal", "dhal", "daal", "dhall", "split pea",
                "black eyed pea", "cowpea", "pigeon pea", "gandule", "cannellini", "borlotti", "fava", "ful medame",
                "ful", "edamame", "rajma", "lobio", "fasolada", "pasulj", "cassoulet", "chili con carne", "habichuela",
                "masoor", "toor", "urad", "moong", "mung", "gigante", "butter bean", "lima bean", "adzuki", "azuki",
                "anko", "red bean", "black bean", "pinto", "kidney bean", "navy bean", "white bean", "baked bean",
                "refried bean", "akara", "moi moi", "ewa", "red red", "gallo pinto",
            ]),
            (.rice, [
                "rice", "risotto", "pilaf", "pilau", "pulao", "plov", "biryani", "biriyani", "paella", "congee", "jook",
                "juk", "jollof", "arroz", "arancini", "onigiri", "bibimbap", "jambalaya", "kedgeree", "khichdi",
                "kitchari", "tahdig", "chelow", "polow", "nasi", "dirty rice", "risi e bisi", "risi", "basmati",
                "arborio", "carnaroli", "sushi", "maki", "nigiri", "donburi", "katsudon", "oyakodon", "gyudon",
                "chirashi", "omurice", "horchata", "kheer", "sutlac", "arroz con leche", "champorado", "chaufa",
                "mujaddara", "mujadara", "maqluba", "maqlooba", "kabsa", "mandi", "machboos", "thieboudienne", "waakye",
                "hoppin john", "dolsot", "zongzi", "lo mai gai", "mochi", "sticky rice",
            ]),
            (.tomato, [
                "tomato", "gazpacho", "salmorejo", "marinara", "pomodoro", "passata", "pico de gallo",
                "pappa al pomodoro", "panzanella", "matbucha", "tomatada",
            ]),
            (.pumpkin, [
                "pumpkin", "butternut", "kabocha", "calabaza", "acorn squash", "delicata", "hubbard", "winter squash",
                "squash", "zapallo", "ayote", "kabak", "hobak", "kaddu", "ghapama",
            ]),
            (.mushroom, [
                "mushroom", "shiitake", "porcini", "cremini", "crimini", "chanterelle", "morel", "enoki",
                "oyster mushroom", "king oyster", "maitake", "portobello", "portabella", "champignon", "funghi",
                "duxelles", "hongo", "wood ear", "huitlacoche",
            ]),
            (.avocado, [
                "avocado", "guacamole", "aguacate", "palta",
            ]),
            (.lemon, [
                "lemon", "limoncello", "avgolemono", "citron", "meyer lemon", "preserved lemon",
            ]),
            (.garlic, [
                "garlic", "aglio", "toum", "aioli", "allioli", "skordalia", "ajo", "ajillo", "lahsun", "black garlic",
            ]),
            (.noodles, [
                "noodle", "vermicelli", "ramen", "udon", "soba", "rice stick", "glass noodle",
            ]),
        ]

        /// Seasoning-grade phrases (3.4): gapped out in passes 3 and 4; in pass 5 they count as tomato or lemon.
        static let seasoningPhrases: [String] = [
            "tomato paste", "tomato puree", "tomato sauce", "sun dried tomato", "lemon juice", "lemon zest",
            "lemon peel", "lemon wedge", "lemon slice",
        ]

        /// Sweet foods (3.7): a fallback dish with one among its first four non-staple ingredients is squash.
        static let sweetPhrases: [String] = [
            "sugar", "brown sugar", "powdered sugar", "confectioners sugar", "honey", "maple syrup", "chocolate",
            "cocoa", "condensed milk", "dulce de leche", "jaggery", "palm sugar", "piloncillo", "panela", "molasses",
            "golden syrup", "date syrup", "vanilla", "caramel", "marshmallow", "jam",
        ]
    }
}
