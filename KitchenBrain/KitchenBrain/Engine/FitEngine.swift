import Foundation

struct FactIngredient: Hashable, Sendable {
    var name: String
    var words: [String]
}

/// Everything the fit engine needs to know about one dish.
struct DishFacts: Hashable, Sendable {
    var title: String
    /// meat, fish, dairy, vegetarian, vegan, pareve, or "" when unknown.
    var style: String
    /// Allergen class → the ingredient names that carry it; "listed in the cookbook" when only the cookbook flag says so.
    var allergens: [Allergen: [String]]
    /// Tag → the ingredient names that carry it.
    var tags: [FoodTag: [String]]
    var titleWords: [String]
    var ingredients: [FactIngredient]
    /// The cookbook's swap line (what a vegetarian eats instead, or a vegan swap); "" when none.
    var swapHint: String
    /// AI dishes: the AI's own adaptation for a member, keyed by member id.
    var personalSwaps: [UUID: String]
    /// The title and the swap line scanned once here, for every screen that reads this dish. Each scan keeps the text
    /// it was made from: a title or swap line changed after `init` is scanned again where it is used.
    fileprivate let titleScan: TitleScan
    fileprivate let hintScan: HintScan

    /// Scans every ingredient name with `FoodRules.scan`, the title too when `scansTitle` (spec (g2) step 4: never for
    /// cookbook dishes), and adds the cookbook flags
    /// ("dairy", "egg", "peanuts", "nuts", "fish", "shellfish", "gluten", "soy", "sesame", "pork", "alcohol").
    init(title: String, style: String, ingredientNames: [String], cookbookFlags: [String] = [], swapHint: String = "", personalSwaps: [UUID: String] = [:], scansTitle: Bool = true) {
        self.title = title
        self.style = style
        self.swapHint = swapHint
        self.personalSwaps = personalSwaps
        self.titleWords = FoodText.words(title)
        var allergens: [Allergen: [String]] = [:]
        var tags: [FoodTag: [String]] = [:]
        var ingredients: [FactIngredient] = []
        ingredients.reserveCapacity(ingredientNames.count)
        for name in ingredientNames {
            let words = FoodText.words(name)
            ingredients.append(FactIngredient(name: name, words: words))
            // A name with no , / ( ) is one piece, so the words already split give the same scan (spec (g2) step 2).
            let scan = FitText.hasPieces(name) ? FoodRules.scan(name) : FoodRules.scan(words: words)
            for allergen in scan.allergens where !(allergens[allergen]?.contains(name) ?? false) {
                allergens[allergen, default: []].append(name)
            }
            for tag in scan.tags where !(tags[tag]?.contains(name) ?? false) {
                tags[tag, default: []].append(name)
            }
        }
        // The flag list is never trusted to be complete and the scan is never trusted alone: both are unioned.
        for flag in cookbookFlags {
            if let allergen = Allergen(cookbookFlag: flag) {
                if allergens[allergen] == nil { allergens[allergen] = [FitText.fromCookbook] }
            } else if flag == "pork" {
                if tags[.pork] == nil { tags[.pork] = [FitText.fromCookbook] }
            } else if flag == "alcohol" {
                if tags[.alcohol] == nil { tags[.alcohol] = [FitText.fromCookbook] }
            }
        }
        let titleScan = TitleScan(title: title, words: titleWords)
        if scansTitle {
            // A title's "meat" or "stock" names nothing specific.
            for allergen in Allergen.allCases where titleScan.classes & Bits.of(allergen) != 0 && allergens[allergen] == nil {
                allergens[allergen] = [FitText.fromTitle]
            }
            for tag in FoodTag.allCases where titleScan.tags & Bits.of(tag) != 0 && tag != .otherMeat && tag != .meatStock && tags[tag] == nil {
                tags[tag] = [FitText.fromTitle]
            }
        }
        self.allergens = allergens
        self.tags = tags
        self.ingredients = ingredients
        self.titleScan = titleScan
        self.hintScan = HintScan(swapHint)
    }

    // Equality and hashing are over the fields above; the scans follow from them.
    static func == (lhs: DishFacts, rhs: DishFacts) -> Bool {
        lhs.title == rhs.title && lhs.style == rhs.style && lhs.allergens == rhs.allergens && lhs.tags == rhs.tags
            && lhs.titleWords == rhs.titleWords && lhs.ingredients == rhs.ingredients && lhs.swapHint == rhs.swapHint
            && lhs.personalSwaps == rhs.personalSwaps
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(title)
        hasher.combine(style)
        hasher.combine(allergens)
        hasher.combine(tags)
        hasher.combine(titleWords)
        hasher.combine(ingredients)
        hasher.combine(swapHint)
        hasher.combine(personalSwaps)
    }
}

enum FitVerdict: String, Codable, Hashable, Sendable {
    case fits, fitsWithSwap, doesNotFit
}

struct MemberFit: Codable, Hashable, Identifiable, Sendable {
    var memberID: UUID
    var verdict: FitVerdict
    /// For the cook, never sent to the AI: "contains tree nuts (pine nuts)", "has chicken", "kosher: pork". "" when it fits.
    var reason: String
    /// The named swap when `verdict == .fitsWithSwap`: "Leave out the cilantro." or the cookbook's swap line; "" otherwise.
    var swap: String

    var id: UUID { memberID }
}

struct TableFit: Codable, Hashable, Sendable {
    /// One entry per household member who is not a `.baby`, in household order. Babies eat their own food: they get
    /// no fit line and no "Everyone can eat it" claim (00-brief: no baby safety claims), but their Never include
    /// still applies in `TableScreen.allows`.
    var members: [MemberFit]

    /// Every member `.fits`.
    var everyoneCanEat: Bool { members.allSatisfy { $0.verdict == .fits } }
    /// Nobody `.doesNotFit`.
    var everyoneWithSwaps: Bool { !members.contains { $0.verdict == .doesNotFit } }
    var unchangedCount: Int { members.filter { $0.verdict == .fits }.count }
    var swapCount: Int { members.filter { $0.verdict == .fitsWithSwap }.count }

