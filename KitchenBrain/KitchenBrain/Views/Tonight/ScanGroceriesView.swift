// ScanGroceriesView.swift
// Kitchen Brain, direction "Pilot": the scan cover (screens spec 7, spec (d8) and (h5)). Package V2.
//
// "Sous" round: several photos of the fridge, freezer and pantry, taken in a row and read together by the AI (one photo
// of a receipt or the shopping works the same way), then saved on the cook's word. The cover
// draws `ScanSession`: the camera (7.1) or the photo (7.2 to 7.5) behind, the panel for the stage in front and the
// close button above both. It presents the photo library, Settings (7.3, 7.5) and the small item editor (KB-13)
// itself, because the root cannot present over its own cover (1.4).
//
// DECISION (V2): the status bar is white over the camera and the photos (7.1, 7.2) through the cover's preferred
// scheme, while everything inside is drawn light; it turns dark over the sample's surface (7.4) and while a sheet or
// the photo library is up, so nothing presented from here is ever drawn dark.

import Accessibility
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

struct ScanGroceriesView: View {
    @State private var session: ScanSession
    /// The library picker's picks (multi-select, up to the photos left in the tray).
    @State private var pickerItems: [PhotosPickerItem] = []
    /// "Sous" round: the found panel's "Ask Sous what to make" asks the root once the cover has closed.
    @Environment(PilotRouter.self) private var router: PilotRouter?
    /// `wantsWhiteStatusBar`, half a second late when it turns true, so a sheet on its way out stays light.
    @State private var settledWhite = true

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Effects.settingKey) private var effectsOn = true

    /// The contract (7): `ContentView` presents it in a `fullScreenCover` while `router.showsScan` is true.
    init() {
        _session = State(initialValue: ScanSession())
    }

    #if DEBUG
    /// Screenshot shots: the cover in one state, on the bundled sample fridge photo. No camera, Keychain, network, AI,
    /// permission prompt or sound (`ScanSession.Shot`).
    init(shot: ScanSession.Shot) {
        _session = State(initialValue: ScanSession(shot: shot))
    }
    #endif

    var body: some View {
        GeometryReader { geo in
            let metrics = ScanMetrics(size: geo.size, insets: geo.safeAreaInsets,
                                      accessibilityType: typeSize.isAccessibilitySize)
            ZStack(alignment: .bottom) {
                ScanBackdrop(session: session, metrics: metrics)
                ScanPanelArea(session: session, metrics: metrics, onAdd: { add() },
                              onAddAndAsk: router == nil ? nil : { add(thenAskSous: true) },
                              onOpenSystemSettings: { openSystemSettings() })
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .overlay(alignment: .topLeading) {
                ScanCloseButton(onSurface: session.showsSurface) { close() }
            }
        }
        .animation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion),
                   value: session.stage)
        .accessibilityAction(.escape) { close() }
        .photosPicker(isPresented: $session.isShowingLibrary, selection: $pickerItems,
                      maxSelectionCount: pickerLimit, selectionBehavior: .ordered, matching: .images)
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            pickerItems = []
            session.libraryPicked(items)
        }
        .sheet(isPresented: $session.isShowingSettings, onDismiss: { session.settingsClosed() }) {
            // It brings its own `[.large]`, `.pilotSheet()` and NavigationStack, and opens at the top (7.3).
            SettingsView()
        }
        .sheet(item: $session.editing, onDismiss: { session.editorClosed() }) { target in
            editor(for: target)
        }
        // Everything inside is light; the preferred scheme below only sets the status bar.
        .environment(\.colorScheme, .light)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .tint(PilotColor.ink)
        .preferredColorScheme(wantsWhiteStatusBar && settledWhite ? .dark : .light)
        .task { await session.start() }
        .task(id: wantsWhiteStatusBar) { await settleStatusBar() }
        .onChange(of: session.stage) { _, stage in announce(stage) }
        .onDisappear { session.cancel() }
    }

    // MARK: Presentations

    @ViewBuilder private func editor(for target: ScanEditTarget) -> some View {
        if let item = session.item(target.id) {
            ScanItemEditor(item: item, crop: session.crops[target.id], onUpdate: { changed in
                session.update(changed)
            }, onRemove: {
                session.remove(target.id)
            })
        }
    }

    /// How many photos the library may add: what is left in the tray (at least 1, so the picker always opens).
    private var pickerLimit: Int {
        max(1, ScanPhotosTiming.maxPhotos - session.shots.count - session.pendingShots)
    }

    /// White over the camera and the photos; dark over the surface and while anything is presented over the cover.
    private var wantsWhiteStatusBar: Bool {
        !session.showsSurface && !session.isShowingLibrary && !session.isShowingSettings && session.editing == nil
    }

    private func settleStatusBar() async {
        let wanted = wantsWhiteStatusBar
        if wanted {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
        }
        settledWhite = wanted
    }

    // MARK: Actions

    /// "Add <n> to Kitchen" (7.4, spec (h7)): the session saves the rows in one batch and the cover closes in that
    /// same main-actor turn, with no file written in between: the crops were saved when they were cut, and the
    /// last-scan photo and the toast (`ScanEvents.didAdd`) follow once the cover is on its way. So the screen below
    /// has the new rows as the scan closes, and Tonight plans again from them. Only when the crops are still being cut
    /// does the cover wait for them (a moment, with the key loading).
    private func add(thenAskSous: Bool = false) {
        guard session.canAdd else { return }
        let saving = session
        let store = context
        let close = dismiss
        let sous = thenAskSous ? router : nil
        Task { @MainActor in
            await saving.add(in: store)
            close()
            // "Sous" round: the kitchen has the new rows now; Sous answers from them.
            sous?.askSous(ScanText.askSousPrompt)
        }
    }

    /// Closing the cover at any point cancels what is in flight (7.2).
    private func close() {
        session.cancel()
        dismiss()
    }

    /// 7.5 Camera access is off: the app's page in the Settings app.
    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    /// VoiceOver hears each new state: the phase, the message head or what was found.
    private func announce(_ stage: ScanStage) {
        guard let text = ScanGroceriesView.announcement(for: stage, count: session.items.count,
                                                        isSample: session.isSample,
                                                        video: session.isVideoScan) else { return }
        AccessibilityNotification.Announcement(text).post()
    }

    static func announcement(for stage: ScanStage, count: Int, isSample: Bool, video: Bool = false) -> String? {
        switch stage {
        case .starting, .camera, .library:
            return nil
        case .working(let phase):
            return phase.head(video: video)
        case .stopped:
            return ScanText.stoppedHead
        case .needsKey:
            return ScanText.needsKeyHead
        case .keySaved:
            return ScanText.keySavedHead
        case .failed:
            return video ? ScanText.failedVideoHead : ScanText.failedHead
        case .photoProblem(let problem):
            return problem.head
        case .cameraOff:
            return ScanText.cameraOffHead
        case .found:
            return isSample ? ScanText.sampleBanner + " " + ScanText.foundHead(count) : ScanText.foundHead(count)
        case .nothingFound:
            return ScanText.nothingHead
        }
    }
}

