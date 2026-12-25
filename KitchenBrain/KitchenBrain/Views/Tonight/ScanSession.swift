// ScanSession.swift
// Kitchen Brain, direction "Pilot": one scan, from the photo to the kitchen (screens spec 7, spec (d8), (h5) and
// (f7); KB-01, KB-07, KB-13, KB-16, KB-22, PERF-02, PERF-03 and the PERF-16 scan points). Package V2.
//
// The session decides and the screens (ScanGroceriesView and its panels) only draw it. Photo work, crops and file
// writes run in detached tasks; SwiftData stays on the main actor. Every string is in ScanText.swift.

import Accessibility
import AVFoundation
import Foundation
import Observation
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

// MARK: - Pieces of a scan

/// The photo of one scan: the exact upload (the 1600 px JPEG, spec (h5) step 4) and those same bytes decoded for the
/// screen. Kept until the cover closes, so "Try again" sends the same bytes with no new encode (KB-07).
struct ScanPhoto: @unchecked Sendable {
    let jpeg: Data
    let image: UIImage
    let source: ScanSource
}

/// Where a photo came from, so "Choose another" goes back the same way. `.video`: a frame of a video scan.
enum ScanSource: String, Sendable {
    case camera, library, shot, video
}

/// What one scan sent: one photo, the frames of one video, or several photos ("Sous" round), in order, exactly as sent.
enum ScanUpload: @unchecked Sendable {
    case photo(Data)
    case frames([Data])
    case photos([Data])
}

/// "Sous" round: one photo in the camera's tray, before the read. `jpeg` is the exact upload (1600 px); `thumb` is
/// the tray's small picture of the same bytes.
struct ScanShot: Identifiable, @unchecked Sendable {
    let id = UUID()
    let jpeg: Data
    let thumb: UIImage
}

/// Why a photo could not be used (7.5).
enum ScanProblem: Equatable, Sendable {
    /// The camera or the library gave nothing readable.
    case unopenable
    /// The bytes did not become the 1600 px JPEG.
    case unpreparable
    /// The recording failed, or gave no frame that could be read (CEO round).
    case unreadableVideo

    var meta: String {
        switch self {
        case .unopenable: return ScanText.unopenedMeta
        case .unpreparable: return ScanText.unpreparedMeta
        case .unreadableVideo: return ScanText.unreadableVideoMeta
        }
    }

    var head: String {
        self == .unreadableVideo ? ScanText.videoUnreadHead : ScanText.unopenedHead
    }
}

/// Where the flow is (screens spec 7).
enum ScanStage: Equatable {
    /// Before `.task` ran: black, and the close button.
    case starting
    /// 7.1 The camera.
    case camera
    /// No camera on this device (7.1): the library is up, or was closed without a pick.
    case library
    /// 7.5 Camera access is off.
    case cameraOff
    /// 7.2 Reading, at a phase.
    case working(ScanPhase)
    /// 7.2 Stop.
    case stopped
    /// 7.3 No AI key: nothing was sent.
    case needsKey
    /// 7.3 After Settings, with a key now saved: "Try again" sends the same JPEG.
    case keySaved
    /// 7.5 The AI failed.
    case failed(AIFailure)
    /// 7.5 The photo could not be opened or prepared.
    case photoProblem(ScanProblem)
    /// 7.4 Found items.
    case found
    /// 7.4 Nothing found.
    case nothingFound
}

/// The item the small editor is open on (KB-13).
struct ScanEditTarget: Identifiable, Hashable {
    let id: UUID
}

/// Crops cut, saved and decoded together off main: the crop files already in `ItemPhotoStore` (by item) for the
/// kitchen rows, and the 120 px images for the screen.
private struct ScanCrops: @unchecked Sendable {
    var names: [UUID: String] = [:]
    var images: [UUID: UIImage] = [:]
}

// MARK: - The session

/// One scan (spec (d8)): the phase, the JPEG, the result, the crops and the save. `@MainActor`, so SwiftData and
/// the screens read it directly; everything slow runs detached and comes back through `attempt`, so an answer that
/// arrives after Stop, Retake or Close is dropped.
@MainActor @Observable final class ScanSession {
    // MARK: What the screens draw

    private(set) var stage: ScanStage = .starting
    /// The prepared photo. It stays until a new one replaces it or the cover closes (7.5).
    private(set) var photo: ScanPhoto?
    private(set) var result: ScanResult?
    /// The found items as the cook edits them: `include` (a tap on a crop or a check) and the small editor (KB-13).
    var items: [ScannedItem] = []
    /// Item crops decoded at 120 px off main ((h6)). They arrive after the list and fade in.
    private(set) var crops: [UUID: UIImage] = [:]
    /// 7.4 mode choice (KB-13): `.replace` for a fridge photo, else `.add`. The sample has no choice: it only adds.
    var mode: StockMode = .add
    /// The found panel at its large height (7.4 `.large`); the sample opens there.
    var showsAllItems = false
    private(set) var isSaving = false
    /// True from the shutter until the new photo is ready: the frozen camera stays on screen meanwhile.
    private(set) var capturing = false
    private(set) var hasCamera = true
    /// The provider the AI messages name: `AIFailure(error).message(provider:)` (KB-22).
    private(set) var providerLabel = AIProvider.gemini.label
    /// DEBUG shots only: a still picture in place of the live camera. Nil in the app.
    private(set) var cameraStill: UIImage?

    // MARK: Photos ("Sous" round)

    /// The photos taken (or picked) this time, in order, at most `ScanPhotosTiming.maxPhotos`. The shutter adds one and
    /// the camera stays up; "Read N photos" sends them all in one call (`finishPhotos`). They stay in the tray after a
    /// failed read, so "Back to the camera" can add or remove one and read again.
    private(set) var shots: [ScanShot] = []
    /// Photos between the shutter and the tray (being made into their upload off main).
    private(set) var pendingShots = 0
    /// One line on the camera when a photo could not be used ("That photo didn't work"); clears on the next shutter.
    private(set) var shotNote: String?

    /// The photos as they are sent.
    var photos: [Data] { shots.map(\.jpeg) }
    /// Room for another photo (taken or still being made).
    var canTakeMorePhotos: Bool { shots.count + pendingShots < ScanPhotosTiming.maxPhotos }

    // MARK: Video and the confirm step (CEO round, package SCAN)

