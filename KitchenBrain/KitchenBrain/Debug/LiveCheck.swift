// LiveCheck.swift
// Kitchen Brain: "live-check", the app's own requests against a real server, one after the other: the tester code, a
// full and a quick scan, Sous, dinner ideas, food types, store prices, a note and the numbers left. DEBUG only.
//
// CI starts the server with a stand-in for the AI (server/test/stand-in.mjs) and launches the app with
// KB_SHOT=live-check KB_SERVER=http://127.0.0.1:8787 KB_CODE=kb-check-only1. The result is written to
// Library/Caches/kb-live-check.txt, one "ok" or "FAILED" line per step, and shown on the screen.

#if DEBUG
import SwiftUI
import UIKit

struct LiveCheckView: View {
    @State private var lines: [String] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: "Live check").font(.title2.bold())
                ForEach(lines, id: \.self) { Text(verbatim: $0).font(.footnote.monospaced()) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .task { await run() }
    }

    private struct Unexpected: Error { let what: String }

    private func step(_ name: String, _ work: () async throws -> String) async {
        let start = Date()
        do {
            let said = try await work()
            lines.append("ok \(name): \(said) (\(Int(Date().timeIntervalSince(start) * 1000)) ms)")
        } catch {
            lines.append("FAILED \(name): \(error) / \(AIFailure(error).message(provider: "Claude"))")
        }
    }

    private func expect(_ fits: Bool, _ what: String) throws { if !fits { throw Unexpected(what: what) } }

    private func run() async {
        let code = ProcessInfo.processInfo.environment["KB_CODE"] ?? ""
        let client = ClaudeClient(apiKey: code, model: .sonnet)
        let ai = ClaudeKitchenAI(client: client)
        let photos = await Task.detached { Self.photos() }.value
        let household = Household.sample
        let inventory = "Fridge: milk, eggs, spinach"

        await step("wrong code") {
            try expect(await KitchenServer.check("kb-not-a-code") == .refused, "was not refused")
            return "refused"
        }
        await step("tester code") {
            guard case .valid(let status) = await KitchenServer.check(code) else { throw Unexpected(what: "not valid") }
            try expect(status.fullScansLeft == 4 && status.quickScansLeft == 96, "\(status)")
            // An unsigned simulator build may have no Keychain; the rest of the check hands the code over itself.
            let saved = KitchenServer.agree(code: code, status: status)
            return "4 full and 96 quick scans, \(status.ai.joined()), saved \(saved)"
        }
        await step("full scan of \(photos.count) photos") {
            UserDefaults.standard.set(KitchenServer.ScanKind.full.rawValue, forKey: KitchenServer.kindKey)
            UserDefaults.standard.set(4, forKey: KitchenServer.fullLeftKey)
            let found = try await ai.scanPhotos(photos)
            try expect(found.items.count == 3 && found.items.allSatisfy { $0.cropRect != nil }, "\(found.items.count) items")
            return found.items.map(\.name).joined(separator: ", ")
        }
        await step("quick scan of 1 photo") {
            try expect(KitchenServer.scanKind == .quick, "the next scan is not a quick one")
            let found = try await ai.scanGroceries(jpeg: photos.first)
            try expect(found.items.count == 3, "\(found.items.count) items")
            return "\(found.items.count) items"
        }
        await step("Sous") {
            var talker = client
            talker.job = "chat"
            let snapshot = SousSnapshot(household: household, inventory: inventory, pantryNames: ["milk", "eggs", "spinach"],
                                        planLines: [], listLines: [], now: Date())
            let answer = try await SousBrain.reply(history: [SousTurn(isUser: true, text: "What can I make tonight?")],
                                                   snapshot: snapshot, client: .claude(talker))
            try expect(!answer.reply.isEmpty, "empty")
            return answer.reply
        }
        await step("chat, streamed") {
            var text = ""
            for try await piece in ai.chatStream(history: [ChatMessage(role: .user, text: "Dinner?")], inventory: inventory,
                                                 household: household) { text += piece }
            try expect(!text.isEmpty, "empty")
            return text
        }
        await step("dinner ideas") {
            let ideas = try await ai.suggestRecipes(inventory: inventory, household: household,
                                                    request: RecipeRequest(mealType: .dinner, preferences: "", prioritizeExpiring: false))
            try expect(!ideas.isEmpty, "none")
            return "\(ideas.count)"
        }
        await step("food types") {
            let options = try await ai.itemOptions(for: "cheese", shopping: ShoppingPrefs())
            try expect(!options.varieties.isEmpty, "none")
            return "\(options.varieties.count)"
        }
        await step("store prices") {
            let report = try await ai.lookUpPrices([PriceLookupItem(name: "eggs")], shopping: ShoppingPrefs())
            return "\(report.quotes.filter(\.found).count) found"
        }
        await step("a note") {
            try expect(await KitchenServer.sendNote(.missing, "A check from the app", code: code), "did not arrive")
            return "arrived"
        }
        await step("scans left") {
            guard case .valid(let status) = await KitchenServer.check(code) else { throw Unexpected(what: "not valid") }
            try expect(status.fullScansLeft == 3 && status.quickScansLeft == 95, "\(status)")
            return "3 full and 95 quick"
        }
        lines.append("done")
        if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            try? FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
            try? lines.joined(separator: "\n").write(to: caches.appendingPathComponent("kb-live-check.txt"), atomically: true, encoding: .utf8)
        }
    }

    /// The sample fridge cut into three shelf photos, at the size a phone sends.
    nonisolated private static func photos() -> [Data] {
        guard let picture = UIImage(named: "scan-sample-fridge")?.cgImage else { return [] }
        let height = CGFloat(picture.height), width = CGFloat(picture.width)
        return [0.0, 0.3, 0.55].compactMap { top in
            let band = CGRect(x: 0, y: height * top, width: width, height: height * 0.45).integral
            guard let cut = picture.cropping(to: band) else { return nil }
            return ImagePrep.jpegForUpload(UIImage(cgImage: cut), maxDimension: CGFloat(ScanTiming.photoPixels))
        }
    }
}
#endif
