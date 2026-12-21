import Foundation

// KitchenAIShopping.swift — the CEO round's shared AI types, prompts and phone-side maths: video scans, item options
// (types and brands), store prices with web search, and the household's eating memory. Foundation only, so it builds
// and is tested on Linux. The methods are on `KitchenAIService` (KitchenAI.swift); each client implements them.

// MARK: - Item options ("cheese" → types and brands)

/// One type of a generic item: "Shredded low-moisture mozzarella".
struct ItemVarietyOption: Codable, Hashable, Identifiable, Sendable {
    var name: String
    /// One short line: "Melts well; pizza and lasagna."
    var detail: String
    /// The usual package: "8 oz bag", "dozen", "half gallon".
    var unit: String
    /// Calories per 100 g, 0 when unknown.
    var caloriesPer100g: Double
    /// Calories per unit (one egg, one slice), 0 when unknown or not meaningful.
    var caloriesPerUnit: Double
    /// `FoodCategory.rawValue`.
    var category: String
    /// `StorageLocation.rawValue`.
    var location: String

    var id: String { name }

    /// The AI writes "calories_per_hundred_grams": "100g" does not survive the snake-case key conversion.
    enum CodingKeys: String, CodingKey {
        case name, detail, unit, caloriesPerUnit, category, location
        case caloriesPer100g = "caloriesPerHundredGrams"
    }

    var foodCategory: FoodCategory { FoodCategory(rawValue: category) ?? CategoryGuesser.guess(name) }
    var storage: StorageLocation { StorageLocation(rawValue: location) ?? foodCategory.defaultLocation }
    /// nil instead of 0 for the model's fields.
    var calories100g: Double? { caloriesPer100g > 0 ? caloriesPer100g : nil }
    var caloriesUnit: Double? { caloriesPerUnit > 0 ? caloriesPerUnit : nil }
}

/// One brand of a generic item, and where it is sold among the cook's stores.
struct ItemBrandOption: Codable, Hashable, Identifiable, Sendable {
    var name: String
    /// `GroceryStore.rawValue`s (as the AI spelled them; read with `GroceryStore(loose:)`).
    var stores: [String]
    /// "budget", "mid" or "premium".
    var priceTier: String
    /// One short line, or "".
    var note: String

    var id: String { name }

    enum CodingKeys: String, CodingKey {
        case name, stores, priceTier, note
    }

    var groceryStores: [GroceryStore] { stores.compactMap { GroceryStore(loose: $0) } }
}

/// The answer to "what kinds of cheese?": types first (most common first), then brands.
struct ItemOptions: Codable, Hashable, Sendable {
    /// The generic name asked about, as the AI read it ("Cheese").
    var item: String
    var varieties: [ItemVarietyOption]
    var brands: [ItemBrandOption]
    /// True for the demo's built-in answer (no AI key).
    var isSample = false

    enum CodingKeys: String, CodingKey {
        case item, varieties, brands
    }

    init(item: String, varieties: [ItemVarietyOption], brands: [ItemBrandOption], isSample: Bool = false) {
        self.item = item
        self.varieties = varieties
        self.brands = brands
        self.isSample = isSample
    }
}

// MARK: - Prices

/// One line to price: what the cook wants, as specific as it is known.
struct PriceLookupItem: Codable, Hashable, Sendable {
    var name: String
    var brand: String = ""
    var variety: String = ""
    var quantity: Double = 1
    var unit: String = ""

    init(name: String, brand: String = "", variety: String = "", quantity: Double = 1, unit: String = "") {
        self.name = name
        self.brand = brand
        self.variety = variety
        self.quantity = quantity
        self.unit = unit
    }

    /// "Eggs (Vital Farms, large brown eggs), 1 dozen" for the prompt.
    var promptLine: String {
        var line = ItemDetails.described(name: name, brand: brand, variety: variety)
        if quantity != 1 || !unit.isEmpty {
            line += ", " + Quantity.format(quantity, unit: unit)
        }
        return line
    }
}

