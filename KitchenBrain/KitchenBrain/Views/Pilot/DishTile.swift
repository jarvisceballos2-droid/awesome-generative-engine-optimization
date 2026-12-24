// DishTile.swift
// Kitchen Brain, direction "Pilot": dish pictures (design-system.md 3.12 and 3.13). Package V0a.
//
//     DishMediaView(.photo(image, focus: UnitPoint(x: 0.5, y: 0.58)), cornerRadius: 0)
//     DishMediaView(.tile(.shakshuka), cornerRadius: PilotRadius.card)
//     DishTile(art.motif, tint: art.tint)                    // art = DishArt.of(draft), DishMotifRules.swift
//
// DishMedia, DishMediaView, FocalImage, DishTile and DishTileArt are the Components-API sketch's. One change: a photo
// is never drawn full size. DishMediaView hands it to DishPhotoFill, which scales it down to the frame's pixel size off
// the main thread (DishPhotoLoader, spec h6 and PERF-08) and fades it in over the placeholder. The old DishPhoto
// (Views/Shared/Components.swift) loads the bundled dish photos the same way.

import Foundation
import SwiftUI
import UIKit

// MARK: - 3.12 Dish media

/// A dish picture: a photo with its focal point, or the photo-less linocut tile (3.13).
enum DishMedia {
    case photo(UIImage, focus: UnitPoint = UnitPoint(x: 0.5, y: 0.5))
    case tile(DishMotif, tint: DishTint? = nil)
    /// A photo by its name (`WebPhotos.asset`), which loads itself; `motif` is the food shown when it can't be loaded.
    case named(String, motif: DishMotif, tint: DishTint? = nil)

    /// A dish with no bundled photo in hand: its real photo by exact title, else a photo of that kind of food.
    static func dish(_ title: String, art: DishArt) -> DishMedia {
        if let name = WebPhotos.asset(for: title) { return .named(name, motif: art.motif, tint: art.tint) }
        return .tile(art.motif, tint: art.tint)
    }

    /// True when a photo fills the frame, so words over it need the photo's scrim.
    var isPhoto: Bool {
        switch self {
        case .photo, .named: return true
        case let .tile(motif, _): return motif.photoName != nil
        }
    }
}

extension DishMotif {
    /// The real photo of this food: bundled for two dishes, else from the web table.
    var photoName: String? {
        switch self {
        case .shakshuka: return "dish-shakshuka"
        case .bandeja: return "dish-bandeja-paisa"
        default: return WebPhotos.asset(forFood: rawValue)
        }
    }
}

/// Draws DishMedia filling its frame, clipped to the given corners. `zoom` scales the picture inside the clip
/// (the winning dish grows to 1.08 on close, 2.8). `placeholder` is what a photo fades in over while it is scaled down
/// off the main thread: pass the dish's tint ground (`DishArt.of(draft).tint.background`) when the dish is known, so
/// no grey block shows (3.13); the default is the Pilot surface grey. A tile ignores it.
struct DishMediaView: View {
    let media: DishMedia
    var placement: MotifPlacement? = nil
    var corners: RectangleCornerRadii
    var zoom: CGFloat = 1
    var placeholder: Color = PilotColor.surface

    init(_ media: DishMedia, cornerRadius: CGFloat, placement: MotifPlacement? = nil, zoom: CGFloat = 1,
         placeholder: Color = PilotColor.surface) {
        self.media = media
        self.placement = placement
        self.corners = RectangleCornerRadii(topLeading: cornerRadius, bottomLeading: cornerRadius,
                                            bottomTrailing: cornerRadius, topTrailing: cornerRadius)
        self.zoom = zoom
        self.placeholder = placeholder
    }

    init(_ media: DishMedia, corners: RectangleCornerRadii, placement: MotifPlacement? = nil, zoom: CGFloat = 1,
         placeholder: Color = PilotColor.surface) {
        self.media = media
        self.placement = placement
        self.corners = corners
        self.zoom = zoom
        self.placeholder = placeholder
    }

