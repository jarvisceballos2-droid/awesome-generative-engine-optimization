// KitchenServer.swift
// Kitchen Brain for testers: the app's own small server (KitchenBrain/server). It holds the AI key, so no key is in the
// app. Each tester gets a code ("kb-maple-7rq4") that works only there: it is never sent to an AI company. The server
// picks the AI model, counts what each code uses and stops at its share.
//
// A tester's code is used only after they agreed to where their photos and words go (`agree`). When the server later
// answers with another AI company's name, the agreement no longer counts and the app asks again.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum KitchenServer {
    /// The server's address. While it is empty the app has no tester codes and asks for none.
    static let address: String = {
        #if DEBUG
        // The checks run the app's own requests against a server on the same computer (KitchenBrain/checks).
        if let other = ProcessInfo.processInfo.environment["KB_SERVER"] { return other }
        #endif
        return "https://kitchen-brain-beta-5tz8.vercel.app"
    }()

    static var isOn: Bool { url("") != nil }

    static func url(_ path: String) -> URL? {
        guard isSafe(address), let base = URL(string: address), base.host != nil else { return nil }
        return path.isEmpty ? base : base.appendingPathComponent(path)
    }

    private static func isSafe(_ address: String) -> Bool {
        #if DEBUG
        if address.hasPrefix("http://127.0.0.1:") { return true }
        #endif
        return address.hasPrefix("https://")
    }

    /// What a tester adds in Settings to get real answers, for sentences.
    static let keyName = isOn ? "your tester code" : "an AI key"

    static var privacyPage: URL? { url("privacy.html") }

    // MARK: The code

    static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Anything that starts "kb-" is a tester code, never an AI company's key.
    static func isCode(_ key: String) -> Bool { clean(key).hasPrefix("kb-") }

    /// What the server says about a code.
    struct Status: Decodable, Equatable, Sendable {
        /// How much of this code's share is used, 0 to 100.
        var percentUsed: Int
        /// True when lists can go straight to Instacart.
        var instacart: Bool
        /// The companies whose AI answers, like ["Anthropic"].
        var ai: [String]
        /// Scans this code has left in the whole test.
        var fullScansLeft: Int
        var quickScansLeft: Int
        /// True when the server keeps testers' notes.
        var notes: Bool

        enum CodingKeys: String, CodingKey {
            case percentUsed = "percent_used", instacart, ai, notes
            case fullScansLeft = "full_scans_left", quickScansLeft = "quick_scans_left"
        }

        init(percentUsed: Int = 0, instacart: Bool = false, ai: [String], fullScansLeft: Int = 4, quickScansLeft: Int = 96,
             notes: Bool = true) {
            self.percentUsed = percentUsed
            self.instacart = instacart
            self.ai = ai
            self.fullScansLeft = fullScansLeft
            self.quickScansLeft = quickScansLeft
            self.notes = notes
        }

        /// Lenient: an answer that leaves something out still counts.
        init(from decoder: Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            ai = try box.decode([String].self, forKey: .ai)
            percentUsed = (try? box.decode(Int.self, forKey: .percentUsed)) ?? 0
            instacart = (try? box.decode(Bool.self, forKey: .instacart)) ?? false
            fullScansLeft = (try? box.decode(Int.self, forKey: .fullScansLeft)) ?? 0
            quickScansLeft = (try? box.decode(Int.self, forKey: .quickScansLeft)) ?? 0
            notes = (try? box.decode(Bool.self, forKey: .notes)) ?? false
        }
    }

    // MARK: Scans

    /// A full scan finds the most and costs about ten times as much, so each code gets a few. Quick ones are for
    /// every other day.
    enum ScanKind: String, Sendable {
        case full, quick
    }

    static let fullLeftKey = "tester.fullScansLeft"
    static let quickLeftKey = "tester.quickScansLeft"
    static let kindKey = "tester.scanKind"

    static var fullScansLeft: Int { UserDefaults.standard.integer(forKey: fullLeftKey) }
    static var quickScansLeft: Int { UserDefaults.standard.integer(forKey: quickLeftKey) }

    /// The next scan's kind: what the tester picked, or a full one first and quick ones after it.
    static var scanKind: ScanKind {
        guard fullScansLeft > 0 else { return .quick }
        return ScanKind(rawValue: UserDefaults.standard.string(forKey: kindKey) ?? "") ?? .full
    }

    /// What the scan tells the server it is.
    static var scanJob: String { scanKind == .full ? "scan" : "quick" }

    /// A scan worked: the next one starts as a quick one, and the numbers are read again.
    static func scanned(_ job: String) {
        let defaults = UserDefaults.standard
        let key = job == "quick" ? quickLeftKey : fullLeftKey
        defaults.set(max(0, defaults.integer(forKey: key) - 1), forKey: key)
        defaults.set(ScanKind.quick.rawValue, forKey: kindKey)
        Task.detached(priority: .utility) { await refresh() }
    }

    // MARK: Notes

    /// What a tester can tell us, in the server's words.
    enum NoteKind: String, CaseIterable, Identifiable, Sendable {
        case missing, wrong, liked, disliked
        var id: String { rawValue }
    }

    /// Sends one note with the tester's code. False when it didn't arrive.
    static func sendNote(_ kind: NoteKind, _ text: String, code given: String? = nil, session: URLSession = .shared) async -> Bool {
        let saved = await Task.detached(priority: .userInitiated) { activeCode() }.value
        let code = given ?? saved
        guard let code, let url = Self.url("v1/feedback") else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(code, forHTTPHeaderField: "x-api-key")
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["kind": kind.rawValue, "text": text, "app": version])
        guard let (_, response) = try? await session.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    /// True when notes can be sent.
    static var takesNotes: Bool { isActive && UserDefaults.standard.bool(forKey: notesKey) }
    private static let notesKey = "tester.notes"

    enum CheckResult: Equatable, Sendable {
        case valid(Status)
        case refused
        case unreachable
    }

    /// Asks the server about a code. Costs nothing and calls no AI.
    static func check(_ code: String, session: URLSession = .shared) async -> CheckResult {
        guard let url = Self.url("v1/models") else { return .unreachable }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(clean(code), forHTTPHeaderField: "x-api-key")
        guard let (data, response) = try? await session.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode else { return .unreachable }
        if status == 401 { return .refused }
        guard status == 200, let answer = try? JSONDecoder().decode(Status.self, from: data) else { return .unreachable }
        return .valid(answer)
    }

    // MARK: On this phone

    private static let account = "tester-code"
    private static let askedKey = "tester.asked"
    private static let agreedKey = "tester.agreedTo"
    private static let percentKey = "tester.percentUsed"
    private static let instacartKey = "tester.instacart"

    /// The saved code. Reads the Keychain: call it off the main thread.
    static func savedCode() -> String? {
        let code = clean(KeychainStore.read(account) ?? "")
        return isCode(code) ? code : nil
    }

    /// The code, only while its owner's agreement stands. Reads the Keychain: call it off the main thread.
    static func activeCode() -> String? { isActive ? savedCode() : nil }

    /// True once a code was saved and its owner agreed. No Keychain read.
    static var isActive: Bool { isOn && !agreedTo.isEmpty }

    /// The AI companies the tester agreed to.
    static var agreedTo: [String] { UserDefaults.standard.stringArray(forKey: agreedKey) ?? [] }

    static var percentUsed: Int { UserDefaults.standard.integer(forKey: percentKey) }

    /// True when "Shop on Instacart" goes through the server.
    static var hasInstacart: Bool { isActive && UserDefaults.standard.bool(forKey: instacartKey) }

    /// True until the tester answered the code screen, or when the AI companies changed since.
    static var shouldAsk: Bool { isOn && !UserDefaults.standard.bool(forKey: askedKey) }

    /// "Not now": the code screen stays in Settings.
    static func skip() { UserDefaults.standard.set(true, forKey: askedKey) }

    /// Saves the code and what its owner agreed to. False when the Keychain refused it.
    static func agree(code: String, status: Status) -> Bool {
        guard !status.ai.isEmpty, KeychainStore.save(clean(code), account: account) else { return false }
        let defaults = UserDefaults.standard
        defaults.set(status.ai, forKey: agreedKey)
        defaults.set(true, forKey: askedKey)
        note(status)
        AIProvider.selected = .claude            // the server speaks Claude's format, whichever AI answers
        AIPause.clear()
        return true
    }

    /// "Turn off AI": forgets the agreement and the code.
    static func turnOff() {
        KeychainStore.delete(account)
        for key in [agreedKey, percentKey, instacartKey, fullLeftKey, quickLeftKey, kindKey, notesKey] { UserDefaults.standard.removeObject(forKey: key) }
        AIPause.clear()
    }

    /// At launch and when Settings opens: how much is used, and whether the AI company is still the one agreed to.
    static func refresh() async {
        guard isActive, let code = savedCode(), case .valid(let status) = await check(code) else { return }
        if status.ai.allSatisfy(agreedTo.contains) {
            note(status)
        } else {
            UserDefaults.standard.removeObject(forKey: agreedKey)
            UserDefaults.standard.removeObject(forKey: askedKey)
        }
    }

    private static func note(_ status: Status) {
        UserDefaults.standard.set(min(max(status.percentUsed, 0), 100), forKey: percentKey)
        UserDefaults.standard.set(status.instacart, forKey: instacartKey)
        UserDefaults.standard.set(status.fullScansLeft, forKey: fullLeftKey)
        UserDefaults.standard.set(status.quickScansLeft, forKey: quickLeftKey)
        UserDefaults.standard.set(status.notes, forKey: notesKey)
    }

    // MARK: Requests

    /// The server takes requests up to 4.5 MB, and photos grow by a third on the way, so a big set of photos is
    /// scaled down together until it fits. Boxes are fractions of a photo, so they stay right.
    static func fitting(_ photos: [Data], limit: Int = 3_000_000) -> [Data] {
        #if canImport(UIKit)
        var fitted = photos
        for size in [1280, 1024, 800] {
            if fitted.reduce(0, { $0 + $1.count }) <= limit { break }
            fitted = photos.map { ImagePrep.jpegForUpload(data: $0, maxPixel: CGFloat(size)) ?? $0 }
        }
        return fitted
        #else
        return photos
        #endif
    }

    /// Instacart's shopping-list page for these lines, made by the server. Throws `InstacartError`.
    static func instacartURL(title: String, lines: [DeliveryLine], session: URLSession = .shared) async throws -> URL {
        let code = await Task.detached(priority: .userInitiated) { activeCode() }.value
        guard let code, let url = Self.url("v1/instacart") else { throw InstacartError.missingKey }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(code, forHTTPHeaderField: "x-api-key")
        let items: [[String: Any]] = lines.map { line in
            let measure = InstacartClient.measure(line)
            return ["name": line.name, "quantity": measure.quantity, "unit": measure.unit, "display_text": line.displayText]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: ["title": title, "lines": items])
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw InstacartError.http(status) }
        guard let link = InstacartClient.link(from: data, allowsTestHost: true) else { throw InstacartError.noLink }
        return link
    }
}