/// One store's price for one item, as found on the store's site. `found == false` means the search found no price:
/// the app shows "no price found", never a guess.
struct PriceQuote: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    /// The item's name exactly as sent (`PriceLookupItem.name`).
    var item: String
    /// `GroceryStore.rawValue` as the AI wrote it; read with `groceryStore`.
    var store: String
    var found: Bool
    /// Dollars for the package in `unit`; nil when not found.
    var price: Double?
    /// The package priced: "12 ct", "8 oz", "1 lb".
    var unit: String
    /// The product as the store names it.
    var productName: String
    /// The page the price came from; "" when there is none.
    var url: String

    enum CodingKeys: String, CodingKey {
        case item, store, found, price, unit, productName, url
    }

    init(item: String, store: String, found: Bool, price: Double?, unit: String = "", productName: String = "", url: String = "") {
        self.item = item
        self.store = store
        self.found = found
        self.price = price
        self.unit = unit
        self.productName = productName
        self.url = url
    }

    var groceryStore: GroceryStore? { GroceryStore(loose: store) }

    /// The price only when it was found and is a sane number; otherwise nil (shown as "no price found").
    var usablePrice: Double? {
        guard found, let price, price.isFinite, price > 0, price < 10_000 else { return nil }
        return price
    }

    /// `url` when it is a web link.
    var link: URL? {
        guard url.hasPrefix("https://") || url.hasPrefix("http://") else { return nil }
        return URL(string: url)
    }
}

/// A page the search read, from the provider's own search results (not written by the model).
struct PriceSource: Codable, Hashable, Sendable {
    var title: String
    var url: String
}

/// The answer to "I'm going grocery shopping today": prices per store per item, when they were checked, and the
/// pages read. `recommendation` is worked out on the phone from the found prices only.
struct PriceReport: Codable, Hashable, Sendable {
    var quotes: [PriceQuote]
    /// One short line from the AI about the search ("Publix prices are for the Aventura store."), or "".
    var note: String
    var checkedAt: Date
    var area: String
    var stores: [GroceryStore]
    /// The item names asked about, in order.
    var items: [String]
    var sources: [PriceSource] = []
    /// True for demo prices (no AI key): every screen must say "Sample prices".
    var isSample = false

    init(quotes: [PriceQuote], note: String, checkedAt: Date, area: String, stores: [GroceryStore], items: [String], sources: [PriceSource] = [], isSample: Bool = false) {
        self.quotes = quotes
        self.note = note
        self.checkedAt = checkedAt
        self.area = area
        self.stores = stores
        self.items = items
        self.sources = sources
        self.isSample = isSample
    }

    var recommendation: PriceRecommendation { PriceMath.recommend(self) }

    /// The quote for one item at one store, if the AI gave one.
    func quote(item: String, store: GroceryStore) -> PriceQuote? {
        quotes.first { $0.item.caseInsensitiveCompare(item) == .orderedSame && $0.groceryStore == store }
    }
}

/// The model's raw answer for a price lookup. Read leniently: the answer is free text (web search can't be held to a
/// schema), so a quote that can't be read, or has no item or store, is dropped instead of failing the whole report.
struct PriceAnswer: Decodable, Sendable {
    var quotes: [PriceQuote]
    var note: String?

    enum CodingKeys: String, CodingKey {
        case quotes, note
    }

    init(quotes: [PriceQuote], note: String?) {
        self.quotes = quotes
        self.note = note
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rows = (try? container.decodeIfPresent([LenientRow<PriceQuote>].self, forKey: .quotes)) ?? nil
        quotes = (rows ?? []).compactMap(\.value).filter { !$0.item.isEmpty && !$0.store.isEmpty }
        note = LenientField.string(container, .note)
    }
}