    /// "Sous" round: `.photos` (several photos, then one read) is the default and the only choice the camera shows.
    /// Kept while the cover is open, so Retake comes back to the same choice.
    private(set) var captureMode: ScanCaptureMode = .photos
    /// True while the camera records a video (the stage stays `.camera`).
    private(set) var isRecording = false
    /// True while several pictures are being read or shown (a photos scan, or an old video scan): the panels speak of
    /// photos, and the boxes follow `coverFrame`.
    private(set) var isVideoScan = false
    /// The photos (or a video's frames) as sent, in order; empty for a single photo.
    private(set) var videoFrames: [Data] = []
    /// The frame behind the panel, an index in `videoFrames`; its boxes are the ones drawn.
    private(set) var coverFrame = 0
    /// One line of advice after a video (the AI's tip, or "too dark" from the frames); nil when all was fine.
    private(set) var coaching: String?
    /// True when the last scan went out as a tester's quick one: the results then say it can miss things.
    private var wasQuick = false
    /// Flagged items the cook opened or changed: no longer "Check this", and added as confirmed.
    private(set) var checked: Set<UUID> = []

    // Presentations, bound by ScanGroceriesView.
    var isShowingLibrary = false
    var isShowingSettings = false
    var editing: ScanEditTarget?

    // MARK: Private state

    /// This answer's crop files, saved in `ItemPhotoStore` as soon as they are cut, so "Add" only points the new rows
    /// at files that are already there (spec (h7)). A file no row takes is left to the launch's orphan sweep (spec (c4)).
    @ObservationIgnored private var cropNames: [UUID: String] = [:]
    /// `KitchenAI.isUsingDemo`, read once in `.task` (spec (d8)) and again when Settings closes (7.3).
    @ObservationIgnored private var keyLookup: Task<Bool, Never>?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var clock: Task<Void, Never>?
    /// Cuts, saves and decodes this answer's crops; "Add" waits for it when they are not saved yet.
    @ObservationIgnored private var cropping: Task<Void, Never>?
    /// Bumped by every new photo, Try again, Stop, Retake, the sample and Close; late answers compare against it.
    @ObservationIgnored private var attempt = 0
    /// What the last scan sent, so Try again sends the same bytes (a photo or a video's frames).
    @ObservationIgnored private var lastUpload: ScanUpload?
    /// The cover closed: a recording that finishes after that is thrown away.
    @ObservationIgnored private var isClosed = false
    /// The kept frames were mostly dark.
    @ObservationIgnored private var clipIsDark = false
    /// The item the editor was last opened on, for `editorClosed()`.
    @ObservationIgnored private var lastEdited: UUID?
    /// When the cook took or picked the photo (PERF-16 `scan.total`); nil once that scan is logged.
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var lastSource: ScanSource = .camera
    @ObservationIgnored private var didStart = false
    /// DEBUG shots replace `start()`: no camera, Keychain, network, AI or permission prompt.
    @ObservationIgnored private var startOverride: ((ScanSession) async -> Void)?

    /// Cheap and side-effect free: SwiftUI may make one per body pass of the presenter.
    init() {}

    // MARK: Reading the stage

    /// The reading phase while one runs (7.2), nil otherwise. Setting it shows the reading panel at that phase.
    var phase: ScanPhase? {
        get {
            if case .working(let current) = stage { return current }
            return nil
        }
        set {
            if let newValue { stage = .working(newValue) }
        }
    }

    var isSample: Bool { result?.isSample ?? false }
    var includedCount: Int { items.filter(\.include).count }
    /// Included items still flagged "Check this".
    var toCheckCount: Int { ScanConfirmRule.toCheck(items, checked: checked) }

    /// True when the row should say "Check this".
    func needsCheck(_ item: ScannedItem) -> Bool { ScanConfirmRule.needsCheck(item, checked: checked) }

    /// The items whose boxes belong on the photo behind the panel: all of a photo's, a video's on the cover frame.
    var boxedItems: [ScannedItem] {
        guard !videoFrames.isEmpty else { return items }
        return items.filter { ScanMerge.frameIndex(of: $0, frameCount: videoFrames.count) == coverFrame }
    }

    /// The live camera fills the screen: the camera stage, and from the shutter until the photo is ready.
    var showsCamera: Bool {
        switch stage {
        case .camera: return true
        case .working(.preparing): return capturing
        default: return false
        }
    }

    /// The photo fills the top of the screen behind the panel (7.2 to 7.5). The sample has no photo (7.4).
    var showsPhoto: Bool {
        guard photo != nil, !showsCamera else { return false }
        switch stage {
        case .working, .stopped, .needsKey, .keySaved, .failed, .nothingFound: return true
        case .found: return !isSample
        case .starting, .camera, .library, .cameraOff, .photoProblem: return false
        }
    }

    /// The sample's surface background (7.4): no photo, and dark close and status bar.
    var showsSurface: Bool { stage == .found && isSample }

    // MARK: Start

    /// Called once from the cover's `.task`. Opens the camera at once (7.1 DECISION), the camera-off screen when
    /// access is off (7.5), or the library when there is no camera (7.1).
    func start() async {
        guard !didStart else { return }
        didStart = true
        if let startOverride {
            await startOverride(self)
            return
        }
        keyLookup = lookUpKey()
        hasCamera = UIImagePickerController.isSourceTypeAvailable(.camera)
        guard hasCamera else {
            stage = .library
            // The cover is still coming up; the library sheet waits for it.
            try? await Task.sleep(nanoseconds: 450_000_000)
            if !Task.isCancelled, stage == .library { isShowingLibrary = true }
            return
        }
        openCamera()
    }

    /// Reads whether there is a key, and the provider's name, off main (both read the Keychain).
    private func lookUpKey() -> Task<Bool, Never> {
        let read = Task.detached(priority: .userInitiated) { () -> ScanKeyState in
            let active = KitchenAI.activeProvider
            return ScanKeyState(usingDemo: active == nil, label: (active ?? AIProvider.selected).label)
        }
        return Task { [weak self] in
            let state = await read.value
            self?.providerLabel = state.label
            return state.usingDemo
        }
    }

    private func openCamera() {
        guard hasCamera else {
            stage = .library
            isShowingLibrary = true
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted:
            showCameraOff()
        case .authorized, .notDetermined:
            stage = .camera
        @unknown default:
            stage = .camera
        }
    }