    func fit(for memberID: UUID) -> MemberFit? { members.first { $0.memberID == memberID } }

    /// "Everyone can eat it" · "Everyone, with 1 swap" · "Everyone, with 2 swaps" · "Not for Rosa" ·
    /// "Not for Rosa or Lucy" · "Not for Rosa, Lucy or Dad" · "Nobody at the table can eat it".
    func summary(in household: Household) -> String {
        guard !members.isEmpty else { return "" }
        if everyoneCanEat { return "Everyone can eat it" }
        if everyoneWithSwaps {
            let swaps = swapCount
            return swaps == 1 ? "Everyone, with 1 swap" : "Everyone, with \(swaps) swaps"
        }
        let left = members.filter { $0.verdict == .doesNotFit }
        if left.count == members.count { return "Nobody at the table can eat it" }
        // Household order; a member the household no longer has goes last.
        let labels = household.promptLabels
        var names: [String] = []
        for (index, member) in household.members.enumerated() where left.contains(where: { $0.memberID == member.id }) {
            let name = member.name.trimmingCharacters(in: .whitespacesAndNewlines)
            names.append(name.isEmpty ? labels[index] : name)
        }
        for fit in left where !household.members.contains(where: { $0.id == fit.memberID }) {
            names.append("someone")
        }
        switch names.count {
        case 0: return "Nobody at the table can eat it"
        case 1: return "Not for \(names[0])"
        case 2: return "Not for \(names[0]) or \(names[1])"
        case 3: return "Not for \(names[0]), \(names[1]) or \(names[2])"
        default: return "Not for \(names[0]), \(names[1]) and \(names.count - 2) others"
        }
    }
}

/// One member's rules with the typed text parsed once, so screening never parses per dish.
struct MemberRules: Sendable {
    let member: HouseholdMember
    /// `member.neverInclude` as classes, plus `AllergyText.parse(member.allergies)` (spec (g5) step 1).
    let neverInclude: FoodList
    /// `member.avoids` mapped through `Avoid.tag`, plus `AllergyText.parse(member.dislikes)` (spec (g5) step 4).
    let doesntEat: FoodList
    /// The two lists as bit sets and term ids, for screening many dishes (`FitEngine.fit(_:house:dish:)`).
    fileprivate let screen: MemberScreen
    /// The terms `screen`'s ids refer to.
    fileprivate let terms: TermIndex

    init(_ member: HouseholdMember) {
        self.member = member
        var never = AllergyText.parse(member.allergies)
        never.classes.formUnion(member.neverInclude)
        self.neverInclude = never
        var doesnt = AllergyText.parse(member.dislikes)
        for avoid in member.avoids {
            doesnt.tags.insert(avoid.tag)
        }
        self.doesntEat = doesnt
        var terms = TermIndex()
        self.screen = MemberScreen(never: never, doesntEat: doesnt, terms: &terms)
        self.terms = terms
    }
}

/// The household's rules prepared once, for screening many dishes quickly. Build one per plan, search or count and
/// reuse it for every dish: `allows` and `fit` never call `AllergyText.parse`.
struct TableScreen: Sendable {
    let household: Household
    /// One per member, household order.
    let memberRules: [MemberRules]
    /// `AllergyText.parse(household.rules.dislikes)` ("Never cook with…").
    let houseDislikes: FoodList
    /// `houseDislikes` as bit sets and term ids.
    private let house: ListScreen
    /// Each member's lists as bit sets and term ids, household order.
    private let screens: [MemberScreen]
    /// Every typed term of the table (house and members), so a dish's words are looked through once.
    private let terms: TermIndex

    init(_ household: Household) {
        self.household = household
        let memberRules = household.members.map { MemberRules($0) }
        self.memberRules = memberRules
        let houseDislikes = AllergyText.parse(household.rules.dislikes)
        self.houseDislikes = houseDislikes
        var terms = TermIndex()
        self.house = ListScreen(houseDislikes, terms: &terms)
        var screens: [MemberScreen] = []
        screens.reserveCapacity(memberRules.count)
        for rules in memberRules {
            screens.append(MemberScreen(never: rules.neverInclude, doesntEat: rules.doesntEat, terms: &terms))
        }
        self.screens = screens
        self.terms = terms
    }

    /// The hard filter (spec (g) "Hard filter").
    func allows(_ dish: DishFacts) -> Bool {
        var view = DishView(dish, terms: terms)
        if house.blocks(&view) { return false }
        if FitEngine.traditionReason(kosher: household.rules.kosher, halal: household.rules.halal, view) != nil { return false }
        // Step 1 for every member, babies included.
        for screen in screens where screen.never.blocks(&view) {
            return false
        }
        // Every member doesNotFit. Babies have no fit line, so a table of babies alone is never "every member".
        var anyone = false
        for (index, rules) in memberRules.enumerated() where rules.member.stage != .baby {
            anyone = true
            let fit = FitEngine.memberFit(rules, screens[index], house: household.rules, view: &view, neverIncludeChecked: true)
            if fit.verdict != .doesNotFit { return true }
        }
        return !anyone
    }

    func fit(_ dish: DishFacts) -> TableFit {
        var view = DishView(dish, terms: terms)
        var fits: [MemberFit] = []
        fits.reserveCapacity(memberRules.count)
        for (index, rules) in memberRules.enumerated() where rules.member.stage != .baby {
            fits.append(FitEngine.memberFit(rules, screens[index], house: household.rules, view: &view, neverIncludeChecked: false))
        }
        return TableFit(members: fits)
    }
}