/// One element of a list read leniently: nil when it can't be decoded, so one bad row never sinks the list.
struct LenientRow<Value: Decodable>: Decodable {
    var value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

/// Field readers for the model's free-text JSON: a missing key or null is "" (or nil), and a number written as a
/// string ("3.49", "$3.49") still reads.
enum LenientField {
    static func string<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> String {
        if let text = (try? container.decodeIfPresent(String.self, forKey: key)) ?? nil {
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let number = (try? container.decodeIfPresent(Double.self, forKey: key)) ?? nil {
            return String(number)
        }
        return ""
    }

    static func number<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Double? {
        if let number = (try? container.decodeIfPresent(Double.self, forKey: key)) ?? nil {
            return number
        }
        guard let text = (try? container.decodeIfPresent(String.self, forKey: key)) ?? nil else { return nil }
        let digits = text.filter { $0.isNumber || $0 == "." }
        return Double(digits)
    }

    static func bool<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Bool? {
        if let flag = (try? container.decodeIfPresent(Bool.self, forKey: key)) ?? nil {
            return flag
        }
        switch string(container, key).lowercased() {
        case "true", "yes": return true
        case "false", "no": return false
        default: return nil
        }
    }

    static func strings<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> [String] {
        if let list = (try? container.decodeIfPresent([LenientRow<String>].self, forKey: key)) ?? nil {
            return list.compactMap(\.value).filter { !$0.isEmpty }
        }
        let single = string(container, key)
        return single.isEmpty ? [] : [single]
    }
}

extension PriceQuote {
    /// Lenient: null or missing unit, product name and url read as ""; `found` defaults to "a price was given"; a price
    /// written as a string still reads. A quote with no item or store reads with "" there (PriceAnswer drops it).
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let price = LenientField.number(container, .price)
        self.init(item: LenientField.string(container, .item),
                  store: LenientField.string(container, .store),
                  found: LenientField.bool(container, .found) ?? (price != nil),
                  price: price,
                  unit: LenientField.string(container, .unit),
                  productName: LenientField.string(container, .productName),
                  url: LenientField.string(container, .url))
    }
}

extension ItemVarietyOption {
    /// Lenient: missing or null fields read as "" or 0; only the name is required.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let name = LenientField.string(container, .name)
        guard !name.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .name, in: container, debugDescription: "A type needs a name.")
        }
        self.init(name: name,
                  detail: LenientField.string(container, .detail),
                  unit: LenientField.string(container, .unit),
                  caloriesPer100g: LenientField.number(container, .caloriesPer100g) ?? 0,
                  caloriesPerUnit: LenientField.number(container, .caloriesPerUnit) ?? 0,
                  category: LenientField.string(container, .category),
                  location: LenientField.string(container, .location))
    }
}

extension ItemOptions {
    /// Lenient: a type or brand that can't be read is dropped instead of failing the whole answer.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let varieties = (try? container.decodeIfPresent([LenientRow<ItemVarietyOption>].self, forKey: .varieties)) ?? nil
        let brands = (try? container.decodeIfPresent([LenientRow<ItemBrandOption>].self, forKey: .brands)) ?? nil
        self.init(item: LenientField.string(container, .item),
                  varieties: (varieties ?? []).compactMap(\.value),
                  brands: (brands ?? []).compactMap(\.value))
    }
}

extension ItemBrandOption {
    /// Lenient: missing or null stores, price tier and note read as empty.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let name = LenientField.string(container, .name)
        guard !name.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .name, in: container, debugDescription: "A brand needs a name.")
        }
        self.init(name: name,
                  stores: LenientField.strings(container, .stores),
                  priceTier: LenientField.string(container, .priceTier),
                  note: LenientField.string(container, .note))
    }
}

/// Which search backed a price lookup, for `PriceMath.verify`.
enum PriceSearchKind: Sendable {
    /// Claude's server web search: its results carry the real page links.
    case webSearch
    /// Gemini's Google Search grounding: its links are redirects, its titles name the sites.
    case googleSearch
}

extension GroceryStore {
    /// The sites a price for this store may come from: its own, and Amazon for Whole Foods (whose prices are listed
    /// there).
    var priceDomains: [String] {
        self == .wholeFoods ? [domain, GroceryStore.amazonFresh.domain] : [domain]
    }
}

/// One store's basket.
struct StoreTotal: Hashable, Sendable {
    var store: GroceryStore
    /// Sum of the found prices.
    var total: Double
    var foundCount: Int
    /// Items with no price at this store.
    var missing: [String]
}

/// Part of a split trip: these items are cheapest at this store.
struct StoreSplit: Hashable, Sendable {
    var store: GroceryStore
    var items: [String]
    var total: Double
}

/// Which store to go to, or how to split the list.
struct PriceRecommendation: Hashable, Sendable {
    /// Every store, cheapest complete basket first (most items found, then lowest total).
    var storeTotals: [StoreTotal]
    /// The best single store: the most items found, then the lowest total. Nil when nothing was priced.
    var bestStore: StoreTotal?
    /// Each item at its cheapest store, grouped by store (stores in `PriceReport.stores` order).
    var split: [StoreSplit]
    var splitTotal: Double
    /// Items no store had a price for.
    var unpriced: [String]
    /// What splitting saves over `bestStore` on the items both price; 0 when it saves nothing.
    var savingsBySplitting: Double

    /// Splitting is worth suggesting only when it saves at least $5 and uses at most 2 stores.
    var suggestsSplit: Bool { savingsBySplitting >= 5 && split.count == 2 }
}