    // MARK: The camera (spec (h5) steps 1 and 2)

    /// The shutter: the panel shows "Getting the photo ready" in the same frame (spec (h5) step 1) over the frozen
    /// preview, which stays until the photo is ready.
    func shutterTapped() {
        guard stage == .camera else { return }
        if captureMode == .photos {
            photoShutterTapped()
            return
        }
        endWork()
        clearScan()
        photo = nil
        capturing = true
        isVideoScan = false
        lastSource = .camera
        startedAt = Date()
        phase = .preparing
    }

    /// The photo's data from `AVCapturePhoto.fileDataRepresentation()`; nil when the capture failed.
    func cameraFinished(_ data: Data?) {
        if captureMode == .photos {
            photoTaken(data)
            return
        }
        guard capturing, phase == .preparing else { return }
        let mine = attempt
        guard let data else {
            photoFailed(.unopenable)
            return
        }
        work = Task { [weak self] in
            await self?.prepare(data, source: .camera, attempt: mine)
        }
    }

    /// The camera asked for access and the cook said no.
    func cameraDenied() {
        guard stage == .camera else { return }
        capturing = false
        showCameraOff()
    }

    /// The camera could not start (no usable device): the library instead (7.1).
    func cameraUnavailable() {
        guard stage == .camera else { return }
        hasCamera = false
        stage = .library
        isShowingLibrary = true
    }

    // MARK: Photos ("Sous" round)

    /// Photos mode's shutter: the camera stays up (no reading panel yet) and one more photo is on its way to the tray.
    private func photoShutterTapped() {
        guard canTakeMorePhotos else { return }
        if shots.isEmpty, pendingShots == 0 {
            // A fresh set: anything from an earlier read goes.
            clearScan()
            videoFrames = []
            lastUpload = nil
        }
        shotNote = nil
        pendingShots += 1
        lastSource = .camera
        Effects.play(.light)
    }

    /// The camera's bytes for one photo of the set: made into its upload and tray thumbnail off main, then added.
    private func photoTaken(_ data: Data?) {
        guard pendingShots > 0 else { return }
        guard let data else {
            pendingShots -= 1
            shotNote = ScanText.photoFailed
            Effects.play(.error)
            return
        }
        addShots([data], source: .camera)
    }

    /// Makes each picture's upload and thumbnail in one detached task per batch, then appends them in order (up to
    /// the cap). `pendingShots` already counts camera photos; library picks are counted here.
    private func addShots(_ raws: [Data], source: ScanSource) {
        let pixels = CGFloat(ScanTiming.photoPixels)
        let thumbs = CGFloat(ScanPhotosTiming.thumbPixels)
        if source != .camera { pendingShots += raws.count }
        let begin = Date()
        Task { [weak self] in
            let made = await Task.detached(priority: .userInitiated) { () -> [ScanShot?] in
                raws.map { raw in
                    ImagePrep.photoForScan(raw, maxPixel: pixels, thumbPixel: thumbs).map { ScanShot(jpeg: $0.jpeg, thumb: $0.thumb) }
                }
            }.value
            guard let self, !self.isClosed else { return }
            self.pendingShots = max(0, self.pendingShots - raws.count)
            let good = made.compactMap { $0 }
            if good.count < made.count { self.shotNote = ScanText.photoFailed }
            let room = max(0, ScanPhotosTiming.maxPhotos - self.shots.count)
            self.shots.append(contentsOf: good.prefix(room))
            PerfLog.shared.log("scan.prepare", since: begin, note: "\(source.rawValue), \(good.count) of \(raws.count) photos")
            if let number = good.isEmpty ? nil : self.shots.count {
                AccessibilityNotification.Announcement(ScanText.photoAddedSpoken(number)).post()
            }
            // No camera here: the picked photos are read at once.
            if source == .library, self.stage == .library, !self.shots.isEmpty {
                self.finishPhotos()
            }
        }
    }

    /// The tray's remove button.
    func removeShot(_ id: ScanShot.ID) {
        shots.removeAll { $0.id == id }
        shotNote = nil
        Effects.play(.light)
    }

