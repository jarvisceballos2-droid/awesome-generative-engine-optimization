// ShotsV1.swift
// Kitchen Brain, direction "Pilot": package V1's screenshot shots (wave-2 plan, "Screenshot shots"; screens.md 3, 4).
// DEBUG only. The integrator makes ShotHarness.view(for:) try `shotV1` first.
//
//     "home"        05-home.png: Spinach & chickpea stew, a cookbook dish with a photo, the kale crop among its
//                   ingredients, then the rail (Mediterranean grain bowls, Kaddo bourani, ...), with the tab bar
//     "home-plain"  05c-home-plain.png: Shakshuka, a dish without a photo: its tile hero with "From your fridge" and
//                   the eggs crop, the eggs and bell pepper crops among its ingredients, with the tab bar
//     "ask"         05b-ask.png: Ask over the "home" state at 17:15 (so "Ready by 6:00"), its cards with their
//                   counts, first answers and the kale card's crop; no tab bar (Ask hides it)
//     "search"      x6-search (states/x6-search.png): Ask over the "home" state with "pumpkin" typed in the field
//                   and the cookbook's answers, searched as typed words (4.2); no keyboard, no tab bar
//
// Fixed sample data only: the sample household (ShotData.useSampleHousehold), the sample kitchen in ShotData's
// in-memory store, ShotData's cookbook dishes, and Tonight in a fixed state (`TonightView(selection:fixed:)`), which
// never calls the planner. No network, AI, Keychain, permission prompt or sound. The kitchen crops a scan would have
// saved are cut here, once per launch, from the bundled sample fridge photo and written to ItemPhotoStore under fixed
// names. The home settles within the harness's 3.5 s: the cookbook is already loaded (ShotData.dishes), the cards'
// facts take one detached pass, and the pictures load off the main thread.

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
            return AnyView(v1Tonight(order: [0, 3, 4, 1, 2, 5, 6, 7], opensAsk: false))
        case "home-plain":
            // Shakshuka first (05c's tile hero), then 05c's rail: the stew, the rest.
            return AnyView(v1Tonight(order: [5, 0, 3, 4, 1, 2, 6, 7], opensAsk: false))
        case "ask":
            return AnyView(v1Tonight(order: [0, 3, 4, 1, 2, 5, 6, 7], opensAsk: true))
        case "search":
            return AnyView(v1Tonight(order: [0, 3, 4, 1, 2, 5, 6, 7], opensAsk: true, askText: "pumpkin"))
        default:
            return nil
        }
    }

    /// Tonight on ShotData's dishes in `order` (indices into `ShotData.dishes(8)`), Ask open over it for "ask", with
    /// `askText` typed in its field for "search".
    @MainActor private static func v1Tonight(order: [Int], opensAsk: Bool, askText: String? = nil) -> some View {
        ShotData.useSampleHousehold()
        let container = ShotData.container()
        v1Crops(in: container.mainContext)
        let dishes = ShotData.dishes(8)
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

/// Tonight in the root's frame: the router in the environment and, while Ask is closed, the tab bar in the bottom
/// inset, as ContentView holds them (screens.md 1.4).
private struct V1TonightShot: View {
    let state: TonightFixedState
    @State private var tab: AppTab = .tonight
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