/// The phone-side sums: only found prices count, so a missing price never makes a store look cheap without saying so.
enum PriceMath {
    static func recommend(_ report: PriceReport) -> PriceRecommendation {
        let stores = report.stores
        var totals: [StoreTotal] = []
        for store in stores {
            var total = 0.0
            var found = 0
            var missing: [String] = []
            for item in report.items {
                if let price = report.quote(item: item, store: store)?.usablePrice {
                    total += price
                    found += 1
                } else {
                    missing.append(item)
                }
            }
            totals.append(StoreTotal(store: store, total: total, foundCount: found, missing: missing))
        }
        let ranked = totals.sorted { lhs, rhs in
            lhs.foundCount != rhs.foundCount ? lhs.foundCount > rhs.foundCount : lhs.total < rhs.total
        }
        let best = ranked.first.flatMap { $0.foundCount > 0 ? $0 : nil }

        // Each item at its cheapest store.
        var cheapest: [String: (store: GroceryStore, price: Double)] = [:]
        var unpriced: [String] = []
        for item in report.items {
            var pick: (store: GroceryStore, price: Double)? = nil
            for store in stores {
                guard let price = report.quote(item: item, store: store)?.usablePrice else { continue }
                if pick == nil || price < pick!.price {
                    pick = (store, price)
                }
            }
            if let pick {
                cheapest[item] = pick
            } else {
                unpriced.append(item)
            }
        }
        var split: [StoreSplit] = []
        for store in stores {
            let items = report.items.filter { cheapest[$0]?.store == store }
            guard !items.isEmpty else { continue }
            split.append(StoreSplit(store: store, items: items, total: items.reduce(0) { $0 + (cheapest[$1]?.price ?? 0) }))
        }
        let splitTotal = split.reduce(0) { $0 + $1.total }

        // Compare on the items the best store prices, so a missing item never counts as a saving.
        var savings = 0.0
        if let best {
            let shared = report.items.filter { !best.missing.contains($0) }
            let splitOnShared = shared.reduce(0) { $0 + (cheapest[$1]?.price ?? 0) }
            savings = max(0, best.total - splitOnShared)
        }
        return PriceRecommendation(storeTotals: ranked, bestStore: best, split: split, splitTotal: splitTotal,
                                   unpriced: unpriced, savingsBySplitting: savings)
    }

    /// The cheapest found price for one item across the report's stores, or nil when no store had one.
    static func cheapest(item: String, in report: PriceReport) -> (price: Double, store: GroceryStore)? {
        var pick: (price: Double, store: GroceryStore)? = nil
        for store in report.stores {
            guard let price = report.quote(item: item, store: store)?.usablePrice else { continue }
            if pick == nil || price < (pick?.price ?? .infinity) {
                pick = (price, store)
            }
        }
        return pick
    }

    /// Keeps a found price only when the search itself backs it up; every other quote becomes "not found". The model
    /// writes the quotes, but `sources` come from the provider's own search results, so a price the model recalled or
    /// guessed never shows as checked.
    /// - No sources at all (the model never searched, or Google returned no grounding): nothing counts.
    /// - Claude web search: the quote's page must be on the store's own site, and that page (or at least its site)
    ///   must be among the pages the search returned.
    /// - Google Search grounding (its links are redirects): the store's site must be among the grounding pages.
    static func verify(_ quotes: [PriceQuote], sources: [PriceSource], search: PriceSearchKind) -> [PriceQuote] {
        let sourceURLs = Set(sources.map { normalizedURL($0.url) })
        let sourceHosts = Set(sources.compactMap { host(of: $0.url) })
        let sourceTitles = sources.map { $0.title.lowercased() }
        return quotes.map { quote in
            var checked = quote
            guard quote.found, quote.price != nil else { return checked }
            let backed: Bool
            if sources.isEmpty {
                backed = false
            } else if let store = quote.groceryStore {
                switch search {
                case .webSearch:
                    if let host = host(of: quote.url), store.priceDomains.contains(where: { matches(host, domain: $0) }) {
                        backed = sourceURLs.contains(normalizedURL(quote.url)) || sourceHosts.contains(host)
                    } else {
                        backed = false
                    }
                case .googleSearch:
                    backed = store.priceDomains.contains { domain in
                        sourceHosts.contains { matches($0, domain: domain) }
                            || sourceTitles.contains { $0.contains(domain) }
                    }
                }
            } else {
                backed = false
            }
            if !backed {
                checked.found = false
                checked.price = nil
                checked.url = ""
            }
            return checked
        }
    }

    /// "publix.com" for "https://www.publix.com/pd/eggs?x=1": lowercased, without "www."; nil for anything that is
    /// not a web link.
    static func host(of url: String) -> String? {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("https://") || trimmed.hasPrefix("http://"),
              var host = URLComponents(string: trimmed)?.host?.lowercased(), !host.isEmpty else { return nil }
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        return host
    }

