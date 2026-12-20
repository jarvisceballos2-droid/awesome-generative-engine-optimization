// GroceryTripParts.swift
// Kitchen Brain, CEO round, package Groceries: the parts of "Your trip" (GroceryTripView.swift), built from the
// Pilot tokens and components only: the checking state, the header, the advice card, a stop of the plan, a store's
// total, an item's prices, a bullet list, the notes and sources, and the small tag. The words are in
// GroceryTripText.swift and ShoppingText.swift.

import SwiftUI

// MARK: - Checking

/// While the search runs: a quiet spinner, "Checking prices…", what is being priced where, and the stores.
struct GroceryTripChecking: View {
    let line: String
    let stores: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressView()
                .tint(PilotColor.ink)
                .accessibilityHidden(true)
            Text(ShoppingText.checkingPrices)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
                .padding(.top, PilotSpace.l)
                .accessibilityAddTraits(.isHeader)
            Text(line)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, PilotSpace.s6)
            Text(stores)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, PilotSpace.xxs)
            Text(GroceryTripText.checkingDetail)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, PilotSpace.l)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, PilotSpace.xl)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Header

/// "Aventura, FL 33180 · checked today, 4:05 PM" with "Sample prices" when it is the demo; the stores with a quiet
/// "Change"; "Check again"; and, for a long list, "Priced the first 30 of 34 items."
struct GroceryTripHeader: View {
    let meta: String
    let stores: String
    let isSample: Bool
    let limit: String?
    let onChange: () -> Void
    let onCheckAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s) {
                Text(meta)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                if isSample {
                    GroceryTag(text: ShoppingText.samplePrices, tint: PilotColor.soon.opacity(0.22))
                }
                Spacer(minLength: 0)
            }
            HStack(alignment: .center, spacing: PilotSpace.s) {
                Text(stores)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(GroceryTripText.change, action: onChange)
                    .buttonStyle(.pilotQuiet(.small))
                    .accessibilityLabel(Text(GroceryTripText.changeStoresLabel))
                    .padding(.trailing, -PilotSpace.m)
            }
            if let limit {
                Text(limit)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
            }
            Button(GroceryTripText.checkAgain, action: onCheckAgain)
                .buttonStyle(.pilotQuiet(.small, weight: .regular, tone: .secondary))
                .padding(.leading, -PilotSpace.m)
        }
        .padding(.horizontal, PilotLayout.margin)
    }
}

// MARK: - Advice

/// The recommendation on a surface card: "Publix has the most for less: about $46.10" in the head style, then
/// "Aldi is about $3.10 less for the same 7 items, but is missing 3" in ink 2.
/// Yolk: a white card (hair ring, --e1, radius 20), the `kicker` ("Where to go") in 700 meta ink 2 above the 800
/// headline, 16 at the sides and 20 above and below (kbweb 07-trip-prices).
struct GroceryTripAdvice: View {
    let headline: String
    let subline: String?
    var kicker: String? = nil

    var body: some View {
        let yolk = KBDesign.isYolk
        VStack(alignment: .leading, spacing: PilotSpace.s6) {
            if let kicker {
                Text(kicker)
                    .pilotText(.metaStrong)
                    .foregroundStyle(PilotColor.ink2)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, -PilotSpace.xxs)
            }
            Text(headline)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let subline {
                Text(subline)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotSpace.l)
        .padding(.vertical, yolk ? PilotSpace.margin : PilotSpace.l)
        .background {
            if yolk {
                Color.clear.yolkCard()
            } else {
                PilotSurface(shape: AnyShape(PilotRadius.shape(PilotRadius.card)), color: PilotColor.surface)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - A stop of the plan

/// One store of the plan: its name and "5 items · about $24.10", then each item with its price there (a link to the
/// store's page when the search gave one), "no price found" in ink 2 otherwise.
struct GroceryTripStop: View {
    struct Line: Hashable {
        var item: String
        var price: String
        var found: Bool
        var link: URL?
    }

    let store: String
    let line: String
    let lines: [Line]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s) {
                Text(store)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: PilotSpace.s)
                Text(line)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.bottom, PilotSpace.s)
            ForEach(lines, id: \.self) { entry in
                GroceryPriceLine(title: entry.item, detail: "", price: entry.price, found: entry.found, link: entry.link)
            }
        }
    }
}

// MARK: - Store totals