enum FitEngine {
    /// One person's verdict (spec (g) "Per-person verdict"), from rules parsed once.
    static func fit(_ rules: MemberRules, house: HouseRules, dish: DishFacts) -> MemberFit {
        var view = DishView(dish, terms: rules.terms)
        return memberFit(rules, rules.screen, house: house, view: &view, neverIncludeChecked: false)
    }

    /// Convenience for one-off checks: parses the member's text, then the call above.
    static func fit(_ member: HouseholdMember, rules: HouseRules, dish: DishFacts) -> MemberFit {
        fit(MemberRules(member), house: rules, dish: dish)
    }

    static func table(_ household: Household, dish: DishFacts) -> TableFit { TableScreen(household).fit(dish) }

    // MARK: - Private

    /// Spec (g5), steps 1 to 5, with `screen` (the member's lists, term ids in `view.termIndex`). `neverIncludeChecked`
    /// skips step 1 when the caller has just passed it.
    fileprivate static func memberFit(_ rules: MemberRules, _ screen: MemberScreen, house: HouseRules, view: inout DishView,
                                      neverIncludeChecked: Bool) -> MemberFit {
        let member = rules.member
        // 1. Never include (hard, never relaxed, never swapped).
        if !neverIncludeChecked, screen.never.blocks(&view) {
            return MemberFit(memberID: member.id, verdict: .doesNotFit, reason: neverIncludeReason(screen.never, &view), swap: "")
        }
        // 2. Traditions (hard).
        let kosher = member.keepsKosher || house.kosher
        let halal = member.keepsHalal || house.halal
        if let reason = traditionReason(kosher: kosher, halal: halal, view) {
            return MemberFit(memberID: member.id, verdict: .doesNotFit, reason: reason, swap: "")
        }
        // 3. Eating style.
        var swaps: [String] = []
        var handled: [Int] = []
        switch eatingStep(rules, screen, kosher: kosher, halal: halal, view: &view) {
        case .fine:
            break
        case let .swap(text, resolved):
            swaps.append(text)
            handled = resolved
        case let .doesNotFit(reason):
            return MemberFit(memberID: member.id, verdict: .doesNotFit, reason: reason, swap: "")
        }
        // 4. Doesn't eat.
        switch doesntEatStep(screen, handled: handled, view: &view) {
        case .fine:
            break
        case let .swap(text, _):
            swaps.append(text)
        case let .doesNotFit(reason):
            return MemberFit(memberID: member.id, verdict: .doesNotFit, reason: reason, swap: "")
        }
        // 5.
        if swaps.isEmpty {
            return MemberFit(memberID: member.id, verdict: .fits, reason: "", swap: "")
        }
        return MemberFit(memberID: member.id, verdict: .fitsWithSwap, reason: "", swap: swaps.joined(separator: " "))
    }

    /// Step 2's reason, or nil when kosher and halal allow the dish.
    fileprivate static func traditionReason(kosher: Bool, halal: Bool, _ view: DishView) -> String? {
        if kosher {
            if view.tags & Bits.of(.pork) != 0 { return "kosher: pork" }
            if view.classes & Bits.of(.shellfish) != 0 { return "kosher: shellfish" }
            if view.tags & Bits.of(.nonKosherFish) != 0 { return "kosher: \(FoodTag.nonKosherFish.noun)" }
            if view.isMeat && view.isDairy { return "kosher: meat with dairy" }
            if view.tags & Bits.of(.gelatin) != 0 { return "kosher: gelatin" }
        }
        if halal {
            for tag in [FoodTag.pork, .alcohol, .gelatin] where view.tags & Bits.of(tag) != 0 {
                return "halal: \(tag.noun) (\(FitText.sourceList(view.facts.tags[tag] ?? [])))"
            }
        }
        return nil
    }

    /// Step 1's reason for a list that `blocks` the dish.
    private static func neverIncludeReason(_ never: ListScreen, _ view: inout DishView) -> String {
        let classes = view.classes & never.classes
        if let allergen = Allergen.allCases.first(where: { classes & Bits.of($0) != 0 }) {
            return "contains \(allergen.noun) (\(FitText.sourceList(view.facts.allergens[allergen] ?? [])))"
        }
        let tags = view.tags & never.tags
        if let tag = FoodTag.allCases.first(where: { tags & Bits.of($0) != 0 }) {
            return "contains \(tag.noun) (\(FitText.sourceList(view.facts.tags[tag] ?? [])))"
        }
        for id in never.terms where view.names(id) {
            return "contains \(view.termIndex.terms[id].joined(separator: " "))"
        }
        return "contains something on your list"
    }

    private enum StepOutcome {
        case fine
        /// A swap sentence, and the ingredients (indices) it takes out of the dish for this member.
        case swap(String, resolved: [Int])
        case doesNotFit(String)
    }

