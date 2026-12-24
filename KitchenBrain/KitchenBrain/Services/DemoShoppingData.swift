import Foundation

/// Offline answers for the CEO-round AI calls when there is no AI key. Everything here is labelled as a sample
/// (`isSample`), and sample prices say so: they are typical shelf prices, not checked today.
enum DemoShoppingData {
    // MARK: Video scan

    /// The sample fridge from a "video": the photo sample with brands, types and confidence, and one low-confidence
    /// item so the confirm step has something to ask about.
    static let videoScan: ScanResult = {
        func item(_ name: String, _ quantity: Double, _ unit: String, _ category: String, _ location: String, _ days: Int,
                  brand: String, variety: String, confidence: Double) -> ScannedItem {
            var found = ScannedItem(name: name, quantity: quantity, unit: unit, category: category, location: location, shelfLifeDays: days)
            found.brand = brand
            found.variety = variety
            found.confidence = confidence
            found.frame = 0
            return found
        }
        return ScanResult(
            items: [
                item("Eggs", 12, "", "dairy", "fridge", 21, brand: "Vital Farms", variety: "Large pasture-raised brown eggs", confidence: 0.95),
                item("Milk", 1, "half gallon", "dairy", "fridge", 7, brand: "Publix", variety: "2% reduced-fat milk", confidence: 0.9),
                item("Cheese", 1, "8 oz bag", "dairy", "fridge", 21, brand: "Kraft", variety: "Shredded low-moisture mozzarella", confidence: 0.85),
                item("Greek yogurt", 1, "32 oz tub", "dairy", "fridge", 14, brand: "Chobani", variety: "Plain nonfat Greek yogurt", confidence: 0.9),
                item("Salmon fillets", 2, "", "seafood", "fridge", 1, brand: "", variety: "Atlantic salmon fillets", confidence: 0.8),
                item("Red bell peppers", 3, "", "produce", "fridge", 5, brand: "", variety: "", confidence: 0.92),
                item("Baby spinach", 1, "5 oz box", "produce", "fridge", 4, brand: "Organic Girl", variety: "Baby spinach", confidence: 0.7),
                item("Butter", 1, "8 oz", "dairy", "fridge", 30, brand: "Kerrygold", variety: "Salted butter", confidence: 0.88),
                item("Hot sauce", 1, "bottle", "pantry", "fridge", 0, brand: "", variety: "", confidence: 0.55),
            ],
            summary: "Sample fridge with brands. Add \(KitchenServer.keyName) in Settings to scan your own.",
            kind: "fridge",
            isSample: true,
            tip: "Nice and steady. Next time, hold the door shelf for a second so labels can be read."
        )
    }()

    // MARK: Item options

    static func itemOptions(for name: String) -> ItemOptions {
        let key = name.lowercased()
        if let entry = optionTable.first(where: { key.contains($0.key) }) {
            var options = entry.options
            options.isSample = true
            return options
        }
        let plain = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return ItemOptions(item: plain.prefix(1).uppercased() + plain.dropFirst(), varieties: [], brands: [], isSample: true)
    }

    private static func variety(_ name: String, _ detail: String, _ unit: String, _ per100: Double, _ perUnit: Double, _ category: String, _ location: String) -> ItemVarietyOption {
        ItemVarietyOption(name: name, detail: detail, unit: unit, caloriesPer100g: per100, caloriesPerUnit: perUnit, category: category, location: location)
    }

    private static func brand(_ name: String, _ stores: [GroceryStore], _ tier: String, _ note: String = "") -> ItemBrandOption {
        ItemBrandOption(name: name, stores: stores.map(\.rawValue), priceTier: tier, note: note)
    }