    /// True for the domain itself and its subdomains ("www.target.com" matches "target.com"; "nottarget.com" does not).
    static func matches(_ host: String, domain: String) -> Bool {
        host == domain || host.hasSuffix("." + domain)
    }

    /// A link without scheme, "www.", query, fragment or trailing slash, for comparing pages.
    static func normalizedURL(_ url: String) -> String {
        var text = url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for prefix in ["https://", "http://"] where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
        }
        if text.hasPrefix("www.") { text = String(text.dropFirst(4)) }
        if let cut = text.firstIndex(where: { $0 == "?" || $0 == "#" }) { text = String(text[..<cut]) }
        while text.hasSuffix("/") { text = String(text.dropLast()) }
        return text
    }

    /// Cleans the model's quotes: keeps only items and stores that were asked about, drops duplicates (first wins),
    /// and turns a price without `found` (or a silly number) into "not found".
    static func clean(_ quotes: [PriceQuote], items: [String], stores: [GroceryStore]) -> [PriceQuote] {
        var seen = Set<String>()
        var kept: [PriceQuote] = []
        for var quote in quotes {
            guard let item = items.first(where: { $0.caseInsensitiveCompare(quote.item.trimmingCharacters(in: .whitespaces)) == .orderedSame }),
                  let store = quote.groceryStore, stores.contains(store) else { continue }
            let key = item.lowercased() + "|" + store.rawValue
            guard seen.insert(key).inserted else { continue }
            quote.item = item
            quote.store = store.rawValue
            if quote.usablePrice == nil {
                quote.found = false
                quote.price = nil
            }
            if quote.link == nil {
                quote.url = ""
            }
            kept.append(quote)
        }
        // Every asked pair gets a row, so screens can say "no price found" without guessing.
        for item in items {
            for store in stores where !seen.contains(item.lowercased() + "|" + store.rawValue) {
                kept.append(PriceQuote(item: item, store: store.rawValue, found: false, price: nil))
            }
        }
        return kept
    }
}

// MARK: - What the household eats

/// What the app has learned about how this household eats, for every planning prompt: loved dishes, "not again",
/// what was cooked lately and what gets cooked often. The kitchen (`promptInventory`) and the people
/// (`Household.promptText`) are sent separately; this adds the history. Names never appear (titles only).
struct KitchenMemory: Equatable, Sendable {
    var loved: [String] = []
    var notAgain: [String] = []
    var recent: [String] = []
    /// Cooked 3 or more times in the last 90 days, most often first.
    var often: [String] = []

    static let empty = KitchenMemory()

    init(loved: [String] = [], notAgain: [String] = [], recent: [String] = [], often: [String] = []) {
        self.loved = loved
        self.notAgain = notAgain
        self.recent = recent
        self.often = often
    }

    /// From a planner request (its titles come from MealHistory).
    init(request: RecipeRequest) {
        // The "on repeat" staples were added to `lovedTitles` for ranking only; the prompt names them elsewhere.
        let staples = Set(request.rotationTitles)
        self.init(loved: request.lovedTitles.filter { !staples.contains($0) }, notAgain: request.notAgainTitles,
                  recent: request.recentTitles)
    }

    /// From the saved history.
    init(records: [MealRecord], now: Date = Date()) {
        loved = MealLog.lovedTitles(records, days: 60, now: now)
        notAgain = MealLog.notAgainTitles(records)
        recent = MealLog.recentTitles(records, days: 14, now: now)
        let start = Calendar.current.date(byAdding: .day, value: -90, to: now) ?? now
        var counts: [String: (title: String, count: Int)] = [:]
        for record in records where record.cookedOn >= start {
            let key = record.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            counts[key] = (record.title, (counts[key]?.count ?? 0) + 1)
        }
        often = counts.values.filter { $0.count >= 3 }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.title < $1.title }
            .map(\.title)
    }

    var isEmpty: Bool { loved.isEmpty && notAgain.isEmpty && recent.isEmpty && often.isEmpty }

    /// Lines for a prompt, or "" when nothing is known. Lists are capped so prompts stay short.
    var promptText: String {
        guard !isEmpty else { return "" }
        var lines = ["How this household eats (from what they cooked and rated):"]
        if !loved.isEmpty { lines.append("- Loved: " + loved.prefix(12).joined(separator: "; ")) }
        if !often.isEmpty { lines.append("- Cooks often: " + often.prefix(8).joined(separator: "; ")) }
        if !recent.isEmpty { lines.append("- Cooked in the last two weeks (don't repeat): " + recent.prefix(14).joined(separator: "; ")) }
        if !notAgain.isEmpty { lines.append("- Didn't like, never suggest: " + notAgain.prefix(20).joined(separator: "; ")) }
        return lines.joined(separator: "\n")
    }
}

