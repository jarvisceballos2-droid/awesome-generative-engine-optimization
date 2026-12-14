// KitchenCamera.swift
// Kitchen Brain, direction "Pilot": the scan's camera (screens spec 7.1, spec (h5) step 2, PERF-04). Package V2.
//
// The live preview fills the screen under white chrome: the top and bottom scrims, the flash (starts off), the hint,
// the shutter, "Photos" and "Sample". The close button belongs to ScanGroceriesView, which draws it above everything.
// The shutter freezes the preview and hands over the photo's bytes as they come from the camera; nothing here
// decodes a photo (ScanSession prepares it off main).

import Accessibility
import AVFoundation
import SwiftUI
import UIKit

/// The camera with its chrome. `ScanGroceriesView` shows it while `ScanSession.showsCamera` is true.
///
/// CEO round (package SCAN): a "Video" / "Photo" switch, Video first. In video mode the shutter records a short video
/// with no sound (so only camera access is asked for): a timer, a ring that fills to 20 s, and live coaching from
/// `ScanVideoCoach` ("Slow down" when the phone turns too fast, "Hold steady on the shelf" between pans).
struct KitchenCameraView: View {
    /// The shutter and the buttons show only while the camera waits for a photo (7.1).
    var showsControls: Bool = true
    /// DEBUG shots: a still picture in place of the live camera. Nothing starts the camera then.
    var still: UIImage? = nil
    /// The shutter was tapped: the reading panel shows in the same frame (spec (h5) step 1).
    let onShutter: () -> Void
    /// The photo's bytes (`fileDataRepresentation()`), or nil when the capture failed.
    let onPhoto: (Data?) -> Void
    let onLibrary: () -> Void
    let onSample: () -> Void
    /// The cook said no to camera access.
    let onDenied: () -> Void
    /// No camera could start.
    let onUnavailable: () -> Void
    /// Photo or video. The session owns the choice; the switch asks for a change through `onMode`.
    var mode: ScanCaptureMode = .photo
    var onMode: (ScanCaptureMode) -> Void = { _ in }
    /// A video started recording.
    var onRecordStarted: () -> Void = {}
    /// The finished video's file (the caller deletes it), or nil when the recording failed.
    var onVideo: (URL?) -> Void = { _ in }

