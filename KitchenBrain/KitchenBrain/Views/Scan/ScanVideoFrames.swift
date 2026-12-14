// ScanVideoFrames.swift
// Kitchen Brain, CEO round, package SCAN: from the recorded video to the frames the AI reads.
//
// Runs off the main actor (ScanSession calls it from a detached task). Candidate frames are read every half second
// with AVAssetImageGenerator at `ScanVideoTiming.framePixels`, judged on a small grey copy (`ScanFrameMath`), and only
// the sharp, distinct ones are kept: about one a second, at most `ScanVideoTiming.maxFrames`, then spread to the AI
// call's own cap (`KitchenPrompts.maxVideoFrames`), so the frames kept here are exactly the frames sent and every
// box the AI returns can be cut from its own frame.

import AVFoundation
import CoreGraphics
import Foundation
import UIKit

/// The frames of one video scan, as sent: JPEGs oldest first, and the frame shown behind the panel.
struct ScanVideoClip: @unchecked Sendable {
    let frames: [Data]
    /// The index in `frames` of `cover`.
    let coverIndex: Int
    let cover: UIImage
    /// The kept frames are mostly dark: the confirm step suggests more light when the AI has no tip of its own.
    let isDark: Bool
    /// How long the video ran, for the log.
    let seconds: Double
}

enum ScanVideoFrames {
    /// Reads `url` and picks its frames; nil when the video cannot be read or gives no frame. Checks for
    /// cancellation between frames. The movie file is left in place (the caller deletes it).
    static func extract(from url: URL) async -> ScanVideoClip? {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration) else { return nil }
        let seconds = CMTimeGetSeconds(duration)
        guard seconds.isFinite, seconds > 0.2 else { return nil }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let side = CGFloat(ScanVideoTiming.framePixels)
        generator.maximumSize = CGSize(width: side, height: side)
        let tolerance = CMTime(seconds: 0.1, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        var candidates: [ScanFrameCandidate] = []
        var jpegs: [Data] = []
        for time in ScanFrameMath.sampleTimes(duration: seconds) {
            if Task.isCancelled { return nil }
            guard let read = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)) else {
                continue
            }
            // Encoded at once, so at most one decoded frame is held at a time.
            guard let gray = ImagePrep.grayFrame(read.image, maxSide: ScanVideoTiming.judgePixels),
                  let jpeg = ImagePrep.jpegForUpload(frame: read.image) else { continue }
            candidates.append(ScanFrameMath.candidate(time: time, frame: gray))
            jpegs.append(jpeg)
        }
        guard !candidates.isEmpty, !Task.isCancelled else { return nil }

        let kept = ScanFrameMath.spread(ScanFrameMath.select(candidates), limit: KitchenPrompts.maxVideoFrames)
        let frames = kept.map { jpegs[$0] }
        guard !frames.isEmpty else { return nil }
        let coverIndex = frames.count / 2
        guard let cover = ImagePrep.thumbnail(frames[coverIndex], maxPixel: side) else { return nil }
        return ScanVideoClip(frames: frames, coverIndex: coverIndex, cover: cover,
                             isDark: ScanFrameMath.isDark(candidates, kept: kept), seconds: seconds)
    }

    /// A new, empty place for one recording, in the app's temporary folder.
    static func newMovieURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("scan-\(UUID().uuidString).mov")
    }

    /// Deletes a recording once its frames are read, or when it is not used.
    static func discard(_ url: URL?) {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