// MARK: - Behind the panel

/// The camera (7.1), the photo (7.2 to 7.5), the sample's surface (7.4) or black.
private struct ScanBackdrop: View {
    let session: ScanSession
    let metrics: ScanMetrics

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            if session.showsSurface {
                PilotColor.surface.ignoresSafeArea()
            } else {
                ScanScrim.backdrop.ignoresSafeArea()
            }
            if session.showsCamera {
                KitchenCameraView(
                    showsControls: session.stage == .camera,
                    still: session.cameraStill,
                    onShutter: { session.shutterTapped() },
                    onPhoto: { data in session.cameraFinished(data) },
                    onLibrary: { session.chooseFromPhotos() },
                    onSample: { session.runSample() },
                    onDenied: { session.cameraDenied() },
                    onUnavailable: { session.cameraUnavailable() },
                    mode: session.captureMode,
                    onMode: { session.setCaptureMode($0) },
                    onRecordStarted: { session.recordingStarted() },
                    onVideo: { url in session.videoFinished(url) },
                    shots: session.shots,
                    pendingShots: session.pendingShots,
                    note: session.shotNote,
                    onRemoveShot: { session.removeShot($0) },
                    onRead: { session.finishPhotos() }
                )
                .transition(.opacity)
            } else if session.showsPhoto, let photo = session.photo {
                ScanPhotoLayer(photo: photo, session: session, metrics: metrics)
                    .transition(.opacity)
            }
        }
        // The frozen camera hands over to the photo with a fade (at once with Effects off).
        .animation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion),
                   value: session.showsCamera)
    }
}

