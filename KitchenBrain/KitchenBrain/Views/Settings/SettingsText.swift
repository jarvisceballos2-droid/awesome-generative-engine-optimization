// SettingsText.swift
// Kitchen Brain, direction "Pilot": the words of Settings (screens spec 11.1) and "Check my kitchen brain" (11.4),
// package V6. Foundation-only, so every rule here is tested on Linux (eng/tests/V6). The screens are SettingsView.swift,
// the Settings*Section.swift files, SettingsSheets.swift and KitchenCheckView.swift.
// Labels have no full stop; sentences do. Curly quotes and apostrophes.

import Foundation

/// Which key a provider would answer with (`APIKeyStore.Source`, without the Keychain).
enum SettingsKeyKind: Equatable, Sendable {
    /// Pasted in Settings and kept in the Keychain.
    case personal
    /// Bundled with this build.
    case demo
    /// No key at all.
    case missing
}

/// What saving or testing a key came to (KB-10). The screens map `KeyCheck.Outcome` onto it.
enum SettingsKeyResult: Equatable, Sendable {
    /// `.valid`: the provider took the key.
    case connected
    /// `.rejected(text)`: the provider refused the key; the text is the provider's sentence.
    case refused(String)
    /// `.unreachable(text)`: the provider could not be asked; the text says why.
    case unchecked(String)
    /// The Keychain write failed.
    case notSaved

    /// True only for `.connected`.
    var isConnected: Bool { self == .connected }
}

/// One row of "Speed" in "Check my kitchen brain".
struct SettingsTimingRow: Equatable, Sendable {
    let title: String
    let value: String
}

enum SettingsText {
    // MARK: Screen (11.1)

    static let title = "Settings"
    static let done = "Done"
    static let cancel = "Cancel"
    static let save = "Save"

    // MARK: At the table

    static let tableHead = "At the table"
    /// The people row's VoiceOver hint (its label is the names).
    static let tableHint = "Change who\u{2019}s at the table and what each person eats."

    /// "Elena", "Elena and Rosa", "Elena, Rosa and Dad".
    static func names(_ names: [String]) -> String {
        let clean = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        switch clean.count {
        case 0: return ""
        case 1: return clean[0]
        default: return clean.dropLast().joined(separator: ", ") + " and " + (clean.last ?? "")
        }
    }

    // MARK: House rules

    static let houseHead = "House rules"
    static let kosher = "Kosher kitchen"
    static let kosherDetail = "Keep meat and dairy apart"
    static let halal = "Halal kitchen"
    /// The halal switch's meta line, so the three switches read alike (the AI's house rule says the same words).
    static let halalDetail = "No pork or alcohol"
    static let budget = "Budget-friendly"
    static let budgetDetail = "Cheaper cuts and pantry staples"

    static let weeknights = "Weeknights"
    static let weeknightHead = "How long on a weeknight?"
    static let weeknightDetail = "Monday to Thursday. I\u{2019}ll still show longer dinners when you ask for them."

    /// The weeknight chips and value, in the order of `HouseRules.weeknightChoices` (30, 45, 60, nil).
    static func weeknightLabel(_ minutes: Int?) -> String {
        guard let minutes else { return "As long as it takes" }
        switch minutes {
        case 30: return "30 minutes or less"
        case 45: return "About 45 minutes"
        case 60: return "About an hour"
        default: return "About \(minutes) minutes"
        }
    }

    static let rotation = "On repeat & spice night"

    /// "Tacos, Spaghetti and 2 more · Spice night Friday"; "Pick your easy favourites" when nothing is set.
    static func rotationValue(_ labels: [String], spiceDay: String?) -> String {
        var parts: [String] = []
        switch labels.count {
        case 0: break
        case 1, 2: parts.append(labels.joined(separator: ", "))
        default: parts.append("\(labels.prefix(2).joined(separator: ", ")) and \(labels.count - 2) more")
        }
        if let spiceDay { parts.append("Spice night \(spiceDay)") }
        return parts.isEmpty ? "Pick your easy favourites" : parts.joined(separator: " \u{00B7} ")
    }