    /// "Read N photos": every photo in one call (`KitchenAIService.scanPhotos`). The answer goes through the video's
    /// frames pipeline: `videoFrames` are the photos, each item's `frame` is its photo, and the photo with the most
    /// finds goes behind the panel with its boxes.
    func finishPhotos() {
        guard !shots.isEmpty, pendingShots == 0, stage == .camera || stage == .library else { return }
        endWork()
        clearScan()
        let jpegs = photos
        videoFrames = jpegs
        coverFrame = 0
        clipIsDark = false
        isVideoScan = true
        capturing = false
        startedAt = Date()
        phase = .preparing
        Effects.play(.primary)
        let mine = attempt
        let pixels = CGFloat(ScanTiming.photoPixels)
        let first = jpegs[0]
        work = Task { [weak self] in
            let cover = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                ImagePrep.thumbnail(first, maxPixel: pixels)
            }.value
            guard let self, mine == self.attempt, !Task.isCancelled else { return }
            if let cover { self.photo = ScanPhoto(jpeg: first, image: cover, source: .camera) }
            await self.send(.photos(jpegs), attempt: mine)
        }
    }

    // MARK: Video (CEO round, package SCAN)

    /// The Video / Photo switch on the camera.
    func setCaptureMode(_ newMode: ScanCaptureMode) {
        guard !isRecording, stage == .camera else { return }
        captureMode = newMode
    }

    /// The camera started recording: anything from an earlier scan is cleared.
    func recordingStarted() {
        guard stage == .camera else { return }
        endWork()
        clearScan()
        photo = nil
        isRecording = true
    }

    /// The recording ended (on Stop, or on its own at 20 s): pick the frames off main, then send them. `url` is nil
    /// when the recording failed. The file is deleted once its frames are read.
    func videoFinished(_ url: URL?) {
        isRecording = false
        guard !isClosed, stage == .camera else {
            ScanVideoFrames.discard(url)
            return
        }
        endWork()
        clearScan()
        photo = nil
        capturing = true
        isVideoScan = true
        lastSource = .video
        startedAt = Date()
        phase = .preparing
        let mine = attempt
        guard let url else {
            photoFailed(.unreadableVideo)
            return
        }
        work = Task { [weak self] in
            await self?.prepareVideo(url, attempt: mine)
        }
    }

    /// `ScanVideoFrames.extract` in a detached task that stops with this one (Stop, Retake, Close); PerfLog
    /// "scan.frames".
    private func prepareVideo(_ url: URL, attempt mine: Int) async {
        let begin = Date()
        let picking = Task.detached(priority: .userInitiated) { () -> ScanVideoClip? in
            let clip = await ScanVideoFrames.extract(from: url)
            ScanVideoFrames.discard(url)
            return clip
        }
        let clip = await withTaskCancellationHandler {
            await picking.value
        } onCancel: {
            picking.cancel()
        }
        guard mine == attempt, !Task.isCancelled else { return }
        let note = clip.map { "\($0.frames.count) frames from \(Int($0.seconds)) s" } ?? "failed"
        PerfLog.shared.log("scan.frames", since: begin, note: note)
        guard let clip else {
            photoFailed(.unreadableVideo)
            return
        }
        videoFrames = clip.frames
        coverFrame = clip.coverIndex
        clipIsDark = clip.isDark
        photo = ScanPhoto(jpeg: clip.frames[clip.coverIndex], image: clip.cover, source: .video)
        capturing = false
        await send(.frames(clip.frames), attempt: mine)
    }

    // MARK: The confirm step (CEO round, package SCAN)

    /// "Add something it missed": a blank row, opened in the editor at once. From "Nothing found" too.
    func addMissed() {
        guard stage == .found || stage == .nothingFound, !isSaving else { return }
        if result == nil { result = ScanResult(items: [], summary: "", kind: "fridge") }
        let item = ScanConfirmRule.blankItem()
        items.append(item)
        checked.insert(item.id)
        stage = .found
        showsAllItems = true
        edit(item.id)
    }

    /// Takes the item out of this scan (the editor's "Remove from this scan").
    func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        checked.remove(id)
        if editing?.id == id { editing = nil }
        Effects.play(.light)
    }

    /// The editor closed: the item counts as checked; a row the cook added but never named goes away.
    func editorClosed() {
        guard let id = lastEdited else { return }
        lastEdited = nil
        guard let item = item(id) else { return }
        if Self.trimmed(item.name).isEmpty {
            items.removeAll { $0.id == id }
            checked.remove(id)
        } else {
            checked.insert(id)
        }
    }

    // MARK: The library (spec (h5) step 3, KB-16)

    /// "Sous" round: the multi-select picker's onChange. In photos mode the picks join the tray (up to the cap); with
    /// no camera they are read at once. No photo is decoded on main.
    func libraryPicked(_ picked: [PhotosPickerItem]) {
        guard !picked.isEmpty else { return }
        guard captureMode == .photos else {
            libraryPicked(picked.first)
            return
        }
        let room = max(0, ScanPhotosTiming.maxPhotos - shots.count - pendingShots)
        let chosen = Array(picked.prefix(room))
        guard !chosen.isEmpty else { return }
        if shots.isEmpty, pendingShots == 0 {
            clearScan()
            videoFrames = []
            lastUpload = nil
        }
        lastSource = .library
        shotNote = nil
        pendingShots += chosen.count
        Task { [weak self] in
            var raws: [Data] = []
            for item in chosen {
                if let data = try? await item.loadTransferable(type: Data.self) { raws.append(data) }
            }
            guard let self, !self.isClosed else { return }
            self.pendingShots = max(0, self.pendingShots - chosen.count)
            if raws.count < chosen.count { self.shotNote = ScanText.photoFailed }
            guard !raws.isEmpty else {
                if self.stage == .library { self.photoFailed(.unopenable) }
                return
            }
            self.addShots(raws, source: .library)
        }
    }

    /// The PhotosPicker's onChange. The phase is `.loadingPhoto` before `loadTransferable` is awaited (KB-16), and
    /// no photo is decoded on main.
    func libraryPicked(_ item: PhotosPickerItem?) {
        guard let item else { return }
        endWork()
        clearScan()
        photo = nil
        capturing = false
        lastSource = .library
        isVideoScan = false
        startedAt = Date()
        phase = .loadingPhoto
        let mine = attempt
        work = Task { [weak self] in
            let data: Data? = try? await item.loadTransferable(type: Data.self)
            guard let self, mine == self.attempt, !Task.isCancelled else { return }
            guard let data else {
                self.photoFailed(.unopenable)
                return
            }
            await self.prepare(data, source: .library, attempt: mine)
        }
    }

    // MARK: Prepare and send (spec (h5) steps 4 to 7)

    /// The 1600 px JPEG, made and decoded in one detached task (PERF-02); PerfLog "scan.prepare".
    private func prepare(_ raw: Data, source: ScanSource, attempt mine: Int) async {
        phase = .preparing
        let begin = Date()
        let pixels = CGFloat(ScanTiming.photoPixels)
        let made = await Task.detached(priority: .userInitiated) { () -> ScanPhoto? in
            guard let jpeg = ImagePrep.jpegForUpload(data: raw, maxPixel: pixels),
                  let image = ImagePrep.thumbnail(jpeg, maxPixel: pixels) else { return nil }
            return ScanPhoto(jpeg: jpeg, image: image, source: source)
        }.value
        guard mine == attempt, !Task.isCancelled else { return }
        let note = made.map { "\(source.rawValue), \(raw.count / 1024) KB to \($0.jpeg.count / 1024) KB" }
        PerfLog.shared.log("scan.prepare", since: begin, note: note ?? "\(source.rawValue), failed")
        guard let made else {
            photoFailed(.unpreparable)
            return
        }
        photo = made
        capturing = false
        await send(.photo(made.jpeg), attempt: mine)
    }

    /// Sends the photo inside the 45 s deadline (PERF-03), or a video's frames inside 75 s, unless there is no key:
    /// then nothing is sent (7.3, KB-01).
    private func send(_ upload: ScanUpload, attempt mine: Int) async {
        lastUpload = upload
        let lookup = keyLookup ?? lookUpKey()
        keyLookup = lookup
        let usingDemo = await lookup.value
        guard mine == attempt, !Task.isCancelled else { return }
        if usingDemo {
            showNeedsKey()
            return
        }
        phase = .sending
        wasQuick = KitchenServer.isActive && KitchenServer.scanKind == .quick
        startClock(attempt: mine)
        do {
            let answer: ScanResult
            switch upload {
            case .photo(let jpeg):
                answer = try await AIDeadline.run(seconds: ScanTiming.deadline) {
                    try await KitchenAI.make().scanGroceries(jpeg: jpeg)
                }
            case .frames(let frames):
                answer = try await AIDeadline.run(seconds: ScanVideoTiming.deadline) {
                    try await KitchenAI.make().scanVideoFrames(frames)
                }
            case .photos(let jpegs):
                answer = try await AIDeadline.run(seconds: ScanPhotosTiming.deadline) {
                    try await KitchenAI.make().scanPhotos(jpegs)
                }
            }
            guard mine == attempt, !Task.isCancelled else { return }
            clock?.cancel()
            AIPause.clear()
            // As before the redesign: a real answer counts (a no-op while `Membership.demoAllAccess`, KB-20).
            Membership.shared.charge(.photoScan)
            logTotal(answer.items.isEmpty ? "nothing found" : "found \(answer.items.count)")
            show(answer, upload: upload, attempt: mine)
        } catch {
            // Stop, Retake, Close or a newer try own the screen now.
            guard mine == attempt else { return }
            clock?.cancel()
            failed(AIFailure(error))
        }
    }

    private func failed(_ failure: AIFailure) {
        switch failure {
        case .noKey:
            // DemoAIError.needsKey or a key that went missing: the needs-key screen (7.3).
            showNeedsKey()
        case .cancelled:
            stage = .stopped
            logTotal("stopped")
        case .keyRejected, .quotaUsedUp, .rateLimited, .offline, .timedOut, .busy, .unreadable, .declined, .other:
            AIPause.note(failure)
            stage = .failed(failure)
            logTotal("failed, \(failure.logName)")
            Effects.play(.error)
        }
    }

    /// "Sending" → "Reading your groceries" at 1.5 s → "Still reading" at 10 s (spec (h5) step 6). The meter moves
    /// only on these changes.
    private func startClock(attempt mine: Int) {
        clock?.cancel()
        let begin = Date()
        clock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self, mine == self.attempt, let current = self.phase, current.isSending else { return }
                let next = ScanPhase.sendingPhase(after: Date().timeIntervalSince(begin))
                if next != current { self.phase = next }
                if next == .stillReading { return }
            }
        }
    }

    // MARK: The answer (7.4, spec (h5) step 8, (f7))

    private func show(_ answer: ScanResult, jpeg: Data?, attempt mine: Int) {
        show(answer, upload: jpeg.map { ScanUpload.photo($0) }, attempt: mine)
    }

    /// CEO round: the answer opens as the confirm step (the list, opened up), with one row per thing
    /// (`ScanMerge`: a video can show the same pack in two frames), and the video's advice above it.
    private func show(_ answer: ScanResult, upload: ScanUpload?, attempt mine: Int) {
        result = answer
        items = ScanMerge.merged(answer.items)
        crops = [:]
        cropNames = [:]
        checked = []
        coaching = answer.coaching ?? (isVideoScan && clipIsDark ? ScanText.videoTooDark : nil)
            ?? (wasQuick && !answer.isSample ? TesterText.quickNote : nil)
        // 7.4: `.replace` for a fridge photo, else `.add`. The sample always adds: it only puts in new rows
        // (`ScanSampleRule`), so it has no mode choice.
        mode = answer.isFridgePhoto && !answer.isSample ? .replace : .add
        showsAllItems = true
        guard !items.isEmpty else {
            stage = .nothingFound
            Effects.play(.error)
            return
        }
        stage = .found
        if !answer.isSample { Effects.play(.success) }
        switch upload {
        case .photo(let jpeg):
            cutCrops(from: [jpeg], items: items, attempt: mine)
        case .frames(let frames), .photos(let frames):
            cutCrops(from: frames, items: items, attempt: mine)
            showCover(ScanMerge.coverFrame(items, frameCount: frames.count), of: frames, attempt: mine)
        case nil:
            break
        }
    }

    /// Puts the frame that shows the most finds behind the panel, decoded off main.
    private func showCover(_ index: Int, of frames: [Data], attempt mine: Int) {
        guard index != coverFrame, index >= 0, index < frames.count else { return }
        let jpeg = frames[index]
        let pixels = CGFloat(ScanVideoTiming.framePixels)
        Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                ImagePrep.thumbnail(jpeg, maxPixel: pixels)
            }.value
            guard let self, mine == self.attempt, let image else { return }
            self.coverFrame = index
            self.photo = ScanPhoto(jpeg: jpeg, image: image, source: self.captureMode == .photos ? .camera : .video)
        }
    }

    /// `ItemCropper`, the crop files and the 120 px decode, detached ((f7), (h6)). The rows show at once; the crops
    /// fade in. Each crop is saved with `ItemPhotoStore` as soon as it is cut, so "Add" writes no file before the
    /// cover closes (spec (h7)).
    /// `jpegs` is one photo, or a video's frames: each item is cut from the frame its box belongs to
    /// (`ScanMerge.frameIndex`).
    private func cutCrops(from jpegs: [Data], items found: [ScannedItem], attempt mine: Int) {
        var groups: [Int: [ScannedItem]] = [:]
        for item in found where item.cropRect != nil {
            guard let frame = ScanMerge.frameIndex(of: item, frameCount: jpegs.count) else { continue }
            groups[frame, default: []].append(item)
        }
        guard !groups.isEmpty else { return }
        let pixels = CGFloat(ScanTiming.cropPixels)
        cropping?.cancel()
        let making: Task<ScanCrops, Never> = Task.detached(priority: .userInitiated) { () -> ScanCrops in
            var crops = ScanCrops()
            let store = ItemPhotoStore.shared
            for (frame, boxed) in groups {
                for (id, data) in ItemCropper.crops(fromJPEG: jpegs[frame], items: boxed) {
                    if let name = try? store.save(data) { crops.names[id] = name }
                    if let image = ImagePrep.thumbnail(data, maxPixel: pixels) { crops.images[id] = image }
                }
            }
            return crops
        }
        cropping = Task { [weak self] in
            let made = await making.value
            guard let self, mine == self.attempt, !Task.isCancelled else { return }
            self.cropNames = made.names
            self.crops = made.images
        }
    }

    /// A tap on a crop or a check (7.4): in or out, with a light haptic.
    func toggle(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].include.toggle()
        Effects.play(.light)
    }

    /// The small editor's changes (KB-13). Nothing is saved to the kitchen here.
    func update(_ item: ScannedItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
        // A change is the cook's word on it: no longer "Check this".
        checked.insert(item.id)
    }

    func edit(_ id: UUID) {
        lastEdited = id
        editing = ScanEditTarget(id: id)
    }

    func item(_ id: UUID) -> ScannedItem? {
        items.first { $0.id == id }
    }

    // MARK: The key: "Add <n> to Kitchen" (7.4)

    /// Whether "Add" can save now: found items, at least one of them included and named, and no save under way.
    var canAdd: Bool {
        !isSaving && stage == .found && result != nil
            && items.contains { $0.include && !Self.trimmed($0.name).isEmpty }
    }

    /// One batch `KitchenStore.stock` with the photo file names (each crop was saved when it was cut), then
    /// `try? context.save()` and the first-scan celebration, in one main-actor turn: the cover closes as soon as this
    /// returns (spec (h7)), and the screen below already has the new rows then (Tonight plans again when the scan
    /// closes). After that, off the cover's way, the last-scan photo is written off main and `ScanEvents.didAdd` is
    /// posted. The sample fridge never changes the cook's own rows (KB-01, KB-18): it adds only the names that are not
    /// in the kitchen yet, as new rows with notes "Sample" (`ScanSampleRule`). Returns how many things went in (a real
    /// scan's included items, the sample's new rows); 0 when none did. After a save `isSaving` stays true, so a second
    /// tap while the cover closes adds nothing.
    @discardableResult
    func add(in context: ModelContext) async -> Int {
        guard canAdd, let result else { return 0 }
        isSaving = true
        let sample = result.isSample
        if !sample, cropNames.isEmpty, let cutting = cropping {
            // "Add" came before the crops were saved: they are a moment away, and each row should keep its photo.
            await cutting.value
        }
        var chosen = items.filter { $0.include && !Self.trimmed($0.name).isEmpty }
        guard !chosen.isEmpty else {
            isSaving = false
            return 0
        }
        let stockMode: StockMode
        if sample {
            // KB-01, KB-18: a name the kitchen already has is left out, as `SampleData.load` does, so no row of the
            // cook's own changes and "Remove sample data" takes every sample row out again. A failed fetch could
            // hide a name that is there, so then nothing goes in.
            guard let pantry = try? context.fetch(FetchDescriptor<PantryItem>()) else {
                isSaving = false
                return 0
            }
            chosen = ScanSampleRule.newItems(chosen, name: { $0.name }, kitchen: pantry.map(\.name))
            stockMode = .add
        } else {
            stockMode = mode
        }
        let names: [UUID: String] = sample ? [:] : cropNames
        let incoming = chosen.map { item in
            StockIncoming(
                name: Self.trimmed(item.name),
                // As before the redesign: an amount the AI left at 0 goes in as 1.
                quantity: item.quantity > 0 ? item.quantity : 1,
                unit: Self.trimmed(item.unit),
                category: item.foodCategory,
                location: item.storage,
                shelfLifeDays: item.shelfLifeDays > 0 ? item.shelfLifeDays : nil,
                photoFileName: names[item.id],
                notes: sample ? "Sample" : nil,
                brand: Self.trimmed(item.brand ?? ""),
                variety: Self.trimmed(item.variety ?? ""),
                // CEO round: the confirm step is the cook's word. Only a flagged item the cook never opened stays
                // unconfirmed, so the Kitchen tab can still ask "Is this right?" about it.
                confirmed: ScanConfirmRule.confirmed(item, checked: checked, sample: sample)
            )
        }
        // One fetch and one save for the batch; a replaced row's old crop goes once that save lands (spec (d8)).
        let inserted = incoming.isEmpty ? 0 : KitchenStore.stock(incoming, mode: stockMode, in: context)
        try? context.save()
        // The rows own their crops now. The crops of items left out stay for the launch's orphan sweep (spec (c4)).
        cropNames = [:]

        // The first real scan, once ever (Effects off: no celebration and no haptic).
        if !sample, Celebration.firstScan.shouldCelebrate() {
            Celebration.firstScan.markCelebrated()
            Effects.play(.success)
        }
        let count = sample ? inserted : chosen.count
        // 6.1: only a real fridge photo that was added becomes the last scan.
        announce(count, lastScan: !sample && result.isFridgePhoto ? photo?.jpeg : nil)
        return count
    }

    /// After the save: the last-scan photo is written off main (Kitchen's strip reads it when it hears the event),
    /// then `ScanEvents.didAdd` goes out on the main thread and the screen below shows the toast.
    private func announce(_ count: Int, lastScan: Data?) {
        let now = Date()
        Task {
            if let lastScan {
                await Task.detached(priority: .userInitiated) { () -> Void in
                    _ = try? LastScan.save(lastScan, at: now, folder: AppFolders.support, defaults: .standard)
                }.value
            }
            NotificationCenter.default.post(name: ScanEvents.didAdd, object: nil,
                                            userInfo: ScanEvents.userInfo(count: count))
        }
    }

    // MARK: Stop, Try again, Retake, the sample

    /// 7.2 Stop: cancels the session's task (the request stops with it).
    func stop() {
        guard phase != nil else { return }
        endWork()
        capturing = false
        stage = .stopped
        logTotal("stopped")
    }

    /// Try again: the same JPEG, no new encode (KB-07). With no photo yet, Retake.
    func retry() {
        let upload: ScanUpload
        if let lastUpload {
            upload = lastUpload
        } else if let photo {
            upload = .photo(photo.jpeg)
        } else {
            retake()
            return
        }
        endWork()
        clearScan()
        startedAt = Date()
        phase = .sending
        let mine = attempt
        work = Task { [weak self] in
            await self?.send(upload, attempt: mine)
        }
    }

    /// Back to the camera (or the library with no camera). The photo stays until a new one replaces it. In photos
    /// mode the tray keeps its photos, so one can be removed or added before reading again.
    func retake() {
        endWork()
        clearScan()
        capturing = false
        isVideoScan = false
        videoFrames = []
        lastUpload = nil
        shotNote = nil
        openCamera()
    }

    /// "Choose another" (7.5): the way the failed photo came.
    func chooseAnother() {
        if lastSource == .library || !hasCamera {
            chooseFromPhotos()
        } else {
            retake()
        }
    }

    func chooseFromPhotos() {
        if captureMode == .photos {
            // From a message panel (nothing found, a failed read): start a fresh set from the camera screen, so the
            // picks land in the tray the cook can see.
            if stage != .camera && stage != .library {
                shots = []
                retake()
            }
        } else {
            captureMode = .photo
        }
        isShowingLibrary = true
    }

    /// "Try the sample fridge" (7.4, KB-01): `DemoKitchenAI.sampleScan`, offline, with or without a key. It never
    /// makes an AI client and never sends anything.
    ///
    /// CEO round: from Video, the sample "video" (`DemoShoppingData.videoScan`: brands, types, one item to check and
    /// a tip), so the confirm step shows what it does.
    func runSample() {
        endWork()
        capturing = false
        isShowingLibrary = false
        isVideoScan = false
        videoFrames = []
        lastUpload = nil
        startedAt = nil
        // "Sous" round: the photos sample is the one with brands, types and one item to check.
        let sample = captureMode == .photo ? DemoKitchenAI.sampleScan : DemoShoppingData.videoScan
        show(sample, upload: nil, attempt: attempt)
    }

    func openSettings() {
        isShowingSettings = true
    }

    /// Settings closed (7.3): read the key again; with one saved now, the needs-key panel offers "Try again".
    func settingsClosed() {
        let lookup = lookUpKey()
        keyLookup = lookup
        Task { [weak self] in
            let usingDemo = await lookup.value
            guard let self, !usingDemo, self.stage == .needsKey else { return }
            self.stage = .keySaved
        }
    }

    /// The cover closed: everything in flight stops (7.2 "Closing the cover at any point cancels too", PERF-03).
    func cancel() {
        let wasWorking = phase != nil
        isClosed = true
        isRecording = false
        endWork()
        capturing = false
        if wasWorking { logTotal("closed") }
    }

    // MARK: Helpers

    private func endWork() {
        attempt += 1
        work?.cancel()
        work = nil
        clock?.cancel()
        clock = nil
        cropping?.cancel()
        cropping = nil
    }

    private func clearScan() {
        result = nil
        items = []
        crops = [:]
        cropNames = [:]
        showsAllItems = false
        editing = nil
        checked = []
        coaching = nil
    }

    private func showNeedsKey() {
        clock?.cancel()
        capturing = false
        stage = .needsKey
        logTotal("needs key")
    }

    private func showCameraOff() {
        stage = .cameraOff
        Effects.play(.error)
    }

    private func photoFailed(_ problem: ScanProblem) {
        capturing = false
        stage = .photoProblem(problem)
        switch problem {
        case .unopenable: logTotal("photo not opened")
        case .unpreparable: logTotal("photo not prepared")
        case .unreadableVideo: logTotal("video not read")
        }
        Effects.play(.error)
    }

    /// PerfLog "scan.total" (PERF-16) from the photo to the outcome, once per photo or Try again.
    private func logTotal(_ outcome: String) {
        guard let startedAt else { return }
        PerfLog.shared.log("scan.total", since: startedAt, note: outcome)
        self.startedAt = nil
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// What the Keychain says, carried out of the detached read.
private struct ScanKeyState: Sendable {
    let usingDemo: Bool
    let label: String
}

private extension AIFailure {
    /// A short name for the PerfLog note.
    var logName: String {
        switch self {
        case .noKey: return "no key"
        case .keyRejected: return "key rejected"
        case .quotaUsedUp: return "quota"
        case .rateLimited: return "rate limited"
        case .offline: return "offline"
        case .timedOut: return "timed out"
        case .busy: return "busy"
        case .unreadable: return "unreadable"
        case .declined: return "declined"
        case .cancelled: return "cancelled"
        case .other: return "other"
        }
    }
}

// MARK: - Kitchen's last-scan strip (6.1)

/// The last fridge photo, decoded for Kitchen's "Scanned at 4:12 PM" strip.
struct LastScanPhoto: @unchecked Sendable {
    let image: UIImage
    let scannedAt: Date
}

extension LastScan {
    /// The last fridge photo decoded at `maxPixel` and when it was added, read off main; nil when there is none.
    /// Pair it with `LastScan.tagText(scannedAt:now:calendar:time:)`, which hides anything older than yesterday.
    static func photo(maxPixel: CGFloat) async -> LastScanPhoto? {
        await Task.detached(priority: .utility) { () -> LastScanPhoto? in
            guard let found = LastScan.load(folder: AppFolders.support, defaults: .standard),
                  let data = try? Data(contentsOf: found.url),
                  let image = ImagePrep.thumbnail(data, maxPixel: maxPixel) else { return nil }
            return LastScanPhoto(image: image, scannedAt: found.scannedAt)
        }.value
    }
}

// MARK: - Screenshot shots (DEBUG)

#if DEBUG
extension ScanSession {
    /// The scan states the screenshot shots draw (wave-2 plan "Screenshot shots"), on the bundled sample fridge
    /// photo. A shot never starts the camera, reads the Keychain, asks for a permission, calls the AI or plays a
    /// sound. `ScanGroceriesView(shot:)` shows one.
    enum Shot: String, CaseIterable, Sendable {
        /// 07b-scan-camera: the camera chrome over the sample photo in place of the live preview.
        case camera
        /// x3-scanning: "Reading your groceries".
        case reading
        /// x3b-scan-key: no AI key.
        case needsKey
        /// x3c-scan-found: the boxes, the crops and "Add 12 to Kitchen".
        case found
        /// x3d-scan-failed: the AI failed (offline).
        case failed
        /// x3e-camera-off: camera access is off.
        case cameraOff
        /// The sample fridge's results at the large height, over the surface.
        case sample
        /// The found panel at its large height, with the mode choice and the rows.
        case foundAll
        case stopped
        case nothingFound
        case keySaved
        /// "Sous" round, scan-photos: the camera with three shelf photos in the tray and "Read 3 photos".
        case photos
        /// "Sous" round, scan-photos-found: the photos' answer over photo 2 of 3, with its boxes.
        case photosFound
    }

    convenience init(shot: Shot) {
        self.init()
        startOverride = { session in await session.play(shot) }
    }

    private func play(_ shot: Shot) async {
        hasCamera = true
        providerLabel = AIProvider.gemini.label
        switch shot {
        case .cameraOff:
            stage = .cameraOff
            return
        case .sample:
            show(DemoKitchenAI.sampleScan, jpeg: nil, attempt: attempt)
            return
        case .photos, .photosFound:
            await playPhotos(shot)
            return
        case .camera, .reading, .needsKey, .found, .failed, .foundAll, .stopped, .nothingFound, .keySaved:
            break
        }
        guard let made = await Self.shotPhoto() else {
            stage = .photoProblem(.unopenable)
            return
        }
        switch shot {
        case .camera:
            cameraStill = made.image
            stage = .camera
        case .reading:
            photo = made
            phase = .reading
        case .needsKey:
            photo = made
            stage = .needsKey
        case .keySaved:
            photo = made
            stage = .keySaved
        case .failed:
            photo = made
            stage = .failed(.offline)
        case .stopped:
            photo = made
            stage = .stopped
        case .nothingFound:
            photo = made
            show(ScanResult(items: [], summary: "", kind: "fridge"), jpeg: nil, attempt: attempt)
        case .found, .foundAll:
            photo = made
            show(Self.shotResult, jpeg: made.jpeg, attempt: attempt)
            showsAllItems = shot == .foundAll
        case .cameraOff, .sample, .photos, .photosFound:
            break
        }
    }

    /// The photos shots: the sample fridge cut into three overlapping shelf photos (top, middle, bottom), as the
    /// camera would have taken them. The found shot reads them as one answer, each item boxed in its own photo.
    private func playPhotos(_ shot: Shot) async {
        let pixels = CGFloat(ScanTiming.photoPixels)
        let thumbs = CGFloat(ScanPhotosTiming.thumbPixels)
        let bands = Self.shotBands
        let made: [ScanShot] = await Task.detached(priority: .userInitiated) { () -> [ScanShot] in
            guard let picture = UIImage(named: "scan-sample-fridge")?.cgImage else { return [] }
            let height = CGFloat(picture.height), width = CGFloat(picture.width)
            return bands.compactMap { band -> ScanShot? in
                let rect = CGRect(x: 0, y: height * band.lowerBound, width: width,
                                  height: height * (band.upperBound - band.lowerBound)).integral
                guard let cut = picture.cropping(to: rect),
                      let jpeg = ImagePrep.jpegForUpload(UIImage(cgImage: cut), maxDimension: pixels),
                      let thumb = ImagePrep.thumbnail(jpeg, maxPixel: thumbs) else { return nil }
                return ScanShot(jpeg: jpeg, thumb: thumb)
            }
        }.value
        guard !made.isEmpty else {
            stage = .photoProblem(.unopenable)
            return
        }
        shots = made
        switch shot {
        case .photos:
            if let image = UIImage(named: "scan-sample-fridge") { cameraStill = image }
            stage = .camera
        default:
            let jpegs = photos
            videoFrames = jpegs
            isVideoScan = true
            coverFrame = 0
            if let cover = await Task.detached(priority: .userInitiated, operation: { () -> UIImage? in
                ImagePrep.thumbnail(jpegs[0], maxPixel: pixels)
            }).value {
                photo = ScanPhoto(jpeg: jpegs[0], image: cover, source: .shot)
            }
            show(Self.shotPhotosResult, upload: .photos(jpegs), attempt: attempt)
        }
    }

    /// The three shelf photos as bands of the sample fridge's height (they overlap, as real shelf photos do).
    private static let shotBands: [ClosedRange<CGFloat>] = [0...0.45, 0.3...0.75, 0.55...1]

    /// `shotResult` spread over the three shelf photos: each item in the band its centre falls in (middle band for
    /// 300 to 700 of 1000), its box moved into that photo.
    private static var shotPhotosResult: ScanResult {
        let items = shotResult.items.map { item -> ScannedItem in
            var copy = item
            guard let box = item.box, box.count == 4 else { return copy }
            let centre = (box[0] + box[2]) / 2
            let index = centre < 300 ? 0 : (centre <= 700 ? 1 : 2)
            let band = shotBands[index]
            let top = Double(band.lowerBound) * 1000, span = Double(band.upperBound - band.lowerBound) * 1000
            copy.frame = index
            copy.box = [(box[0] - top) / span * 1000, box[1], (box[2] - top) / span * 1000, box[3]]
            copy.y = nil
            return copy
        }
        return ScanResult(items: items, summary: "", kind: "fridge",
                          tip: "Nice photos. Next time, take one more of the door shelves.")
    }

    /// The bundled sample fridge photo as a scan photo, made off main the way a real one is.
    private static func shotPhoto() async -> ScanPhoto? {
        let pixels = CGFloat(ScanTiming.photoPixels)
        return await Task.detached(priority: .userInitiated) { () -> ScanPhoto? in
            guard let picture = UIImage(named: "scan-sample-fridge"),
                  let jpeg = ImagePrep.jpegForUpload(picture, maxDimension: pixels),
                  let image = ImagePrep.thumbnail(jpeg, maxPixel: pixels) else { return nil }
            return ScanPhoto(jpeg: jpeg, image: image, source: .shot)
        }.value
    }

    /// The sample fridge's items with boxes drawn around them on the sample photo ([ymin, xmin, ymax, xmax] of 1000),
    /// as a real fridge photo's answer: not a sample, kind "fridge".
    private static var shotResult: ScanResult {
        let boxes: [String: [Double]] = [
            "Salmon fillets": [388, 160, 480, 470],
            "Red bell peppers": [96, 71, 207, 469],
            "Cucumbers": [154, 480, 210, 751],
            "Strawberries": [246, 231, 346, 557],
            "Milk": [510, 568, 738, 745],
            "Eggs": [642, 226, 729, 552],
            "Orange juice": [510, 90, 733, 209],
            "Kale": [771, 77, 929, 392],
            "Romaine lettuce": [771, 419, 942, 729],
            "Lemon curd": [385, 546, 483, 662],
        ]
        let items = DemoKitchenAI.sampleScan.items.map { item -> ScannedItem in
            var copy = item
            copy.box = boxes[item.name]
            return copy
        }
        return ScanResult(items: items, summary: "", kind: "fridge")
    }
}
#endif