/// The latest `KitchenMemory`, readable from any thread (prompts are built off the main actor). MealHistory updates it
/// on load and after every change.
final class KitchenMemoryBox: @unchecked Sendable {
    static let shared = KitchenMemoryBox()

    private let lock = NSLock()
    private var memory = KitchenMemory.empty

    var current: KitchenMemory {
        lock.lock()
        defer { lock.unlock() }
        return memory
    }

    func update(_ newValue: KitchenMemory) {
        lock.lock()
        memory = newValue
        lock.unlock()
    }

    func update(records: [MealRecord], now: Date = Date()) {
        update(KitchenMemory(records: records, now: now))
    }
}

// MARK: - Prompts

extension KitchenPrompts {
    /// The system prompt for price lookups: a careful shopper, not a chef.
    static let priceSystem = """
    You are Kitchen Brain's shopping helper. You check real, current grocery prices with web search on the stores' \
    own websites. You never estimate or invent a price: if you did not see it on a page, you say it was not found.
    """

    /// The video scan sends at most this many frames.
    static let maxVideoFrames = 8

    /// Evenly picks at most `maxVideoFrames` frames, keeping the first and the last.
    static func pickFrames(_ frames: [Data], limit: Int = maxVideoFrames) -> [Data] {
        guard frames.count > limit, limit > 1 else { return Array(frames.prefix(max(limit, 0))) }
        let step = Double(frames.count - 1) / Double(limit - 1)
        return (0..<limit).map { frames[Int((Double($0) * step).rounded())] }
    }

    static func videoScan(frameCount: Int) -> String {
        """
        These \(frameCount) frames come from one short video, in order, panning across the inside of a fridge, \
        freezer or pantry. List each distinct food or household item once, even when it shows in several frames. \
        Use the plain name a person would write on a list. Use the quantity and unit when you can see them, \
        otherwise 1 and an empty unit. Choose where it is stored. Set frame to the 0-based frame that shows the item best, and box to \
        [ymin, xmin, ymax, xmax] around it in that frame, each from 0 to 1000 with 0, 0 at the top left. Set x and y to \
        its center in that frame, from 0 to 1. Set kind to "fridge".
        \(specifics)
        In tip, write one short, friendly instruction when the frames were hard to read, like "Slow down and hold \
        each shelf for a second.", "Turn on a light or open the door wider." or "Move a little closer to the \
        shelves."; leave tip empty when the video was fine.
        In summary, write one short sentence about what you found.
        """
    }

    /// "Sous" round: a photo scan sends at most this many photos.
    static let maxPhotos = 8

    /// Several photos of one kitchen, taken in a row, read together. Each photo arrives after a "Photo N:" label.
    static func photoScan(count: Int) -> String {
        let photos = count == 1 ? "This photo shows" : "These \(count) photos show"
        return """
        \(photos) different parts of the same kitchen (fridge shelves, the door, the freezer, the pantry). \
        List every distinct food or household item once. If the same item shows in two photos, count it once unless \
        it is clearly two packages. Use the plain name a person would write on a list. Use the quantity and unit when \
        you can see them, otherwise 1 and an empty unit. Choose where it is stored from what the photo shows. Set frame \
        to the 0-based index of the photo that shows the item best (Photo 1 is 0), and box to [ymin, xmin, ymax, xmax] \
        around it in that photo, each from 0 to 1000 with 0, 0 at the top left. Set x and y to its center in that \
        photo, from 0 to 1. Set kind to "fridge".
        \(specifics)
        In tip, write one short, friendly instruction when photos were hard to read, like "Turn on a light or open the \
        door wider.", "Step back so the whole shelf fits." or "Hold still for a sharper photo."; leave tip empty when \
        the photos were fine.
        In summary, write one short sentence about what you found.
        """
    }

    /// The photos scan answer: the video scan's shape, with `frame` = photo index.
    static var photoScanSchema: [String: Any] {
        JSONSchema.object([
            "items": JSONSchema.array(scanItemSchema(withFrame: true)),
            "summary": JSONSchema.string(),
            "kind": JSONSchema.enumeration(["receipt", "haul", "fridge"]),
            "tip": JSONSchema.string("One short coaching line if the photos were hard to read, else empty."),
        ])
    }

