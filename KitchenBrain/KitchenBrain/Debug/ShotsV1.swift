// ShotsV1.swift
// Kitchen Brain, direction "Pilot": package V1's screenshot shots (wave-2 plan, "Screenshot shots"; screens.md 3, 4).
// DEBUG only. The integrator makes ShotHarness.view(for:) try `shotV1` first.
//
//     "home"        05-home.png: Spinach & chickpea stew, a cookbook dish with a photo, the kale crop among its
//                   ingredients, then the rail (Mediterranean grain bowls, Kaddo bourani, ...), with the tab bar.
//                   The kitchen also has the stew's spices, bread and vinegar, so one thing is left to buy, as in 05
//                   ("7 of 8 in your kitchen", "+ Add garlic to list": the cookbook's stew has garlic, not 05's lemon)
//     "home-plain"  05c-home-plain.png: Shakshuka, a dish without a photo: its tile hero with "From your fridge" and
//                   the eggs crop, the eggs and bell pepper crops among its ingredients, with the tab bar. The kitchen
//                   also has the rest of Shakshuka, so nothing is left to buy, as in 05c ("All 10 in your kitchen")
//     "ask"         05b-ask.png: Ask over the "home" state at 17:15 (so "Ready by 6:00"), its cards with their
//                   counts, first answers and the kale card's crop; no tab bar (Ask hides it)
//     "search"      x6-search (states/x6-search.png): Ask over the "home" state with "pumpkin" typed in the field
//                   and the cookbook's answers, searched as typed words (4.2); no keyboard, no tab bar
//
// Fixed sample data only: the sample household (ShotData.useSampleHousehold), the sample kitchen in ShotData's
// in-memory store (plus the home shots' own rows, `V1ShotKitchen`), ShotData's cookbook dishes, and Tonight in a fixed
// state (`TonightView(selection:fixed:)`), which never calls the planner. No network, AI, Keychain, permission prompt
// or sound. The kitchen crops a scan would have saved are cut here, once per launch, from the bundled sample fridge
// photo and written to ItemPhotoStore under fixed names. The home settles within the harness's 3.5 s: the cookbook is
// already loaded (ShotData.dishes), the cards' facts take one detached pass, and the pictures load off the main thread.

#if DEBUG
import Foundation
import SwiftData
import SwiftUI
import UIKit

extension ShotHarness {
    @MainActor static func shotV1(_ name: String) -> AnyView? {
        switch name {
        case "home":
            // Stew first (05's hero), then 05's rail: grain bowls, Kaddo bourani, the rest.
            return AnyView(v1Tonight(order: [0, 3, 4, 1, 2, 5, 6, 7], opensAsk: false, stock: V1ShotKitchen.stew))
        case "home-plain":
            // A cookbook dish with no photo first (05c's sticker hero, "From your fridge" with the crop when it uses
            // the kale, eggs or peppers), then 05c's rail: the stew, the rest.
            return AnyView(v1Tonight(order: [5, 0, 3, 4, 1, 2, 6, 7], opensAsk: false, stock: V1ShotKitchen.shakshuka,
                                     plainFirst: true))
        case "ask":
            return AnyView(v1Tonight(order: [0, 3, 4, 1, 2, 5, 6, 7], opensAsk: true))
        case "search":
            return AnyView(v1Tonight(order: [0, 3, 4, 1, 2, 5, 6, 7], opensAsk: true, askText: "pumpkin"))
        default:
            return nil
        }
    }

    /// Tonight on ShotData's dishes in `order` (indices into `ShotData.dishes(8)`), Ask open over it for "ask", with
    /// `askText` typed in its field for "search". `stock` joins the sample kitchen first: ShotData drafts its dishes
    /// against the kitchen the first time they are asked for.
    @MainActor private static func v1Tonight(order: [Int], opensAsk: Bool, askText: String? = nil,
                                             stock: [V1ShotItem] = [], plainFirst: Bool = false) -> some View {
        ShotData.useSampleHousehold()
        let container = ShotData.container()
        v1Crops(in: container.mainContext)
        v1Stock(stock, in: container.mainContext)
        var order = order
        let dishes = ShotData.dishes(plainFirst ? 40 : 8)
        if plainFirst {
            let plain = dishes.indices.filter { TonightPhotos.asset(for: dishes[$0].title) == nil }
            let cropped = plain.first { i in
                dishes[i].ingredients.contains { ing in
                    let n = ing.name.lowercased()
                    return n.contains("kale") || n.contains("egg") || n.contains("bell pepper")
                }
            }
            if let first = cropped ?? plain.first {
                order = [first] + order.filter { $0 != first }
            }
        }
        let ideas = order.compactMap { dishes.indices.contains($0) ? dishes[$0] : nil }
        let state = TonightFixedState(ideas: ideas, opensAsk: opensAsk, askText: askText,
                                      now: opensAsk ? v1Clock() : nil)
        return V1TonightShot(state: state)
            .modelContainer(container)
    }