    private static let optionTable: [(key: String, options: ItemOptions)] = [
        ("cheese", ItemOptions(item: "Cheese", varieties: [
            variety("Shredded low-moisture mozzarella", "Melts well; pizza, lasagna.", "8 oz bag", 300, 0, "dairy", "fridge"),
            variety("Sharp cheddar block", "Snacking, mac and cheese.", "8 oz block", 403, 0, "dairy", "fridge"),
            variety("Sliced provolone", "Sandwiches and melts.", "8 oz pack", 351, 70, "dairy", "fridge"),
            variety("Grated Parmesan", "Pasta, salads.", "8 oz tub", 431, 0, "dairy", "fridge"),
            variety("Fresh mozzarella", "Caprese and pizza.", "8 oz ball", 280, 0, "dairy", "fridge"),
            variety("Crumbled feta", "Salads, Greek dishes.", "6 oz tub", 264, 0, "dairy", "fridge"),
        ], brands: [
            brand("Kraft", [.target, .publix, .walmart, .amazonFresh], "mid"),
            brand("Tillamook", [.target, .publix, .wholeFoods], "premium", "Aged cheddar"),
            brand("Sargento", [.target, .publix, .walmart], "mid"),
            brand("Good & Gather", [.target], "budget", "Target's brand"),
            brand("365 by Whole Foods Market", [.wholeFoods, .amazonFresh], "budget"),
            brand("Publix", [.publix], "budget", "Publix's brand"),
            brand("Happy Farms", [.aldi], "budget", "Aldi's brand"),
        ])),
        ("egg", ItemOptions(item: "Eggs", varieties: [
            variety("Large white eggs", "Everyday baking and breakfast.", "dozen", 143, 72, "dairy", "fridge"),
            variety("Large cage-free brown eggs", "Cage-free hens.", "dozen", 143, 72, "dairy", "fridge"),
            variety("Large pasture-raised eggs", "Richer yolks.", "dozen", 143, 72, "dairy", "fridge"),
            variety("Organic large brown eggs", "Organic feed.", "dozen", 143, 72, "dairy", "fridge"),
            variety("Liquid egg whites", "High protein, low fat.", "16 oz carton", 52, 0, "dairy", "fridge"),
        ], brands: [
            brand("Vital Farms", [.target, .wholeFoods, .publix, .amazonFresh], "premium", "Pasture-raised"),
            brand("Eggland's Best", [.target, .publix, .walmart], "mid"),
            brand("Pete and Gerry's", [.wholeFoods, .publix], "premium", "Organic"),
            brand("Good & Gather", [.target], "budget"),
            brand("Goldhen", [.aldi], "budget", "Aldi's brand"),
            brand("Publix", [.publix], "budget"),
        ])),
        ("milk", ItemOptions(item: "Milk", varieties: [
            variety("Whole milk", "Creamiest.", "gallon", 61, 0, "dairy", "fridge"),
            variety("2% reduced-fat milk", "Most popular.", "half gallon", 50, 0, "dairy", "fridge"),
            variety("Lactose-free 2% milk", "Easy on the stomach.", "half gallon", 50, 0, "dairy", "fridge"),
            variety("Unsweetened almond milk", "Dairy-free.", "half gallon", 15, 0, "beverages", "fridge"),
            variety("Oat milk", "Dairy-free, good in coffee.", "half gallon", 48, 0, "beverages", "fridge"),
        ], brands: [
            brand("Publix", [.publix], "budget"),
            brand("Horizon Organic", [.target, .publix, .wholeFoods], "premium"),
            brand("Fairlife", [.target, .publix, .walmart], "premium", "Ultra-filtered"),
            brand("Lactaid", [.target, .publix, .walmart], "mid"),
            brand("Oatly", [.target, .wholeFoods, .publix], "premium"),
            brand("Friendly Farms", [.aldi], "budget", "Aldi's brand"),
        ])),
        ("yogurt", ItemOptions(item: "Yogurt", varieties: [
            variety("Plain nonfat Greek yogurt", "High protein.", "32 oz tub", 59, 0, "dairy", "fridge"),
            variety("Vanilla Greek yogurt", "Lightly sweet.", "5.3 oz cup", 95, 140, "dairy", "fridge"),
            variety("Whole-milk plain yogurt", "Creamy, for cooking.", "32 oz tub", 61, 0, "dairy", "fridge"),
            variety("Icelandic skyr", "Thick and tangy.", "5.3 oz cup", 63, 100, "dairy", "fridge"),
        ], brands: [
            brand("Chobani", [.target, .publix, .walmart, .amazonFresh], "mid"),
            brand("Fage", [.target, .publix, .wholeFoods], "premium"),
            brand("Siggi's", [.target, .wholeFoods, .publix], "premium"),
            brand("Friendly Farms", [.aldi], "budget"),
        ])),
        ("bread", ItemOptions(item: "Bread", varieties: [
            variety("Whole wheat sandwich bread", "Everyday sandwiches.", "20 oz loaf", 247, 70, "bakery", "pantry"),
            variety("White sandwich bread", "Soft, kid-friendly.", "20 oz loaf", 265, 70, "bakery", "pantry"),
            variety("Sourdough loaf", "Toast and soups.", "24 oz loaf", 289, 0, "bakery", "pantry"),
            variety("Cuban bread", "Pressed sandwiches.", "loaf", 270, 0, "bakery", "pantry"),
        ], brands: [
            brand("Dave's Killer Bread", [.target, .publix, .wholeFoods], "premium"),
            brand("Nature's Own", [.target, .publix, .walmart], "mid"),
            brand("Publix Bakery", [.publix], "mid", "Baked in store"),
            brand("L'oven Fresh", [.aldi], "budget", "Aldi's brand"),
        ])),
    ]

