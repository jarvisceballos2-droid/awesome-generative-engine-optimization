// GroceryTripView.swift
// Kitchen Brain, CEO round, package Groceries: "Your trip", the sheet behind "I'm going grocery shopping today".
//
//     .sheet(isPresented: $showsTrip) { GroceryTripView(items: lookups, listCount: toBuy.count) }
//
// It asks the AI, with web search on, for today's prices of the list at the cook's stores near their area
// (`KitchenAIService.lookUpPrices`, Claude web search or Gemini Google Search). Then, top to bottom:
// - where to go: "Publix has the most for less: about $46 · Aldi is about $3 less for the same 7 items, but is missing 3", with the choice
//   of one stop or a split trip when splitting saves money, and that plan's stores and items;
// - each store's total ("about $46.10 · 9 of 10 items") and what it is missing;
// - item by item, every found price ("about $3.49"), its package, the store's page as a link, cheapest first, and
//   "No price found at …" for the rest;
// - the items no store had a price for, the AI's note, and the pages the search read.
// The header says where and when: "Aventura, FL 33180 · checked today, 4:05 PM". Demo answers (no key) carry the
// "Sample prices" tag and say how to get real ones. Errors (offline, a rejected key, a busy provider) are one plain
// sentence with "Try again". A report is kept for the rest of the day (GroceryTripCache), so opening the trip again
// costs no new search until "Check again" or a change of stores.

import SwiftData
import SwiftUI

struct GroceryTripView: View {
    /// What to price, at most `GroceryTripText.maxItems`.
    let items: [PriceLookupItem]
    /// How many items are on the list (to say when only the first 30 were priced).
    let listCount: Int

    @AppStorage(ShoppingPrefs.storageKey) private var prefs = ShoppingPrefs()
    @AppStorage(StoresText.otherKey) private var otherStores = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private enum Phase {
        case checking
        case failed(String)
        case done(PriceReport)
    }

    @State private var phase: Phase = .checking
    @State private var splitChosen = false
    @State private var showsStores = false
    /// Bumped by "Check again" and "Try again"; with `forceNext` it skips the day's cached report.
    @State private var runs = 0
    @State private var forceNext = false

    init(items: [PriceLookupItem], listCount: Int) {
        self.items = Array(items.prefix(GroceryTripText.maxItems))
        self.listCount = listCount
    }

    var body: some View {
        VStack(spacing: 0) {
            titleRow
                .padding(.top, PilotSpace.xl)
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, PilotSpace.s)
                    .padding(.bottom, PilotSpace.xxl)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .task(id: TripRun(runs: runs, prefs: prefs.rawValue)) { await check() }
        .sheet(isPresented: $showsStores) {
            GroceryStoresSheet(prefs: prefs, other: otherStores) { newPrefs, newOther in
                if newOther != otherStores { otherStores = newOther }
                if newPrefs != prefs { prefs = newPrefs }        // a new task id: a new check
            }
        }
        .presentationDetents([.large])
        .pilotSheet()
    }

    // MARK: - Title

