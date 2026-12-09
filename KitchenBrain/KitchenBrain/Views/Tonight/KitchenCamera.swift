import SwiftUI
import AVFoundation
import UIKit

/// Full-screen camera for scanning groceries. Takes the sharpest photo the phone can (quality-first
/// processing, full 12 MP), with tap to focus, pinch or tap to zoom, flash, and a look before you use it.
struct KitchenCameraView: View {
    var onUse: (UIImage) -> Void
    var onCancel: () -> Void

    @StateObject private var camera = CameraController()
    @State private var focusMark: CGPoint?
    @State private var shutterFlash = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let photo = camera.photo {
                review(photo)
            } else {
                live
            }
        }
        .statusBarHidden()
        .task { await camera.start() }
        .onDisappear { camera.stop() }
    }

    // MARK: Live camera

    private var live: some View {
        ZStack {
            switch camera.state {
            case .running:
                CameraPreview(
                    session: camera.session,
                    onTap: { layerPoint, devicePoint in
                        camera.focus(at: devicePoint)
                        showFocusMark(at: layerPoint)
                    },
                    onPinch: { scale, began in
                        camera.pinch(scale, began: began)
                    }
                )
                .ignoresSafeArea()
            case .starting:
                ProgressView()
                    .tint(.white)
            case .denied:
                message(
                    title: "Camera access is off",
                    detail: "Turn on camera access for Kitchen Brain in Settings to scan groceries.",
                    showSettings: true
                )
            case .unavailable:
                message(
                    title: "No camera available",
                    detail: "This device's camera couldn't be started. Choose a photo instead.",
                    showSettings: false
                )
            }

            if let focusMark {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .frame(width: 74, height: 74)
                    .position(focusMark)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            if shutterFlash {
                Color.white
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            VStack(spacing: 0) {
                topBar
                Spacer()
                if camera.state == .running {
                    Text("Fit the receipt or shelf in the frame · Tap to focus")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.45), in: Capsule())
                        .padding(.bottom, 14)
                    zoomChips
                        .padding(.bottom, 18)
                }
                shutterBar
            }
        }
    }

    private var topBar: some View {
        HStack {
            GlassCircleButton(symbol: "xmark", label: "Close", action: onCancel)
            Spacer()
            if camera.hasFlash && camera.state == .running {
                GlassCircleButton(symbol: camera.flash.symbol, label: camera.flash.label) {
                    camera.flash = camera.flash.next
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var zoomChips: some View {
        HStack(spacing: 8) {
            ForEach(camera.zoomPresets, id: \.self) { preset in
                let selected = camera.nearestPreset == preset
                Button {
                    camera.setZoom(preset)
                } label: {
                    Text(selected ? CameraController.zoomText(camera.zoom) : CameraController.zoomText(preset, short: true))
                        .font(.system(size: selected ? 13 : 12, weight: .semibold))
                        .foregroundStyle(selected ? Theme.accent : .white)
                        .frame(width: selected ? 42 : 34, height: selected ? 42 : 34)
                        .background(Color.black.opacity(0.5), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Zoom \(CameraController.zoomText(preset))")
            }
        }
        .animation(.easeOut(duration: 0.15), value: camera.nearestPreset)
    }

    private var shutterBar: some View {
        ZStack {
            Button {
                shutter()
            } label: {
                ZStack {
                    Circle()
                        .strokeBorder(Color.white, lineWidth: 4)
                        .frame(width: 78, height: 78)
                    Circle()
                        .fill(camera.isCapturing ? Color.white.opacity(0.5) : Color.white)
                        .frame(width: 64, height: 64)
                }
            }
            .buttonStyle(.plain)
            .disabled(camera.state != .running || camera.isCapturing)
            .accessibilityLabel("Take photo")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .padding(.bottom, 22)
    }

    private func message(title: String, detail: String, showSettings: Bool) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "camera")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.white.opacity(0.8))
            Text(title)
                .font(Theme.serif(26))
                .foregroundStyle(.white)
            Text(detail)
                .font(.system(size: 15))
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
            if showSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") {
                    UIApplication.shared.open(url)
                }
                .buttonStyle(.accentPill)
                .padding(.top, 10)
            }
        }
        .padding(.horizontal, 32)
    }

    // MARK: Review

    private func review(_ photo: UIImage) -> some View {
        VStack(spacing: 0) {
            Image(uiImage: photo)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 12) {
                Button {
                    camera.retake()
                } label: {
                    Text("Retake")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Button("Use Photo") {
                    onUse(photo)
                }
                .buttonStyle(.accentPill)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 12)
        }
    }

    // MARK: Actions

    private func shutter() {
        camera.capture()
        withAnimation(.easeOut(duration: 0.05)) { shutterFlash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.easeOut(duration: 0.2)) { shutterFlash = false }
        }
    }

    private func showFocusMark(at point: CGPoint) {
        withAnimation(.easeOut(duration: 0.15)) { focusMark = point }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if focusMark == point {
                withAnimation(.easeOut(duration: 0.3)) { focusMark = nil }
            }
        }
    }
}

// MARK: - Camera engine

