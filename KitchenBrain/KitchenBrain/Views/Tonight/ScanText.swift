// ScanText.swift
// Kitchen Brain, direction "Pilot": the scan's words, phases, timings, box geometry, editor steps and the last-scan
// record (screens spec 7 and 6.1, spec (d8), (h5) and (f7)). Package V2.
//
// Foundation only, so eng/tests/V2a compiles this file as it is on Linux. The screens (ScanGroceriesView and its
// panels) and ScanSession read every string from here, so the copy is written once.

import Foundation

// MARK: - Phases (7.2, spec (h5) steps 1, 3, 4 and 6)

/// Where a scan is between the tap and the answer. The meter moves only when the phase changes, never on a clock.
enum ScanPhase: Equatable, Sendable {
    /// A library photo is loading (`phase = .loadingPhoto` before `loadTransferable` is awaited, KB-16).
    case loadingPhoto
    /// The shutter was tapped, or the photo is being made into the 1600 px JPEG.
    case preparing
    /// The photo is on its way (spec (h5) step 5).
    case sending
    /// 1.5 s after sending starts.
    case reading
    /// 10 s after sending starts.
    case stillReading

    var head: String {
        switch self {
        case .loadingPhoto: return "Opening the photo"
        case .preparing: return "Getting the photo ready"
        case .sending: return "Sending the photo"
        case .reading: return "Reading your groceries"
        case .stillReading: return "Still reading"
        }
    }

    var meta: String {
        switch self {
        case .loadingPhoto, .preparing, .sending: return "One photo, read once."
        case .reading: return "Naming everything I can see."
        case .stillReading: return "You can stop and try again."
        }
    }

    /// The head when several pictures are read together ("Sous" round: the photos scan; the old video scan, which
    /// the camera no longer offers, reads the same way).
    func head(video: Bool) -> String {
        guard video else { return head }
        switch self {
        case .loadingPhoto: return "Opening your photos"
        case .preparing: return "Getting your photos ready"
        case .sending: return "Sending your photos"
        case .reading: return "Reading your kitchen"
        case .stillReading: return "Still reading"
        }
    }

    func meta(video: Bool) -> String {
        guard video else { return meta }
        switch self {
        case .loadingPhoto, .preparing, .sending: return "All your photos, read together."
        case .reading: return "Naming what\u{2019}s there, with brands and types."
        case .stillReading: return "Lots of photos take a little longer. You can stop and try again."
        }
    }

    /// The meter's value for this phase (7.2); a finished scan is 1.
    var meter: Double {
        switch self {
        case .loadingPhoto: return 0.10
        case .preparing: return 0.15
        case .sending: return 0.35
        case .reading: return 0.60
        case .stillReading: return 0.80
        }
    }

    /// True once the photo is on its way, so Stop cancels a request.
    var isSending: Bool {
        switch self {
        case .sending, .reading, .stillReading: return true
        case .loadingPhoto, .preparing: return false
        }
    }

    /// The phase a running send shows `elapsed` seconds after it started (spec (h5) step 6).
    static func sendingPhase(after elapsed: Double) -> ScanPhase {
        if elapsed >= ScanTiming.stillReadingAfter { return .stillReading }
        if elapsed >= ScanTiming.readingAfter { return .reading }
        return .sending
    }
}

/// The clock of one send (spec (h5) steps 5 and 6).
enum ScanTiming {
    /// "Reading your groceries", 1.5 s after sending starts.
    static let readingAfter: Double = 1.5
    /// "Still reading", 10 s after sending starts.
    static let stillReadingAfter: Double = 10
    /// The whole send runs inside `AIDeadline.run(seconds: 45)`.
    static let deadline: Double = 45
    /// The display image and the upload are both at most this many pixels on the long edge.
    static let photoPixels: Double = 1600
    /// Item crops are decoded for the screen at this size, off main (spec (h6): 40 pt at 3x).
    static let cropPixels: Double = 120
    /// Up to 8 boxes on the photo; the others are in the list only (7.4).
    static let boxLimit = 8
}

