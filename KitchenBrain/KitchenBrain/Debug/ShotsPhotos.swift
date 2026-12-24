// ShotsPhotos.swift
// Kitchen Brain: "photos-1", "photos-2"… put every web photo on contact sheets (120 a sheet, numbered as in
// WebPhotos.json), so a wrong or broken picture is seen before a build goes out. Also "tester-code", "tester-agree"
// and "photo-credits". DEBUG only.

#if DEBUG
import SwiftUI

extension ShotHarness {
    @MainActor static func shotPhotos(_ name: String) -> AnyView? {
        switch name {
        case "tester-code":
            return AnyView(TesterStartView(shotCode: "", status: nil).pilotRoot())
        case "tester-agree":
            return AnyView(TesterStartView(shotCode: "kb-test", status: .init(percentUsed: 0, instacart: false, ai: ["Anthropic"])).pilotRoot())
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
