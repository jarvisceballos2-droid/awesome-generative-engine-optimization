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
        case .reading: return "Naming what\u{2019}s there and checking what\u{2019}s fresh."
        case .stillReading: return "You can stop and try again."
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
    // 7.1 Camera
    static let cameraHint = "The fridge, a receipt or your shopping."
    static let photos = "Photos"
    static let sample = "Sample"
    static let shutterSpoken = "Take the photo"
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
    static let needsKeyHead = "Photo scanning needs an AI key."
    static let needsKeyMeta = "Add one in Settings, or try the sample fridge to see how it works."
    static let openSettings = "Open Settings"
    static let trySample = "Try the sample fridge"
    /// After Settings closes with a key saved (7.3 "the sheet changes to Try again"). DECISION: the words are V2's.
    static let keySavedHead = "Your AI key is saved."
    static let keySavedMeta = "Try again and I\u{2019}ll read this photo."

    // 7.4 Found items
    static let foundMeta = "Tap any to leave it out."
    static let addMode = "Add to what\u{2019}s there"
    static let replaceMode = "Replace amounts"
    static let addModeMeta = "Amounts are added to the ones listed."
    static let replaceModeMeta = "Amounts in the photo replace the ones listed."
    static let sampleBanner = "Sample items, not from your photo."
    static let nothingHead = "Nothing found"
    static let nothingMeta = "No groceries found in that photo. Try a clearer shot."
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
