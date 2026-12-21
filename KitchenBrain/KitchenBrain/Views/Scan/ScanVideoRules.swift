// ScanVideoRules.swift
// Kitchen Brain, CEO round, package SCAN: the rules behind the video scan and the confirm step.
//
// Foundation only (no UIKit, AVFoundation or SwiftUI), so it typechecks and runs on Linux next to the AI layer. The
// camera (KitchenCamera), the frame picker (ScanVideoFrames) and the session (ScanSession) call these; the words they
// show are in ScanText.swift.

import Foundation

// MARK: - Photo or video

/// How the scan's camera captures. "Sous" round: `.photos` (several photos in a row, read together) is the default
/// and the only one the camera offers. `.photo` (one photo) and `.video` stay so older code paths compile.
enum ScanCaptureMode: String, CaseIterable, Sendable {
    case video, photo, photos
}

/// The photos scan ("Sous" round): how many, and how long the one read may take.
enum ScanPhotosTiming {
    /// At most this many photos in one scan (`KitchenPrompts.maxPhotos`).
    static let maxPhotos = 8
    /// Tray thumbnails are decoded at this long edge, off main.
    static let thumbPixels: Double = 240
    /// One read of several full photos: the client allows 90 s and one retry, so the whole send gets this long.
    static let deadline: Double = 150
}

/// The clock and the sizes of one video scan.
enum ScanVideoTiming {
    /// The shortest video worth reading: "Stop" before this asks for a few more seconds.
    static let minSeconds: Double = 5
    /// The recording stops on its own here.
    static let maxSeconds: Double = 20
    /// Candidate frames are read this often; the sharpest one of each second is kept ("about 1 frame per second").
    static let sampleEvery: Double = 0.5
    /// One kept frame per window of this many seconds.
    static let window: Double = 1
    /// At most this many sharp, distinct frames are kept from one video (the AI call then spreads them to its own
    /// cap, `KitchenPrompts.maxVideoFrames`).
    static let maxFrames = 12
    /// Each frame's long edge, in pixels, as decoded and sent.
    static let framePixels: Double = 1024
    /// The grey copy each frame is judged on (sharpness, sameness, light).
    static let judgePixels = 256
    /// A video send carries several frames: a little longer than a photo's 45 s (the clients allow 60 s each).
    static let deadline: Double = 75
}

// MARK: - Live coaching while recording

/// What the camera says while a video records: when to slow down, when to hold still on a shelf, and how long is
/// left. `update` is called about ten times a second with the time since recording started and how fast the phone
/// turns (CoreMotion rotation rate, radians a second, already smoothed).
struct ScanVideoCoach: Equatable {
    enum Cue: Equatable {
        /// The first seconds: where to start.
        case start
        /// Between shelves: move on, slowly.
        case pan
        /// Pause on the shelf so labels can be read.
        case holdSteady
        /// The phone turns too fast for sharp frames.
        case slowDown
        /// "Stop" came before the shortest useful video: this many seconds more.
        case keepGoing(Int)
        /// Long enough: stop whenever every shelf has been seen.
        case canStop
        /// The last seconds before the recording stops on its own.
        case almostDone(Int)
    }

    /// Turning faster than this (rad/s, smoothed) blurs the frames: "Slow down".
    static let fastRate = 1.2
    /// After a fast move, "Hold steady on the shelf" this long.
    static let settleSeconds = 1.5
    /// The rhythm once started: hold on a shelf, then pan to the next.
    static let holdSeconds = 1.5
    static let panSeconds = 2.5
    static let startSeconds = 2.0
    /// How long the "a few more seconds" answer to an early Stop stays up.
    static let keepGoingSeconds = 1.5

    private(set) var cue: Cue = .start
    private var wasFast = false
    private var settleUntil: Double = -1
    private var keepGoingUntil: Double = -1

    init() {}