    @StateObject private var camera = CameraController()
    @StateObject private var motion = ScanMotionWatcher()
    @State private var focus: CameraFocusMark?
    @State private var elapsed: Double = 0
    @State private var coach = ScanVideoCoach()
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ScanScrim.backdrop.ignoresSafeArea()
            preview
            if let focus {
                CameraFocusRing()
                    .position(focus.point)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .id(focus.id)
            }
            CameraChrome(
                showsControls: showsControls,
                mode: mode,
                isRecording: camera.isRecording,
                elapsed: elapsed,
                cue: coach.cue,
                flash: camera.flash,
                hasFlash: mode == .video ? camera.hasTorch : (camera.hasFlash || still != nil),
                torchOn: camera.torchOn,
                canShoot: camera.state == .running || still != nil,
                onFlash: { toggleLight() },
                onShutter: { mode == .video ? record() : shoot() },
                onLibrary: { onLibrary() },
                onSample: { onSample() },
                onMode: { onMode($0) }
            )
        }
        .task {
            guard still == nil else { return }
            camera.setMode(mode)
            await camera.start()
        }
        .onDisappear {
            motion.stop()
            camera.stop()
        }
        .onChange(of: mode) { _, newMode in
            camera.setMode(newMode)
        }
        .onChange(of: camera.captured) { _, captured in
            if let captured { onPhoto(captured.data) }
        }
        .onChange(of: camera.recorded) { _, recorded in
            if let recorded { onVideo(recorded.url) }
        }
        .onChange(of: coach.cue) { _, cue in
            guard cue == .slowDown else { return }
            Effects.play(.light)
            AccessibilityNotification.Announcement(ScanText.cueSlowDown).post()
        }
        .task(id: camera.isRecording) { await runClock() }
        .onChange(of: camera.state) { _, state in
            switch state {
            case .denied: onDenied()
            case .unavailable: onUnavailable()
            case .starting, .running: break
            }
        }
    }

    @ViewBuilder private var preview: some View {
        if let still {
            Image(uiImage: still)
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
                .accessibilityHidden(true)
        } else {
            CameraPreview(
                session: camera.session,
                isFrozen: camera.isFrozen,
                onTap: { layerPoint, devicePoint in
                    camera.focus(at: devicePoint)
                    withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
                        focus = CameraFocusMark(point: layerPoint)
                    }
                },
                onPinch: { scale, began in camera.pinch(scale, began: began) }
            )
            .ignoresSafeArea()
            .opacity(camera.state == .running ? 1 : 0)
            .accessibilityHidden(true)
            .task(id: focus?.id) {
                guard focus != nil else { return }
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
                    focus = nil
                }
            }
        }
    }

    private func shoot() {
        if still != nil {
            onShutter()
            return
        }
        guard camera.state == .running, !camera.isCapturing else { return }
        onShutter()
        camera.capture()
    }

    /// Start, or stop once the video is long enough (before that, the coach asks for a few more seconds).
    private func record() {
        guard still == nil else { return }
        if camera.isRecording {
            guard ScanVideoCoach.canStop(elapsed: elapsed) else {
                coach.noteEarlyStop(elapsed: elapsed)
                coach.update(elapsed: elapsed, rate: motion.rate)
                return
            }
            camera.stopRecording()
            Effects.play(.light)
            return
        }
        guard camera.state == .running, camera.mode == .video else { return }
        elapsed = 0
        coach = ScanVideoCoach()
        camera.startRecording()
        Effects.play(.primary)
        onRecordStarted()
    }

    /// While recording: the timer and the coach ten times a second, and the stop at 20 s.
    private func runClock() async {
        guard camera.isRecording else { return }
        let begin = Date()
        motion.start()
        defer { motion.stop() }
        while !Task.isCancelled, camera.isRecording {
            let now = Date().timeIntervalSince(begin)
            elapsed = now
            coach.update(elapsed: now, rate: motion.rate)
            if now >= ScanVideoTiming.maxSeconds {
                camera.stopRecording()
                return
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    /// Photo mode: the flash (off, on, auto). Video mode: the light (torch), on or off.
    private func toggleLight() {
        if mode == .video {
            camera.setTorch(!camera.torchOn)
        } else {
            camera.flash = camera.flash.next
        }
    }
}

// MARK: - Chrome (7.1)

/// The scan's camera colours: the 35% top scrim (`PilotColor.pilotShade`, black 35% in light), the bottom scrim at
/// 45% (7.1 gives a value the tokens do not have), and the black behind a camera or a photo.
enum ScanScrim {
    static let top = PilotColor.pilotShade
    static let bottom = Color.black.opacity(0.45)
    static let backdrop = Color.black
    /// 7.1: the top scrim is 100 pt (the photo scrim's height), the bottom one 180 pt.
    static let topHeight = PilotLayout.photoScrimHeight
    static let bottomHeight: CGFloat = 180
}

/// The camera's white chrome over the preview (7.1).
private struct CameraChrome: View {
    let showsControls: Bool
    let mode: ScanCaptureMode
    let isRecording: Bool
    let elapsed: Double
    let cue: ScanVideoCoach.Cue
    let flash: CameraController.Flash
    let hasFlash: Bool
    let torchOn: Bool
    let canShoot: Bool
    let onFlash: () -> Void
    let onShutter: () -> Void
    let onLibrary: () -> Void
    let onSample: () -> Void
    let onMode: (ScanCaptureMode) -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                LinearGradient(colors: [ScanScrim.top, ScanScrim.top.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: ScanScrim.topHeight)
                Spacer(minLength: 0)
                LinearGradient(colors: [ScanScrim.bottom.opacity(0), ScanScrim.bottom], startPoint: .top,
                               endPoint: .bottom)
                    .frame(height: ScanScrim.bottomHeight + (mode == .video ? 40 : 0))
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            if showsControls {
                VStack(spacing: 0) {
                    ZStack {
                        if isRecording {
                            RecordingClock(elapsed: elapsed)
                                .transition(.opacity)
                        }
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            if hasFlash {
                                FlashButton(symbol: lightSymbol, label: lightLabel, action: onFlash)
                                    .padding(.trailing, PilotSpace.s)
                            }
                        }
                    }
                    .frame(minHeight: PilotLayout.minTarget)
                    Spacer(minLength: 0)
                    CameraBottomBar(mode: mode, isRecording: isRecording, elapsed: elapsed, cue: cue,
                                    canShoot: canShoot, onShutter: onShutter, onLibrary: onLibrary,
                                    onSample: onSample, onMode: onMode)
                }
                .transition(.opacity)
            }
        }
        .foregroundStyle(PilotColor.onInk)
    }

    private var lightSymbol: String {
        guard mode == .video else { return flash.symbol }
        return torchOn ? "flashlight.on.fill" : "flashlight.off.fill"
    }

    private var lightLabel: String {
        guard mode == .video else { return flash.label }
        return torchOn ? ScanText.lightOn : ScanText.lightOff
    }
}

