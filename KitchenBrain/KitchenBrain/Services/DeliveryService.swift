// DeliveryService.swift
// Kitchen Brain, "Sous" round, package groceries-ai: the grocery list goes to a delivery service.
//
// With an Instacart Developer Platform key (pasted in Settings → Delivery, kept in the Keychain, never bundled or
// logged), "Send to Instacart" creates a shopping-list page from the list's lines and the app opens the page's URL:
// the cook picks a store, checks the items and pays in Instacart. Without a key, or when the call fails, the list is
// copied and the partner's site opens, so the cook can paste it. Walmart and Amazon Fresh always work that way.
//
// The request follows Instacart's "Create shopping list page" endpoint (POST /idp/v1/products/products_link); the
// answer is read leniently, so an extra or renamed field never breaks the fallback.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Where the list can go.
enum DeliveryPartner: String, CaseIterable, Identifiable, Sendable {
    case instacart, walmart, amazonFresh

    var id: String { rawValue }

    var label: String {
        switch self {
        case .instacart: return "Instacart"
        case .walmart: return "Walmart"
        case .amazonFresh: return "Amazon Fresh"
        }
    }

    /// The page the fallback opens after copying the list: the store front, or a search for the first item.
    func fallbackURL(firstItem: String?) -> URL {
        switch self {
        case .instacart:
            return URL(string: "https://www.instacart.com/store")!
        case .walmart:
            var parts = URLComponents(string: "https://www.walmart.com/search")!
            let query = firstItem?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            parts.queryItems = [URLQueryItem(name: "q", value: query.isEmpty ? "groceries" : query)]
            return parts.url ?? URL(string: "https://www.walmart.com/cp/food/976759")!
        case .amazonFresh:
            return URL(string: "https://www.amazon.com/alm/storefront?almBrandId=QW1hem9uIEZyZXNo")!
        }
    }
}

/// One thing to buy, as a delivery service reads it.
struct DeliveryLine: Equatable, Sendable {
    /// What to search for: the type when known ("Large brown eggs"), with the brand in front when one is wanted.
    var name: String
    var quantity: Double
    /// The app's unit as typed ("lb", "can", ""); `DeliveryUnits` maps it.
    var unit: String
    /// The line as a person reads it: "2 lb chicken thighs".
    var displayText: String

    init(name: String, quantity: Double, unit: String, brand: String = "", variety: String = "") {
        let base = variety.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? name.trimmingCharacters(in: .whitespacesAndNewlines)
            : variety.trimmingCharacters(in: .whitespacesAndNewlines)
        let maker = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = maker.isEmpty ? base : "\(maker) \(base)"
        self.quantity = quantity.isFinite && quantity > 0 ? quantity : 1
        self.unit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        let amount = self.unit.isEmpty
            ? (self.quantity == 1 ? "" : Quantity.format(self.quantity, unit: ""))
            : Quantity.format(self.quantity, unit: self.unit)
        self.displayText = amount.isEmpty ? self.name : "\(amount) \(self.name)"
    }
}