    /// Step 3.
    private static func eatingStep(_ rules: MemberRules, _ screen: MemberScreen, kosher: Bool, halal: Bool, view: inout DishView) -> StepOutcome {
        let eating = rules.member.eating
        let facts = view.facts
        switch eating {
        case .everything:
            return .fine
        case .meatLover:
            if view.isMeat { return .fine }
            // Only the sides this member may have (a kosher meat lover gets no meat beside a dairy dish).
            let sides = AddedFood.sides.filter {
                mayOffer($0.food, screen, view.termIndex, kosher: kosher, halal: halal, besideDairy: view.isDairy)
            }
            guard !sides.isEmpty else { return .doesNotFit("no meat") }
            return .swap("Add \(FitText.spokenList(sides.map { $0.word }, last: "or")) on the side.", resolved: [])
        case .noRedMeat, .pescatarian, .vegetarian, .vegan:
            break
        }

        // What conflicts, as bit sets, and whether the dish's style names a food no ingredient carries.
        let vegetarianOrVegan = eating == .vegetarian || eating == .vegan
        var tags: UInt32 = 0
        var classes: UInt16 = 0
        var styleOnly = false
        let meat: Bool
        switch eating {
        case .noRedMeat:
            tags = view.tags & Bits.redMeat
            meat = tags != 0
        default:
            meat = view.isMeat
            tags = view.tags & Bits.meat
            if meat && tags == 0 { styleOnly = true }
        }
        let fish = vegetarianOrVegan && view.isFish
        if fish {
            classes |= view.classes & Bits.fish
            if view.classes & Bits.fish == 0 { styleOnly = true }
        }
        let gelatin = vegetarianOrVegan && view.tags & Bits.of(.gelatin) != 0
        if gelatin { tags |= Bits.of(.gelatin) }
        let vegan = eating == .vegan
        let dairy = vegan && view.isDairy
        if dairy {
            classes |= view.classes & Bits.of(.milk)
            if view.classes & Bits.of(.milk) == 0 { styleOnly = true }
        }
        let egg = vegan && view.classes & Bits.of(.egg) != 0
        if egg { classes |= Bits.of(.egg) }
        let honey = vegan && view.tags & Bits.of(.honey) != 0
        if honey { tags |= Bits.of(.honey) }
        guard meat || fish || gelatin || dairy || egg || honey else { return .fine }

        let found = view.ingredients(classes: classes, tags: tags)
        let unnamed = styleOnly || found.unnamed
        let named = found.indices
        let terms = view.termIndex

        // (1) The AI's own adaptation for this member.
        if let personal = facts.personalSwaps[rules.member.id],
           !personal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           mayOffer(AddedFood(personal), screen, terms, kosher: kosher, halal: halal, besideDairy: false) {
            return .swap(personal, resolved: named)
        }
        // (2) Only stock lines, and their foods not in the title.
        if !unnamed, !named.isEmpty, named.allSatisfy({ view.isStockLine($0) }), !view.titleNames(classes: classes, tags: tags),
           mayOffer(AddedFood.vegetableBroth, screen, terms, kosher: kosher, halal: halal, besideDairy: false) {
            return .swap("Use vegetable broth instead of the \(FitText.spokenList(view.displayNames(named), last: "and")).", resolved: named)
        }
        // (3) The cookbook's swap line, for meat or fish. It stands in for the meat or fish, and a vegan also leaves out
        // the dairy and eggs. Honey needs its own swap, and gelatin has none, so neither is left in the dish behind it.
        if meat || fish, !gelatin, !facts.swapHint.isEmpty,
           mayOffer(view.swapHintFood(), screen, terms, kosher: kosher, halal: halal, besideDairy: false) {
            let leavesOutAnimal = vegan && (dairy || egg)
            var text = facts.swapHint + (leavesOutAnimal ? " Leave out the dairy and eggs." : "")
            var honeyResolved = true
            if honey {
                // The honey lines that "Leave out the dairy and eggs." does not already take out get maple syrup.
                let honeyFound = view.ingredients(classes: 0, tags: Bits.of(.honey))
                let animal = leavesOutAnimal ? view.ingredients(classes: classes & (Bits.of(.milk) | Bits.of(.egg)), tags: 0).indices : []
                let sweet = honeyFound.indices.filter { !animal.contains($0) }
                if honeyFound.unnamed || honeyFound.indices.isEmpty || view.titleNames(classes: 0, tags: Bits.of(.honey)) {
                    honeyResolved = false
                } else if !sweet.isEmpty {
                    if mayOffer(AddedFood.mapleSyrup, screen, terms, kosher: kosher, halal: halal, besideDairy: false) {
                        text += " Use maple syrup instead of the \(FitText.spokenList(view.displayNames(sweet), last: "and"))."
                    } else {
                        honeyResolved = false
                    }
                }
            }
            if honeyResolved {
                return .swap(text, resolved: named)
            }
        }
        // (4) A vegan's dairy, eggs and honey, none of them in the title.
        if vegan, !meat, !fish, !gelatin, !unnamed, !named.isEmpty, !view.titleNames(classes: classes, tags: tags) {
            let animal = view.ingredients(classes: classes & (Bits.of(.milk) | Bits.of(.egg)), tags: 0).indices
            let sweet = view.ingredients(classes: 0, tags: tags & Bits.of(.honey)).indices.filter { !animal.contains($0) }
            if sweet.isEmpty || mayOffer(AddedFood.mapleSyrup, screen, terms, kosher: kosher, halal: halal, besideDairy: false) {
                var sentences: [String] = []
                if !animal.isEmpty {
                    sentences.append("Leave out the \(FitText.spokenList(view.displayNames(animal), last: "and")).")
                }
                if !sweet.isEmpty {
                    sentences.append("Use maple syrup instead of the \(FitText.spokenList(view.displayNames(sweet), last: "and")).")
                }
                return .swap(sentences.joined(separator: " "), resolved: named)
            }
        }
        // No swap.
        var foods = view.displayNames(named)
        if foods.isEmpty {
            foods = FitText.kindNouns(meat: meat, fish: fish, dairy: dairy, egg: egg, gelatin: gelatin, honey: honey)
        }
        return .doesNotFit("has \(FitText.spokenList(Array(foods.prefix(2)), last: "and"))")
    }

