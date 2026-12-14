// ShoppingText.swift
// Kitchen Brain: the shared words for prices, stores and the household (CEO round). Foundation only. Groceries,
// Plan and Kitchen all show prices and "already have", so the wording lives here once.

import Foundation

enum ShoppingText {
    // MARK: Prices

    static let goingShopping = "I\u{2019}m going grocery shopping today"
    static let noPriceFound = "no price found"
    static let samplePrices = "Sample prices"
    static let checkingPrices = "Checking prices\u{2026}"

    /// "about $3.49".
    static func about(_ price: Double) -> String {
        "about " + dollars(price)
    }

    /// "$3.49".
    static func dollars(_ price: Double) -> String {
        price.formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")))
    }

    /// "checked Dec 14" (or "checked today, 4:05 PM" for today).
    static func checked(_ date: Date, now: Date = Date()) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return "checked today, " + date.formatted(date: .omitted, time: .shortened)
        }
        return "checked " + date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// "Cheapest: Aldi, about $24.10 for 9 of 10 items."
    static func cheapest(_ total: StoreTotal, itemCount: Int) -> String {
        let count = total.foundCount == itemCount ? "all \(itemCount) items" : "\(total.foundCount) of \(itemCount) items"
        return "Cheapest: \(total.store.name), \(about(total.total)) for \(count)."
    }

    /// "Split between Aldi and Target to save about $6.20."
    static func split(_ recommendation: PriceRecommendation) -> String? {
        guard recommendation.suggestsSplit else { return nil }
        let names = recommendation.split.map(\.store.name).joined(separator: " and ")
        return "Split between \(names) to save \(about(recommendation.savingsBySplitting))."
    }

    // MARK: Kitchen

    static let alreadyHave = "Already in your kitchen"
    static let isThisRight = "Is this right?"

    // MARK: Household

    static let admin = "Admin"
    static func householdLine(_ household: Household) -> String {
        let count = household.members.count
        return "\(household.kind.label) \u{00B7} \(count == 1 ? "1 person" : "\(count) people")"
    }
}