    /// The cue for this moment; also stored in `cue`.
    @discardableResult
    mutating func update(elapsed: Double, rate: Double) -> Cue {
        let next = cueFor(elapsed: max(0, elapsed), rate: rate.isFinite ? abs(rate) : 0)
        cue = next
        return next
    }

    /// "Stop" was tapped before `ScanVideoTiming.minSeconds`: say how many more seconds.
    mutating func noteEarlyStop(elapsed: Double) {
        keepGoingUntil = elapsed + Self.keepGoingSeconds
    }

    /// True when a tap on Stop at `elapsed` should stop the recording.
    static func canStop(elapsed: Double) -> Bool { elapsed >= ScanVideoTiming.minSeconds }

    private mutating func cueFor(elapsed: Double, rate: Double) -> Cue {
        let fast = rate > Self.fastRate
        defer { wasFast = fast }
        if fast { return .slowDown }
        if wasFast { settleUntil = elapsed + Self.settleSeconds }
        if elapsed < keepGoingUntil {
            return .keepGoing(max(1, Int((ScanVideoTiming.minSeconds - elapsed).rounded(.up))))
        }
        if elapsed < settleUntil { return .holdSteady }
        let left = ScanVideoTiming.maxSeconds - elapsed
        if left <= 3 { return .almostDone(max(1, Int(left.rounded(.up)))) }
        if elapsed < Self.startSeconds { return .start }
        // From the first shelf on: hold, then pan, again and again.
        let cycle = Self.holdSeconds + Self.panSeconds
        let inCycle = (elapsed - Self.startSeconds).truncatingRemainder(dividingBy: cycle)
        if inCycle < Self.holdSeconds { return .holdSteady }
        if elapsed >= ScanVideoTiming.minSeconds, elapsed < ScanVideoTiming.minSeconds + 2.5 { return .canStop }
        return .pan
    }

    /// "0:07" for the recording timer.
    static func clock(_ seconds: Double) -> String {
        let whole = max(0, Int(seconds.isFinite ? seconds : 0))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    /// The recording's share of the longest video, 0...1, for the ring around the button.
    static func progress(_ seconds: Double) -> Double {
        guard seconds.isFinite else { return 0 }
        return min(1, max(0, seconds / ScanVideoTiming.maxSeconds))
    }
}

/// Smooths the phone's rotation rate (an exponential average), so one jolt is not "Slow down".
struct ScanMotionSmoother: Equatable {
    static let weight = 0.3
    private(set) var rate: Double = 0

    mutating func add(x: Double, y: Double, z: Double) {
        let raw = (x * x + y * y + z * z).squareRoot()
        guard raw.isFinite else { return }
        rate = rate * (1 - Self.weight) + raw * Self.weight
    }

    mutating func reset() { rate = 0 }
}

// MARK: - Picking frames

/// A small greyscale copy of one frame (8 bits a pixel, rows top to bottom), for judging it.
struct ScanGrayFrame: Sendable {
    let pixels: [UInt8]
    let width: Int
    let height: Int
}

/// One frame read from the video, as the picker judges it.
struct ScanFrameCandidate: Sendable {
    let time: Double
    /// The variance of the Laplacian: higher is sharper.
    let sharpness: Double
    /// 16 x 16 block averages, to tell a new view from the same one again.
    let signature: [UInt8]
    /// 0...255.
    let brightness: Double
}

enum ScanFrameMath {
    /// Frames whose sharpness is under this share of the median are blurry and dropped.
    static let blurShare = 0.45
    /// Frames that differ from the last kept one by less than this (mean, 0...255, on the 16 x 16 signature) show
    /// the same thing and are dropped.
    static let sameBelow = 6.0
    /// A video whose frames average under this brightness is too dark to read well.
    static let darkBelow = 45.0
    static let signatureSide = 16