    var body: some View {
        let shape = UnevenRoundedRectangle(cornerRadii: corners, style: .continuous)
        Group {
            switch media {
            case let .photo(image, focus):
                DishPhotoFill(source: .image(image), focus: focus, placeholder: placeholder)
            case let .named(name, motif, tint):
                DishPhotoFill(source: .asset(name), focus: UnitPoint(x: 0.5, y: 0.55),
                              placeholder: (tint ?? motif.tint).background)
            case let .tile(motif, tint):
                if let name = motif.photoName {
                    // The plain tint shows until the photo is there (and stays when the phone is offline).
                    DishPhotoFill(source: .asset(name), focus: UnitPoint(x: 0.5, y: 0.55),
                                  placeholder: (tint ?? motif.tint).background)
                } else if KBDesign.isYolk {
                    // Yolk: the die-cut sticker on its food tint (YolkStickers.swift), centred; Pilot's tint and
                    // placement do not apply.
                    YolkTile(motif: motif)
                } else {
                    DishTileArt(motif: motif, tint: tint ?? motif.tint, placement: placement ?? motif.placement)
                }
            }
        }
        .scaleEffect(zoom)
        .clipShape(shape)
        .contentShape(shape)
        .accessibilityHidden(true)
        .accessibilityIgnoresInvertColors()
    }
}

/// A photo that fills its frame with the image's point `focus` at the same fraction of the frame, as CSS
/// background-position does (05 hero: 0.5, 0.58). One source image re-crops itself as its frame changes, which is
/// what the vote card's 72 -> 112 pt morph needs (2.5).
struct FocalImage: View {
    let image: UIImage
    let focus: UnitPoint
    init(_ image: UIImage, focus: UnitPoint) { self.image = image; self.focus = focus }

    var body: some View {
        GeometryReader { geo in
            let w = max(image.size.width, 1), h = max(image.size.height, 1)
            let k = max(geo.size.width / w, geo.size.height / h)
            let dw = w * k, dh = h * k
            Image(uiImage: image)
                .resizable()
                .frame(width: dw, height: dh)
                .offset(x: (geo.size.width - dw) * focus.x, y: (geo.size.height - dh) * focus.y)
        }
    }
}

// MARK: - 3.13 Dish tile

/// The photo-less dish picture: tint ground, then the motif's cream, yolk and deep layers (template images from the
/// assets package, motif-<key>-<layer>), placed by MotifPlacement. Never any words. Under Yolk it is the motif's
/// die-cut sticker on its pale food tint instead (YolkTile).
struct DishTile: View {
    let motif: DishMotif
    var tint: DishTint? = nil
    var placement: MotifPlacement? = nil
    var cornerRadius: CGFloat = PilotRadius.card

    init(_ motif: DishMotif, tint: DishTint? = nil, placement: MotifPlacement? = nil, cornerRadius: CGFloat = PilotRadius.card) {
        self.motif = motif
        self.tint = tint
        self.placement = placement
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        DishMediaView(.tile(motif, tint: tint), cornerRadius: cornerRadius, placement: placement)
    }
}

private struct DishTileArt: View {
    let motif: DishMotif
    let tint: DishTint
    let placement: MotifPlacement

    var body: some View {
        GeometryReader { geo in
            let frame = placement.layerFrame(in: geo.size)
            ZStack(alignment: .topLeading) {
                tint.background
                ForEach(motif.layers, id: \.self) { layer in
                    Image(motif.assetName(layer))
                        .renderingMode(.template)
                        .resizable()
                        .foregroundStyle(motif.color(for: layer, tint: tint))
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
            }
        }
    }
}

// MARK: - Photos, scaled down off the main thread (spec h6, PERF-08)

/// Fills its frame with a dish photo that was scaled down to the frame's pixel size off the main thread, its `focus`
/// placed as FocalImage places it. `placeholder` shows until the picture is ready; the picture then fades in over
/// 150 ms (`PilotMotion.fade`), or appears at once with Effects off. A picture already in the cache shows on the first
/// frame, with no fade. While the frame changes size (a morph, a rotation) the last picture of the same source stays
/// up until the sharper one is ready; a different source never shows the old one.
struct DishPhotoFill: View {
    let source: DishPhotoLoader.Source
    var focus: UnitPoint = UnitPoint(x: 0.5, y: 0.5)
    var placeholder: Color = PilotColor.surface

    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @State private var shown: Shown? = nil