/// "● 0:07" at the top while a video records: a red dot and the time, on a dark pill.
private struct RecordingClock: View {
    let elapsed: Double

    var body: some View {
        HStack(spacing: PilotSpace.s6) {
            Circle()
                .fill(PilotColor.red)
                .frame(width: 8, height: 8)
            Text(ScanVideoCoach.clock(elapsed))
                .pilotText(.tag)
                .monospacedDigit()
        }
        .foregroundStyle(PilotColor.onInk)
        .padding(.horizontal, PilotSpace.m)
        .frame(minHeight: 28)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(ScanText.recordingSpoken(Int(elapsed))))
        .accessibilityHint(Text(ScanText.recordingLimitHint))
    }
}

/// The hint (or, while recording, the coach) 24 above the shutter, the Video / Photo switch, the shutter 32 above
/// the home indicator, "Photos" leading and "Sample" trailing.
private struct CameraBottomBar: View {
    let mode: ScanCaptureMode
    let isRecording: Bool
    let elapsed: Double
    let cue: ScanVideoCoach.Cue
    let canShoot: Bool
    let onShutter: () -> Void
    let onLibrary: () -> Void
    let onSample: () -> Void
    let onMode: (ScanCaptureMode) -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: PilotSpace.l) {
            guidance
                .frame(minHeight: 28)
                .padding(.horizontal, PilotLayout.margin)
                .animation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion),
                           value: cue)
            if !isRecording {
                CaptureModeSwitch(mode: mode, onMode: onMode)
                    .transition(.opacity)
            }
            ZStack {
                if !isRecording {
                    HStack(spacing: 0) {
                        CameraTextButton(title: ScanText.photos, action: onLibrary)
                        Spacer(minLength: 0)
                        CameraTextButton(title: ScanText.sample, action: onSample)
                            .accessibilityLabel(Text(ScanText.trySample))
                    }
                    .padding(.horizontal, PilotLayout.margin)
                    .transition(.opacity)
                }
                if mode == .video {
                    RecordButton(isRecording: isRecording, progress: ScanVideoCoach.progress(elapsed),
                                 action: onShutter)
                        .disabled(!canShoot)
                } else {
                    ShutterButton(action: onShutter)
                        .disabled(!canShoot)
                }
            }
        }
        .padding(.bottom, PilotSpace.xxl)
    }

    /// Before recording: the hint. While recording: the coach's line; "Slow down" on red so it is seen at a glance.
    @ViewBuilder private var guidance: some View {
        if isRecording {
            let line = CameraBottomBar.line(for: cue)
            Text(line)
                .pilotText(.label)
                .multilineTextAlignment(.center)
                .padding(.horizontal, PilotSpace.m)
                .padding(.vertical, PilotSpace.xs)
                .background {
                    Capsule().fill(cue == .slowDown ? PilotColor.red : Color.black.opacity(0.35))
                }
                .id(line)
                .transition(.opacity)
                .accessibilityAddTraits(.updatesFrequently)
        } else {
            Text(mode == .video ? ScanText.videoHint : ScanText.cameraHint)
                .pilotText(.meta)
                .multilineTextAlignment(.center)
        }
    }

    static func line(for cue: ScanVideoCoach.Cue) -> String {
        switch cue {
        case .start: return ScanText.cueStart
        case .pan: return ScanText.cuePan
        case .holdSteady: return ScanText.cueHoldSteady
        case .slowDown: return ScanText.cueSlowDown
        case .keepGoing(let seconds): return ScanText.cueKeepGoing(seconds)
        case .canStop: return ScanText.cueCanStop
        case .almostDone(let seconds): return ScanText.cueAlmostDone(seconds)
        }
    }
}