    /// Step 4. `handled` are the ingredients step 3's swap already takes out. Besides the tags and terms, a typed term
    /// that is exactly one class word ("seafood", "dairy", "eggs") counts as its whole class (`MemberScreen.doesntClasses`).
    private static func doesntEatStep(_ screen: MemberScreen, handled: [Int], view: inout DishView) -> StepOutcome {
        let classes = view.classes & screen.doesntClasses
        let tags = view.tags & screen.doesntTags
        var terms: [Int] = []
        for id in screen.doesntTerms where view.names(id) {
            terms.append(id)
        }
        guard classes != 0 || tags != 0 || !terms.isEmpty else { return .fine }
        // A conflicting food in the title cannot be left out.
        if tags != 0, let tag = view.firstTitleTag(in: tags) {
            return .doesNotFit("has \(tag.noun)")
        }
        if classes != 0, let allergen = view.firstTitleClass(in: classes) {
            return .doesNotFit("has \(allergen.noun)")
        }
        let termIndex = view.termIndex
        if let id = terms.first(where: { termIndex.contains($0, in: view.facts.titleWords) }) {
            return .doesNotFit("has \(termIndex.terms[id].joined(separator: " "))")
        }
        let found = view.ingredients(classes: classes, tags: tags)
        let facts = view.facts
        if found.unnamed {
            // Only the cookbook's flag says so: there is no ingredient to leave out.
            if let tag = FoodTag.allCases.first(where: { tags & Bits.of($0) != 0 && DishView.unnamedSource($0, in: facts) }) {
                return .doesNotFit("has \(tag.noun)")
            }
            if let allergen = Allergen.allCases.first(where: { classes & Bits.of($0) != 0 && DishView.unnamedSource($0, in: facts) }) {
                return .doesNotFit("has \(allergen.noun)")
            }
        }
        var indices = found.indices
        for id in terms {
            for (position, ingredient) in facts.ingredients.enumerated()
            where !indices.contains(position) && termIndex.contains(id, in: ingredient.words) {
                indices.append(position)
            }
        }
        indices.sort()
        var sentences: [String] = []
        for index in indices where !handled.contains(index) {
            let name = FitText.displayName(view.facts.ingredients[index].name)
            let sentence = view.isStockLine(index) ? "Use vegetable broth instead of the \(name)." : "Leave out the \(name)."
            if !sentences.contains(sentence) { sentences.append(sentence) }
            if sentences.count == 3 { break }
        }
        return sentences.isEmpty ? .fine : .swap(sentences.joined(separator: " "), resolved: [])
    }

    /// Spec (g5) step 3: a swap whose added food is a Never include class, tag or term, a tradition conflict, or one
    /// of this member's Doesn't-eat classes, tags or terms is not offered. `terms` holds the text of `screen`'s term ids.
    private static func mayOffer(_ food: AddedFood, _ screen: MemberScreen, _ terms: TermIndex, kosher: Bool, halal: Bool,
                                 besideDairy: Bool) -> Bool {
        let never = screen.never
        if food.classes & never.classes != 0 || food.tags & never.tags != 0 { return false }
        if never.terms.contains(where: { terms.contains($0, in: food.words) }) { return false }
        if kosher {
            if food.tags & Bits.kosherTags != 0 || food.classes & Bits.of(.shellfish) != 0 { return false }
            if food.tags & Bits.meat != 0, food.classes & Bits.of(.milk) != 0 || besideDairy { return false }
        }
        if halal, food.tags & Bits.halalTags != 0 { return false }
        if food.classes & screen.doesntClasses != 0 || food.tags & screen.doesntTags != 0 { return false }
        if screen.doesntTerms.contains(where: { terms.contains($0, in: food.words) }) { return false }
        return true
    }
}

// MARK: - Screening internals

/// Classes and tags as bit sets (bit i = case i of `allCases`), so screening compares masks instead of sets.
private enum Bits {
    static func of(_ allergen: Allergen) -> UInt16 {
        switch allergen {
        case .milk: return 1 << 0
        case .egg: return 1 << 1
        case .peanut: return 1 << 2
        case .treeNut: return 1 << 3
        case .fish: return 1 << 4
        case .shellfish: return 1 << 5
        case .wheatGluten: return 1 << 6
        case .soy: return 1 << 7
        case .sesame: return 1 << 8
        }
    }

    static func of(_ tag: FoodTag) -> UInt32 {
        switch tag {
        case .beef: return 1 << 0
        case .lamb: return 1 << 1
        case .pork: return 1 << 2
        case .poultry: return 1 << 3
        case .gameMeat: return 1 << 4
        case .otherMeat: return 1 << 5
        case .meatStock: return 1 << 6
        case .redMeatStock: return 1 << 7
        case .gelatin: return 1 << 8
        case .honey: return 1 << 9
        case .alcohol: return 1 << 10
        case .spicy: return 1 << 11
        case .mushrooms: return 1 << 12
        case .onions: return 1 << 13
        case .cilantro: return 1 << 14
        case .olives: return 1 << 15
        case .nonKosherFish: return 1 << 16
        }
    }

    static func mask(_ allergens: Set<Allergen>) -> UInt16 {
        var bits: UInt16 = 0
        for allergen in allergens { bits |= of(allergen) }
        return bits
    }

    static func mask(_ tags: Set<FoodTag>) -> UInt32 {
        var bits: UInt32 = 0
        for tag in tags { bits |= of(tag) }
        return bits
    }

    static let meat: UInt32 = mask(Set(FoodTag.allCases.filter { $0.isMeat }))
    static let redMeat: UInt32 = mask(Set(FoodTag.allCases.filter { $0.isRedMeat }))
    static let fish: UInt16 = of(.fish) | of(.shellfish)
    static let kosherTags: UInt32 = of(.pork) | of(.nonKosherFish) | of(.gelatin)
    static let halalTags: UInt32 = of(.pork) | of(.alcohol) | of(.gelatin)
}

/// A Never include or "Never cook with…" list as bit sets, its terms as ids in the screen's `TermIndex`.
private struct ListScreen: Sendable {
    let classes: UInt16
    let tags: UInt32
    /// Term ids, in list order.
    let terms: [Int]

    init(_ list: FoodList, terms index: inout TermIndex) {
        classes = Bits.mask(list.classes)
        tags = Bits.mask(list.tags)
        terms = list.terms.compactMap { index.id(for: $0) }
    }

    /// Spec (g5) step 1: a class or tag of the list in the dish, or a term in the title or an ingredient name.
    func blocks(_ view: inout DishView) -> Bool {
        if view.classes & classes != 0 || view.tags & tags != 0 { return true }
        for id in terms where view.names(id) {
            return true
        }
        return false
    }
}

