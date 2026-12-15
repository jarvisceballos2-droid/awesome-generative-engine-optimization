// TonightMedia.swift
// Kitchen Brain, direction "Pilot": the pictures the Tonight home shows (screens.md 3.2, 3.6, 3.7). Package V1.
// The bundled dish photos are loaded off the main thread by V0a's DishPhotoLoader (DishMediaView then scales them
// to their frame, also off the main thread). The kitchen's item crops are read and decoded off the main thread here.
// Both are kept for the life of the tab; views read them from `TonightImages` and draw something else until a picture
// is there.

import Foundation
import Observation
import SwiftUI
import UIKit

/// Which dishes have a bundled photo (3.6 DECISION: exact titles only), and the off-main crop decoder.
enum TonightPhotos {
    /// The photo asset for a dish, for an exact cookbook title only (`DishPhotos`, KB-24); nil means the dish is drawn
    /// as its tile.
    static func asset(for title: String) -> String? {
        DishPhotos.asset(for: title.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// A kitchen crop (`PantryItem.photoFileName`) decoded with ImageIO at `maxPixel` on its long edge.
    /// Off the main thread only: it reads the file.
    static func decodeCrop(_ fileName: String, maxPixel: CGFloat) -> UIImage? {
        let url = ItemPhotoStore.shared.url(for: fileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return ImagePrep.thumbnail(data, maxPixel: maxPixel)
    }
}

/// One kitchen crop a view wants: the 28 pt ingredient thumbs use 84 px, the 64 pt fridge crop 192 px (3.2, 3.6),
/// Ask's 353 x 120 pt use-up card 1080 px (4.1).
struct TonightCropRequest: Hashable {
    let fileName: String
    let maxPixel: CGFloat

    static func thumb(_ fileName: String) -> TonightCropRequest { TonightCropRequest(fileName: fileName, maxPixel: 84) }
    static func fridge(_ fileName: String) -> TonightCropRequest { TonightCropRequest(fileName: fileName, maxPixel: 192) }
    static func card(_ fileName: String) -> TonightCropRequest { TonightCropRequest(fileName: fileName, maxPixel: 1080) }
}

/// The loaded pictures. Main actor; every file read and decode runs in a detached task.
@MainActor
@Observable
final class TonightImages {
    /// Dish photos by asset name, loaded but not decoded (DishMediaView decodes them at their frame's size).
    private(set) var photos: [String: UIImage] = [:]
    /// Kitchen crops by `TonightCropRequest`.
    private(set) var crops: [TonightCropRequest: UIImage] = [:]
    /// Crops whose file could not be read or decoded: the view shows the item's own art for them, not a placeholder.
    private(set) var missingCrops: Set<TonightCropRequest> = []
    /// Loads already asked for (a missing file is not asked for again).
    @ObservationIgnored private var asked: Set<String> = []

    init() {}

    /// The dish's photo once it is loaded; nil for a dish without one, or before it arrives.
    func photo(for title: String) -> UIImage? {
        guard let name = TonightPhotos.asset(for: title) else { return nil }
        return photos[name]
    }

    /// True when the dish has a bundled photo that is not loaded yet.
    func photoPending(for title: String) -> Bool {
        guard let name = TonightPhotos.asset(for: title) else { return false }
        return photos[name] == nil
    }

    func crop(_ request: TonightCropRequest) -> UIImage? { crops[request] }

    /// True once the crop's file turned out to be missing or unreadable (it is not asked for again).
    func cropMissing(_ request: TonightCropRequest) -> Bool { missingCrops.contains(request) }

    /// What a crop's frame shows: the crop once decoded; while it is on its way, the plain surface picture, which the
    /// crop fades in over (DishMediaView); nil once the file turned out to be missing, so the item's own art shows
    /// (KitchenItemPicture, TonightItemThumb). Never the item's art first and the photo after: that swaps twice.
    func cropOrPlaceholder(_ request: TonightCropRequest) -> UIImage? {
        if let crop = crops[request] { return crop }
        return missingCrops.contains(request) ? nil : AskMedia.surface
    }

    /// Loads the bundled dish photos, once each. There are about a hundred, so the hero's goes ahead of the queue
    /// through `loadPhoto(for:)`.
    func loadPhotos() async {
        for name in DishPhotos.photoAssets.sorted() {
            await loadPhoto(named: name)
        }
    }

    /// Loads one dish's bundled photo now, if it has one and it was not asked for yet (Tonight's hero, 3.6).
    func loadPhoto(for title: String) async {
        guard let name = TonightPhotos.asset(for: title) else { return }
        await loadPhoto(named: name)
    }

    private func loadPhoto(named name: String) async {
        guard photos[name] == nil, !asked.contains("photo:" + name) else { return }
        asked.insert("photo:" + name)
        if let image = await DishPhotoLoader.image(named: name) {
            photos[name] = image
        }
    }

    /// Decodes the crops not in memory yet, one after another, in the order asked.
    func loadCrops(_ wanted: [TonightCropRequest]) async {
        for request in wanted where crops[request] == nil {
            let key = "crop:\(request.fileName)@\(Int(request.maxPixel))"
            guard !asked.contains(key) else { continue }
            asked.insert(key)
            let fileName = request.fileName
            let maxPixel = request.maxPixel
            let decoded = await Task.detached(priority: .userInitiated) { () -> TonightDecoded in
                TonightDecoded(image: TonightPhotos.decodeCrop(fileName, maxPixel: maxPixel))
            }.value
            if Task.isCancelled {
                asked.remove(key)           // asked again the next time the crop is wanted
                return
            }
            if let image = decoded.image {
                crops[request] = image
            } else {
                missingCrops.insert(request)
            }
        }
    }
}

/// Carries a decoded UIImage out of its detached task.
private struct TonightDecoded: @unchecked Sendable {
    let image: UIImage?
}
