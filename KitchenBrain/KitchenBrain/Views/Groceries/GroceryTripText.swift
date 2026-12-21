// GroceryTripText.swift
// Kitchen Brain, CEO round, package Groceries: the words and rules of "Your trip", the screen that opens from
// "I'm going grocery shopping today". Foundation only, so every rule here can be unit-tested on Linux.
//
// The prices come from `KitchenAIService.lookUpPrices` (web search on the stores' own sites); the sums come from
// `PriceReport.recommendation` (found prices only). Nothing here ever makes up a price: a store without a price for
// an item says "no price found" and is never counted as cheap.

import Foundation

enum GroceryTripText {
    // MARK: - Copy

    static let title = "Your trip"
    static let done = "Done"
    static let cancel = "Cancel"
    static let change = "Change"
    static let checkAgain = "Check again"
    static let changeStoresLabel = "Change your stores and area"
    static let checkingDetail = "Looking up today\u{2019}s prices on each store\u{2019}s own site. This can take a minute."
    static let whereHead = "Where to go"
    static let byStoreHead = "By store"
    static let byItemHead = "Item by item"
    static let noPriceHead = "No price found"
    static let noPriceDetail = "None of your stores showed a price for these. Check the shelf when you\u{2019}re there."
    static let sourcesHead = "Pages checked"
    static let cheapestTag = "Cheapest"
    static let bestTag = "Best pick"
    static let sampleDetail = "These are typical prices, not checked today. Add an AI key in Settings \u{2192} Advanced to check real prices at your stores."
    static let nothingPricedTitle = "No prices found."
    static let nothingPricedMessage = "The search didn\u{2019}t find prices for your list at your stores. Try again later, or add another store."
    static let shareTrip = "Share this trip"
    static let openPage = "Open the store\u{2019}s page"
    static let elsewhere = "Not priced here"

    /// The most items one lookup prices, so a long list stays a quick, affordable search.
    static let maxItems = 30

    // MARK: - Header

    /// "Aventura, FL 33180 · checked today, 4:05 PM".
    static func meta(area: String, checkedAt: Date, now: Date = Date()) -> String {
        let checked = ShoppingText.checked(checkedAt, now: now)
        let place = area.trimmingCharacters(in: .whitespacesAndNewlines)
        return place.isEmpty ? capitalizedFirst(checked) : "\(place) \u{00B7} \(checked)"
    }

    /// "Target, Whole Foods, Amazon Fresh, Aldi and Publix".
    static func storeNames(_ stores: [GroceryStore]) -> String {
        listed(stores.map(\.name))
    }

    /// "Pricing 10 items at 5 stores near Aventura, FL 33180."
    static func checkingLine(itemCount: Int, storeCount: Int, area: String) -> String {
        let items = itemCount == 1 ? "1 item" : "\(itemCount) items"
        let stores = storeCount == 1 ? "1 store" : "\(storeCount) stores"
        let place = area.trimmingCharacters(in: .whitespacesAndNewlines)
        return place.isEmpty ? "Pricing \(items) at \(stores)." : "Pricing \(items) at \(stores) near \(place)."
    }

    /// "Priced the first 30 of 34 items." or nil when the whole list fits.
    static func limitLine(listCount: Int) -> String? {
        listCount > maxItems ? "Priced the first \(maxItems) of \(listCount) items." : nil
    }

    // MARK: - The recommendation

    /// The big line:
    /// - "Publix has everything for the least: about $46.10" (complete, and the cheapest complete basket)
    /// - "Publix has everything: about $46.10" (the only complete basket)
    /// - "Publix has the most for less: about $46.10 for 9 of 10 items" (no store has everything)
    /// nil when no store had a single price.
    static func headline(_ recommendation: PriceRecommendation, itemCount: Int) -> String? {
        guard let best = recommendation.bestStore else { return nil }
        let complete = recommendation.storeTotals.filter { $0.foundCount == itemCount && itemCount > 0 }
        if best.foundCount == itemCount {
            return complete.count > 1
                ? "\(best.store.name) has everything for the least: \(ShoppingText.about(best.total))"
                : "\(best.store.name) has everything: \(ShoppingText.about(best.total))"
        }
        return "\(best.store.name) has the most for less: \(ShoppingText.about(best.total)) for \(best.foundCount) of \(itemCount) items"
    }

    /// The line under it, compared on the same items:
    /// - a store with fewer items that is cheaper on the items both price: "Aldi is about $3.10 less for the same
    ///   7 items, but is missing 3";
    /// - else the next store with as many items and how much more it is: "Target is about $4.20 more";
    /// - else nil.
    static func subline(_ report: PriceReport) -> String? {
        let recommendation = report.recommendation
        guard let best = recommendation.bestStore else { return nil }
        let others = recommendation.storeTotals.filter { $0.store != best.store && $0.foundCount > 0 }
        var cheaper: (store: GroceryStore, saves: Double, shared: Int, missing: Int)? = nil
        for other in others where other.foundCount < best.foundCount {
            let shared = report.items.filter { !other.missing.contains($0) && !best.missing.contains($0) }
            guard !shared.isEmpty else { continue }
            let theirs = shared.reduce(0) { $0 + (report.quote(item: $1, store: other.store)?.usablePrice ?? 0) }
            let ours = shared.reduce(0) { $0 + (report.quote(item: $1, store: best.store)?.usablePrice ?? 0) }
            let saves = ours - theirs
            guard saves >= 0.01, saves > (cheaper?.saves ?? 0) else { continue }
            cheaper = (other.store, saves, shared.count, other.missing.count)
        }
        if let cheaper {
            let same = cheaper.shared == 1 ? "the same item" : "the same \(cheaper.shared) items"
            return "\(cheaper.store.name) is \(ShoppingText.about(cheaper.saves)) less for \(same), but is missing \(cheaper.missing)"
        }
        if let next = others.first(where: { $0.foundCount == best.foundCount }) {
            let more = next.total - best.total
            if more >= 0.01 {
                return "\(next.store.name) is \(ShoppingText.about(more)) more"
            }
            return "\(next.store.name) costs about the same"
        }
        return nil
    }

