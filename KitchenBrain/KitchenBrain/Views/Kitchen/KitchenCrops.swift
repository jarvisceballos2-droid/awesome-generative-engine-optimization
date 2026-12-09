// KitchenCrops.swift
// Kitchen Brain, direction "Pilot": Kitchen's decoded item crops (screens spec 6.1 "Media"; spec (d8); PERF-08).
// Package V2.
//
// A crop file is read and decoded off the main thread with `ImagePrep.thumbnail(_:maxPixel:)`: 288 px for the use-first
// columns and the fridge rail, 120 px for the 44 pt past-date rows. Decoded crops are kept by file name and size
// (at most `capacity`), so Kitchen draws them at once when it comes back.

import Observation
import SwiftUI
import UIKit

/// A decoded crop, carried out of the detached read (`UIImage` is not Sendable; it is only used on the main actor).
struct KitchenCropImage: @unchecked Sendable {
    let image: UIImage?
}

@MainActor
@Observable
final class KitchenCrops {
    static let shared = KitchenCrops()

    /// Columns and the fridge rail (96 pt tall at 3x).
    static let largePixels = 288
    /// The past-date rows' 44 pt media (PERF-08: "Kitchen rows use `ImagePrep.thumbnail(_, maxPixel: 120)`").
    static let rowPixels = 120

    /// What an item's media shows.
    enum Look {
        /// The crop.
        case photo(UIImage)
        /// The crop is being read: the media's surface placeholder.
        case loading
        /// No photo, or one that cannot be read: the item's tile.
        case tile

        /// The picture for V0's kitchen items: the crop, else an empty image, which V0's `KitchenItemArt` draws as
        /// the item's tile.
        var crop: UIImage {
            if case let .photo(image) = self { return image }
            return UIImage()
        }

        var isLoading: Bool {
            if case .loading = self { return true }
            return false
        }
    }

    private struct Key: Hashable {
        let file: String
        let pixels: Int
    }

    private static let capacity = 160

    private var kept: [Key: UIImage] = [:]
    private var unreadable: Set<Key> = []
    @ObservationIgnored private var reading: Set<Key> = []
    /// Least recently asked for first, for dropping crops past `capacity`: a crop asked for again moves to the end,
    /// so the ones on screen go last. A dropped crop that is still on screen is asked for again (`KitchenCropRequest`).
    @ObservationIgnored private var order: [Key] = []

    /// The look for an item with this photo file (nil: none). It never reads a file; `load` does.
    func look(file: String?, pixels: Int) -> Look {
        guard let file, !file.isEmpty else { return .tile }
        let key = Key(file: file, pixels: pixels)
        if let image = kept[key] {
            return .photo(image)
        }
        return unreadable.contains(key) ? .tile : .loading
    }

    /// Reads and decodes the crop off the main thread, unless it is kept (then it only counts as used), being read or
    /// known to be unreadable. Call it from `.task(id: KitchenCropRequest(...))`, so a crop dropped from the cache
    /// while its item is on screen is read again.
    func load(file: String?, pixels: Int) async {
        guard let file, !file.isEmpty else { return }
        let key = Key(file: file, pixels: pixels)
        if kept[key] != nil {
            touch(key)
            return
        }
        guard !unreadable.contains(key), !reading.contains(key) else { return }
        reading.insert(key)
        let size = CGFloat(pixels)
        let decoded = await Task.detached(priority: .userInitiated) { () -> KitchenCropImage in
            let url = ItemPhotoStore.shared.url(for: file)
            guard let data = try? Data(contentsOf: url) else { return KitchenCropImage(image: nil) }
            return KitchenCropImage(image: ImagePrep.thumbnail(data, maxPixel: size))
        }.value
        reading.remove(key)
        if let image = decoded.image {
            keep(image, for: key)
        } else {
            unreadable.insert(key)
        }
    }

    /// Drops a deleted photo's crops.
    func forget(_ file: String) {
        let gone = order.filter { $0.file == file }
        guard !gone.isEmpty || unreadable.contains(where: { $0.file == file }) else { return }
        for key in gone {
            kept[key] = nil
        }
        order.removeAll { $0.file == file }
        unreadable = unreadable.filter { $0.file != file }
    }

    private func keep(_ image: UIImage, for key: Key) {
        kept[key] = image
        order.removeAll { $0 == key }
        order.append(key)
        if order.count > Self.capacity {
            let drop = order.removeFirst()
            kept[drop] = nil
        }
    }

    /// The crop was asked for again: it goes to the end of the line.
    private func touch(_ key: Key) {
        guard let index = order.firstIndex(of: key), index < order.count - 1 else { return }
        order.remove(at: index)
        order.append(key)
    }
}

/// The id of an item's crop read (`.task(id:)`): the file, and whether its crop is missing from the cache. When a
/// crop is dropped while its item is on screen, the id changes, so the read runs again.
struct KitchenCropRequest: Equatable {
    let file: String?
    let waiting: Bool
}