    /// When to read candidate frames from a video `duration` seconds long: every `ScanVideoTiming.sampleEvery`,
    /// skipping the first and last quarter second (often a jolt from the tap).
    static func sampleTimes(duration: Double, every step: Double = ScanVideoTiming.sampleEvery) -> [Double] {
        guard duration.isFinite, duration > 0, step > 0 else { return [] }
        let start = min(0.25, duration / 2)
        let end = max(start, duration - 0.25)
        var times: [Double] = []
        var t = start
        while t <= end + 0.0001 {
            times.append(t)
            t += step
        }
        return times.isEmpty ? [duration / 2] : times
    }

    /// The variance of the 4-neighbour Laplacian over the frame: the usual blur measure. 0 for a frame too small.
    static func sharpness(_ frame: ScanGrayFrame) -> Double {
        let w = frame.width, h = frame.height
        guard w >= 3, h >= 3, frame.pixels.count >= w * h else { return 0 }
        var sum = 0.0, sumSquares = 0.0, count = 0.0
        frame.pixels.withUnsafeBufferPointer { p in
            for y in 1..<(h - 1) {
                let row = y * w
                for x in 1..<(w - 1) {
                    let i = row + x
                    let lap = 4 * Double(p[i]) - Double(p[i - 1]) - Double(p[i + 1]) - Double(p[i - w]) - Double(p[i + w])
                    sum += lap
                    sumSquares += lap * lap
                    count += 1
                }
            }
        }
        guard count > 0 else { return 0 }
        let mean = sum / count
        return max(0, sumSquares / count - mean * mean)
    }

    /// The frame as `side` x `side` block averages.
    static func signature(_ frame: ScanGrayFrame, side: Int = signatureSide) -> [UInt8] {
        let w = frame.width, h = frame.height
        guard w > 0, h > 0, side > 0, frame.pixels.count >= w * h else { return [] }
        var out = [UInt8](repeating: 0, count: side * side)
        for by in 0..<side {
            let y0 = by * h / side, y1 = max(y0 + 1, (by + 1) * h / side)
            for bx in 0..<side {
                let x0 = bx * w / side, x1 = max(x0 + 1, (bx + 1) * w / side)
                var total = 0, n = 0
                for y in y0..<min(y1, h) {
                    for x in x0..<min(x1, w) {
                        total += Int(frame.pixels[y * w + x])
                        n += 1
                    }
                }
                out[by * side + bx] = n > 0 ? UInt8(total / n) : 0
            }
        }
        return out
    }

    static func brightness(_ frame: ScanGrayFrame) -> Double {
        guard !frame.pixels.isEmpty else { return 0 }
        return Double(frame.pixels.reduce(0) { $0 + Int($1) }) / Double(frame.pixels.count)
    }