/// Runs the capture session on its own queue and publishes what the screen needs.
/// Thread safety is manual: session work runs on `queue`, and published state
/// is only changed on the main queue, so it is safe to hand between them.
final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum State {
        case starting, running, denied, unavailable
    }

    enum Flash {
        case auto, on, off

        var next: Flash {
            switch self {
            case .auto: return .on
            case .on: return .off
            case .off: return .auto
            }
        }

        var symbol: String {
            switch self {
            case .auto: return "bolt.badge.automatic"
            case .on: return "bolt.fill"
            case .off: return "bolt.slash"
            }
        }

        var label: String {
            switch self {
            case .auto: return "Flash auto"
            case .on: return "Flash on"
            case .off: return "Flash off"
            }
        }

        var mode: AVCaptureDevice.FlashMode {
            switch self {
            case .auto: return .auto
            case .on: return .on
            case .off: return .off
            }
        }
    }

    @Published var state: State = .starting
    @Published var photo: UIImage?
    @Published var isCapturing = false
    @Published var flash: Flash = .auto
    @Published var hasFlash = false
    /// Zoom relative to the main lens: 0.5 is ultra-wide, 1 is the main camera.
    @Published var zoom: CGFloat = 1
    @Published var zoomPresets: [CGFloat] = [1, 2]

    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "KitchenBrain.camera")
    private var device: AVCaptureDevice?
    private var configured = false
    /// The device zoom factor that shows the main lens at 1×.
    private var baseZoom: CGFloat = 1
    private var pinchStartZoom: CGFloat = 1

    var nearestPreset: CGFloat {
        zoomPresets.min { abs($0 - zoom) < abs($1 - zoom) } ?? 1
    }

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
        default:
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

    func retake() {
        photo = nil
        queue.async { [session] in
            if !session.isRunning {
                session.startRunning()
            }
        }
    }

    func capture() {
        guard state == .running, !isCapturing else { return }
        isCapturing = true
        let flashMode = flash.mode
        queue.async { [weak self] in
            guard let self else { return }
            let settings = AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .quality
            settings.maxPhotoDimensions = self.output.maxPhotoDimensions
            if self.output.supportedFlashModes.contains(flashMode) {
                settings.flashMode = flashMode
            }
            self.output.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = photo.fileDataRepresentation().flatMap { UIImage(data: $0) }
        DispatchQueue.main.async {
            self.isCapturing = false
            if let image {
                self.photo = image
                // The review screen doesn't need the live camera; Retake turns it back on.
                self.stop()
            }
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
            // Go back to continuous focus once the phone moves.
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
            self.applyZoom(factor: self.pinchStartZoom * scale, on: device, ramp: false)
        }
    }

    /// Jumps to a preset like 0.5×, 1× or 2×.
    func setZoom(_ relative: CGFloat) {
        queue.async { [weak self] in
            guard let self, let device = self.device else { return }
            self.applyZoom(factor: relative * self.baseZoom, on: device, ramp: true)
        }
    }

    private func applyZoom(factor: CGFloat, on device: AVCaptureDevice, ramp: Bool) {
        let upper = min(device.maxAvailableVideoZoomFactor, baseZoom * 10)
        let clamped = min(max(factor, device.minAvailableVideoZoomFactor), upper)
        guard (try? device.lockForConfiguration()) != nil else { return }
        if ramp {
            device.ramp(toVideoZoomFactor: clamped, withRate: 8)
        } else {
            device.videoZoomFactor = clamped
        }
        device.unlockForConfiguration()
        let relative = clamped / baseZoom
        DispatchQueue.main.async {
            self.zoom = relative
        }
    }

    static func zoomText(_ value: CGFloat, short: Bool = false) -> String {
        let rounded = (value * 10).rounded() / 10
        let text: String
        if rounded == rounded.rounded() {
            text = String(Int(rounded))
        } else if short && rounded < 1 {
            text = String(format: "%.1f", Double(rounded)).replacingOccurrences(of: "0.", with: ".")
        } else {
            text = String(format: "%.1f", Double(rounded))
        }
        return short ? text : text + "×"
    }

    // MARK: Setup

    /// Picks the back camera that can switch lenses on its own (ultra-wide up close, telephoto far away).
    private static func bestBackCamera() -> AVCaptureDevice? {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera],
            mediaType: .video,
            position: .back
        )
        let order: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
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
            output.maxPhotoQualityPrioritization = .quality
            // Full 12 MP. Larger 48 MP frames take longer and add nothing once the photo is sized for the AI.
            let sizes = device.activeFormat.supportedMaxPhotoDimensions.filter { $0.width <= 4032 }
            if let largest = sizes.max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) {
                output.maxPhotoDimensions = largest
            }
            if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            session.commitConfiguration()

            // On phones with an ultra-wide lens, zoom factor 1 is the ultra-wide, so start on the main lens.
            let hasUltraWide = device.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera }
            let base = hasUltraWide ? (device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) } ?? 1) : 1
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

            let presets: [CGFloat] = hasUltraWide ? [0.5, 1, 2] : [1, 2]
            let flashAvailable = device.hasFlash
            DispatchQueue.main.async {
                self.zoomPresets = presets
                self.zoom = 1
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

/// The live camera image, with tap to focus and pinch to zoom.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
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