/// One member's Never include and Doesn't eat lists, prepared for screening.
private struct MemberScreen: Sendable {
    let never: ListScreen
    /// The classes of the Doesn't-eat terms that are exactly one class word (`ClassWords`).
    let doesntClasses: UInt16
    let doesntTags: UInt32
    /// Doesn't-eat term ids, in list order.
    let doesntTerms: [Int]

    init(never: FoodList, doesntEat: FoodList, terms index: inout TermIndex) {
        self.never = ListScreen(never, terms: &index)
        var classes: UInt16 = 0
        for term in doesntEat.terms {
            classes |= ClassWords.classes[term] ?? 0
        }
        doesntClasses = classes
        doesntTags = Bits.mask(doesntEat.tags)
        doesntTerms = doesntEat.terms.compactMap { index.id(for: $0) }
    }
}

/// Spec (g4) step 3's class words, as `FoodText.words`, with their classes. Under "Doesn't eat → Something else" a
/// typed term that is exactly one of them names its whole class: "seafood" leaves out the shrimp and the oyster sauce.
/// Any other term names only itself, even when `AllergyText.parse` gives it a class for Never include: "blue cheese",
/// "raw fish" or "soy milk" are matched by their words and never stand for all dairy, all fish or all soy.
private enum ClassWords {
    static let classes: [[String]: UInt16] = {
        let texts = [
            "tree nut", "treenut", "nut", "peanut", "groundnut", "dairy", "milk", "lactose", "casein", "whey", "egg",
            "fish", "finfish", "seafood", "shellfish", "shell fish", "crustacean", "mollusc", "mollusk",
            "gluten", "wheat", "celiac", "coeliac", "soy", "soya", "soybean", "sesame",
        ]
        var byTerm: [[String]: UInt16] = [:]
        for text in texts {
            // The classes come from `AllergyText.parse` itself, so the two lists cannot disagree on what a word names.
            byTerm[FoodText.words(text)] = Bits.mask(AllergyText.parse(text).classes)
        }
        return byTerm
    }()
}

/// The typed terms of one screen. A dish's title and ingredient words are looked through once for all of them, so
/// the cost per dish does not grow with the number of terms the household typed.
private struct TermIndex: Sendable {
    /// Distinct terms, none empty; a term's id is its index here.
    private(set) var terms: [[String]] = []
    /// Term ids by the term's first word.
    private var byFirstWord: [String: [Int]] = [:]
    /// By a first word's first UTF-8 byte: bit n set when some term's first word starts with that byte and is n bytes
    /// long (63 for 63 or more). A word whose bit is clear starts no term, so it is not looked up.
    private var shapes = [UInt64](repeating: 0, count: 256)

    /// The id of `term`, added when new; nil for an empty term, which `FoodText.contains` never finds.
    mutating func id(for term: [String]) -> Int? {
        guard let first = term.first else { return nil }
        if let ids = byFirstWord[first], let known = ids.first(where: { terms[$0] == term }) { return known }
        let id = terms.count
        terms.append(term)
        byFirstWord[first, default: []].append(id)
        let shape = Self.shape(of: first)
        shapes[shape.byte] |= shape.bit
        return id
    }

    /// `FoodText.contains(terms[id], in: words)`.
    func contains(_ id: Int, in words: [String]) -> Bool {
        let term = terms[id]
        let count = words.count
        guard term.count <= count else { return false }
        let firstLength = term[0].utf8.count
        for start in 0...(count - term.count) where words[start].utf8.count == firstLength && words[start] == term[0] {
            var offset = 1
            while offset < term.count && words[start + offset] == term[offset] {
                offset += 1
            }
            if offset == term.count { return true }
        }
        return false
    }

    /// The terms that occur as whole consecutive words (`FoodText.contains`) in the title or an ingredient name.
    func hits(in facts: DishFacts) -> TermHits {
        var hits = TermHits()
        guard !terms.isEmpty else { return hits }
        find(in: facts.titleWords, &hits)
        for ingredient in facts.ingredients {
            find(in: ingredient.words, &hits)
        }
        return hits
    }

    private func find(in words: [String], _ hits: inout TermHits) {
        let count = words.count
        var start = 0
        while start < count {
            let shape = Self.shape(of: words[start])
            if shapes[shape.byte] & shape.bit != 0, let ids = byFirstWord[words[start]] {
                for id in ids where !hits.contains(id) {
                    let term = terms[id]
                    guard start + term.count <= count else { continue }
                    var offset = 1
                    while offset < term.count && words[start + offset] == term[offset] {
                        offset += 1
                    }
                    if offset == term.count { hits.insert(id) }
                }
            }
            start += 1
        }
    }

    /// A word's first UTF-8 byte (0 when empty) and its length as one bit.
    private static func shape(of word: String) -> (byte: Int, bit: UInt64) {
        let utf8 = word.utf8
        return (Int(utf8.first ?? 0), UInt64(1) << UInt64(min(utf8.count, 63)))
    }
}

/// A set of term ids: a bit each for the first 64, a set for any beyond.
private struct TermHits {
    private var low: UInt64 = 0
    private var high: Set<Int> = []

    func contains(_ id: Int) -> Bool {
        id < 64 ? low & (UInt64(1) << UInt64(id)) != 0 : high.contains(id)
    }

    mutating func insert(_ id: Int) {
        if id < 64 {
            low |= UInt64(1) << UInt64(id)
        } else {
            high.insert(id)
        }
    }
}

/// A title's classes and tags as `FoodRules.scan` finds them, with the title and words they were made from.
private struct TitleScan: Sendable {
    let title: String
    let words: [String]
    let classes: UInt16
    let tags: UInt32

    /// `words` is `FoodText.words(title)`, as `DishFacts.titleWords`.
    init(title: String, words: [String]) {
        self.title = title
        self.words = words
        // A title with no , / ( ) is one piece: its words are `words` (spec (g2) step 2).
        let scan = FitText.hasPieces(title) ? FoodRules.scan(title) : FoodRules.scan(words: words)
        classes = Bits.mask(scan.allergens)
        tags = Bits.mask(scan.tags)
    }
}

