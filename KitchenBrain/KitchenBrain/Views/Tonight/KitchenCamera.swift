// KitchenCamera.swift
// Kitchen Brain, direction "Pilot": the scan's camera (screens spec 7.1, spec (h5) step 2, PERF-04). Package V2.
//
// The live preview fills the screen under white chrome: the top and bottom scrims, the flash (starts off), the hint,
// the shutter, "Photos" and "Sample". The close button belongs to ScanGroceriesView, which draws it above everything.
// The shutter freezes the preview and hands over the photo's bytes as they come from the camera; nothing here
// decodes a photo (ScanSession prepares it off main).

import AVFoundation
import SwiftUI
import UIKit

/// The camera with its chrome. `ScanGroceriesView` shows it while `ScanSession.showsCamera` is true.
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

    @StateObject private var camera = CameraController()
    @State private var focus: CameraFocusMark?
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
                flash: camera.flash,
                hasFlash: camera.hasFlash || still != nil,
                canShoot: camera.state == .running || still != nil,
                onFlash: { camera.flash = camera.flash.next },
                onShutter: { shoot() },
                onLibrary: { onLibrary() },
                onSample: { onSample() }
            )
        }
        .task {
            guard still == nil else { return }
            await camera.start()
        }
        .onDisappear { camera.stop() }
        .onChange(of: camera.captured) { _, captured in
            if let captured { onPhoto(captured.data) }
        }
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
    let flash: CameraController.Flash
    let hasFlash: Bool
    let canShoot: Bool
    let onFlash: () -> Void
    let onShutter: () -> Void
    let onLibrary: () -> Void
    let onSample: () -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                LinearGradient(colors: [ScanScrim.top, ScanScrim.top.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: ScanScrim.topHeight)
                Spacer(minLength: 0)
                LinearGradient(colors: [ScanScrim.bottom.opacity(0), ScanScrim.bottom], startPoint: .top,
                               endPoint: .bottom)
                    .frame(height: ScanScrim.bottomHeight)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            if showsControls {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        if hasFlash { FlashButton(flash: flash, action: onFlash).padding(.trailing, PilotSpace.s) }
                    }
                    Spacer(minLength: 0)
                    CameraBottomBar(canShoot: canShoot, onShutter: onShutter, onLibrary: onLibrary, onSample: onSample)
                }
                .transition(.opacity)
            }
        }
        .foregroundStyle(PilotColor.onInk)
    }
}

/// The hint 24 above the shutter, the shutter 32 above the home indicator, "Photos" leading and "Sample" trailing.
private struct CameraBottomBar: View {
    let canShoot: Bool
    let onShutter: () -> Void
    let onLibrary: () -> Void
    let onSample: () -> Void

    var body: some View {
        VStack(spacing: PilotSpace.xl) {
            Text(ScanText.cameraHint)
                .pilotText(.meta)
                .multilineTextAlignment(.center)
                .padding(.horizontal, PilotLayout.margin)
            ZStack {
                HStack(spacing: 0) {
                    CameraTextButton(title: ScanText.photos, action: onLibrary)
                    Spacer(minLength: 0)
                    CameraTextButton(title: ScanText.sample, action: onSample)
                        .accessibilityLabel(Text(ScanText.trySample))
                }
                .padding(.horizontal, PilotLayout.margin)
                ShutterButton(action: onShutter)
                    .disabled(!canShoot)
            }
        }
        .padding(.bottom, PilotSpace.xxl)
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

/// The flash in the trailing 44, white: off (as it starts), on, auto. Reads "Flash off".
private struct FlashButton: View {
    let flash: CameraController.Flash
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: flash.symbol)
                .font(.system(size: PilotIcon.camera.size, weight: PilotIcon.camera.weight))
                .frame(width: PilotLayout.minTarget, height: PilotLayout.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DimOnPressStyle())
        .foregroundStyle(PilotColor.onInk)
        .accessibilityLabel(Text(flash.label))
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
final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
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

    @Published var state: State = .starting
    @Published var flash: Flash = .off
    @Published var hasFlash = false
    @Published private(set) var isCapturing = false
    /// The preview stops on its last frame once the shutter is tapped (`connection.isEnabled = false`).
    @Published private(set) var isFrozen = false
    @Published private(set) var captured: Captured?

    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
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
        queue.async { [session] in
            if session.isRunning {
                session.stopRunning()
            }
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
            session.commitConfiguration()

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
            DispatchQueue.main.async {
                self.hasFlash = flashAvailable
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
