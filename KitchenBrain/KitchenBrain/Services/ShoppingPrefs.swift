import Foundation

/// A store the cook can shop at. The first five are the defaults for Aventura, FL (the founder's area); the rest can
/// be turned on in Settings or the questionnaire. `rawValue` is what is saved and what the AI answers with.
enum GroceryStore: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case target, wholeFoods, amazonFresh, aldi, publix, walmart, costco, traderJoes, sedanos, winnDixie

    var id: String { rawValue }

    /// The name people say.
    var name: String {
        switch self {
        case .target: return "Target"
        case .wholeFoods: return "Whole Foods"
        case .amazonFresh: return "Amazon Fresh"
        case .aldi: return "Aldi"
        case .publix: return "Publix"
        case .walmart: return "Walmart"
        case .costco: return "Costco"
        case .traderJoes: return "Trader Joe\u{2019}s"
        case .sedanos: return "Sedano\u{2019}s"
        case .winnDixie: return "Winn-Dixie"
        }
    }

    /// The store's own website, where the price search looks first.
    var domain: String {
        switch self {
        case .target: return "target.com"
        case .wholeFoods: return "wholefoodsmarket.com"
        case .amazonFresh: return "amazon.com"
        case .aldi: return "aldi.us"
        case .publix: return "publix.com"
        case .walmart: return "walmart.com"
        case .costco: return "costco.com"
        case .traderJoes: return "traderjoes.com"
        case .sedanos: return "sedanos.com"
        case .winnDixie: return "winndixie.com"
        }
    }

    /// Target, Whole Foods, Amazon Fresh, Aldi, Publix.
    static let defaults: [GroceryStore] = [.target, .wholeFoods, .amazonFresh, .aldi, .publix]

    /// Reads a store from the AI's answer: the raw value, the name, or the domain, any case ("Whole Foods Market",
    /// "wholefoods" and "wholeFoods" are all Whole Foods). Nil for a store the app does not know.
    init?(loose text: String) {
        let key = text.lowercased().filter { $0.isLetter }
        guard key.count >= 3 else { return nil }
        if let exact = GroceryStore.allCases.first(where: { $0.rawValue.lowercased() == key }) {
            self = exact
            return
        }
        let found = GroceryStore.allCases.first { store in
            let name = store.name.lowercased().filter { $0.isLetter }
            let domain = store.domain.lowercased().filter { $0.isLetter }
            return key == name || key.hasPrefix(name) || name.hasPrefix(key) || key == domain
        }
        guard let found else { return nil }
        self = found
    }
}

/// Where the household shops: the stores to compare and the area to price in. Saved as JSON in UserDefaults under
/// `storageKey`, so screens can use `@AppStorage(ShoppingPrefs.storageKey) private var prefs = ShoppingPrefs()`.
/// Set in Settings and asked in the questionnaire ("Where do you shop?").
struct ShoppingPrefs: Equatable, RawRepresentable, Sendable {
    /// No dots: AppStorage watches UserDefaults by key path.
    static let storageKey = "shoppingPrefsV1"

    /// The stores to compare, in the order the cook likes them. Never empty when read (falls back to `defaults`).
    var stores: [GroceryStore]
    /// City and state, e.g. "Aventura, FL".
    var area: String
    /// Five-digit ZIP, e.g. "33180".
    var zip: String

    static let defaultArea = "Aventura, FL"
    static let defaultZip = "33180"

    init(stores: [GroceryStore] = GroceryStore.defaults, area: String = ShoppingPrefs.defaultArea, zip: String = ShoppingPrefs.defaultZip) {
        self.stores = stores
        self.area = area
        self.zip = zip
    }

    /// "Aventura, FL 33180", or whichever part is set.
    var areaLine: String {
        [area.trimmingCharacters(in: .whitespacesAndNewlines), zip.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// The stores to use: `stores`, or the defaults when none is chosen.
    var activeStores: [GroceryStore] { stores.isEmpty ? GroceryStore.defaults : stores }

    func includes(_ store: GroceryStore) -> Bool { stores.contains(store) }

    /// Adds or removes a store, keeping the order of `GroceryStore.allCases`.
    mutating func toggle(_ store: GroceryStore) {
        if let index = stores.firstIndex(of: store) {
            stores.remove(at: index)
        } else {
            stores.append(store)
            stores = GroceryStore.allCases.filter { stores.contains($0) }
        }
    }

    // MARK: Saving

    private struct Payload: Codable {
        var stores: [String]
        var area: String
        var zip: String
    }

    /// Lenient: unknown stores are skipped, missing keys take the defaults.
    init?(rawValue: String) {
        guard let data = rawValue.data(using: .utf8),
              let payload = try? JSONDecoder().decode(Payload.self, from: data) else { return nil }
        let known = payload.stores.compactMap { GroceryStore(rawValue: $0) }
        self.stores = known.isEmpty ? GroceryStore.defaults : known
        self.area = payload.area
        self.zip = payload.zip
    }

    var rawValue: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(Payload(stores: stores.map(\.rawValue), area: area, zip: zip)) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func current(_ defaults: UserDefaults = .standard) -> ShoppingPrefs {
        defaults.string(forKey: storageKey).flatMap { ShoppingPrefs(rawValue: $0) } ?? ShoppingPrefs()
    }

    static func save(_ prefs: ShoppingPrefs, _ defaults: UserDefaults = .standard) {
        defaults.set(prefs.rawValue, forKey: storageKey)
    }
}