    static let cuisines = "Cuisines"
    static let cuisineHead = "What does your table love?"
    static let cuisineDetail = "Pick a few. I\u{2019}ll still slip in something new."
    static let surpriseUs = "Surprise us"

    /// The Cuisines value: "Surprise us" when none is picked, otherwise the picks joined with ", ".
    static func cuisineValue(_ cuisines: [String]) -> String {
        let picked = cuisines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return picked.isEmpty ? surpriseUs : picked.joined(separator: ", ")
    }

    static let neverHead = "Never cook with"
    static let neverPrompt = "Like cilantro or olives"

    /// KB-02: one per term in `AllergyText.parse(text).unmatched`.
    static func unmatchedWarning(_ term: String) -> String {
        "Kitchen Brain couldn\u{2019}t match \u{201C}\(term)\u{201D} to its food list. It still leaves out dishes that name it."
    }

    static let traditionHead = "Family tradition"
    static let traditionPrompt = "Like Friday fish, or Sunday roast"
    static let traditionDetail = "I\u{2019}ll keep it in mind when I suggest dinners."

    static let weeklyBudget = "Weekly budget"
    static let budgetSheetDetail = "I\u{2019}ll check your list against it."
    static let budgetField = "Dollars"
    /// The budgets the sheet accepts (the Groceries sheet's range, spec 10).
    static let budgetRange: ClosedRange<Double> = 1...100_000

    /// Whole dollars: "$90", "$1,250". Not a finite number: "$0".
    static func dollars(_ value: Double) -> String {
        guard value.isFinite else { return "$0" }
        let whole = Int(min(max(value.rounded(), -1e15), 1e15))
        return (whole < 0 ? "-$" : "$") + grouped(abs(whole))
    }

    /// The budget typed in the sheet, or nil when it is not a number in `budgetRange`. "$" and "," are allowed.
    static func budgetValue(from text: String) -> Double? {
        let cleaned = text.filter { !"$, ".contains($0) }.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite, budgetRange.contains(value) else { return nil }
        return value
    }

    /// What the budget field starts with: the whole dollars, without "$" or ",".
    static func budgetDraft(_ value: Double) -> String {
        guard value.isFinite, value > 0 else { return "" }
        return String(Int(min(value.rounded(), 1e15)))
    }