/// "Video  Photo": two words over the shutter, the chosen one in full white with a dot under it, the other dimmed.
/// One adjustable element for VoiceOver ("Capture, Video").
private struct CaptureModeSwitch: View {
    let mode: ScanCaptureMode
    let onMode: (ScanCaptureMode) -> Void

    var body: some View {
        HStack(spacing: PilotSpace.xl) {
            ForEach(ScanCaptureMode.allCases, id: \.self) { option in
                Button {
                    guard option != mode else { return }
                    Effects.play(.selection)
                    onMode(option)
                } label: {
                    VStack(spacing: PilotSpace.xs) {
                        Text(CaptureModeSwitch.title(option))
                            .pilotText(.tag)
                            .textCase(.uppercase)
                            .kerning(0.6)
                        Circle()
                            .fill(PilotColor.onInk)
                            .frame(width: 4, height: 4)
                            .opacity(option == mode ? 1 : 0)
                    }
                    .opacity(option == mode ? 1 : 0.6)
                    .frame(minWidth: PilotLayout.minTarget, minHeight: PilotLayout.minTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DimOnPressStyle())
                .foregroundStyle(PilotColor.onInk)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(ScanText.modeSpoken))
        .accessibilityValue(Text(CaptureModeSwitch.title(mode)))
        .accessibilityAdjustableAction { _ in
            onMode(mode == .video ? .photo : .video)
        }
    }

    static func title(_ mode: ScanCaptureMode) -> String {
        mode == .video ? ScanText.modeVideo : ScanText.modePhoto
    }
}

/// Video mode's shutter: the same 72 pt white ring; a red disc to start, a red rounded square to stop, and the ring
/// filling clockwise to the 20 s limit.
private struct RecordButton: View {
    let isRecording: Bool
    let progress: Double
    let action: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(PilotColor.onInk.opacity(isRecording ? 0.35 : 1), lineWidth: 4)
                    .frame(width: 72, height: 72)
                if isRecording {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(PilotColor.onInk, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 68, height: 68)
                }
                RoundedRectangle(cornerRadius: isRecording ? 8 : 30, style: .continuous)
                    .fill(PilotColor.red)
                    .frame(width: isRecording ? 28 : 60, height: isRecording ? 28 : 60)
            }
            .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion),
                       value: isRecording)
            .contentShape(Circle())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityLabel(Text(isRecording ? ScanText.stopRecordingSpoken : ScanText.recordSpoken))
    }
}

/// 7.1: a 72 pt white ring (4 pt) around a 60 pt white disc. Reads "Take the photo".
private struct ShutterButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(PilotColor.onInk, lineWidth: 4).frame(width: 72, height: 72)
                Circle().fill(PilotColor.onInk).frame(width: 60, height: 60)
            }
            .contentShape(Circle())
        }
        .buttonStyle(DimOnPressStyle())
        .accessibilityLabel(Text(ScanText.shutterSpoken))
    }
}