    static var videoScanSchema: [String: Any] {
        JSONSchema.object([
            "items": JSONSchema.array(scanItemSchema(withFrame: true)),
            "summary": JSONSchema.string(),
            "kind": JSONSchema.enumeration(["receipt", "haul", "fridge"]),
            "tip": JSONSchema.string("One short coaching line if the frames were hard to read, else empty."),
        ])
    }

    static func itemOptions(for name: String, shopping: ShoppingPrefs) -> String {
        let stores = shopping.activeStores.map { "\($0.rawValue) (\($0.name))" }.joined(separator: ", ")
        return """
        A shopper near \(shopping.areaLine) wants "\(name)". List the 4 to 8 most common types of it sold in US \
        grocery stores, most common first, each with a short helpful detail, the usual package, calories per 100 g \
        and per unit (0 if unknown or not meaningful), its food category and where it is stored. Then list 3 to 8 \
        common brands of it, each with the stores from this list that usually carry it: \(stores). Write store ids \
        exactly as given before the brackets. Set price_tier to budget, mid or premium; keep note to a few words or \
        leave it empty. Include store brands (like Publix, Good & Gather at Target, 365 at Whole Foods) when they \
        exist. Set item to the plain name, capitalized.
        """
    }

    static var itemOptionsSchema: [String: Any] {
        let variety = JSONSchema.object([
            "name": JSONSchema.string("e.g. 'Shredded low-moisture mozzarella'"),
            "detail": JSONSchema.string("One short line."),
            "unit": JSONSchema.string("Usual package, e.g. '8 oz bag'."),
            "calories_per_hundred_grams": JSONSchema.number(),
            "calories_per_unit": JSONSchema.number(),
            "category": JSONSchema.enumeration(FoodCategory.allCases.map(\.rawValue)),
            "location": JSONSchema.enumeration(StorageLocation.allCases.map(\.rawValue)),
        ])
        let brand = JSONSchema.object([
            "name": JSONSchema.string(),
            "stores": JSONSchema.array(JSONSchema.string(), "Store ids from the list."),
            "price_tier": JSONSchema.enumeration(["budget", "mid", "premium"]),
            "note": JSONSchema.string(),
        ])
        return JSONSchema.object([
            "item": JSONSchema.string(),
            "varieties": JSONSchema.array(variety),
            "brands": JSONSchema.array(brand),
        ])
    }

    /// The price lookup prompt. Asks for JSON in the text (web search answers can't be held to a schema), with
    /// `found: false` whenever a price was not seen on a page in this search.
    static func prices(_ items: [PriceLookupItem], shopping: ShoppingPrefs, today: Date) -> String {
        let stores = shopping.activeStores.map { "- \($0.rawValue): \($0.name), \($0.domain)" }.joined(separator: "\n")
        let list = items.map { "- " + $0.promptLine }.joined(separator: "\n")
        let day = ISO8601DateFormatter.string(from: today, timeZone: .current, formatOptions: [.withFullDate])
        return """
        Today is \(day). I'm going grocery shopping near \(shopping.areaLine). Use web search to find today's price of \
        each item below at each store below, on the store's own website (for Amazon, Amazon Fresh; Whole Foods prices may be on amazon.com). \
        Prefer the exact brand and type when one is given; otherwise the closest common product. Price the usual \
        package and say which in unit.

        Stores (use the id before the colon):
        \(stores)

        Items (use each name exactly as written before any brackets):
        \(list)

        Rules: only give a price you saw on the store's own website in this search. If you didn't find one, set \
        found to false, price to null and url to "". Never estimate or fill in a price from memory. url is the exact \
        page the price is on. Always write every field: item, store, found, price, unit, product_name and url.

        Answer with only this JSON, no other text:
        {"quotes": [{"item": "...", "store": "...", "found": true, "price": 3.49, "unit": "12 ct", \
        "product_name": "...", "url": "https://..."}], "note": "one short line about the search, or empty"}
        """
    }

    /// Decodes JSON that may come wrapped in prose or a fence: the whole text first, then the outermost `{…}`.
    static func decodeLoose<T: Decodable>(_ type: T.Type, from text: String) throws -> T {
        if let whole = try? decode(T.self, from: text) {
            return whole
        }
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close else {
            return try decode(T.self, from: text)
        }
        return try decode(T.self, from: String(text[open...close]))
    }