/// "Publix" (with "Best pick"), "about $46.10 · 9 of 10 items", and "Missing eggs" in ink 2, under a hair line.
struct GroceryStoreTotalRow: View {
    let name: String
    let line: String
    let missing: String?
    let isBest: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s) {
                Text(name)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                if isBest {
                    GroceryTag(text: GroceryTripText.bestTag, tint: PilotColor.surface2)
                }
                Spacer(minLength: PilotSpace.s)
                Text(line)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .multilineTextAlignment(.trailing)
            }
            if let missing {
                Text(missing)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, PilotSpace.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { GroceryHairline() }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Item prices

/// One item: its name and brand and type, then each store that had a price, cheapest first ("Cheapest" on the
/// first when two or more stores priced it), each a link to its page; then "No price found at Target and Aldi".
struct GroceryItemPricesRow: View {
    let name: String
    let brandLine: String
    let quotes: [PriceQuote]
    let missingLine: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name)
                .pilotText(.label)
                .foregroundStyle(PilotColor.ink)
                .accessibilityAddTraits(.isHeader)
            if !brandLine.isEmpty {
                Text(brandLine)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .padding(.top, PilotSpace.xxs)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(quotes.enumerated()), id: \.element.id) { index, quote in
                    GroceryPriceLine(title: quote.groceryStore?.name ?? quote.store,
                                     detail: GroceryTripText.quoteDetail(quote),
                                     price: quote.usablePrice.map(ShoppingText.about) ?? ShoppingText.noPriceFound,
                                     found: quote.usablePrice != nil,
                                     link: quote.link,
                                     tag: index == 0 && quotes.count > 1 ? GroceryTripText.cheapestTag : nil)
                }
            }
            .padding(.top, PilotSpace.xs)
            if let missingLine {
                Text(missingLine)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.xs)
            }
        }
        .padding(.vertical, PilotSpace.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { GroceryHairline() }
    }
}

/// A price line: the title (a store or an item) with an optional tag and a meta line under it, the price trailing.
/// With a link the whole line opens the store's page in Safari, and an arrow says so.
struct GroceryPriceLine: View {
    let title: String
    let detail: String
    let price: String
    let found: Bool
    let link: URL?
    var tag: String? = nil

    var body: some View {
        if let link {
            Link(destination: link) { row(linked: true) }
                .buttonStyle(DimOnPressStyle())
                .accessibilityHint(Text(GroceryTripText.openPage))
        } else {
            row(linked: false)
        }
    }

    private func row(linked: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s) {
            VStack(alignment: .leading, spacing: PilotSpace.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: PilotSpace.s6) {
                    Text(title)
                        .pilotText(.body)
                        .foregroundStyle(PilotColor.ink)
                    if let tag {
                        GroceryTag(text: tag, tint: PilotColor.surface2)
                    }
                }
                if !detail.isEmpty {
                    Text(detail)
                        .pilotText(.meta)
                        .foregroundStyle(PilotColor.ink2)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(price)
                .pilotText(found ? .label : .meta)
                .monospacedDigit()
                .foregroundStyle(found ? PilotColor.ink : PilotColor.ink2)
            if linked {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PilotColor.ink2)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, PilotSpace.s)
        .frame(minHeight: PilotLayout.minTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Lists, notes and sources

/// Items as bullets in body ink, at the margins.
struct GroceryBulletList: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.xs) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text("\u{2022} " + line)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
    }
}

/// The AI's note, the sample line for demo prices, and "Pages checked": the pages the search read, as links.
struct GroceryTripNotes: View {
    let note: String
    let isSample: Bool
    let sources: [PriceSource]

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            if isSample {
                Text(GroceryTripText.sampleDetail)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                Text(trimmed)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let links = sources.compactMap { source -> (title: String, url: URL)? in
                guard source.url.hasPrefix("https://") || source.url.hasPrefix("http://"),
                      let url = URL(string: source.url) else { return nil }
                let title = source.title.trimmingCharacters(in: .whitespacesAndNewlines)
                return (title.isEmpty ? (url.host ?? source.url) : title, url)
            }
            if !links.isEmpty {
                Text(GroceryTripText.sourcesHead)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .padding(.top, PilotSpace.s)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(links.prefix(8).enumerated()), id: \.offset) { _, link in
                    Link(destination: link.url) {
                        Text(link.title)
                            .pilotText(.meta)
                            .underline()
                            .foregroundStyle(PilotColor.ink2)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, minHeight: PilotLayout.minTarget, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(DimOnPressStyle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
    }
}

// MARK: - Small pieces

/// A small capsule tag ("In your fridge", "Cheapest", "Sample prices"): 600 13/16 ink on a quiet tint.
struct GroceryTag: View {
    let text: String
    var tint: Color = PilotColor.surface2

    var body: some View {
        Text(text)
            .pilotText(.tagSmall)
            .foregroundStyle(PilotColor.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, PilotSpace.s6)
            .padding(.vertical, PilotSpace.xxs)
            // Yolk's small tags are radius 6, not capsules (yolk.css .tag, --r-tag-sm).
            .background {
                if KBDesign.isYolk {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tint)
                } else {
                    Capsule().fill(tint)
                }
            }
    }
}

/// The 1 pt `hair` line along the top of a row.
struct GroceryHairline: View {
    var body: some View {
        Rectangle()
            .fill(PilotColor.hair)
            .frame(height: PilotLine.hairline)
            .accessibilityHidden(true)
    }
}
