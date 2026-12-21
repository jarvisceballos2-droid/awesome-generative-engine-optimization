import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Photos for the scan and for thumbnails (PERF-02, spec (h5), (h6)). Every member is nonisolated and safe off the
/// main thread; the `Data` members never decode a photo at full size.
enum ImagePrep {
    /// Shrinks a photo so its long edge is at most `maxDimension` pixels and returns JPEG data for upload.
    /// 1600 px keeps receipt print readable while uploading about half as much as 2048 px.
    static func jpegForUpload(_ image: UIImage, maxDimension: CGFloat = 1600) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }

    /// Decodes `data` (JPEG, HEIC or PNG) straight to an image whose long edge is at most `maxPixel` pixels, upright
    /// (EXIF orientation applied), with ImageIO only: the full-size photo is never decoded. Nil when `data` is not an
    /// image.
    static func downsample(_ data: Data, maxPixel: CGFloat) -> CGImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else { return nil }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary)
    }

    /// `downsample(data, maxPixel:)` encoded as JPEG quality 0.8. This is the exact upload, and the same bytes go to
    /// `ItemCropper`, so the boxes the AI returns line up with them.
    static func jpegForUpload(data: Data, maxPixel: CGFloat = 1600) -> Data? {
        guard let image = downsample(data, maxPixel: maxPixel) else { return nil }
        return jpeg(image, quality: 0.8)
    }

    /// "Sous" round, the photos scan: one camera or library photo as its upload (`jpegForUpload(data:maxPixel:)`, the
    /// 1600 px JPEG the AI reads and the crops are cut from) and a small tray thumbnail decoded from those same bytes.
    /// Call it off the main thread, once per photo. Nil when `data` is not an image.
    static func photoForScan(_ data: Data, maxPixel: CGFloat = 1600, thumbPixel: CGFloat = 240) -> (jpeg: Data, thumb: UIImage)? {
        guard let jpeg = jpegForUpload(data: data, maxPixel: maxPixel),
              let thumb = thumbnail(jpeg, maxPixel: thumbPixel) else { return nil }
        return (jpeg, thumb)
    }

    /// For display: `downsample` as a UIImage at scale 1, already upright.
    static func thumbnail(_ data: Data, maxPixel: CGFloat) -> UIImage? {
        guard let image = downsample(data, maxPixel: maxPixel) else { return nil }
        return UIImage(cgImage: image, scale: 1, orientation: .up)
    }

    /// A frame from the video scan (already sized by `AVAssetImageGenerator.maximumSize`) as the JPEG that is sent
    /// and cropped, quality 0.8.
    static func jpegForUpload(frame: CGImage) -> Data? {
        jpeg(frame, quality: 0.8)
    }

    /// `image` drawn into a small 8-bit grey buffer, its long edge at most `maxSide` pixels, for judging a video frame
    /// (sharpness, sameness, light; `ScanFrameMath`). Nil when the context cannot be made.
    static func grayFrame(_ image: CGImage, maxSide: Int) -> ScanGrayFrame? {
        guard image.width > 0, image.height > 0, maxSide > 0 else { return nil }
        let scale = min(1, Double(maxSide) / Double(max(image.width, image.height)))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? ScanGrayFrame(pixels: pixels, width: width, height: height) : nil
    }

    /// `image` as JPEG data, written by CGImageDestination (no UIKit drawing).
    private static func jpeg(_ image: CGImage, quality: CGFloat) -> Data? {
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