    private struct Shown {
        let source: DishPhotoLoader.Source
        let image: UIImage
    }

    var body: some View {
        GeometryReader { geo in
            let request = DishPhotoLoader.Request(source, size: geo.size, scale: displayScale)
            ZStack {
                placeholder
                if let image = picture(for: request) {
                    FocalImage(image, focus: focus)
                        .transition(.opacity)
                }
            }
            .task(id: request) { await load(request) }
        }
    }

    /// The exact picture from the cache, else the last one shown for this source, else nothing yet.
    private func picture(for request: DishPhotoLoader.Request?) -> UIImage? {
        if let request, let hit = DishPhotoLoader.cached(request) { return hit }
        guard let shown, shown.source == source else { return nil }
        return shown.image
    }

    private func load(_ request: DishPhotoLoader.Request?) async {
        guard let request else { return }
        if let hit = DishPhotoLoader.cached(request) {
            if shown?.image !== hit { shown = Shown(source: request.source, image: hit) }
            return
        }
        guard let image = await DishPhotoLoader.prepare(request), !Task.isCancelled else { return }
        let next = Shown(source: request.source, image: image)
        let isNewSource = shown?.source != request.source
        if isNewSource, let fade = PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion) {
            withAnimation(fade) { shown = next }
        } else {
            shown = next
        }
    }
}

/// Loads dish photos for display without decoding a full-size image on the main thread. `UIImage(named:)` and
/// `byPreparingThumbnail(ofSize:)` run in a detached task; the result, scaled to fill the requested pixel size (never
/// up), goes into an NSCache keyed by the source and that size. Sizes are rounded up to 128 px steps, so a zoom or a
/// small morph reuses one picture. Thread-safe: call `cached(_:)` from anywhere, `prepare(_:)` from any task.
enum DishPhotoLoader {
    /// Where a photo comes from: a bundled asset by name (DishPhotos), or an image the caller already holds.
    enum Source: Equatable, @unchecked Sendable {
        case asset(String)
        case image(UIImage)

        /// Images compare by identity, never by their pixels.
        static func == (a: Source, b: Source) -> Bool {
            switch (a, b) {
            case let (.asset(x), .asset(y)): return x == y
            case let (.image(x), .image(y)): return x === y
            default: return false
            }
        }
    }

    /// A source at a frame's pixel size, rounded up to the next 128 px. nil for an empty frame.
    struct Request: Equatable, @unchecked Sendable {
        let source: Source
        let pixelWidth: Int
        let pixelHeight: Int

        static let step: CGFloat = 128

        init?(_ source: Source, size: CGSize, scale: CGFloat) {
            let s = scale.isFinite && scale > 0 ? scale : 1
            guard size.width.isFinite, size.height.isFinite, size.width >= 1, size.height >= 1 else { return nil }
            self.source = source
            self.pixelWidth = Self.bucket(size.width * s)
            self.pixelHeight = Self.bucket(size.height * s)
        }

        private static func bucket(_ pixels: CGFloat) -> Int {
            Int(max(1, (pixels / step).rounded(.up)) * step)
        }
    }

    /// The prepared picture for `request`, if one is cached. A cache lookup only; never decodes.
    static func cached(_ request: Request) -> UIImage? {
        store.cache.object(forKey: Key(request))
    }