/// The app's units in Instacart's words. Unknown units go as "each", and the line's display text keeps the original.
enum DeliveryUnits {
    private static let known: [String: String] = [
        "": "each", "each": "each", "ea": "each", "x": "each", "piece": "each", "pieces": "each", "pc": "each",
        "lb": "lb", "lbs": "lb", "pound": "lb", "pounds": "lb",
        "oz": "oz", "ounce": "oz", "ounces": "oz",
        "fl oz": "fl oz", "floz": "fl oz",
        "g": "g", "gram": "g", "grams": "g",
        "kg": "kg", "kilogram": "kg", "kilograms": "kg",
        "gallon": "gallon", "gallons": "gallon", "gal": "gallon",
        "quart": "quart", "quarts": "quart", "qt": "quart",
        "pint": "pint", "pints": "pint", "pt": "pint",
        "l": "liter", "liter": "liter", "liters": "liter", "litre": "liter", "litres": "liter",
        "ml": "ml", "milliliter": "ml", "milliliters": "ml",
        "cup": "cup", "cups": "cup",
        "tbsp": "tablespoon", "tablespoon": "tablespoon", "tablespoons": "tablespoon",
        "tsp": "teaspoon", "teaspoon": "teaspoon", "teaspoons": "teaspoon",
        "can": "can", "cans": "can",
        "bunch": "bunch", "bunches": "bunch",
        "head": "head", "heads": "head",
        "package": "package", "packages": "package", "pack": "package", "packs": "package", "pkg": "package",
        "bag": "package", "bags": "package", "box": "package", "boxes": "package", "carton": "package",
        "cartons": "package", "jar": "package", "jars": "package", "bottle": "package", "bottles": "package",
        "dozen": "package",
    ]

    /// "lbs" → "lb", "bag" → "package"; nil when Instacart has no such unit.
    static func instacart(_ unit: String) -> String? {
        known[unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()]
    }
}

/// Where the Instacart key lives, and which Instacart server it talks to.
enum DeliveryKeyStore {
    static let account = "instacart-api-key"
    static let testServerKey = "delivery.instacartTestServer"

    /// The pasted key, trimmed; nil when there is none. Reads the Keychain: call it off the main thread.
    static func key() -> String? {
        let value = KeychainStore.read(account)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        KeychainStore.save(key.trimmingCharacters(in: .whitespacesAndNewlines), account: account)
    }

    static func clear() {
        KeychainStore.delete(account)
    }

    /// Development keys only work on Instacart's test server; Debug builds' Settings has the switch. Release builds
    /// always use the live server.
    static var usesTestServer: Bool {
        get {
            #if DEBUG
            return UserDefaults.standard.bool(forKey: testServerKey)
            #else
            return false
            #endif
        }
        set { UserDefaults.standard.set(newValue, forKey: testServerKey) }
    }
}

enum InstacartError: Error, Equatable {
    case missingKey
    /// 401 or 403: the key was refused.
    case keyRefused
    case http(Int)
    case noLink
}

/// Instacart Developer Platform: one call that turns the list into a shopping-list page.
struct InstacartClient {
    static let productionHost = "connect.instacart.com"
    static let testHost = "connect.dev.instacart.tools"
    static let path = "/idp/v1/products/products_link"

    let apiKey: String
    var usesTestServer = false
    var session: URLSession = .shared
    var timeout: TimeInterval = 20

    var endpoint: URL {
        URL(string: "https://\(usesTestServer ? Self.testHost : Self.productionHost)\(Self.path)")!
    }

    /// The JSON body: a titled shopping list, one line item per line.
    static func body(title: String, lines: [DeliveryLine]) -> [String: Any] {
        let items: [[String: Any]] = lines.map { line in
            let measure = Self.measure(line)
            return [
                "name": line.name,
                "display_text": line.displayText,
                "line_item_measurements": [["quantity": measure.quantity, "unit": measure.unit]],
            ]
        }
        return [
            "title": title,
            "link_type": "shopping_list",
            "line_items": items,
        ]
    }

    /// An unknown unit ("3 sprigs basil") goes as one "each": the display text keeps the cook's words.
    static func measure(_ line: DeliveryLine) -> (quantity: Double, unit: String) {
        guard let unit = DeliveryUnits.instacart(line.unit) else { return (1, "each") }
        return (line.quantity, unit)
    }

