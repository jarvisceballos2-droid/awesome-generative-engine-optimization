// ShotsV2.swift
// Kitchen Brain, direction "Pilot": package V2's screenshot shots (wave-2 plan, "Screenshot shots"; screens spec 14.2).
// DEBUG only. The integrator makes ShotHarness.view(for:) try `shotV2` first.
//
//     "kitchen"        07-kitchen.png: the sample kitchen as a fridge scan at 4:12 PM left it: the strip, "Use the kale
//                      today." with "It goes in tonight's stew." (tonight's pick is ShotData's stew), the fridge
//                      items' crops and the cupboard's tiles, with the tab bar
//     "kitchen-empty"  x4-kitchen-empty.png: nothing in the kitchen, with the tab bar
//     "item"           10-item: the item editor on the kale, as its sheet over "kitchen"
//     "scan"           the result list after "Try the sample fridge" (DemoKitchenAI.sampleScan); no camera
//     "scan-key"       x3b-scan-key: no AI key, over the sample photo
//     "scan-found"     x3c-scan-found: the boxes, the crops and "Add 12 to Kitchen"
//     "scan-failed"    x3d-scan-failed: the AI failed (offline)
//     "camera-off"     x3e-camera-off: camera access is off
//     "chat"           10b-chat: a short finished conversation (ChatSession.shot()), as its sheet
//
// Each calls ShotData.useSampleHousehold() first and shows its screen on ShotData.container(). No network, AI,
// Keychain, permission prompt or sound: the scan states are ScanSession's DEBUG shots, the chat is a session filled
// in advance, and Kitchen never starts the camera. The kitchen's crops are cut once per launch, off the main thread,
// from the bundled sample fridge photo by the scan's own ItemCropper with ScanSession's sample boxes, and written to
// ItemPhotoStore under fixed names, so Kitchen reads them exactly as it reads a real scan's (KitchenCrops). The sheets
// in "item" and "chat" are presented once the screen below them is up; everything settles inside the harness's 3.5 s.

#if DEBUG
import Foundation
import SwiftData
import SwiftUI
import UIKit

extension ShotHarness {
    @MainActor static func shotV2(_ name: String) -> AnyView? {
        switch name {
        case "kitchen":
            return AnyView(v2Kitchen(.kitchen))
        case "kitchen-empty":
            return AnyView(v2Kitchen(.empty))
        case "item":
            return AnyView(v2Kitchen(.item))
        case "scan":
            return AnyView(v2Scan(.sample))
        case "scan-key":
            return AnyView(v2Scan(.needsKey))
        case "scan-found":
            return AnyView(v2Scan(.found))
        case "scan-failed":
            return AnyView(v2Scan(.failed))
        case "camera-off":
            return AnyView(v2Scan(.cameraOff))
        case "chat":
            ShotData.useSampleHousehold()
            return AnyView(
                V2ChatShot(session: V2ShotCache.chat())
                    .modelContainer(ShotData.container())
            )
        default:
            return nil
        }
    }

    /// Kitchen in the root's frame. x4 first empties ShotData's in-memory kitchen.
    @MainActor private static func v2Kitchen(_ moment: V2KitchenMoment) -> some View {
        ShotData.useSampleHousehold()
        let container = ShotData.container()
        if moment == .empty {
            V2ShotCache.emptyKitchen(container.mainContext)
        }
        return V2KitchenShot(moment: moment, router: V2ShotCache.router(moment))
            .modelContainer(container)
    }

    /// The scan cover in one of ScanSession's DEBUG states, as ContentView's full-screen cover shows it.
    @MainActor private static func v2Scan(_ shot: ScanSession.Shot) -> some View {
        ShotData.useSampleHousehold()
        return ScanGroceriesView(shot: shot)
            .modelContainer(ShotData.container())
    }
}

/// The kitchen shots.
private enum V2KitchenMoment {
    /// 07.
    case kitchen
    /// x4.
    case empty
    /// 07 with the item editor on the kale.
    case item
}

/// Kitchen as ContentView holds it (1.4): the router in the environment and the tab bar in the bottom inset. For 07
/// and the editor, the scan's crops and photo are made first (`V2ShotScan`); the editor then opens on the kale.
private struct V2KitchenShot: View {
    let moment: V2KitchenMoment
    @State private var router: PilotRouter
    @State private var tab: AppTab = .kitchen
    @State private var scan: LastScanPhoto?
    @State private var editing: PantryItem?

    init(moment: V2KitchenMoment, router: PilotRouter) {
        self.moment = moment
        _router = State(initialValue: router)
    }

    var body: some View {
        KitchenView(shotScan: scan)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                PilotTabBar(selection: $tab)
            }
            .environment(router)
            .pilotRoot()
            .sheet(item: $editing) { item in
                PantryItemEditor(item: item)
                    .modelContainer(ShotData.container())
            }
            .task { await prepare() }
    }

    private func prepare() async {
        guard moment != .empty else { return }
        let made = await V2ShotScan.made()
        let context = ShotData.container().mainContext
        V2ShotScan.attach(made.files, in: context)
        scan = made.strip
        if moment == .item {
            let items = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
            editing = items.first { $0.name == V2ShotScan.editorItem }
        }
    }
}

/// The chat sheet (4.3) as Ask presents it, once the screen below it is up.
private struct V2ChatShot: View {
    let session: ChatSession
    @State private var showsChat = false