    /// Mean absolute difference of two signatures (0...255); 255 when they cannot be compared.
    static func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 255 }
        var total = 0
        for i in 0..<a.count { total += abs(Int(a[i]) - Int(b[i])) }
        return Double(total) / Double(a.count)
    }

    static func candidate(time: Double, frame: ScanGrayFrame) -> ScanFrameCandidate {
        ScanFrameCandidate(time: time, sharpness: sharpness(frame), signature: signature(frame),
                           brightness: brightness(frame))
    }

    /// Which candidates to keep, as indexes in time order: the sharpest of each `window`, without blurry frames
    /// (under `blurShare` of the median sharpness) or repeats of the last kept view, spread evenly down to `limit`.
    /// At least `min(3, candidates)` frames are always kept (the sharpest ones), so a steady, plain video still sends.
    static func select(_ candidates: [ScanFrameCandidate], window: Double = ScanVideoTiming.window,
                       limit: Int = ScanVideoTiming.maxFrames) -> [Int] {
        guard !candidates.isEmpty, limit > 0 else { return [] }
        // 1. The sharpest of each window.
        var best: [Int: Int] = [:]
        for (index, frame) in candidates.enumerated() {
            let bucket = window > 0 ? Int((frame.time / window).rounded(.down)) : index
            if let kept = best[bucket], candidates[kept].sharpness >= frame.sharpness { continue }
            best[bucket] = index
        }
        let perWindow = best.values.sorted { candidates[$0].time < candidates[$1].time }

        // 2. Not blurry.
        let sorted = perWindow.map { candidates[$0].sharpness }.sorted()
        let median = sorted.isEmpty ? 0 : sorted[sorted.count / 2]
        var sharp = perWindow.filter { candidates[$0].sharpness >= median * blurShare }

        // 3. Not the same view again.
        var distinct: [Int] = []
        for index in sharp {
            if let last = distinct.last,
               difference(candidates[last].signature, candidates[index].signature) < sameBelow {
                // Same view: keep the sharper of the two.
                if candidates[index].sharpness > candidates[last].sharpness { distinct[distinct.count - 1] = index }
                continue
            }
            distinct.append(index)
        }
        sharp = distinct

        // 4. Never fewer than a few: top up with the sharpest of the rest.
        let floor = min(3, perWindow.count, limit)
        if sharp.count < floor {
            let rest = perWindow.filter { !sharp.contains($0) }.sorted { candidates[$0].sharpness > candidates[$1].sharpness }
            sharp.append(contentsOf: rest.prefix(floor - sharp.count))
            sharp.sort { candidates[$0].time < candidates[$1].time }
        }

        // 5. At most `limit`, spread evenly (first and last kept).
        return spread(sharp, limit: limit)
    }

    /// At most `limit` of `items`, evenly spread, keeping the first and the last.
    static func spread<T>(_ items: [T], limit: Int) -> [T] {
        guard items.count > limit else { return items }
        guard limit > 1 else { return Array(items.prefix(max(0, limit))) }
        let step = Double(items.count - 1) / Double(limit - 1)
        return (0..<limit).map { items[Int((Double($0) * step).rounded())] }
    }

    /// True when the kept frames are, on the whole, too dark to read labels.
    static func isDark(_ candidates: [ScanFrameCandidate], kept: [Int]) -> Bool {
        let values = kept.compactMap { $0 < candidates.count ? candidates[$0].brightness : nil }.sorted()
        guard !values.isEmpty else { return false }
        return values[values.count / 2] < darkBelow
    }
}

// MARK: - One item seen in several frames

/// The AI is asked to list each thing once, but a video shows a shelf more than once: the same item can come back
/// from two frames. This keeps one row per thing.
enum ScanMerge {
    /// A name as the merge compares it: lowercased, single spaces, singular ("tomatoes" and "Tomato" match).
    static func key(_ name: String) -> String {
        let words = name.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard var last = words.last else { return "" }
        if last.hasSuffix("ies"), last.count > 4 {
            last = String(last.dropLast(3)) + "y"
        } else if last.hasSuffix("oes"), last.count > 4 {
            last = String(last.dropLast(2))
        } else if last.hasSuffix("s"), !last.hasSuffix("ss"), last.count > 3 {
            last = String(last.dropLast())
        }
        return (words.dropLast() + [last]).joined(separator: " ")
    }