    func request(title: String, lines: [DeliveryLine]) throws -> URLRequest {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: Self.body(title: title, lines: lines))
        return request
    }

    /// The shopping-list page for these lines. Throws `InstacartError`; the key never appears in an error.
    func shoppingListURL(title: String, lines: [DeliveryLine]) async throws -> URL {
        guard !apiKey.isEmpty else { throw InstacartError.missingKey }
        let (data, response) = try await session.data(for: try request(title: title, lines: lines))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { throw InstacartError.keyRefused }
        guard (200..<300).contains(status) else { throw InstacartError.http(status) }
        guard let url = Self.link(from: data, allowsTestHost: usesTestServer) else { throw InstacartError.noLink }
        return url
    }

    /// `products_link_url` from the top level of the answer, and only an https link on Instacart's own site
    /// (`instacart.com` or a subdomain; with the test server, also `instacart.tools`). Anything else (another key, an
    /// image link, another host) is refused, so the app never opens a page Instacart didn't make.
    static func link(from data: Data, allowsTestHost: Bool = false) -> URL? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = object["products_link_url"] as? String,
              let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased()
        else { return nil }
        func on(_ domain: String) -> Bool { host == domain || host.hasSuffix("." + domain) }
        guard on("instacart.com") || (allowsTestHost && on("instacart.tools")) else { return nil }
        return url
    }
}

/// What sending the list came to.
enum DeliveryOutcome: Equatable, Sendable {
    /// Instacart made the page and the app opened it.
    case openedCart(DeliveryPartner)
    /// The list was copied and the partner's site opened.
    case copiedAndOpened(DeliveryPartner)
    /// Instacart failed (or refused the key); the list was copied and the store front opened instead.
    case cartFailed(keyRefused: Bool)
}

enum DeliveryService {
    static let listTitle = "Groceries from Kitchen Brain"

    /// The list's unchecked lines, in its order.
    static func lines(from items: [GroceryItem]) -> [DeliveryLine] {
        items.filter { !$0.isChecked }.map {
            DeliveryLine(name: $0.name, quantity: $0.quantity, unit: $0.unit, brand: $0.brand, variety: $0.variety)
        }
    }

    /// Plain text for the clipboard: one line per item, easy to paste into a store's search or a note.
    static func clipboardText(_ lines: [DeliveryLine]) -> String {
        lines.map { "\u{2022} \($0.displayText)" }.joined(separator: "\n")
    }

    #if canImport(UIKit)
    @MainActor static func copy(_ text: String) {
        UIPasteboard.general.string = text
    }

    /// Sends the list to `partner` and opens the result with `openURL`. Instacart with a key: the cart page; otherwise,
    /// or when that fails, the list is copied and the partner's site opens. Never throws.
    @MainActor static func open(lines: [DeliveryLine], partner: DeliveryPartner, copyText: String? = nil,
                                openURL: (URL) -> Void) async -> DeliveryOutcome {
        let text = copyText ?? clipboardText(lines)
        if partner == .instacart, !lines.isEmpty {
            let testServer = DeliveryKeyStore.usesTestServer
            let key = await Task.detached(priority: .userInitiated) { DeliveryKeyStore.key() }.value
            if key != nil || KitchenServer.hasInstacart {
                do {
                    let url: URL
                    if let key {
                        url = try await InstacartClient(apiKey: key, usesTestServer: testServer)
                            .shoppingListURL(title: listTitle, lines: lines)
                    } else {
                        url = try await KitchenServer.instacartURL(title: listTitle, lines: lines)
                    }
                    openURL(url)
                    return .openedCart(.instacart)
                } catch {
                    copy(text)
                    openURL(partner.fallbackURL(firstItem: lines.first?.name))
                    return .cartFailed(keyRefused: (error as? InstacartError) == .keyRefused)
                }
            }
        }
        copy(text)
        openURL(partner.fallbackURL(firstItem: lines.first?.name))
        return .copiedAndOpened(partner)
    }

    /// For Sous or any screen: the list's unchecked items to `partner`.
    @MainActor static func open(list: [GroceryItem], partner: DeliveryPartner,
                                openURL: (URL) -> Void) async -> DeliveryOutcome {
        await open(lines: lines(from: list), partner: partner, openURL: openURL)
    }
    #endif
}