// MARK: - Copy (screens spec 7)

/// Every string the scan shows. Labels have no full stop; sentences do.
enum ScanText {
    // CEO round: video (package SCAN)
    static let modePhoto = "Photo"
    static let modeVideo = "Video"
    static let modeSpoken = "Capture"
    static let videoHint = "Start at the top shelf and pan down slowly."
    static let recordSpoken = "Start recording"
    static let stopRecordingSpoken = "Stop recording"
    static let recording = "Recording"
    static let lightOff = "Light off"
    static let lightOn = "Light on"
    static let cueStart = "Start at the top shelf."
    static let cuePan = "Now the next shelf, slowly."
    static let cueHoldSteady = "Hold steady on the shelf"
    static let cueSlowDown = "Slow down"
    static let cueCanStop = "Stop when you\u{2019}ve covered every shelf."
    static let unreadableVideoMeta = "That video couldn\u{2019}t be read. Try again, a little slower."
    static let videoTooDark = "Some photos looked dark. Turn on the light or open the door wider next time."
    /// After a failed photos scan: back to the camera, with the photos still in the tray.
    static let recordAgain = "Back to the camera"
    static let videoUnreadHead = "Couldn\u{2019}t read that video"
    static let failedVideoHead = "Couldn\u{2019}t read those photos"

    /// "A few more seconds" when Stop comes before the shortest useful video.
    static func cueKeepGoing(_ seconds: Int) -> String {
        seconds == 1 ? "Keep going, 1 more second." : "Keep going, \(seconds) more seconds."
    }

    /// The last seconds before the recording stops on its own.
    static func cueAlmostDone(_ seconds: Int) -> String {
        seconds == 1 ? "Stopping in 1 second." : "Stopping in \(seconds) seconds."
    }

    /// VoiceOver: "Recording, 7 seconds".
    static func recordingSpoken(_ seconds: Int) -> String {
        seconds == 1 ? "Recording, 1 second" : "Recording, \(seconds) seconds"
    }

    /// "0:07 of 0:20" read as the timer's hint.
    static let recordingLimitHint = "Stops on its own at 20 seconds."

    // CEO round: the confirm step (package SCAN)
    static let confirmMeta = "Check each one, fix anything wrong, then add."
    static let checkThis = "Check this"
    static let checked = "Checked"
    static let addMissed = "Add something it missed"
    static let noBrandYet = "Add brand or type"
    static let checkHint = "Opens it to fix the name, type, brand or amount."
    static let removeItem = "Remove from this scan"

    /// "Found 9 things, 2 to check" / "Found 9 things".
    static func confirmMeta(toCheck: Int) -> String {
        switch toCheck {
        case 0: return confirmMeta
        case 1: return "1 needs a look. Tap it to fix, or add as it is."
        default: return "\(toCheck) need a look. Tap one to fix it, or add as they are."
        }
    }

    // CEO round: the editor's type and brand (package SCAN)
    static let typeLabel = "Type"
    static let typePlaceholder = "Like shredded mozzarella"
    static let brandLabel = "Brand"
    static let brandPlaceholder = "Like Tillamook"
    static let showOptions = "Show common types and brands"
    static let loadingOptions = "Looking up types and brands"
    static let optionsFailed = "Couldn\u{2019}t load types and brands. Type them in instead."
    static let optionsSample = "Sample suggestions. Add \(KitchenServer.keyName) in Settings for any food."
    static let noOptions = "No suggestions for this one. Type it in."

