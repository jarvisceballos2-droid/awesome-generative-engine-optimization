// ShotsSous.swift
// Kitchen Brain: the Sous screens' screenshot shots ("Sous" round, plan section (c)). DEBUG only.
// ShotHarness.view(for:) asks `shotSous` for each name; it draws these four and returns nil for others.
//
//     "sous"         the Sous home, fresh: "Hi Elena. What are we cooking?", six prompt tiles, the input, the tab bar
//     "sous-chat"    a conversation: "What can I make tonight?" with three dish cards (photos) and follow-ups, then
//                    "Add milk and eggs to my list" with its receipt
//     "sous-typing"  one question with the thinking dots
//     "sous-sheet"   Sous as a sheet over the recipe screen
//
// Each uses the sample household (ShotData.useSampleHousehold) and ShotData's in-memory store. The conversations are
// fixed data: no network, AI, Keychain or file is touched.

#if DEBUG
import Foundation
import SwiftData
import SwiftUI

extension ShotHarness {
    @MainActor static func shotSous(_ name: String) -> AnyView? {
        switch name {
        case "sous":
            ShotData.useSampleHousehold()
            return AnyView(SousTabShot(session: SousSession.shot([])).modelContainer(ShotData.container()))
        case "sous-chat":
            ShotData.useSampleHousehold()
            return AnyView(SousTabShot(session: SousSession.shot(SousShotData.chat)).modelContainer(ShotData.container()))
        case "sous-typing":
            ShotData.useSampleHousehold()
            let asked = [SousMessage(role: .user, text: "Something new for Friday")]
            return AnyView(SousTabShot(session: SousSession.shot(asked, thinking: true))
                .modelContainer(ShotData.container()))
        case "sous-sheet":
            ShotData.useSampleHousehold()
            guard let dish = ShotData.dishes(1).first else { return nil }
            return AnyView(SousSheetShot(dish: dish).modelContainer(ShotData.container()))
        default:
            return nil
        }
    }
}

private enum SousShotData {
    static var chat: [SousMessage] {
        [
            SousMessage(role: .user, text: "What can I make tonight?"),
            SousMessage(role: .sous,
                        text: "Here are three that work for everyone tonight. The tacos use most of what you have, and they’re meat-free, so Lucy is all set.",
                        dishes: ["Black bean & pepper tacos", "Beef & broccoli", "Chicken parmesan"],
                        suggestions: []),
            SousMessage(role: .user, text: "Add milk and eggs to my list"),
            SousMessage(role: .sous,
                        text: "Done. Milk and eggs are on your list.",
                        receipts: [SousReceipt(text: SousText.added(["milk", "eggs"]))],
                        suggestions: ["Plan tacos for tonight", "Start a family vote", "Get it delivered"]),
        ]
    }
}

/// The Sous tab in the root's frame: the router in the environment and the tab bar in the bottom inset.
private struct SousTabShot: View {
    let session: SousSession
    @State private var tab: AppTab = .sous
    @State private var router = PilotRouter()

    var body: some View {
        SousHomeView(session: session)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                PilotTabBar(selection: $tab)
            }
            .environment(router)
            .pilotRoot()
    }
}

/// The recipe screen with Sous presented over it, as its "Ask Sous" button does.
private struct SousSheetShot: View {
    let dish: RecipeDraft
    @State private var showsSheet = false
    @State private var router = PilotRouter()

    var body: some View {
        RecipeDetailView(draft: dish, saved: nil)
            .sheet(isPresented: $showsSheet) {
                SousChatView(startPrompt: nil, session: SousSession.shot([
                    SousMessage(role: .user, text: "Help me with \(dish.title)"),
                    SousMessage(role: .sous,
                                text: "Happy to. Take the onions slow so they turn sweet, then let it simmer until it’s thick enough to coat a spoon.",
                                suggestions: ["What can I swap for kale?", "Make it milder for Lucy"]),
                ]))
            }
            .environment(router)
            .task {
                try? await Task.sleep(for: .milliseconds(300))
                showsSheet = true
            }
    }
}
#endif
