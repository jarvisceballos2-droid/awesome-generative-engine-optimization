// DeliveryText.swift
// Kitchen Brain, "Sous" round, package groceries-ai: the words of "Get it delivered" (DeliverySheet.swift), the
// Groceries footer and Settings → Delivery. Foundation only. Plain words, sentence case, one idea per line; labels
// have no full stop, sentences do.

import Foundation

enum DeliveryText {
    // MARK: Groceries footer

    static let getItDelivered = "Get it delivered"

    // MARK: The sheet

    static let title = "Get it delivered"
    static let done = "Done"

    /// "12 things on your list" / "1 thing on your list".
    static func count(_ n: Int) -> String {
        n == 1 ? "1 thing on your list" : "\(n) things on your list"
    }

    static let sendToInstacart = "Send to Instacart"
    static let copyAndOpenInstacart = "Copy list & open Instacart"
    static let sending = "Sending to Instacart\u{2026}"

    /// Under the key when there is no Instacart key: honest about what one-tap needs.
    static let noKeyNote = "One-tap carts need an Instacart developer key. Add one in Settings \u{2192} Delivery. Until then I\u{2019}ll copy your list so you can paste it."
    /// Under the key when there is one.
    static let withKeyNote = "Instacart opens with your list ready. Pick a store, check it over and pay there."

    static let otherStores = "Other stores"
    static let copyAndOpen = "Copy & open"
    static let shareList = "Share list"
    static let shareDetail = "Text it or save it"

    // MARK: Outcomes

    static let openedCart = "Your cart is open in Instacart."
    /// After a copy-and-open: "Copied your list. Paste it in Walmart's search."
    static func copied(_ partner: String) -> String {
        "Copied your list. Paste it in \(partner)\u{2019}s search."
    }
    static let failed = "Instacart didn\u{2019}t answer. Your list is copied instead."
    static let keyRefused = "Instacart didn\u{2019}t accept the key in Settings \u{2192} Delivery. Your list is copied instead."
    static let tryAgain = "Try again"

    // MARK: Settings → Delivery

    static let settingsHead = "Delivery"
    static let settingsDetail = "Send your grocery list to Instacart in one tap."
    static let keyTitle = "Instacart key"
    static let keyFieldLabel = "Instacart API key"
    static let keyPrompt = "Paste an Instacart API key"
    static let saveKey = "Save key"
    static let keySaved = "Saved. \u{201C}Send to Instacart\u{201D} is ready."
    static let keyNotSaved = "Couldn\u{2019}t save the key. Try again."
    static let keyConnected = "Instacart key saved"
    static let keyConnectedDetail = "Your list goes straight to an Instacart cart."
    static let noKey = "No key yet"
    static let noKeyDetail = "Without one I copy your list and open the store, so you can paste it."
    static let removeKey = "Remove Instacart key"
    static let removeKeyTitle = "Remove your Instacart key?"
    static let removedKey = "Removed your Instacart key."
    static let remove = "Remove"
    static let cancel = "Cancel"
    static let testServer = "Use Instacart test server"
    static let testServerDetail = "For development keys. Leave it off for a live key."
    static let howTo = "Get a key at instacart.com/company/business/developers"
    static let howToURL = "https://www.instacart.com/company/business/developers"
    static let keyPrivacy = "Your key stays in this iPhone\u{2019}s Keychain and is only sent to Instacart."
}