    /// "Your trip" in the screen-title style with a quiet "Done" (or "Cancel" while checking) at the margin.
    private var titleRow: some View {
        HStack(alignment: .center, spacing: PilotSpace.s) {
            Text(GroceryTripText.title)
                .pilotText(.title)
                .foregroundStyle(PilotColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button(isChecking ? GroceryTripText.cancel : GroceryTripText.done) { dismiss() }
                .buttonStyle(.pilotQuiet())
                .padding(.trailing, -PilotSpace.m)
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    private var isChecking: Bool {
        if case .checking = phase { return true }
        return false
    }

    // MARK: - Content

    @ViewBuilder private var content: some View {
        switch phase {
        case .checking:
            GroceryTripChecking(line: GroceryTripText.checkingLine(itemCount: items.count,
                                                                   storeCount: prefs.activeStores.count,
                                                                   area: prefs.areaLine),
                                stores: GroceryTripText.storeNames(prefs.activeStores))
        case .failed(let message):
            PilotInlineError(message: message) { checkAgain() }
                .padding(.top, PilotSpace.l)
        case .done(let report):
            results(report)
        }
    }

    @ViewBuilder private func results(_ report: PriceReport) -> some View {
        let recommendation = report.recommendation
        let count = report.items.count
        VStack(alignment: .leading, spacing: 0) {
            GroceryTripHeader(meta: GroceryTripText.meta(area: report.area, checkedAt: report.checkedAt),
                              stores: GroceryTripText.storeNames(report.stores),
                              isSample: report.isSample,
                              limit: GroceryTripText.limitLine(listCount: listCount),
                              onChange: { showsStores = true },
                              onCheckAgain: checkAgain)

            if let headline = GroceryTripText.headline(recommendation, itemCount: count) {
                if KBDesign.isYolk {
                    // Yolk (kbweb 07-trip-prices): "Where to go" is the card's own kicker.
                    GroceryTripAdvice(headline: headline,
                                      subline: GroceryTripText.subline(report),
                                      kicker: GroceryTripText.whereHead)
                        .padding(.top, PilotSpace.xl)
                } else {
                    SectionHeader(GroceryTripText.whereHead, kind: .head)
                        .padding(.top, PilotSpace.xl)
                    GroceryTripAdvice(headline: headline,
                                      subline: GroceryTripText.subline(report))
                        .padding(.top, PilotSpace.m)
                }
                planChoice(recommendation)
                planList(report, plan: plan(report))
                    .padding(.top, PilotSpace.l)

                SectionHeader(GroceryTripText.byStoreHead, kind: .head)
                    .padding(.top, PilotSpace.xxl)
                VStack(spacing: 0) {
                    ForEach(recommendation.storeTotals, id: \.store) { total in
                        GroceryStoreTotalRow(name: total.store.name,
                                             line: GroceryTripText.storeLine(total, itemCount: count),
                                             missing: total.foundCount > 0 ? GroceryTripText.missingLine(total.missing) : nil,
                                             isBest: total.store == recommendation.bestStore?.store)
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.m)

                SectionHeader(GroceryTripText.byItemHead, kind: .head)
                    .padding(.top, PilotSpace.xxl)
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        let found = GroceryTripText.quotes(for: item.name, in: report)
                        GroceryItemPricesRow(name: item.name,
                                             brandLine: ItemDetails.line(brand: item.brand, variety: item.variety),
                                             quotes: found.found,
                                             missingLine: found.missing.isEmpty ? nil : GroceryTripText.notFoundAt(found.missing))
                    }
                }
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, PilotSpace.m)
            } else {
                PilotEmptyState(title: GroceryTripText.nothingPricedTitle, message: GroceryTripText.nothingPricedMessage,
                                primary: .init(GroceryTripText.checkAgain, action: checkAgain))
            }

            if !recommendation.unpriced.isEmpty && recommendation.bestStore != nil {
                SectionHeader(GroceryTripText.noPriceHead, kind: .head, detail: GroceryTripText.noPriceDetail)
                    .padding(.top, PilotSpace.xxl)
                GroceryBulletList(lines: recommendation.unpriced)
                    .padding(.top, PilotSpace.m)
            }

            GroceryTripNotes(note: report.note, isSample: report.isSample, sources: report.sources)
                .padding(.top, PilotSpace.xxl)
        }
    }

    // MARK: - One stop or a split trip

    @ViewBuilder private func planChoice(_ recommendation: PriceRecommendation) -> some View {
        if GroceryTripText.offersSplit(recommendation), let best = recommendation.bestStore {
            VStack(alignment: .leading, spacing: PilotSpace.s) {
                PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                    PilotChip(GroceryTripText.oneStopChip(best.store), isOn: !splitChosen) { splitChosen = false }
                    PilotChip(GroceryTripText.splitChip(recommendation), isOn: splitChosen) { splitChosen = true }
                }
                if let savings = GroceryTripText.splitSavings(recommendation) {
                    Text(savings)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotSpace.l)
        }
    }

    /// The stores to visit and what to buy at each, as chosen.
    private func plan(_ report: PriceReport) -> [StoreSplit] {
        let recommendation = report.recommendation
        if splitChosen && GroceryTripText.offersSplit(recommendation) {
            return recommendation.split
        }
        return GroceryTripText.oneStopPlan(report)
    }

    private func planList(_ report: PriceReport, plan: [StoreSplit]) -> some View {
        VStack(alignment: .leading, spacing: PilotSpace.l) {
            ForEach(plan, id: \.store) { stop in
                GroceryTripStop(store: stop.store.name,
                                line: GroceryTripText.splitStoreLine(stop),
                                lines: stopLines(report, stop: stop))
            }
        }
        .padding(.horizontal, PilotLayout.margin)
    }

    /// Each item of one stop with its price there, or "no price found".
    private func stopLines(_ report: PriceReport, stop: StoreSplit) -> [GroceryTripStop.Line] {
        stop.items.map { item -> GroceryTripStop.Line in
            let quote = report.quote(item: item, store: stop.store)
            if let quote, let price = quote.usablePrice {
                return GroceryTripStop.Line(item: item, price: ShoppingText.about(price), found: true, link: quote.link)
            }
            return GroceryTripStop.Line(item: item, price: ShoppingText.noPriceFound, found: false, link: nil)
        }
    }

    // MARK: - Footer

    @ViewBuilder private var footer: some View {
        if case .done(let report) = phase, report.recommendation.bestStore != nil {
            PinnedFooter {
                ShareLink(item: GroceryTripText.shareText(report, plan: plan(report))) {
                    Text(GroceryTripText.shareTrip)
                }
                .buttonStyle(.pilotSecondary)
            }
        }
    }

    // MARK: - Checking

    @MainActor private func checkAgain() {
        forceNext = true
        runs += 1
    }

    /// The day's cached report for this list and these stores, else a new search. A cancelled search (the sheet
    /// closed, or the stores changed) shows nothing.
    @MainActor private func check() async {
        let shopping = prefs
        let key = GroceryTripCache.key(items: items, prefs: shopping)
        let force = forceNext
        forceNext = false
        if !force, let cached = GroceryTripCache.shared.report(for: key) {
            show(cached)
            return
        }
        phase = .checking
        let ai = KitchenAI.make()
        do {
            let report = try await ai.lookUpPrices(items, shopping: shopping)
            guard !Task.isCancelled else { return }
            GroceryTripCache.shared.store(report, for: key)
            rememberPrices(report)
            show(report)
        } catch {
            guard !Task.isCancelled else { return }
            let failure = AIFailure(error)
            guard failure != .cancelled else { return }
            phase = .failed(failure.message(provider: KitchenAI.activeProvider?.label ?? GroceryTripCache.genericProvider))
        }
    }

    /// Each checked item's cheapest found price, and its store, goes onto the kitchen's matching row
    /// (`PantryItem.lastPrice`), so the item editor and the Kitchen list show what it costs. Sample prices never do.
    @MainActor private func rememberPrices(_ report: PriceReport) {
        guard !report.isSample else { return }
        let rows = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
        guard !rows.isEmpty else { return }
        // Used-up rows count here: they are the ones being bought again.
        let kitchen = rows.map { KitchenHave.Candidate(name: $0.name, variety: $0.variety, quantity: 1) }
        var changed = false
        for item in items {
            guard let best = PriceMath.cheapest(item: item.name, in: report),
                  let index = KitchenHave.matchIndex(for: item.name, variety: item.variety, in: kitchen),
                  index < rows.count else { continue }
            rows[index].lastPrice = best.price
            rows[index].lastPriceStore = best.store.name
            changed = true
        }
        if changed { try? context.save() }
    }

    @MainActor private func show(_ report: PriceReport) {
        splitChosen = report.recommendation.suggestsSplit
        phase = .done(report)
    }
}

/// The trip's task id: a new run, or a change of stores or area, checks again.
private struct TripRun: Equatable {
    var runs: Int
    var prefs: String
}

/// Today's reports, kept in memory for this launch, so reopening the trip does not search again. A report from an
/// earlier day is never reused.
@MainActor
final class GroceryTripCache {
    static let shared = GroceryTripCache()
    /// The provider's name when no provider has a key (only seen if a demo answer fails).
    nonisolated static let genericProvider = "The AI"

    private var reports: [String: PriceReport] = [:]

    /// The list (names, brands, types, amounts) and the stores and area.
    nonisolated static func key(items: [PriceLookupItem], prefs: ShoppingPrefs) -> String {
        items.map(\.promptLine).joined(separator: "\n") + "|" + prefs.rawValue
    }

    func report(for key: String, now: Date = Date()) -> PriceReport? {
        guard let report = reports[key], Calendar.current.isDate(report.checkedAt, inSameDayAs: now) else { return nil }
        return report
    }

    func store(_ report: PriceReport, for key: String) {
        reports[key] = report
    }
}