/// A quiet text button in white on the camera (the Pilot quiet style is ink only): 600 17/22, 44 tall, dims while
/// pressed.
private struct CameraTextButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .pilotText(.label)
                .lineLimit(1)
                .frame(minWidth: PilotLayout.minTarget, minHeight: PilotLayout.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .foregroundStyle(PilotColor.onInk)
    }
}

/// The flash (photo) or the light (video) in the trailing 44, white. Reads "Flash off" / "Light off".
private struct FlashButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: PilotIcon.camera.size, weight: PilotIcon.camera.weight))
                .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .foregroundStyle(PilotColor.onInk)
        .accessibilityLabel(Text(label))
    }
}

/// Where the cook tapped to focus.
private struct CameraFocusMark: Equatable {
    let id = UUID()
    let point: CGPoint
}

/// A white 2 pt ring, radius 12, 72 pt, where the cook tapped to focus.
private struct CameraFocusRing: View {
    var body: some View {
        PilotRadius.shape(PilotRadius.small)
            .strokeBorder(PilotColor.onInk, lineWidth: PilotLine.ring)
            .frame(width: 72, height: 72)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - The capture session (spec (h5) step 2, PERF-04)

/// Runs the capture session on its own queue and publishes what the screen needs. Thread safety is manual: session
/// work runs on `queue`, and published state only changes on the main queue.
///
/// CEO round (package SCAN): video. In video mode the session also has an `AVCaptureMovieFileOutput` (preset `.high`,
/// as Apple's AVCam does; the photo output stays). There is no audio input, so recording asks for camera access only.
final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate,
    AVCaptureFileOutputRecordingDelegate, @unchecked Sendable {
    enum State {
        case starting, running, denied, unavailable
    }

    enum Flash {
        case off, on, auto

        /// Off, then on, then auto (it starts off, spec (h5) step 2).
        var next: Flash {
            switch self {
            case .off: return .on
            case .on: return .auto
            case .auto: return .off
            }
        }

        var symbol: String {
            switch self {
            case .off: return "bolt.slash"
            case .on: return "bolt.fill"
            case .auto: return "bolt.badge.automatic"
            }
        }

        var label: String {
            switch self {
            case .off: return ScanText.flashOff
            case .on: return ScanText.flashOn
            case .auto: return ScanText.flashAuto
            }
        }

        var mode: AVCaptureDevice.FlashMode {
            switch self {
            case .off: return .off
            case .on: return .on
            case .auto: return .auto
            }
        }
    }

    /// One capture's bytes, as the camera gave them. `id` first, so a change compares cheaply.
    struct Captured: Equatable {
        let id = UUID()
        let data: Data?
    }

    /// One finished recording: its file, or nil when it failed. `id` first, so a change compares cheaply.
    struct Recorded: Equatable {
        let id = UUID()
        let url: URL?
    }

    @Published var state: State = .starting
    @Published var flash: Flash = .off
    @Published var hasFlash = false
    @Published private(set) var isCapturing = false
    /// The preview stops on its last frame once the shutter is tapped (`connection.isEnabled = false`).
    @Published private(set) var isFrozen = false
    @Published private(set) var captured: Captured?
    /// Video (CEO round).
    @Published private(set) var mode: ScanCaptureMode = .photo
    @Published private(set) var isRecording = false
    @Published private(set) var recorded: Recorded?
    @Published private(set) var hasTorch = false
    @Published private(set) var torchOn = false

    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    /// The mode the session is (or will be) set up for; read and written on `queue` only.
    private var queueMode: ScanCaptureMode = .photo
    /// Set by `stop()` when it cuts a recording short (the cover closed, the screen went away): nobody is listening
    /// for that file any more, so `fileOutput(_:didFinishRecordingTo:…)` deletes it. On `queue` only.
    private var discardsRecording = false
    private let queue = DispatchQueue(label: "KitchenBrain.camera")
    private var device: AVCaptureDevice?
    private var configured = false
    /// The device zoom factor that shows the main lens at 1x.
    private var baseZoom: CGFloat = 1
    private var pinchStartZoom: CGFloat = 1

    @MainActor
    func start() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                state = .denied
                return
            }
        case .denied, .restricted:
            state = .denied
            return
        @unknown default:
            state = .denied
            return
        }
        queue.async { [weak self] in
            self?.configureAndRun()
        }
    }

    func stop() {
        queue.async { [weak self, session] in
            if let self, self.movieOutput.isRecording {
                self.discardsRecording = true
                self.movieOutput.stopRecording()
            }
            self?.setTorchOnQueue(false)
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    // MARK: Photo or video (CEO round)

    /// Call on the main thread. Before `start` it only records the choice; once running, the session is set up again
    /// for the new mode (a moment: the preview keeps running).
    func setMode(_ newMode: ScanCaptureMode) {
        guard !isRecording else { return }
        mode = newMode
        if newMode == .photo, torchOn { torchOn = false }
        queue.async { [weak self] in
            guard let self else { return }
            self.queueMode = newMode
            guard self.configured else { return }
            if newMode == .photo { self.setTorchOnQueue(false) }
            self.session.beginConfiguration()
            self.applyMode()
            self.session.commitConfiguration()
            self.applyPhotoDimensions()
        }
    }

    /// Call on the main thread. Records with no sound into a new temporary file; stops on its own after a little
    /// more than `ScanVideoTiming.maxSeconds`.
    func startRecording() {
        guard state == .running, mode == .video, !isRecording else { return }
        isRecording = true
        isFrozen = false
        let url = ScanVideoFrames.newMovieURL()
        queue.async { [weak self] in
            guard let self else { return }
            guard self.session.outputs.contains(self.movieOutput), !self.movieOutput.isRecording else {
                DispatchQueue.main.async {
                    self.isRecording = false
                    self.recorded = Recorded(url: nil)
                }
                return
            }
            if let connection = self.movieOutput.connection(with: .video) {
                if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
                if connection.isVideoStabilizationSupported { connection.preferredVideoStabilizationMode = .auto }
            }
            self.discardsRecording = false
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    /// Call on the main thread. The preview freezes on its last frame, as after a photo.
    func stopRecording() {
        guard isRecording else { return }
        isFrozen = true
        queue.async { [weak self] in
            guard let self, self.movieOutput.isRecording else { return }
            self.movieOutput.stopRecording()
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        var finished = error == nil
        // Reaching `maxRecordedDuration` ends with an error that still says the file is good.
        if let error = error as NSError?,
           (error.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) == true {
            finished = true
        }
        // Read the flag on `queue`, where `stop()` sets it.
        queue.async { [weak self] in
            guard let self else {
                ScanVideoFrames.discard(outputFileURL)
                return
            }
            let abandoned = self.discardsRecording
            self.discardsRecording = false
            if !finished || abandoned { ScanVideoFrames.discard(outputFileURL) }
            let url: URL? = finished && !abandoned ? outputFileURL : nil
            DispatchQueue.main.async {
                self.isRecording = false
                // Cut short by `stop()`: the screen is gone and nobody takes the file, so nothing is published.
                guard !abandoned else { return }
                self.isFrozen = true
                self.recorded = Recorded(url: url)
                self.stop()
            }
        }
    }

    /// Video mode's light. Call on the main thread.
    func setTorch(_ on: Bool) {
        guard hasTorch else { return }
        torchOn = on
        queue.async { [weak self] in self?.setTorchOnQueue(on) }
    }

    private func setTorchOnQueue(_ on: Bool) {
        guard let device = self.device, device.hasTorch, device.isTorchModeSupported(on ? .on : .off),
              (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
    }

    /// Inside a configuration, on `queue`: the movie output and preset `.high` for video, preset `.photo` for photos.
    private func applyMode() {
        if queueMode == .video {
            if !session.outputs.contains(movieOutput), session.canAddOutput(movieOutput) {
                session.addOutput(movieOutput)
                movieOutput.maxRecordedDuration = CMTime(seconds: ScanVideoTiming.maxSeconds + 1, preferredTimescale: 600)
            }
            if session.canSetSessionPreset(.high) { session.sessionPreset = .high }
        } else {
            if session.outputs.contains(movieOutput) { session.removeOutput(movieOutput) }
            if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
        }
    }

    /// The largest photo size the active format offers, up to 12 MP (PERF-04); set again after every preset change,
    /// since a size the new format does not list must never be asked for.
    private func applyPhotoDimensions() {
        guard let device = self.device else { return }
        let sizes = device.activeFormat.supportedMaxPhotoDimensions.filter { $0.width <= 4032 }
        if let largest = sizes.max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) {
            output.maxPhotoDimensions = largest
        }
    }

    /// Call on the main thread (the shutter). Balanced quality: a fast shutter, and the photo is sized for the AI
    /// anyway (PERF-04).
    func capture() {
        guard state == .running, !isCapturing else { return }
        isCapturing = true
        isFrozen = true
        let flashMode = flash.mode
        queue.async { [weak self] in
            guard let self else { return }
            let settings = AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .balanced
            settings.maxPhotoDimensions = self.output.maxPhotoDimensions
            if self.output.supportedFlashModes.contains(flashMode) {
                settings.flashMode = flashMode
            }
            self.output.capturePhoto(with: settings, delegate: self)
        }
    }

    /// Hands over the bytes as they are (PERF-04: no decode here), then stops the session; the preview keeps its
    /// frozen frame until the screen moves on.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        DispatchQueue.main.async {
            self.isCapturing = false
            self.captured = Captured(data: data)
            self.stop()
        }
    }

    // MARK: Focus and zoom

    func focus(at devicePoint: CGPoint) {
        queue.async { [weak self] in
            guard let device = self?.device, (try? device.lockForConfiguration()) != nil else { return }
            if device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.autoFocus) {
                device.focusPointOfInterest = devicePoint
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported && device.isExposureModeSupported(.autoExpose) {
                device.exposurePointOfInterest = devicePoint
                device.exposureMode = .autoExpose
            }
            // Back to continuous focus once the phone moves.
            device.isSubjectAreaChangeMonitoringEnabled = true
            device.unlockForConfiguration()
        }
    }

    @objc private func subjectAreaChanged(_ notification: Notification) {
        queue.async { [weak self] in
            guard let device = self?.device, (try? device.lockForConfiguration()) != nil else { return }
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            device.isSubjectAreaChangeMonitoringEnabled = false
            device.unlockForConfiguration()
        }
    }

    func pinch(_ scale: CGFloat, began: Bool) {
        queue.async { [weak self] in
            guard let self, let device = self.device else { return }
            if began {
                self.pinchStartZoom = device.videoZoomFactor
            }
            let upper = min(device.maxAvailableVideoZoomFactor, self.baseZoom * 10)
            let clamped = min(max(self.pinchStartZoom * scale, device.minAvailableVideoZoomFactor), upper)
            guard (try? device.lockForConfiguration()) != nil else { return }
            device.videoZoomFactor = clamped
            device.unlockForConfiguration()
        }
    }

    // MARK: Setup

    /// The back camera that switches lenses on its own (ultra-wide up close, telephoto far away).
    private static func bestBackCamera() -> AVCaptureDevice? {
        let order: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera,
                                                    .builtInWideAngleCamera]
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: order, mediaType: .video, position: .back)
        for type in order {
            if let device = discovery.devices.first(where: { $0.deviceType == type }) {
                return device
            }
        }
        return AVCaptureDevice.default(for: .video)
    }

    private func configureAndRun() {
        if !configured {
            guard let device = Self.bestBackCamera(), let input = try? AVCaptureDeviceInput(device: device) else {
                DispatchQueue.main.async { self.state = .unavailable }
                return
            }

            session.beginConfiguration()
            session.sessionPreset = .photo
            guard session.canAddInput(input), session.canAddOutput(output) else {
                session.commitConfiguration()
                DispatchQueue.main.async { self.state = .unavailable }
                return
            }
            session.addInput(input)
            session.addOutput(output)
            // Known before the mode is applied, so the photo size can be read for any mode.
            self.device = device
            // PERF-04: balanced, never .quality; 12 MP at most (48 MP frames take longer and add nothing at 1600 px).
            output.maxPhotoQualityPrioritization = .balanced
            let sizes = device.activeFormat.supportedMaxPhotoDimensions.filter { $0.width <= 4032 }
            if let largest = sizes.max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) {
                output.maxPhotoDimensions = largest
            }
            // PERF-04: the fast-shutter features, each only where supported, all before startRunning.
            if output.isZeroShutterLagSupported {
                output.isZeroShutterLagEnabled = true
            }
            if output.isResponsiveCaptureSupported {
                output.isResponsiveCaptureEnabled = true
            }
            if output.isFastCapturePrioritizationSupported {
                output.isFastCapturePrioritizationEnabled = true
            }
            if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            // CEO round: video mode adds the movie output and preset `.high` (no audio input).
            applyMode()
            session.commitConfiguration()
            if queueMode == .video {
                applyPhotoDimensions()
            }

            // On phones with an ultra-wide lens, zoom factor 1 is the ultra-wide, so start on the main lens.
            let hasUltraWide = device.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera }
            let switchOver = device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) }
            let base = hasUltraWide ? (switchOver ?? 1) : 1
            if (try? device.lockForConfiguration()) != nil {
                device.videoZoomFactor = min(max(base, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
            }
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(subjectAreaChanged(_:)),
                name: AVCaptureDevice.subjectAreaDidChangeNotification,
                object: device
            )

            self.device = device
            baseZoom = base
            configured = true

            let flashAvailable = device.hasFlash
            let torchAvailable = device.hasTorch
            DispatchQueue.main.async {
                self.hasFlash = flashAvailable
                self.hasTorch = torchAvailable
            }
        }

        if !session.isRunning {
            session.startRunning()
        }
        DispatchQueue.main.async {
            self.state = .running
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - Preview

/// The live camera image, with tap to focus and pinch to zoom. `isFrozen` stops it on its last frame.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var isFrozen: Bool = false
    var onTap: (_ layerPoint: CGPoint, _ devicePoint: CGPoint) -> Void
    var onPinch: (_ scale: CGFloat, _ began: Bool) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.onTap = onTap
        view.onPinch = onPinch
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.onTap = onTap
        uiView.onPinch = onPinch
        if let connection = uiView.previewLayer.connection, connection.isEnabled == isFrozen {
            connection.isEnabled = !isFrozen
        }
    }

    final class PreviewView: UIView {
        var onTap: ((CGPoint, CGPoint) -> Void)?
        var onPinch: ((CGFloat, Bool) -> Void)?

        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        var previewLayer: AVCaptureVideoPreviewLayer {
            // layerClass above guarantees the type.
            layer as! AVCaptureVideoPreviewLayer
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .black
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
            addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:))))
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not used")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if let connection = previewLayer.connection,
               connection.isVideoRotationAngleSupported(90),
               connection.videoRotationAngle != 90 {
                connection.videoRotationAngle = 90
            }
        }

        @objc private func tapped(_ gesture: UITapGestureRecognizer) {
            let point = gesture.location(in: self)
            onTap?(point, previewLayer.captureDevicePointConverted(fromLayerPoint: point))
        }

        @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
            switch gesture.state {
            case .began:
                onPinch?(gesture.scale, true)
            case .changed:
                onPinch?(gesture.scale, false)
            default:
                break
            }
        }
    }
}