    /// 1509 → "1,509".
    static func grouped(_ number: Int) -> String {
        let digits = String(abs(number))
        var out = ""
        for (index, character) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 { out.append(",") }
            out.append(character)
        }
        return (number < 0 ? "-" : "") + out
    }

    // MARK: AI (11.1, KB-06, KB-10)

    /// The section is "AI": every AIFailure sentence sends the cook to "Settings → AI".
    static let aiHead = "AI"

    /// The status row for the provider that answers (`KitchenAI.activeProvider`) and its key.
    static func status(provider: String?, kind: SettingsKeyKind) -> (title: String, detail: String) {
        switch (provider, kind) {
        case (let name?, .personal):
            return ("\(name) connected", "Using your key.")
        case (let name?, .demo):
            return ("\(name) connected", KitchenServer.isActive ? "Using your tester code." : "Using the key built into this test build.")
        default:
            return ("Sample answers", "Add a key for real ideas, scans and chat.")
        }
    }

    static let modelHead = "Model"

    /// The two Claude jobs with their own model (Settings → AI).
    enum ModelJob: Equatable, Sendable {
        case photos, chat
    }

    static func modelJobTitle(_ job: ModelJob) -> String {
        switch job {
        case .photos: return "Photos"
        case .chat: return "Chat with Sous"
        }
    }

    static func modelJobDetail(_ job: ModelJob) -> String {
        switch job {
        case .photos: return "Reads the photos of your fridge, freezer and pantry."
        case .chat: return "Answers you on the Sous screen."
        }
    }

    /// A rough cost per use for one tier, from the shipping estimates (a 6-photo scan; one chat message).
    static func modelCost(_ job: ModelJob, model: ClaudeModel) -> String {
        switch (job, model) {
        case (.photos, .opus): return "About 15\u{00A2} a scan."
        case (.photos, .sonnet): return "About 7\u{00A2} a scan."
        case (.photos, .haiku): return "Under 1\u{00A2} a scan."
        case (.chat, .opus): return "About 1\u{00A2} a message."
        case (.chat, .sonnet): return "Under 1\u{00A2} a message."
        case (.chat, .haiku): return "A tiny fraction of a cent a message."
        }
    }

    /// "Opus 5.5 · Best for photos. Reads small labels. About 15¢ a scan."
    static func modelLine(_ name: String, note: String, cost: String) -> String {
        "\(name) \u{00B7} \(note) \(cost)"
    }

    /// The key field's placeholder: "Paste a Gemini API key", or "Use your own key instead" over a demo key.
    static func keyPrompt(_ provider: String, hasDemo: Bool) -> String {
        hasDemo ? "Use your own key instead" : "Paste a \(provider) API key"
    }

    /// The key field's VoiceOver label: "Gemini API key".
    static func keyFieldLabel(_ provider: String) -> String { "\(provider) API key" }

    static let saveKey = "Save key"

    /// What a Save came to, under the key (KB-10): "Connected." only after the provider took the key.
    static func saveMessage(_ result: SettingsKeyResult) -> String {
        switch result {
        case .connected:
            return "Connected."
        case .refused(let text):
            return text
        case .unchecked(let text):
            return "Saved, not checked: " + text
        case .notSaved:
            return "Couldn\u{2019}t save the key on this iPhone. Try again."
        }
    }

    /// "Remove your Claude key"
    static func removeKey(_ provider: String) -> String { "Remove your \(provider) key" }
    /// The question before removing: "Remove your Claude key?"
    static func removeKeyTitle(_ provider: String) -> String { "Remove your \(provider) key?" }
    static let remove = "Remove"
    /// "Removed your Claude key."
    static func removedKey(_ provider: String) -> String { "Removed your \(provider) key." }

    static let footerLead = "Without a key, Sous answers from your cookbook and your kitchen."

    // MARK: Advanced (keys and models, folded away)

    static let back = "Back"
    static let photoCredits = "Photo credits"
    static let photoCreditsLead = "Real food photos come from Wikimedia Commons, cropped to fit. Thank you to everyone who shared them. The other dish pictures were made with AI."

    static let advancedHead = "Advanced"
    static let advancedDetail = "Your own keys for Sous and Instacart. Most families never need these."
    static let advancedRow = "Keys and models"
    static let advancedShow = "Show"
    static let advancedHide = "Hide"

    /// The key site's link: "Get a Gemini key at aistudio.google.com".
    static func getKey(provider: String, site: String) -> String { "Get a \(provider) key at \(site)" }

    /// Under the link: where the key is kept and the one host it goes to.
    static func keyPrivacy(host: String) -> String {
        "Your key is stored in this iPhone\u{2019}s Keychain and sent only to \(host)."
    }

    static let geminiFreeTier = "Gemini\u{2019}s free tier is for testing: it has daily limits, and Google may use what you send to improve its products."

    /// An engine sentence with curly apostrophes and quotes ("didn't" → "didn’t", "a" in straight quotes → “a”).
    static func curly(_ text: String) -> String {
        var out = ""
        var opening = true
        for character in text {
            switch character {
            case "'":
                out.append("\u{2019}")
            case "\"":
                out.append(opening ? "\u{201C}" : "\u{201D}")
                opening.toggle()
            default:
                out.append(character)
            }
        }
        return out
    }

    // MARK: Sounds and effects

    static let remindersHead = "Sounds and effects"

    // MARK: Your data (KB-18)

    static let dataHead = "Your data"
    static let addSample = "Add sample food"
    static let removeSample = "Remove sample data"

    static let sampleDialogTitle = "Add sample food?"
    static let sampleFoodOnly = "Add food only"
    static let sampleWithFamily = "Add food and sample family"
    static let sampleDialogMessage = "The sample family replaces your household until you remove the sample data."

    static func addedSample(family: Bool) -> String {
        family ? "Added the sample food and family." : "Added the sample food."
    }

    /// "Removed 1 sample item." / "Removed 12 sample items."
    static func removedSample(_ count: Int) -> String {
        count == 1 ? "Removed 1 sample item." : "Removed \(count) sample items."
    }

    static let eraseAll = "Erase all data"
    static let eraseTitle = "Erase everything in your fridge, list and saved recipes?"
    static let eraseConfirm = "Erase all data"
    static let erased = "All data erased."
    /// The toast when the erase could not be saved: nothing was erased (DECISION copy; 11.1 gives only the success).
    static let eraseFailed = "Couldn\u{2019}t erase your data. Try again."

    // MARK: About

    static let aboutHead = "About"
    static let checkTitle = "Check my kitchen brain"
    static let version = "Version"

    // MARK: Check my kitchen brain (11.4, PERF-16, (h9))

    static let checkBack = "Settings"
    static let checkMiddle = "Kitchen brain"
    static let checkHead = "Your kitchen brain"
    static let knowsLoading = "Reading the cookbook\u{2026}"
    static let cookbook = "Cookbook"
    static let cookbookLoading = "Loading\u{2026}"

    /// "1,509 recipes, loaded in 0.4 s"; without a time, "1,509 recipes".
    static func cookbookValue(count: Int, milliseconds: Double?) -> String {
        let recipes = count == 1 ? "1 recipe" : "\(grouped(count)) recipes"
        guard let milliseconds, milliseconds.isFinite else { return recipes }
        return recipes + ", loaded in " + String(format: "%.1f", max(0, milliseconds) / 1000) + " s"
    }

    static let testKey = "Test my AI key"
    static let notTested = "Not tested"
    static let testing = "Testing\u{2026}"

    /// The test row's value after a tap (KB-10 words): "Connected", the refusal, or "Not checked: <text>".
    static func testValue(_ result: SettingsKeyResult) -> String {
        switch result {
        case .connected:
            return "Connected"
        case .refused(let text):
            return text
        case .unchecked(let text):
            return "Not checked: " + text
        case .notSaved:
            return saveMessage(.notSaved)
        }
    }

    /// How long the test took: "Took 420 ms.", "Took 15,000 ms."
    static func testTime(milliseconds: Double) -> String { "Took \(duration(milliseconds))." }

    static let speedHead = "Speed"
    static let notMeasured = "Not measured yet"

    /// The (h9) rows, in order: the title shown and the `PerfLog` name. The scan rows show the last entry.
    static let timingRows: [(title: String, name: String)] = [
        ("App start", "launch.appInit"),
        ("Cookbook load", "cookbook.load"),
        ("First dinner ideas", "tonight.firstIdeas"),
        ("Last scan, one try", "scan.attempt"),
        ("Last scan, start to finish", "scan.total"),
        ("Chat, first words", "chat.firstWords"),
    ]

    /// The Speed rows: each (h9) title with the last time `last` returns for its `PerfLog` name, or "Not measured yet".
    static func timings(_ last: (String) -> Double?) -> [SettingsTimingRow] {
        timingRows.map { row in
            SettingsTimingRow(title: row.title, value: last(row.name).map { duration($0) } ?? notMeasured)
        }
    }

    /// Whole milliseconds (11.4 "name, then milliseconds"): "0 ms", "412 ms", "15,000 ms". Never negative.
    static func duration(_ milliseconds: Double) -> String {
        let ms = milliseconds.isFinite ? min(max(0, milliseconds), 1e12) : 0
        return grouped(Int(ms.rounded())) + " ms"
    }

    static let build = "Build"

    /// The version and build: "1.4 (12), Release"; just the build when the version is unknown.
    static func buildValue(version: String, build: String) -> String {
        let v = version.trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? build : v + ", " + build
    }
}