    /// The picture for `request`: from the cache, or loaded, scaled and cached off the main thread. nil when the
    /// asset is missing or the image cannot be drawn.
    static func prepare(_ request: Request) async -> UIImage? {
        if let hit = cached(request) { return hit }
        let made = await Task.detached(priority: .userInitiated) { () async -> Prepared in
            Prepared(image: await render(request))
        }.value
        return made.image
    }

    /// A bundled photo, loaded off the main thread but not decoded, for `DishMedia.photo`. nil when it is missing.
    static func image(named name: String) async -> UIImage? {
        await Task.detached(priority: .userInitiated) { () async -> Prepared in
            Prepared(image: await original(named: name, filling: 960))
        }.value.image
    }

    // MARK: Off the main thread

    /// The picture behind a name: a photo from the web table, else one bundled with the app.
    private static func original(named name: String, filling pixels: Int) async -> UIImage? {
        if WebPhotos.photo(named: name) != nil {
            return await WebPhotoStore.shared.image(named: name, filling: pixels)
        }
        return UIImage(named: name)
    }

    private static func render(_ request: Request) async -> UIImage? {
        let original: UIImage?
        switch request.source {
        case let .asset(name): original = await Self.original(named: name, filling: request.pixelWidth)
        case let .image(image): original = image
        }
        guard let original else { return nil }
        let pixels = CGSize(width: original.size.width * original.scale, height: original.size.height * original.scale)
        guard pixels.width >= 1, pixels.height >= 1 else { return nil }
        // Scale to fill the requested size, keeping the aspect ratio; never up.
        let k = min(1, max(CGFloat(request.pixelWidth) / pixels.width, CGFloat(request.pixelHeight) / pixels.height))
        let prepared: UIImage?
        if k > 0.98 {
            prepared = await original.byPreparingForDisplay()
        } else {
            let target = CGSize(width: (pixels.width * k).rounded(.up), height: (pixels.height * k).rounded(.up))
            prepared = await original.byPreparingThumbnail(ofSize: target)
        }
        guard let prepared else { return nil }
        let cost = Int(prepared.size.width * prepared.scale) * Int(prepared.size.height * prepared.scale) * 4
        store.cache.setObject(prepared, forKey: Key(request), cost: cost)
        return prepared
    }

    /// Carries a UIImage out of the detached task.
    private struct Prepared: @unchecked Sendable {
        let image: UIImage?
    }

    /// The cache: about 48 MB of decoded pixels (a hero at 1280 x 1024 px is 5 MB, a 64 pt row picture 0.2 MB).
    private final class Store: @unchecked Sendable {
        let cache: NSCache<Key, UIImage> = {
            let cache = NSCache<Key, UIImage>()
            cache.name = "DishPhotoLoader"
            cache.totalCostLimit = 48 * 1024 * 1024
            return cache
        }()
    }

    private static let store = Store()

    /// A cache key: an asset name, or an image held weakly (so a new image at a dead one's address never matches),
    /// plus the pixel size.
    private final class Key: NSObject {
        let name: String?
        let imageID: ObjectIdentifier?
        weak var image: UIImage?
        let pixelWidth: Int
        let pixelHeight: Int

        init(_ request: Request) {
            switch request.source {
            case let .asset(name):
                self.name = name
                self.imageID = nil
                self.image = nil
            case let .image(image):
                self.name = nil
                self.imageID = ObjectIdentifier(image)
                self.image = image
            }
            self.pixelWidth = request.pixelWidth
            self.pixelHeight = request.pixelHeight
        }

        override var hash: Int {
            var hasher = Hasher()
            hasher.combine(name)
            hasher.combine(imageID)
            hasher.combine(pixelWidth)
            hasher.combine(pixelHeight)
            return hasher.finalize()
        }

        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? Key,
                  name == other.name, imageID == other.imageID,
                  pixelWidth == other.pixelWidth, pixelHeight == other.pixelHeight else { return false }
            guard imageID != nil else { return true }
            guard let mine = image, let theirs = other.image else { return false }
            return mine === theirs
        }
    }
}