    // 7.1 Camera ("Sous" round: several photos in a row, then one read)
    static let cameraHint = "Take a photo of each shelf, the door, the freezer and the pantry."
    /// Once a photo is in the tray.
    static let cameraHintMore = "Next shelf. Take as many as you need, up to 8."
    static let cameraHintFull = "That\u{2019}s 8. Read them, or remove one to take another."
    static let photoFailed = "That photo didn\u{2019}t work. Take it again."
    static let photos = "Photos"
    static let sample = "Sample"
    static let shutterSpoken = "Take a photo"
    static let trayLabel = "Your photos"

    /// The primary key once there is a photo: "Read 1 photo" / "Read 3 photos".
    static func readKey(_ count: Int) -> String {
        count == 1 ? "Read 1 photo" : "Read \(count) photos"
    }

    /// The shutter's spoken value: "3 photos taken" (nil before the first).
    static func takenSpoken(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return count == 1 ? "1 photo taken" : "\(count) photos taken"
    }

    /// A tray thumbnail's remove button: "Remove photo 2".
    static func removePhotoSpoken(_ number: Int) -> String { "Remove photo \(number)" }

    /// VoiceOver after the shutter: "Photo 3 added".
    static func photoAddedSpoken(_ number: Int) -> String { "Photo \(number) added" }
    static let close = "Close"
    static let flashOff = "Flash off"
    static let flashOn = "Flash on"
    static let flashAuto = "Flash auto"

    // 7.2 Reading
    static let stop = "Stop"
    static let readingCaption = "Nothing is saved until you say so."
    static let stoppedHead = "Stopped"
    static let stoppedMeta = "Nothing was saved."
    static let tryAgain = "Try again"
    static let retake = "Retake"

    // 7.3 No AI key
    static var needsKeyHead: String { KitchenServer.isOn ? "Photo scanning needs your tester code." : "Photo scanning needs an AI key." }
    static let needsKeyMeta = "Add one in Settings, or try the sample fridge to see how it works."
    static let openSettings = "Open Settings"
    static let trySample = "Try the sample fridge"
    /// After Settings closes with a key saved (7.3 "the sheet changes to Try again"). DECISION: the words are V2's.
    static var keySavedHead: String { KitchenServer.isOn ? "Sous is on." : "Your AI key is saved." }
    static let keySavedMeta = "Try again and I\u{2019}ll read your photos."

    // 7.4 Found items
    static let foundMeta = "Tap any to leave it out."
    static let addMode = "Add to it"
    static let replaceMode = "Replace it"
    static let addModeMeta = "Amounts are added to the ones listed."
    static let replaceModeMeta = "Amounts in the photos replace the ones listed."
    static let sampleBanner = "Sample items, not from your photos."
    static let nothingHead = "Nothing found"
    static let nothingMeta = "I couldn\u{2019}t find any food. Try brighter, closer photos."
    /// "Sous" round: the found panel's way to the chat.
    static let askSous = "Add and ask Sous what to make"
    static let askSousPrompt = "What can I make with what I just scanned?"
    static let chooseFromPhotos = "Choose from Photos"
    static let showAll = "Show all items"
    static let showFewer = "Show fewer"
    static let included = "Included"
    static let leftOut = "Left out"
    /// VoiceOver hints are short sentences.
    static let editHint = "Edits the item."
    static let leaveOutHint = "Leaves it out of the kitchen."

    // 7.5 Errors and the camera permission
    static let failedHead = "Couldn\u{2019}t read that photo"
    static let unopenedHead = "Couldn\u{2019}t open that photo"
    static let unopenedMeta = "That photo couldn\u{2019}t be opened."
    static let unpreparedMeta = "That photo couldn\u{2019}t be prepared for upload."
    static let chooseAnother = "Choose another"
    static let cameraOffHead = "Camera access is off"
    static let cameraOffMeta = "Turn on camera access for Kitchen Brain in Settings to scan groceries."

    // No camera on this device (7.1 "the cover opens on the photo library instead"). DECISION: the words are V2's,
    // for when the library is closed without a pick.
    static let noCameraHead = "Choose a photo"
    static let noCameraMeta = "There\u{2019}s no camera I can use here. Pick a photo of the fridge, a receipt or your shopping."