/// The 1600 px photo across the top, `scaledToFill`, down to 48 under the panel's top (7.2), under the 100 pt top
/// scrim; on success, a box and a tag around each found item (7.4).
private struct ScanPhotoLayer: View {
    let photo: ScanPhoto
    let session: ScanSession
    let metrics: ScanMetrics

    var body: some View {
        let frame = CGSize(width: metrics.width, height: metrics.photoHeight)
        VStack(spacing: 0) {
            Image(uiImage: photo.image)
                .resizable()
                .scaledToFill()
                .frame(width: frame.width, height: frame.height)
                .clipped()
                .accessibilityIgnoresInvertColors()
                .overlay(alignment: .top) {
                    LinearGradient(colors: [ScanScrim.top, ScanScrim.top.opacity(0)], startPoint: .top,
                                   endPoint: .bottom)
                        .frame(height: ScanScrim.topHeight)
                }
                .overlay(alignment: .topLeading) {
                    if session.stage == .found {
                        ScanPhotoBoxes(items: session.boxedItems, imageSize: photo.image.size, frame: frame,
                                       visibleBottom: metrics.fullHeight - metrics.compact,
                                       visibleTop: metrics.safeTop, keepClear: [closeButtonZone])
                            .transition(.opacity)
                    }
                }
            Spacer(minLength: 0)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// The close button (44 at x 8 under the status bar, `ScanCloseButton`) and 4 around it, which tags keep off.
    private var closeButtonZone: CGRect {
        CGRect(x: PilotSpace.s, y: metrics.safeTop, width: PilotLayout.minTarget, height: PilotLayout.minTarget)
            .insetBy(dx: -PilotSpace.xs, dy: -PilotSpace.xs)
    }
}

// MARK: - The panel

/// The bottom panel for the stage: the reading and message panels (7.2, 7.3, 7.5, "Nothing found") or the found
/// items (7.4). It slides up when it first appears; between stages only its content cross-fades.
private struct ScanPanelArea: View {
    let session: ScanSession
    let metrics: ScanMetrics
    let onAdd: () -> Void
    let onAddAndAsk: (() -> Void)?
    let onOpenSystemSettings: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if hasPanel {
            ZStack(alignment: .bottom) {
                if session.stage == .found {
                    ScanResultsPanel(session: session, metrics: metrics, onAdd: onAdd, onAddAndAsk: onAddAndAsk)
                        .transition(.opacity)
                } else {
                    ScanPanel(minHeight: metrics.compactInside, maxHeight: metrics.largeInside) {
                        ScanStagePanel(session: session, onOpenSystemSettings: onOpenSystemSettings)
                    }
                    .transition(.opacity)
                }
            }
            .transition(arrival)
        }
    }

    private var hasPanel: Bool {
        switch session.stage {
        case .starting, .camera:
            return false
        case .library, .cameraOff, .working, .stopped, .needsKey, .keySaved, .failed, .photoProblem, .found,
             .nothingFound:
            return true
        }
    }

    /// Up from the bottom like a sheet; a fade under Reduce Motion.
    private var arrival: AnyTransition {
        PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
            ? AnyTransition.move(edge: .bottom)
            : AnyTransition.opacity
    }
}

/// The close button (xmark in the leading 44, at x 8 under the status bar, 7.1): white over the camera and photos,
/// ink over the sample's surface.
private struct ScanCloseButton: View {
    let onSurface: Bool
    let action: () -> Void

    var body: some View {
        PilotIconButton(.close, label: ScanText.close, color: onSurface ? PilotColor.ink : PilotColor.onInk,
                        action: action)
            .padding(.leading, PilotSpace.s)
    }
}