    /// Items per price search. Each call prices this many items at every active store, so the search budget
    /// (`priceSearchesPerBatch`) covers the job instead of the model filling gaps.
    static let priceBatchSize = 8
    static let priceSearchesPerBatch = 12

    /// The list in batches of `priceBatchSize`, in order.
    static func priceBatches(_ items: [PriceLookupItem], size: Int = priceBatchSize) -> [[PriceLookupItem]] {
        let step = max(size, 1)
        return stride(from: 0, to: items.count, by: step).map { Array(items[$0..<min($0 + step, items.count)]) }
    }

    /// One batch's checked answer.
    struct PriceBatchResult: Sendable {
        var quotes: [PriceQuote]
        var note: String
        var sources: [PriceSource]
    }

    typealias PriceBatchOutcome = Result<PriceBatchResult, Error>

    /// A batch's outcome and its place in the list, as the task group hands them back (in any order).
    struct IndexedPriceBatch: Sendable {
        var index: Int
        var outcome: PriceBatchOutcome
    }

    /// The whole price lookup for both clients: the list in batches (run side by side), each answer read leniently
    /// and checked against its own search results (`PriceMath.verify`), then one report. A batch that fails leaves
    /// its items "no price found"; only when every batch fails is the first error thrown. `ask` sends one prompt
    /// with search on; `invalidJSON` wraps a decoding error in the client's own error.
    static func checkPrices(
        _ items: [PriceLookupItem],
        shopping: ShoppingPrefs,
        checkedAt: Date,
        search: PriceSearchKind,
        ask: @escaping @Sendable (String) async throws -> (text: String, sources: [PriceSource]),
        invalidJSON: @escaping @Sendable (Error) -> Error
    ) async throws -> PriceReport {
        let batches = priceBatches(items)
        guard !batches.isEmpty else {
            return priceReport(from: PriceAnswer(quotes: [], note: nil), items: [], shopping: shopping, sources: [], checkedAt: checkedAt)
        }
        let prompts = batches.map { prices($0, shopping: shopping, today: checkedAt) }
        let results: [PriceBatchOutcome] = await withTaskGroup(of: IndexedPriceBatch.self) { group in
            for (index, prompt) in prompts.enumerated() {
                group.addTask {
                    do {
                        let answer = try await ask(prompt)
                        let decoded: PriceAnswer
                        do {
                            decoded = try decodeLoose(PriceAnswer.self, from: answer.text)
                        } catch {
                            throw invalidJSON(error)
                        }
                        let checked = PriceMath.verify(decoded.quotes, sources: answer.sources, search: search)
                        let note = (decoded.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let result = PriceBatchResult(quotes: checked, note: note, sources: answer.sources)
                        return IndexedPriceBatch(index: index, outcome: .success(result))
                    } catch {
                        return IndexedPriceBatch(index: index, outcome: .failure(error))
                    }
                }
            }
            var ordered: [PriceBatchOutcome?] = Array(repeating: nil, count: prompts.count)
            for await done in group {
                ordered[done.index] = done.outcome
            }
            return ordered.compactMap { $0 }
        }
        var quotes: [PriceQuote] = []
        var notes: [String] = []
        var sources: [PriceSource] = []
        var firstError: Error?
        for result in results {
            switch result {
            case .success(let batch):
                quotes += batch.quotes
                if !batch.note.isEmpty && !notes.contains(batch.note) { notes.append(batch.note) }
                sources += batch.sources
            case .failure(let error):
                if firstError == nil { firstError = error }
            }
        }
        let anySucceeded = results.contains { outcome in
            if case .success = outcome { return true }
            return false
        }
        if let firstError, !anySucceeded {
            throw firstError
        }
        let answer = PriceAnswer(quotes: quotes, note: notes.joined(separator: " "))
        return priceReport(from: answer, items: items, shopping: shopping, sources: sources, checkedAt: checkedAt)
    }

    /// Builds the report from the model's answer and the search's own sources.
    static func priceReport(from answer: PriceAnswer, items: [PriceLookupItem], shopping: ShoppingPrefs, sources: [PriceSource], checkedAt: Date) -> PriceReport {
        let names = items.map(\.name)
        let stores = shopping.activeStores
        var seen = Set<String>()
        let uniqueSources = sources.filter { !$0.url.isEmpty && seen.insert($0.url).inserted }
        return PriceReport(
            quotes: PriceMath.clean(answer.quotes, items: names, stores: stores),
            note: (answer.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            checkedAt: checkedAt,
            area: shopping.areaLine,
            stores: stores,
            items: names,
            sources: uniqueSources
        )
    }
}