/// A swap line scanned as added food, with the text it was made from.
private struct HintScan: Sendable {
    let text: String
    let food: AddedFood

    init(_ text: String) {
        self.text = text
        food = AddedFood(text)
    }
}

/// A food a swap adds to the member's plate, scanned for `mayOffer`.
private struct AddedFood: Sendable {
    let classes: UInt16
    let tags: UInt32
    let words: [String]

    /// `FoodRules.scan(text)` as bit sets and `FoodText.words(text)`, each piece's words worked out once. The pieces'
    /// words, in order, are the text's words: , / ( ) are never part of a word.
    init(_ text: String) {
        guard FitText.hasPieces(text) else {
            let words = FoodText.words(text)
            let scan = FoodRules.scan(words: words)
            self.classes = Bits.mask(scan.allergens)
            self.tags = Bits.mask(scan.tags)
            self.words = words
            return
        }
        var classes: UInt16 = 0
        var tags: UInt32 = 0
        var words: [String] = []
        for piece in FitText.pieces(text) {
            let pieceWords = FoodText.words(piece)
            let scan = FoodRules.scan(words: pieceWords)
            classes |= Bits.mask(scan.allergens)
            tags |= Bits.mask(scan.tags)
            words.append(contentsOf: pieceWords)
        }
        self.classes = classes
        self.tags = tags
        self.words = words
    }

    static let vegetableBroth = AddedFood("vegetable broth")
    static let mapleSyrup = AddedFood("maple syrup")
    /// The meat lover's sides, in sentence order.
    static let sides: [(word: String, food: AddedFood)] = ["chicken", "steak", "sausage"].map { ($0, AddedFood($0)) }
}

/// One dish prepared for screening: its classes and tags as bit sets, and what is worked out only when needed.
private struct DishView {
    let facts: DishFacts
    let classes: UInt16
    let tags: UInt32
    /// Spec (g5) definitions.
    let isMeat: Bool
    let isFish: Bool
    let isDairy: Bool
    /// The screen's typed terms; which of them the dish names is found the first time one is asked about.
    let termIndex: TermIndex
    private var termHits: TermHits?
    private var titleClasses: UInt16 = 0
    private var titleTags: UInt32 = 0
    private var titleScanned = false
    private var hintFood: AddedFood?

    init(_ facts: DishFacts, terms: TermIndex) {
        self.facts = facts
        self.termIndex = terms
        var classes: UInt16 = 0
        for allergen in facts.allergens.keys { classes |= Bits.of(allergen) }
        var tags: UInt32 = 0
        for tag in facts.tags.keys { tags |= Bits.of(tag) }
        self.classes = classes
        self.tags = tags
        isMeat = tags & Bits.meat != 0 || facts.style == "meat"
        isFish = classes & Bits.fish != 0 || facts.style == "fish"
        isDairy = classes & Bits.of(.milk) != 0 || facts.style == "dairy"
    }

    /// True when the typed term with this id occurs as whole words in the title or an ingredient name.
    mutating func names(_ id: Int) -> Bool {
        if let hits = termHits { return hits.contains(id) }
        let hits = termIndex.hits(in: facts)
        termHits = hits
        return hits.contains(id)
    }

    /// True when one of these classes or tags is "in the title": a phrase of the table that carries it occurs in the
    /// title's words. The title is scanned once per dish, the first time it is needed.
    mutating func titleNames(classes: UInt16, tags: UInt32) -> Bool {
        scanTitle()
        return titleClasses & classes != 0 || titleTags & tags != 0
    }

    /// The first of these tags (allCases order) that is in the title.
    mutating func firstTitleTag(in tags: UInt32) -> FoodTag? {
        scanTitle()
        let both = titleTags & tags
        guard both != 0 else { return nil }
        return FoodTag.allCases.first { both & Bits.of($0) != 0 }
    }

    /// The first of these classes (allCases order) that is in the title.
    mutating func firstTitleClass(in classes: UInt16) -> Allergen? {
        scanTitle()
        let both = titleClasses & classes
        guard both != 0 else { return nil }
        return Allergen.allCases.first { both & Bits.of($0) != 0 }
    }

    /// The cookbook swap line as added food: the scan `DishFacts.init` made, or a new one when `swapHint` changed since.
    mutating func swapHintFood() -> AddedFood {
        if let food = hintFood { return food }
        let food = facts.hintScan.text == facts.swapHint ? facts.hintScan.food : AddedFood(facts.swapHint)
        hintFood = food
        return food
    }

    /// The ingredients (indices, in order) that carry these classes or tags; `unnamed` when one of them is carried
    /// only by the cookbook flag or the title.
    func ingredients(classes: UInt16, tags: UInt32) -> (indices: [Int], unnamed: Bool) {
        var indices: [Int] = []
        var unnamed = false
        func add(_ names: [String]?) {
            for name in names ?? [] {
                let length = name.utf8.count
                if let index = facts.ingredients.firstIndex(where: { $0.name.utf8.count == length && $0.name == name }) {
                    if !indices.contains(index) { indices.append(index) }
                } else {
                    unnamed = true
                }
            }
        }
        if classes != 0 {
            for allergen in Allergen.allCases where classes & Bits.of(allergen) != 0 { add(facts.allergens[allergen]) }
        }
        if tags != 0 {
            for tag in FoodTag.allCases where tags & Bits.of(tag) != 0 { add(facts.tags[tag]) }
        }
        indices.sort()
        return (indices, unnamed)
    }

    /// True when a source of this tag is no ingredient (only the cookbook flag or the title).
    static func unnamedSource(_ tag: FoodTag, in facts: DishFacts) -> Bool {
        hasUnnamedSource(facts.tags[tag] ?? [], in: facts)
    }