    // The small editor (KB-13)
    static let nameLabel = "What is it?"
    static let namePlaceholder = "Name"
    static let amountLabel = "Amount"
    static let unitLabel = "Unit"
    static let unitPlaceholder = "Unit, like lb or can"
    static let categoryLabel = "Category"
    static let goodForLabel = "Good for"
    static let done = "Done"
    static let less = "Less"
    static let more = "More"

    /// "Found 12 things" / "Found 1 thing" (7.4 head, a label).
    static func foundHead(_ count: Int) -> String {
        count == 1 ? "Found 1 thing" : "Found \(count) things"
    }

    /// "Add 12 to Kitchen" (spec (h5) step 8).
    static func addKey(_ count: Int) -> String { "Add \(count) to Kitchen" }

    /// The toast on the screen below after adding (7.4): "Added 12 things to your kitchen."
    static func addedToast(_ count: Int) -> String {
        count == 1 ? "Added 1 thing to your kitchen." : "Added \(count) things to your kitchen."
    }

    /// The toast when "Add" put nothing new in: every sample item's name was already in the kitchen
    /// (`ScanSampleRule`). DECISION: the words are V2's.
    static let nothingNewToast = "It\u{2019}s all in your kitchen already."

    /// The editor's "Good for" value: "Keeps for months" for 0 or less (the engine's "no date"), "1 day", "5 days".
    static func goodFor(days: Int) -> String {
        if days <= 0 { return "Keeps for months" }
        return days == 1 ? "1 day" : "\(days) days"
    }

    /// The row's spoken label: "Salmon fillets. 2. Use tomorrow. Seafood." from the name and `detailLine`
    /// ("2 · Use tomorrow · Seafood"), so VoiceOver never reads the dots.
    static func spoken(name: String, detail: String) -> String {
        let parts = [name] + detail.components(separatedBy: " \u{00B7} ")
        return parts
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { part in
                guard let last = part.last, ".!?".contains(last) else { return part + "." }
                return part
            }
            .joined(separator: " ")
    }

    /// The row's detail line as shown: it may only wrap before a dot, so a part ("Dairy & Eggs", "Keeps 7 days") is
    /// never split across lines and no line ends on a dot. The spaces inside each part and after each dot become
    /// no-break spaces.
    static func lineBreakingBetweenParts(_ detail: String) -> String {
        detail.components(separatedBy: " \u{00B7} ")
            .map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }
            .joined(separator: " \u{00B7}\u{00A0}")   // a line breaks before a dot, never leaves one hanging
    }
}

// MARK: - The small editor's steps (KB-13)

enum ScanEditSteps {
    /// The amount stepper: quarters below 1, whole steps from 1 (0.5 → 0.75 → 1 → 2; 2.5 → 1.5 → 1 → 0.75).
    /// Never below 0.25 or above 999.
    static func amount(_ value: Double, up: Bool) -> Double {
        let q = value.isFinite ? value : 1
        if up {
            return q < 1 ? min(1, max(0, q) + 0.25) : min(999, q + 1)
        }
        return q > 1 ? max(1, q - 1) : max(0.25, q - 0.25)
    }

    /// The "Good for" stepper in whole days: 0 ("Keeps for months") up to 999.
    static func days(_ value: Int, up: Bool) -> Int {
        let d = max(0, value)
        return up ? min(999, d + 1) : max(0, d - 1)
    }

    /// Typed text as the session keeps it: without spaces or new lines at either end.
    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The typed name, trimmed; a blank one keeps `fallback`, so a found row never loses its name.
    static func name(_ typed: String, fallback: String) -> String {
        let name = trimmed(typed)
        return name.isEmpty ? fallback : name
    }
}

// MARK: - The sample fridge in the kitchen (KB-01, KB-18)