    // MARK: Prices

    /// Typical shelf prices in dollars (Miami area, late 2026) for common items, by store. Samples, never "checked".
    private static let samplePrices: [(key: String, unit: String, prices: [GroceryStore: Double])] = [
        ("egg", "12 ct", [.target: 3.99, .wholeFoods: 4.79, .amazonFresh: 4.29, .aldi: 2.89, .publix: 4.49]),
        ("milk", "half gallon", [.target: 2.99, .wholeFoods: 3.49, .amazonFresh: 3.19, .aldi: 2.35, .publix: 3.29]),
        ("cheese", "8 oz", [.target: 2.79, .wholeFoods: 3.69, .amazonFresh: 3.09, .aldi: 2.09, .publix: 3.39]),
        ("yogurt", "32 oz", [.target: 5.49, .wholeFoods: 5.99, .amazonFresh: 5.29, .aldi: 3.95, .publix: 6.19]),
        ("bread", "20 oz loaf", [.target: 3.29, .wholeFoods: 4.29, .amazonFresh: 3.49, .aldi: 1.89, .publix: 3.99]),
        ("butter", "16 oz", [.target: 4.99, .wholeFoods: 5.49, .amazonFresh: 5.19, .aldi: 3.89, .publix: 5.79]),
        ("chicken", "1 lb", [.target: 4.49, .wholeFoods: 6.99, .amazonFresh: 4.99, .aldi: 3.49, .publix: 5.29]),
        ("banana", "1 lb", [.target: 0.29, .wholeFoods: 0.25, .amazonFresh: 0.27, .aldi: 0.24, .publix: 0.69]),
        ("rice", "2 lb", [.target: 2.59, .wholeFoods: 3.29, .amazonFresh: 2.79, .aldi: 1.95, .publix: 3.19]),
        ("tomato", "1 lb", [.target: 2.49, .wholeFoods: 2.99, .amazonFresh: 2.59, .aldi: 1.79, .publix: 2.99]),
        ("onion", "3 lb bag", [.target: 3.29, .wholeFoods: 3.99, .amazonFresh: 3.49, .aldi: 2.49, .publix: 3.99]),
        ("spinach", "5 oz", [.target: 2.99, .wholeFoods: 2.99, .amazonFresh: 2.79, .aldi: 1.99, .publix: 3.49]),
        ("salmon", "1 lb", [.target: 9.99, .wholeFoods: 11.99, .amazonFresh: 10.99, .aldi: 8.49, .publix: 12.99]),
        ("avocado", "each", [.target: 1.19, .wholeFoods: 1.50, .amazonFresh: 1.29, .aldi: 0.89, .publix: 1.67]),
    ]

    static let sampleNote = "Sample prices, not checked today. Add \(KitchenServer.keyName) in Settings to check real prices."

    /// Sample prices for the items this table knows; every other item is "no price found".
    static func prices(_ items: [PriceLookupItem], shopping: ShoppingPrefs, now: Date = Date()) -> PriceReport {
        let stores = shopping.activeStores
        var quotes: [PriceQuote] = []
        for item in items {
            let key = (item.name + " " + item.variety).lowercased()
            let entry = samplePrices.first { key.contains($0.key) }
            for store in stores {
                if let entry, let price = entry.prices[store] {
                    quotes.append(PriceQuote(item: item.name, store: store.rawValue, found: true, price: price, unit: entry.unit,
                                             productName: "Sample: \(item.name)", url: ""))
                } else {
                    quotes.append(PriceQuote(item: item.name, store: store.rawValue, found: false, price: nil))
                }
            }
        }
        return PriceReport(quotes: quotes, note: sampleNote, checkedAt: now, area: shopping.areaLine, stores: stores,
                           items: items.map(\.name), sources: [], isSample: true)
    }
}