    /// True when a source of this class is no ingredient (only the cookbook flag or the title).
    static func unnamedSource(_ allergen: Allergen, in facts: DishFacts) -> Bool {
        hasUnnamedSource(facts.allergens[allergen] ?? [], in: facts)
    }

    private static func hasUnnamedSource(_ names: [String], in facts: DishFacts) -> Bool {
        names.contains { name in
            let length = name.utf8.count
            return !facts.ingredients.contains { $0.name.utf8.count == length && $0.name == name }
        }
    }

    /// An ingredient whose words include broth, stock or bouillon.
    func isStockLine(_ index: Int) -> Bool {
        facts.ingredients[index].words.contains { word in
            switch word.utf8.count {
            case 5: return word == "broth" || word == "stock"
            case 8: return word == "bouillon"
            default: return false
            }
        }
    }

    func displayNames(_ indices: [Int]) -> [String] {
        var names: [String] = []
        for index in indices {
            let name = FitText.displayName(facts.ingredients[index].name)
            if !names.contains(name) { names.append(name) }
        }
        return names
    }

    /// The title's classes and tags: the scan `DishFacts.init` made, or a new one when the title changed since.
    private mutating func scanTitle() {
        guard !titleScanned else { return }
        let saved = facts.titleScan
        let scan = saved.title == facts.title && saved.words == facts.titleWords ? saved : TitleScan(title: facts.title, words: facts.titleWords)
        titleClasses = scan.classes
        titleTags = scan.tags
        titleScanned = true
    }
}

/// Sentence pieces for reasons and swaps.
private enum FitText {
    /// Source names for a class or tag that no ingredient carries.
    static let fromCookbook = "listed in the cookbook"
    static let fromTitle = "in the title"

    /// True when the text holds , / ( or ), where `FoodRules.scan` splits it into pieces (spec (g2) step 2).
    static func hasPieces(_ text: String) -> Bool {
        text.utf8.contains { $0 == 0x2C || $0 == 0x2F || $0 == 0x28 || $0 == 0x29 }
    }

    /// The text split at , / ( ) exactly as `FoodRules.scan` splits it. In ASCII text every one of those characters is
    /// a single byte and a whole Character, so the bytes are split without walking Characters.
    static func pieces(_ text: String) -> [String] {
        if text.utf8.allSatisfy({ $0 < 0x80 }) {
            return text.utf8.split(whereSeparator: { $0 == 0x2C || $0 == 0x2F || $0 == 0x28 || $0 == 0x29 })
                .map { String(decoding: $0, as: UTF8.self) }
        }
        return text.split(whereSeparator: { $0 == "," || $0 == "/" || $0 == "(" || $0 == ")" }).map { String($0) }
    }

    /// Spec (g5) "Names in these sentences": cut at the first comma or opening parenthesis, trimmed, first letter
    /// lowercased unless the second letter is upper case ("Beef stock" → "beef stock", "BBQ sauce" stays).
    static func displayName(_ name: String) -> String {
        if let ascii = asciiDisplayName(name) { return ascii }
        var cut = name
        if let stop = name.firstIndex(where: { $0 == "," || $0 == "(" }) {
            cut = String(name[..<stop])
        }
        var trimmed = cut.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let first = trimmed.first else { return trimmed }
        let rest = trimmed.dropFirst()
        if let second = rest.first, second.isUppercase { return trimmed }
        return first.lowercased() + rest
    }

    /// `displayName` for ASCII text, on its bytes (the same cut, trim and case rules); nil for any other text. In ASCII,
    /// `.whitespacesAndNewlines` is tab, line feed, vertical tab, form feed, carriage return and space, and only A to Z
    /// are upper case.
    private static func asciiDisplayName(_ name: String) -> String? {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(name.utf8.count)
        var cut = -1
        for byte in name.utf8 {
            if byte >= 0x80 { return nil }
            if cut < 0 && (byte == 0x2C || byte == 0x28) { cut = bytes.count }
            bytes.append(byte)
        }
        func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || (byte >= 0x09 && byte <= 0x0D) }
        func trimmed(_ end: Int) -> Range<Int> {
            var lower = 0
            var upper = end
            while lower < upper && isSpace(bytes[lower]) { lower += 1 }
            while upper > lower && isSpace(bytes[upper - 1]) { upper -= 1 }
            return lower..<upper
        }
        var range = trimmed(cut < 0 ? bytes.count : cut)
        if range.isEmpty { range = trimmed(bytes.count) }
        guard !range.isEmpty else { return "" }
        var shown = Array(bytes[range])
        let secondIsUpper = shown.count > 1 && shown[1] >= 0x41 && shown[1] <= 0x5A
        if !secondIsUpper && shown[0] >= 0x41 && shown[0] <= 0x5A { shown[0] += 0x20 }
        return String(decoding: shown, as: UTF8.self)
    }

    /// Up to two source names for a reason, joined with a comma: "heavy cream, butter".
    static func sourceList(_ names: [String]) -> String {
        var shown: [String] = []
        for name in names {
            let display = displayName(name)
            if !shown.contains(display) { shown.append(display) }
            if shown.count == 2 { break }
        }
        return shown.joined(separator: ", ")
    }

    /// "a", "a and b", "a, b and c" (or "or").
    static func spokenList(_ items: [String], last: String) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " \(last) " + items[items.count - 1]
    }

    /// What a style conflict is about when no ingredient can be named.
    static func kindNouns(meat: Bool, fish: Bool, dairy: Bool, egg: Bool, gelatin: Bool, honey: Bool) -> [String] {
        var nouns: [String] = []
        if meat { nouns.append("meat") }
        if fish { nouns.append("fish") }
        if dairy { nouns.append("dairy") }
        if egg { nouns.append("eggs") }
        if gelatin { nouns.append("gelatin") }
        if honey { nouns.append("honey") }
        return nouns
    }
}