    var body: some View {
        PilotColor.canvas
            .ignoresSafeArea()
            .sheet(isPresented: $showsChat) {
                ChatView(session: session)
                    .modelContainer(ShotData.container())
            }
            .task { await present() }
            .pilotRoot()
    }

    private func present() async {
        try? await Task.sleep(nanoseconds: 300_000_000)
        guard !Task.isCancelled else { return }
        showsChat = true
    }
}

/// What a fridge scan of the bundled sample photo would have left in the kitchen: each fridge item's crop, written to
/// ItemPhotoStore under a fixed name, and the photo for Kitchen's strip, scanned today at 4:12 PM. Made once per
/// launch, off the main thread, from the photo's 1600 px upload (as the scan sends it) by the scan's own ItemCropper.
private enum V2ShotScan {
    struct Made: @unchecked Sendable {
        /// Item name to its photo file.
        let files: [String: String]
        let strip: LastScanPhoto?
    }

    /// The item the editor shot opens.
    static let editorItem = "Kale"

    /// The sample kitchen's fridge items and their boxes in the sample photo, [ymin, xmin, ymax, xmax] of 1000:
    /// ScanSession's "scan-found" boxes, under the sample kitchen's names. The kale's is the box around its head that
    /// 07's "Use the kale today" tile shows; its "scan-found" box, [771, 77, 929, 392], takes in the drawer's rim.
    private static let cuts: [(name: String, file: String, box: [Double])] = [
        ("Kale", "shot-v2-kale.jpg", [809, 170, 909, 323]),
        ("Strawberries", "shot-v2-strawberries.jpg", [246, 231, 346, 557]),
        ("Salmon fillets", "shot-v2-salmon-fillets.jpg", [388, 160, 480, 470]),
        ("Eggs", "shot-v2-eggs.jpg", [642, 226, 729, 552]),
        ("Milk", "shot-v2-milk.jpg", [510, 568, 738, 745]),
        ("Bell peppers", "shot-v2-bell-peppers.jpg", [96, 71, 207, 469]),
        ("Cucumbers", "shot-v2-cucumbers.jpg", [154, 480, 210, 751]),
        ("Romaine", "shot-v2-romaine.jpg", [771, 419, 942, 729]),
    ]

    @MainActor static func made() async -> Made {
        if let made = V2ShotCache.scan { return made }
        let calendar = Calendar.current
        let scannedAt = calendar.date(bySettingHour: 16, minute: 12, second: 0, of: Date()) ?? Date()
        let made = await Task.detached(priority: .userInitiated) { () -> Made in
            cut(scannedAt: scannedAt)
        }.value
        V2ShotCache.scan = made
        return made
    }

    /// Gives each sample row its crop's file name, in one save.
    @MainActor static func attach(_ files: [String: String], in context: ModelContext) {
        guard !files.isEmpty, let items = try? context.fetch(FetchDescriptor<PantryItem>()) else { return }
        var changed = false
        for item in items {
            guard let file = files[item.name], item.photoFileName != file else { continue }
            item.photoFileName = file
            changed = true
        }
        if changed {
            try? context.save()
        }
    }

    /// File I/O and image work: off the main thread only.
    private static func cut(scannedAt: Date) -> Made {
        guard let photo = UIImage(named: "scan-sample-fridge"),
              let jpeg = ImagePrep.jpegForUpload(photo, maxDimension: 1600) else {
            return Made(files: [:], strip: nil)
        }
        let items = cuts.map { cut in
            ScannedItem(name: cut.name, quantity: 1, unit: "", category: "", location: "fridge", shelfLifeDays: 3,
                        box: cut.box)
        }
        let crops = ItemCropper.crops(fromJPEG: jpeg, items: items)
        let store = ItemPhotoStore.shared
        try? FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        var files: [String: String] = [:]
        for (item, cut) in zip(items, cuts) {
            guard let data = crops[item.id] else { continue }
            do {
                try data.write(to: store.url(for: cut.file), options: .atomic)
                files[cut.name] = cut.file
            } catch {
                continue
            }
        }
        let strip = ImagePrep.thumbnail(jpeg, maxPixel: KitchenStrip.pixels)
            .map { LastScanPhoto(image: $0, scannedAt: scannedAt) }
        return Made(files: files, strip: strip)
    }
}

/// What this launch has made, so a body may ask again.
@MainActor private enum V2ShotCache {
    static var scan: V2ShotScan.Made?
    private static var emptied = false
    private static var routers: [V2KitchenMoment: PilotRouter] = [:]
    private static var chatSession: ChatSession?

    /// On the Kitchen tab, with tonight's pick (ShotData's stew) for the use-first line; none for x4.
    static func router(_ moment: V2KitchenMoment) -> PilotRouter {
        if let made = routers[moment] { return made }
        let router = PilotRouter()
        router.tab = .kitchen
        if moment != .empty {
            router.tonightPick = ShotData.dishes(1).first
        }
        routers[moment] = router
        return router
    }

    /// Every item out of ShotData's in-memory kitchen, in one save.
    static func emptyKitchen(_ context: ModelContext) {
        guard !emptied else { return }
        emptied = true
        let items = (try? context.fetch(FetchDescriptor<PantryItem>())) ?? []
        for item in items {
            context.delete(item)
        }
        try? context.save()
    }

    static func chat() -> ChatSession {
        if let made = chatSession { return made }
        let made = ChatSession.shot()
        chatSession = made
        return made
    }
}
#endif
