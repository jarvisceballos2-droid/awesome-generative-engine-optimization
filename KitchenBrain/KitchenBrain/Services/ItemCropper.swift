import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Fridge-item photo crops (spec (f7)): each scanned item cut out of the photo the AI read, for the Kitchen rows.
enum ItemCropper {
    /// Crops each item's `cropRect` out of `jpeg` (the uploaded bytes, so boxes line up), pads 6% of the box size on
    /// every side, clamps to the image, downsamples so the long edge is at most `maxPixel`, encodes JPEG quality 0.8.
    /// Items without a `cropRect` are skipped. Run it in a detached task.
    static func crops(fromJPEG jpeg: Data, items: [ScannedItem], maxPixel: CGFloat = 360) -> [UUID: Data] {
        let wanted = items.compactMap { item in item.cropRect.map { (id: item.id, rect: $0) } }
        guard !wanted.isEmpty, let photo = upright(jpeg) else { return [:] }

        let width = CGFloat(photo.width)
        let height = CGFloat(photo.height)
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        var crops: [UUID: Data] = [:]
        for (id, rect) in wanted {
            // The box in pixels (origin top-left, like the photo's rows), padded by 6% of its own size on every side.
            let box = CGRect(x: rect.minX * width, y: rect.minY * height, width: rect.width * width, height: rect.height * height)
            let padded = box.insetBy(dx: -box.width * 0.06, dy: -box.height * 0.06).intersection(bounds).integral
            guard !padded.isNull, padded.width >= 1, padded.height >= 1,
                  let piece = photo.cropping(to: padded),
                  let data = encoded(shrunk(piece, maxPixel: maxPixel), quality: 0.8) else { continue }
            crops[id] = data
        }
        return crops
    }

    /// The photo upright, at its own size (the upload is already at most 1600 px). Nil when `data` is not an image.
    private static func upright(_ data: Data) -> CGImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else { return nil }
        // No size limit: the whole image, with any EXIF orientation applied, as the AI saw it.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// `image` scaled down so its long edge is at most `maxPixel`; unchanged when it already fits.
    private static func shrunk(_ image: CGImage, maxPixel: CGFloat) -> CGImage {
        let longest = CGFloat(max(image.width, image.height))
        guard maxPixel > 0, longest > maxPixel else { return image }
        let scale = maxPixel / longest
        let width = max(1, Int((CGFloat(image.width) * scale).rounded()))
        let height = max(1, Int((CGFloat(image.height) * scale).rounded()))
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }

    /// `image` as JPEG data, written by CGImageDestination.
    private static func encoded(_ image: CGImage, quality: CGFloat) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
