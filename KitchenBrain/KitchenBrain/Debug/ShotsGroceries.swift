// ShotsGroceries.swift
// Kitchen Brain, "Sous" round, package groceries-ai: screenshot shots. DEBUG only. ShotHarness asks `shotGroceries`
// for each name; it draws these four and returns nil for any other.
//
//     "groceries-delivery"      the Groceries tab with "Get it delivered" open over it, no Instacart key: the key
//                               reads "Copy list & open Instacart" with the honest note under it
//     "groceries-delivery-key"  the same with a key saved: "Send to Instacart"
//     "settings-delivery"       Settings opened at Delivery, no key
//     "settings-ai-models"      Settings opened at the AI block's model rows, Claude answering with the demo key:
//                               "Photos" on Best and "Chat with Sous" on Balanced
//
// No network, Keychain, AI or sound: the key states are given to the screens' DEBUG inits, the list is fixed, and
// nothing is sent. The sheet is presented 0.3 s after the tab appears, as the "cooked" shot does.

#if DEBUG
import SwiftData
import SwiftUI

extension ShotHarness {
    @MainActor static func shotGroceries(_ name: String) -> AnyView? {
        switch name {
        case "groceries-delivery", "groceries-delivery-key":
            ShotData.useSampleHousehold()
            return AnyView(
                GroceriesDeliveryShot(hasKey: name == "groceries-delivery-key")
                    .modelContainer(ShotData.container())
            )
        case "settings-delivery":
            ShotData.useSampleHousehold()
            return AnyView(
                SettingsView(shotKeys: .noKeys, startAt: .delivery, deliveryKey: false)
                    .modelContainer(ShotData.container())
                    .overlay(alignment: .top) { v6StatusBarGround }
            )
        case "settings-ai-models":
            ShotData.useSampleHousehold()
            UserDefaults.standard.set(ClaudeModel.opus.rawValue, forKey: "ai.scanModel")
            UserDefaults.standard.set(ClaudeModel.sonnet.rawValue, forKey: "ai.chatModel")
            let keys = SettingsKeyState(selected: .claude, gemini: .missing, claude: .demo)
            return AnyView(
                SettingsView(shotKeys: keys, startAt: .aiModels)
                    .modelContainer(ShotData.container())
                    .overlay(alignment: .top) { v6StatusBarGround }
            )
        default:
            return nil
        }
    }

    /// A short, ordinary week's list, as the sheet counts and shares it.
    static let groceriesShotLines: [DeliveryLine] = [
        DeliveryLine(name: "Chicken thighs", quantity: 2, unit: "lb"),
        DeliveryLine(name: "Greek yogurt", quantity: 1, unit: ""),
        DeliveryLine(name: "Olive oil", quantity: 1, unit: "bottle"),
        DeliveryLine(name: "Bananas", quantity: 6, unit: ""),
        DeliveryLine(name: "Coffee", quantity: 1, unit: "bag"),
        DeliveryLine(name: "Tortillas", quantity: 1, unit: "package"),
        DeliveryLine(name: "Shredded cheddar", quantity: 8, unit: "oz"),
    ]
}

/// The Groceries tab in the root's frame (the router and the tab bar), with "Get it delivered" presented over it.
private struct GroceriesDeliveryShot: View {
    let hasKey: Bool
    @State private var tab: AppTab = .groceries
    @State private var router = PilotRouter()
    @State private var showsSheet = false

    var body: some View {
        GroceriesView()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !router.hidesTabBar {
                    PilotTabBar(selection: $tab)
                }
            }
            .environment(router)
            .pilotRoot()
            .sheet(isPresented: $showsSheet) {
                DeliverySheet(lines: ShotHarness.groceriesShotLines,
                              shareText: DeliveryService.clipboardText(ShotHarness.groceriesShotLines),
                              shotHasKey: hasKey)
            }
            .task {
                try? await Task.sleep(for: .milliseconds(300))
                showsSheet = true
            }
    }
}
#endif
