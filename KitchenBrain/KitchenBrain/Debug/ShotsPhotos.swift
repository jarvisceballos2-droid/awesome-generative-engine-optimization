// ShotsPhotos.swift
// Kitchen Brain: "photos-1", "photos-2"… put every web photo on contact sheets (120 a sheet, numbered as in
// WebPhotos.json), so a wrong or broken picture is seen before a build goes out. Also "tester-code", "tester-agree"
// "tester-settings", "tester-tell-us", "tester-scan", "live-check" (LiveCheck.swift) and "photo-credits". DEBUG only.

#if DEBUG
import SwiftUI

extension ShotHarness {
    @MainActor static func shotPhotos(_ name: String) -> AnyView? {
        switch name {
        case "tester-code":
            return AnyView(TesterStartView(shotCode: "", status: nil).pilotRoot())
        case "tester-agree":
            return AnyView(TesterStartView(shotCode: "kb-test", status: .init(percentUsed: 0, instacart: false, ai: ["Anthropic"])).pilotRoot())
        case "tester-settings":
            testerNumbers()
            return AnyView(ScrollView { SettingsTesterSection(shotActive: true).padding(.top, 60) }
                .background(PilotColor.canvas.ignoresSafeArea()).pilotRoot())
        case "tester-tell-us":
            return AnyView(TellUsView(kind: .wrong, text: "It said we had milk, but that was the oat creamer.").pilotRoot())
        case "tester-scan":
            testerNumbers()
            ShotData.useSampleHousehold()
            return AnyView(ScanGroceriesView(shot: .photos).environment(PilotRouter()).modelContainer(ShotData.container()))
        case "live-check":
            return AnyView(LiveCheckView())
        case "photo-credits":
            return AnyView(PhotoCreditsView().pilotRoot())
        default:
            break
        }
        guard name.hasPrefix("photos-"), let page = Int(name.dropFirst(7)), page > 0 else { return nil }
        let ids = WebPhotos.all.compactMap { Int($0.id) }.sorted()
        return AnyView(PhotoSheet(ids: Array(ids.dropFirst((page - 1) * 120).prefix(120))))
    }
}

/// A tester who agreed, with one full scan used.
private func testerNumbers() {
    let defaults = UserDefaults.standard
    defaults.set(["Anthropic"], forKey: "tester.agreedTo")
    defaults.set(true, forKey: "tester.asked")
    defaults.set(true, forKey: "tester.notes")
    defaults.set(3, forKey: KitchenServer.fullLeftKey)
    defaults.set(96, forKey: KitchenServer.quickLeftKey)
    defaults.set(8, forKey: "tester.percentUsed")
}

private struct PhotoSheet: View {
    let ids: [Int]

    var body: some View {
        VStack(spacing: 1) {
            ForEach(0..<15, id: \.self) { row in
                HStack(spacing: 1) {
                    ForEach(0..<8, id: \.self) { column in cell(row * 8 + column) }
                }
            }
        }
        .background(Color.black)
        .ignoresSafeArea()
    }

    @ViewBuilder private func cell(_ index: Int) -> some View {
        if index < ids.count {
            Color.gray
                .overlay { DishPhotoFill(source: .asset("web:\(ids[index])")) }
                .clipped()
                .overlay(alignment: .bottomTrailing) {
                    Text(verbatim: "\(ids[index])").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                        .padding(1).background(Color.black)
                }
        } else {
            Color.black
        }
    }
}
#endif