    private static func plain(_ text: String?) -> String {
        (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Two finds are the same thing when their names match and their brands and types do not disagree (a blank one
    /// agrees with anything).
    static func same(_ a: ScannedItem, _ b: ScannedItem) -> Bool {
        let nameA = key(a.name)
        guard !nameA.isEmpty, nameA == key(b.name) else { return false }
        let brandA = plain(a.brand), brandB = plain(b.brand)
        if !brandA.isEmpty, !brandB.isEmpty, brandA != brandB { return false }
        let typeA = plain(a.variety), typeB = plain(b.variety)
        if !typeA.isEmpty, !typeB.isEmpty, typeA != typeB { return false }
        return true
    }

    /// One row per thing, in the order first seen. The surer find leads (its box, frame and words); blanks are
    /// filled from the other; the amount is the larger one (the same pack seen twice is still one pack).
    static func merged(_ items: [ScannedItem]) -> [ScannedItem] {
        var out: [ScannedItem] = []
        for item in items {
            guard let index = out.firstIndex(where: { same($0, item) }) else {
                out.append(item)
                continue
            }
            out[index] = combine(out[index], item)
        }
        return out
    }

    static func combine(_ first: ScannedItem, _ second: ScannedItem) -> ScannedItem {
        let firstSure = first.confidence ?? 0
        let secondSure = second.confidence ?? 0
        var lead = secondSure > firstSure ? second : first
        let other = secondSure > firstSure ? first : second
        lead.id = first.id
        lead.name = first.name
        if plain(lead.brand).isEmpty, !plain(other.brand).isEmpty { lead.brand = other.brand }
        if plain(lead.variety).isEmpty, !plain(other.variety).isEmpty { lead.variety = other.variety }
        if lead.unit.trimmingCharacters(in: .whitespaces).isEmpty, !other.unit.isEmpty { lead.unit = other.unit }
        lead.quantity = max(lead.quantity, other.quantity)
        if lead.cropRect == nil, other.cropRect != nil {
            lead.box = other.box
            lead.frame = other.frame
        }
        let sure = [first.confidence, second.confidence].compactMap { $0 }
        lead.confidence = sure.max()
        lead.include = first.include || second.include
        return lead
    }

    /// The frame that shows the most finds with a box: the photo behind the confirm step. 0 when none says.
    static func coverFrame(_ items: [ScannedItem], frameCount: Int) -> Int {
        guard frameCount > 0 else { return 0 }
        var counts: [Int: Int] = [:]
        for item in items where item.cropRect != nil {
            guard let frame = item.frame, frame >= 0, frame < frameCount else { continue }
            counts[frame, default: 0] += 1
        }
        let best = counts.max { a, b in a.value == b.value ? a.key > b.key : a.value < b.value }
        return best?.key ?? min(frameCount - 1, frameCount / 2)
    }

    /// The frame an item's box belongs to, or nil when the box cannot be placed on any frame sent.
    static func frameIndex(of item: ScannedItem, frameCount: Int) -> Int? {
        guard frameCount > 0 else { return nil }
        if let frame = item.frame { return frame >= 0 && frame < frameCount ? frame : nil }
        return frameCount == 1 ? 0 : nil
    }
}

// MARK: - The confirm step

/// "Is this right?" before anything reaches the kitchen. An item is flagged "Check this" when the AI said it was
/// unsure (`ScannedItem.needsConfirm`); an answer that gave no confidence at all (older answers, the photo sample) is
/// not flagged, so a whole list is never marked. A flagged item the cook opened and closed, or changed, counts as
/// checked.
enum ScanConfirmRule {
    static func isFlagged(_ item: ScannedItem) -> Bool {
        item.confidence != nil && item.needsConfirm
    }

    static func needsCheck(_ item: ScannedItem, checked: Set<UUID>) -> Bool {
        isFlagged(item) && !checked.contains(item.id)
    }

    /// What goes into `PantryItem.confirmed` when "Add" is tapped: confirmed unless it was flagged and never checked,
    /// so the Kitchen tab can still ask about it. The labelled sample is always confirmed (it is not the cook's food).
    static func confirmed(_ item: ScannedItem, checked: Set<UUID>, sample: Bool) -> Bool {
        sample || !needsCheck(item, checked: checked)
    }

    /// How many included items still say "Check this".
    static func toCheck(_ items: [ScannedItem], checked: Set<UUID>) -> Int {
        items.filter { $0.include && needsCheck($0, checked: checked) }.count
    }

    /// A blank item for "Add something it missed": the cook names it. Sure (confidence 1), since the cook said so.
    static func blankItem() -> ScannedItem {
        // A blank category and place: the name decides them (`foodCategory`, `storage`) until the cook picks one.
        var item = ScannedItem(name: "", quantity: 1, unit: "", category: "", location: "", shelfLifeDays: 7)
        item.confidence = 1
        item.brand = ""
        item.variety = ""
        return item
    }
}