    /// The split is offered when it uses at least two stores and saves at least a dollar.
    static func offersSplit(_ recommendation: PriceRecommendation) -> Bool {
        recommendation.split.count >= 2 && recommendation.savingsBySplitting >= 1
    }

    /// "One stop: Publix".
    static func oneStopChip(_ store: GroceryStore) -> String {
        "One stop: \(store.name)"
    }

    /// "Split: Aldi + Target" (three or more stores: "Split: 3 stores").
    static func splitChip(_ recommendation: PriceRecommendation) -> String {
        let names = recommendation.split.map(\.store.name)
        return names.count <= 2 ? "Split: " + names.joined(separator: " + ") : "Split: \(names.count) stores"
    }

    /// "Splitting saves about $6.20 on the items Publix has." / "Splitting saves about $1.40; one stop is simpler."
    static func splitSavings(_ recommendation: PriceRecommendation) -> String? {
        guard let best = recommendation.bestStore, offersSplit(recommendation) else { return nil }
        let saves = ShoppingText.about(recommendation.savingsBySplitting)
        return recommendation.suggestsSplit
            ? "Splitting saves \(saves) on the items \(best.store.name) has."
            : "Splitting saves \(saves); one stop is simpler."
    }

    // MARK: - Stores and items

    /// "about $46.10 · 10 of 10 items", "about $12.40 · 3 of 10 items", or "no price found".
    static func storeLine(_ total: StoreTotal, itemCount: Int) -> String {
        guard total.foundCount > 0 else { return ShoppingText.noPriceFound }
        return "\(ShoppingText.about(total.total)) \u{00B7} \(total.foundCount) of \(itemCount) items"
    }

    /// "Missing eggs and milk", or nil when nothing is missing.
    static func missingLine(_ missing: [String]) -> String? {
        guard !missing.isEmpty else { return nil }
        return "Missing " + listed(missing.map(lowerFirst))
    }

    /// "5 items · about $24.10".
    static func splitStoreLine(_ split: StoreSplit) -> String {
        let count = split.items.count == 1 ? "1 item" : "\(split.items.count) items"
        return "\(count) \u{00B7} \(ShoppingText.about(split.total))"
    }

    /// One quote's second line: "12 ct · Vital Farms Pasture-Raised Large Brown Eggs"; "" when the store said nothing
    /// more.
    static func quoteDetail(_ quote: PriceQuote) -> String {
        [quote.unit, quote.productName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " \u{00B7} ")
    }

    /// "No price found at Target and Aldi".
    static func notFoundAt(_ stores: [GroceryStore]) -> String {
        "No price found at " + storeNames(stores)
    }

    /// One item's found quotes, cheapest first, and the stores that had no price.
    static func quotes(for item: String, in report: PriceReport) -> (found: [PriceQuote], missing: [GroceryStore]) {
        var found: [PriceQuote] = []
        var missing: [GroceryStore] = []
        for store in report.stores {
            if let quote = report.quote(item: item, store: store), quote.usablePrice != nil {
                found.append(quote)
            } else {
                missing.append(store)
            }
        }
        found.sort { ($0.usablePrice ?? .infinity) < ($1.usablePrice ?? .infinity) }
        return (found, missing)
    }

    // MARK: - Sharing

    /// The trip as text: the headline, then each store and its items with prices.
    static func shareText(_ report: PriceReport, plan: [StoreSplit], now: Date = Date()) -> String {
        var lines = [title + " \u{00B7} " + meta(area: report.area, checkedAt: report.checkedAt, now: now)]
        if report.isSample { lines.append(ShoppingText.samplePrices) }
        if let head = headline(report.recommendation, itemCount: report.items.count) { lines.append(head) }
        let unpriced = report.recommendation.unpriced
        for stop in plan {
            lines.append("")
            lines.append("\(stop.store.name) (\(ShoppingText.about(stop.total)))")
            // Items no store priced are listed once, under "No price found".
            for item in stop.items where !unpriced.contains(item) {
                if let price = report.quote(item: item, store: stop.store)?.usablePrice {
                    lines.append("\u{2022} \(item), \(ShoppingText.about(price))")
                } else {
                    lines.append("\u{2022} \(item), \(ShoppingText.noPriceFound)")
                }
            }
        }
        if !unpriced.isEmpty {
            lines.append("")
            lines.append(noPriceHead)
            lines.append(contentsOf: unpriced.map { "\u{2022} \($0)" })
        }
        return lines.joined(separator: "\n")
    }

    /// The one-stop plan: every item at the best store except the ones no store priced (those are listed once, under
    /// "No price found"); its total covers the items it priced.
    static func oneStopPlan(_ report: PriceReport) -> [StoreSplit] {
        let recommendation = report.recommendation
        guard let best = recommendation.bestStore else { return [] }
        let items = report.items.filter { !recommendation.unpriced.contains($0) }
        return [StoreSplit(store: best.store, items: items, total: best.total)]
    }

    // MARK: - Helpers

    /// "a", "a and b", "a, b and c".
    static func listed(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }

    private static func lowerFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        // Keep brand-like words that are all capitals ("BBQ sauce") as they are.
        let firstWord = text.split(separator: " ").first.map(String.init) ?? text
        if firstWord.count > 1 && firstWord == firstWord.uppercased() { return text }
        return String(first).lowercased() + text.dropFirst()
    }

    private static func capitalizedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }
}