/// The sample fridge never changes the cook's own rows. As `SampleData.load` does, it skips every name that is already
/// in the kitchen (trimmed, in any case, with any unit), so each sample item that goes in is a new row marked "Sample",
/// which "Remove sample data" takes out again.
enum ScanSampleRule {
    /// A name as the kitchen compares it: trimmed and lowercased.
    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The items whose names are not in `kitchen`, in their order.
    static func newItems<Item>(_ items: [Item], name: (Item) -> String, kitchen: [String]) -> [Item] {
        let there = Set(kitchen.map { Self.key($0) })
        return items.filter { !there.contains(Self.key(name($0))) }
    }
}

// MARK: - Boxes on the photo (7.4, spec (f7))

enum ScanGeometry {
    /// Where an image of `imageSize` lands when it fills `frame` (scaledToFill, centred). It may overflow one axis.
    static func fillRect(imageSize: CGSize, in frame: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, frame.width > 0, frame.height > 0 else {
            return CGRect(origin: .zero, size: frame)
        }
        let scale = max(frame.width / imageSize.width, frame.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (frame.width - size.width) / 2, y: (frame.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    /// An item's `cropRect` (0–1, origin top-left) on screen, in the coordinates of `frame`.
    static func boxRect(unit: CGRect, imageSize: CGSize, in frame: CGSize) -> CGRect {
        let fill = fillRect(imageSize: imageSize, in: frame)
        return CGRect(x: fill.minX + unit.minX * fill.width, y: fill.minY + unit.minY * fill.height,
                      width: unit.width * fill.width, height: unit.height * fill.height)
    }

    /// The part of `box` inside `visible`, or nil when less than `minSide` of it shows on either axis.
    static func visiblePart(of box: CGRect, in visible: CGRect, minSide: CGFloat = 24) -> CGRect? {
        let clipped = box.intersection(visible)
        guard !clipped.isNull, clipped.width >= minSide, clipped.height >= minSide else { return nil }
        return clipped
    }

    /// The top of a tag `tagHeight` tall: `gap` below the box, or `gap` above it when below would cross `bottom`.
    static func tagTop(box: CGRect, tagHeight: CGFloat, gap: CGFloat = 8, bottom: CGFloat) -> CGFloat {
        let below = box.maxY + gap
        if below + tagHeight <= bottom { return below }
        return max(0, box.minY - gap - tagHeight)
    }

    /// The leading edge of a tag `tagWidth` wide: the box's, kept `inset` inside a frame `width` wide.
    static func tagLeading(box: CGRect, tagWidth: CGFloat, width: CGFloat, inset: CGFloat = 8) -> CGFloat {
        let maxX = max(inset, width - inset - tagWidth)
        return min(max(box.minX, inset), maxX)
    }

    // MARK: Tags over the boxes

    /// Where each box's tag goes when every box shows at once (7.4). The boxes are drawn first and every tag over
    /// all of them, so each tag takes the first of these spots that covers no other box, no tag placed before it
    /// and nothing in `keepClear` (the close button): `gap` below its box (the spec's place), just inside its top
    /// edge, `gap` above it, beside its top corner (only where nothing is near), just inside its bottom edge. Below
    /// and above, a tag may slide sideways while its middle stays over its box. When every spot covers something,
    /// the tag takes the one that covers least. The box with the fewest free spots chooses first, then top to
    /// bottom. `area` is where tags may go (inside the sides, under the status bar, above the panel); a tag wider
    /// than it is narrowed to it. The frames come back in the order of `boxes`, in their coordinates.
    static func tagFrames(boxes: [CGRect], sizes: [CGSize], area: CGRect, keepClear: [CGRect] = [],
                          gap: CGFloat = 8) -> [CGRect] {
        let count = min(boxes.count, sizes.count)
        let widest = max(0, area.width)
        let fitted = (0..<count).map { index in
            CGSize(width: min(max(0, sizes[index].width), widest), height: max(0, sizes[index].height))
        }
        let zones = keepClear.map { TagObstacle(rect: $0, clearX: 0, clearY: 0, strictClear: 0, weight: 4) }
        // Another box keeps 4 clear at its sides and 10 above and below, so a tag is never taken for that box's
        // label (12 all round for a spot beside a box); a tag keeps 4 clear of other tags and costs most to cover.
        func obstacles(around index: Int, tags: [CGRect]) -> [TagObstacle] {
            let others = boxes.indices.filter { $0 != index }.map { other in
                TagObstacle(rect: boxes[other], clearX: gap / 2, clearY: gap + 2, strictClear: gap + 4, weight: 1)
            }
            let tagged = tags.map { TagObstacle(rect: $0, clearX: gap / 2, clearY: gap / 2, strictClear: gap / 2,
                                                weight: 8) }
            return others + tagged + zones
        }
        let freeSpots = (0..<count).map { index -> Int in
            let around = obstacles(around: index, tags: [])
            return tagSpots(box: boxes[index], size: fitted[index], area: area, gap: gap, obstacles: around)
                .filter { tagCost($0, obstacles: around) <= 0 }.count
        }
        let order = (0..<count).sorted { first, second in
            (freeSpots[first], boxes[first].minY, boxes[first].minX, first)
                < (freeSpots[second], boxes[second].minY, boxes[second].minX, second)
        }
        var frames = Array(repeating: CGRect.zero, count: count)
        var placed: [CGRect] = []
        for index in order {
            let around = obstacles(around: index, tags: placed)
            let spots = tagSpots(box: boxes[index], size: fitted[index], area: area, gap: gap, obstacles: around)
            let frame = cheapestSpot(spots, obstacles: around)
                ?? fallbackTagFrame(box: boxes[index], size: fitted[index], area: area, gap: gap)
            frames[index] = frame
            placed.append(frame)
        }
        return frames
    }

    /// Something a tag keeps off: the room it keeps around it (`strictClear` for a spot beside a box) and what
    /// covering a square point of it costs.
    private struct TagObstacle {
        let rect: CGRect
        let clearX: CGFloat
        let clearY: CGFloat
        let strictClear: CGFloat
        let weight: CGFloat
    }

    /// A place a tag could go. A strict one (beside its box) only counts when it covers nothing at all.
    private struct TagSpot {
        let frame: CGRect
        let strict: Bool
    }

    /// A line a tag could sit on: its top, the range its leading edge may slide in, and where it would start.
    private struct TagRow {
        let top: CGFloat
        let lowest: CGFloat
        let highest: CGFloat
        let preferred: CGFloat
        let alternate: CGFloat
        let strict: Bool
    }

    /// Every spot inside `area` for a tag of `size` around `box`, best first: below, inside the top, above, beside
    /// (trailing, then leading), inside the bottom.
    private static func tagSpots(box: CGRect, size: CGSize, area: CGRect, gap: CGFloat,
                                 obstacles: [TagObstacle]) -> [TagSpot] {
        let width = size.width
        let height = size.height
        let lowest = area.minX
        let highest = max(lowest, area.maxX - width)
        // Below and above: the tag's middle stays over the box, and it starts at the box's leading edge if it can.
        let leading = min(max(box.minX, lowest), highest)
        let slideFrom = max(box.minX - width / 2, lowest)
        let slideTo = min(box.maxX - width / 2, highest)
        func outside(_ top: CGFloat) -> TagRow {
            guard slideFrom <= slideTo else {
                return TagRow(top: top, lowest: leading, highest: leading, preferred: leading, alternate: leading,
                              strict: false)
            }
            return TagRow(top: top, lowest: slideFrom, highest: slideTo, preferred: min(max(leading, slideFrom), slideTo),
                          alternate: min(max(box.maxX - width, slideFrom), slideTo), strict: false)
        }
        // Inside: `gap` in from the box's edges, under the area's top and above its bottom.
        let innerTop = max(box.minY + gap, area.minY)
        let innerBottom = min(box.maxY - gap, area.maxY)
        let innerFrom = max(box.minX + gap, lowest)
        let innerTo = min(box.maxX - gap, area.maxX) - width
        let fitsInside = innerBottom - innerTop >= height && innerFrom <= innerTo
        func inside(_ top: CGFloat) -> TagRow? {
            guard fitsInside else { return nil }
            return TagRow(top: top, lowest: innerFrom, highest: innerTo, preferred: innerFrom, alternate: innerTo,
                          strict: false)
        }
        // Beside: level with the box's top, `gap` off its side.
        let besideTop = max(box.minY, area.minY)
        func beside(_ start: CGFloat) -> TagRow {
            TagRow(top: besideTop, lowest: start, highest: start, preferred: start, alternate: start, strict: true)
        }
        let rows: [TagRow?] = [outside(box.maxY + gap), inside(innerTop), outside(box.minY - gap - height),
                               beside(box.maxX + gap), beside(box.minX - gap - width), inside(innerBottom - height)]
        var spots: [TagSpot] = []
        for row in rows.compactMap({ $0 }) {
            for start in tagStarts(on: row, width: width, height: height, obstacles: obstacles) {
                let frame = CGRect(x: start, y: row.top, width: width, height: height)
                if isWithin(frame, area) {
                    spots.append(TagSpot(frame: frame, strict: row.strict))
                }
            }
        }
        return spots
    }

    /// Where a tag on `row` may start, nearest its preferred start first: the preferred and alternate starts, and
    /// just clear of each obstacle level with the row.
    private static func tagStarts(on row: TagRow, width: CGFloat, height: CGFloat,
                                  obstacles: [TagObstacle]) -> [CGFloat] {
        var starts = [row.preferred, row.alternate]
        for obstacle in obstacles
        where obstacle.rect.maxY + obstacle.clearY > row.top && obstacle.rect.minY - obstacle.clearY < row.top + height {
            starts.append(obstacle.rect.maxX + obstacle.clearX)
            starts.append(obstacle.rect.minX - obstacle.clearX - width)
        }
        let inRange = starts
            .filter { $0 >= row.lowest - 0.5 && $0 <= row.highest + 0.5 }
            .map { min(max($0, row.lowest), row.highest) }
        let nearestFirst = inRange.sorted { first, second in
            (abs(first - row.preferred), first) < (abs(second - row.preferred), second)
        }
        var distinct: [CGFloat] = []
        for start in nearestFirst where !distinct.contains(where: { abs($0 - start) < 0.01 }) {
            distinct.append(start)
        }
        return distinct
    }

    /// What a tag at `spot` covers: each obstacle's area under it, grown by the room the obstacle keeps, times its
    /// weight. Zero means the spot is free.
    private static func tagCost(_ spot: TagSpot, obstacles: [TagObstacle]) -> CGFloat {
        var cost: CGFloat = 0
        for obstacle in obstacles {
            let clearX = spot.strict ? obstacle.strictClear : obstacle.clearX
            let clearY = spot.strict ? obstacle.strictClear : obstacle.clearY
            let common = spot.frame.insetBy(dx: -clearX, dy: -clearY).intersection(obstacle.rect)
            if !common.isNull && !common.isEmpty {
                cost += common.width * common.height * obstacle.weight
            }
        }
        return cost
    }

    /// The first free spot; else the one that covers least, leaving out strict spots, which must be free.
    private static func cheapestSpot(_ spots: [TagSpot], obstacles: [TagObstacle]) -> CGRect? {
        var best: (cost: CGFloat, frame: CGRect)?
        for spot in spots {
            let cost = tagCost(spot, obstacles: obstacles)
            if cost <= 0 { return spot.frame }
            if spot.strict { continue }
            if let current = best, current.cost <= cost { continue }
            best = (cost: cost, frame: spot.frame)
        }
        return best?.frame
    }

    /// No spot inside `area` at all: below the box, or above it when below crosses the area's bottom, kept to the
    /// area's sides.
    private static func fallbackTagFrame(box: CGRect, size: CGSize, area: CGRect, gap: CGFloat) -> CGRect {
        let start = min(max(box.minX, area.minX), max(area.minX, area.maxX - size.width))
        let top = tagTop(box: box, tagHeight: size.height, gap: gap, bottom: area.maxY)
        return CGRect(x: start, y: top, width: size.width, height: size.height)
    }

    /// Whether `inner` lies inside `outer`, give or take half a point.
    private static func isWithin(_ inner: CGRect, _ outer: CGRect) -> Bool {
        inner.minX >= outer.minX - 0.5 && inner.maxX <= outer.maxX + 0.5
            && inner.minY >= outer.minY - 0.5 && inner.maxY <= outer.maxY + 0.5
    }
}

// MARK: - What the scan tells the screen below

/// Posted on the main thread after "Add <n> to Kitchen" saved its rows and wrote the last-scan photo. The cover
/// closes as the rows are saved (spec (h7)), so this comes a moment after it. The screen below shows
/// `ScanText.addedToast(count)` (7.4 "Toast on Kitchen"). The count is 0 when the sample fridge put nothing new in
/// (`ScanText.nothingNewToast`).
///
///     .onReceive(NotificationCenter.default.publisher(for: ScanEvents.didAdd)) { note in
///         toast = PilotToastItem(text: ScanText.addedToast(ScanEvents.count(in: note)))
///     }
enum ScanEvents {
    static let didAdd = Notification.Name("KitchenBrain.scanDidAdd")
    /// `userInfo` key: how many things were added (an Int).
    static let countKey = "count"

    static func userInfo(count: Int) -> [String: Int] { [countKey: count] }

    /// The count a `didAdd` notification carries; 0 when it carries none.
    static func count(in note: Notification) -> Int {
        (note.userInfo?[countKey] as? Int) ?? 0
    }
}

// MARK: - The last scan (6.1 DECISION, written by ScanSession for a fridge photo that was added)

/// The last fridge photo and when it was added: `LastScan.jpg` in Application Support (outside ItemPhotos, so the
/// launch sweep of unused crops never removes it) and the `Date` under "pilot.lastScanAt".
enum LastScan {
    static let fileName = "LastScan.jpg"
    static let dateKey = "pilot.lastScanAt"

    static func url(in folder: URL) -> URL { folder.appendingPathComponent(fileName) }

    /// Writes the photo, then the time, so the time never points at a missing photo. File I/O: call it off main.
    static func save(_ jpeg: Data, at date: Date, folder: URL, defaults: UserDefaults) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try jpeg.write(to: url(in: folder), options: .atomic)
        defaults.set(date, forKey: dateKey)
    }

    /// The photo's file and the time, when both exist; nil otherwise. It checks the file: call it off main.
    static func load(folder: URL, defaults: UserDefaults) -> (url: URL, scannedAt: Date)? {
        guard let date = defaults.object(forKey: dateKey) as? Date else { return nil }
        let file = url(in: folder)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return (file, date)
    }

    /// Kitchen's tag (6.1): "Scanned at 4:12 PM" today, "Scanned yesterday at 4:12 PM" yesterday, nil for anything
    /// older (the strip hides). `time` is the clock time as the screen formats it.
    static func tagText(scannedAt: Date, now: Date, calendar: Calendar, time: String) -> String? {
        if calendar.isDate(scannedAt, inSameDayAs: now) {
            return "Scanned at \(time)"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(scannedAt, inSameDayAs: yesterday) {
            return "Scanned yesterday at \(time)"
        }
        return nil
    }
}