    /// Today at 17:15: with the sample household's default 45 weeknight minutes, "Ready by 6:00" and "45 minutes or
    /// less" (4.1).
    @MainActor private static func v1Clock() -> Date {
        Calendar.current.date(bySettingHour: 17, minute: 15, second: 0, of: Date()) ?? Date()
    }

    /// Gives Kale, Eggs and Bell peppers the crops a fridge scan would have saved: rectangles of the bundled sample
    /// fridge photo (1931 x 2560 px), written as JPEG files with fixed names. Once per launch.
    @MainActor private static func v1Crops(in context: ModelContext) {
        guard !V1ShotCrops.made else { return }
        V1ShotCrops.made = true
        guard let photo = UIImage(named: "scan-sample-fridge")?.cgImage else { return }
        let scaleX = CGFloat(photo.width) / 1931
        let scaleY = CGFloat(photo.height) / 2560
        let store = ItemPhotoStore.shared
        try? FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let items = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
        for item in items {
            guard let cut = V1ShotCrops.rects.first(where: { $0.name == item.name }) else { continue }
            let rect = CGRect(x: cut.rect.minX * scaleX, y: cut.rect.minY * scaleY,
                              width: cut.rect.width * scaleX, height: cut.rect.height * scaleY)
            guard let cropped = photo.cropping(to: rect),
                  let jpeg = UIImage(cgImage: cropped).jpegData(compressionQuality: 0.9) else { continue }
            do {
                try jpeg.write(to: store.url(for: cut.fileName), options: .atomic)
                item.photoFileName = cut.fileName
            } catch {
                continue
            }
        }
        try? context.save()
    }

    /// Adds a shot's own kitchen rows (`V1ShotKitchen`) to the sample kitchen, once per launch, each only when no row
    /// has its name yet. No dates, so the use-first rows stay the sample's (the kale, the salmon, the strawberries).
    @MainActor private static func v1Stock(_ stock: [V1ShotItem], in context: ModelContext) {
        guard !stock.isEmpty, !V1ShotKitchen.stocked else { return }
        V1ShotKitchen.stocked = true
        let items = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
        let known = Set(items.map { $0.name.lowercased() })
        for row in stock where !known.contains(row.name.lowercased()) {
            context.insert(PantryItem(name: row.name, category: row.category))
        }
        try? context.save()
    }
}

/// The crops `v1Crops` cuts, in the sample fridge photo's pixels, and whether they are made this launch.
@MainActor private enum V1ShotCrops {
    static var made = false
    static let rects: [(name: String, fileName: String, rect: CGRect)] = [
        ("Kale", "shot-v1-kale.jpg", CGRect(x: 141, y: 1997, width: 614, height: 435)),
        ("Eggs", "shot-v1-eggs.jpg", CGRect(x: 435, y: 1574, width: 634, height: 320)),
        ("Bell peppers", "shot-v1-bell-peppers.jpg", CGRect(x: 134, y: 211, width: 768, height: 327)),
    ]
}

/// One kitchen row a shot adds.
private struct V1ShotItem {
    let name: String
    let category: FoodCategory
}

/// What the home shots add to the sample kitchen, so the hero's facts read as the stills' do (3.2): 05 has one thing
/// left to buy, 05c nothing. Names as a fridge scan would save them; the cookbook's matching (PantryMatch) does the
/// rest, as it does for any kitchen.
@MainActor private enum V1ShotKitchen {
    static var stocked = false

    /// "home": the cookbook's Spinach & chickpea stew, all but the garlic ("7 of 8 in your kitchen").
    static let stew: [V1ShotItem] = [
        V1ShotItem(name: "Crusty bread", category: .bakery),
        V1ShotItem(name: "Smoked paprika", category: .spices),
        V1ShotItem(name: "Ground cumin", category: .spices),
        V1ShotItem(name: "Red pepper flakes", category: .spices),
        V1ShotItem(name: "Sherry vinegar", category: .pantry),
    ]

    /// "home-plain": the rest of Shakshuka ("All 10 in your kitchen", "Nothing to buy").
    static let shakshuka: [V1ShotItem] = [
        V1ShotItem(name: "Yellow onions", category: .produce),
        V1ShotItem(name: "Garlic", category: .produce),
        V1ShotItem(name: "Ground cumin", category: .spices),
        V1ShotItem(name: "Sweet paprika", category: .spices),
        V1ShotItem(name: "Harissa", category: .spices),
        V1ShotItem(name: "Cilantro", category: .produce),
        V1ShotItem(name: "Crusty bread", category: .bakery),
    ]
}

/// Tonight in the root's frame: the router in the environment and, while Ask is closed, the tab bar in the bottom
/// inset, as ContentView holds them (screens.md 1.4).
private struct V1TonightShot: View {
    let state: TonightFixedState
    @State private var tab: AppTab = .recipes
    @State private var router = PilotRouter()

    var body: some View {
        TonightView(selection: $tab, fixed: state)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !router.hidesTabBar {
                    PilotTabBar(selection: $tab)
                }
            }
            .environment(router)
            .pilotRoot()
    }
}
#endif
