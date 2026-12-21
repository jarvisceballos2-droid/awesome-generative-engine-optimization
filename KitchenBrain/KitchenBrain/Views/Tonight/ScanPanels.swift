// ScanPanels.swift
// Kitchen Brain, direction "Pilot": the scan's bottom panel and its states (screens spec 7.2, 7.3, 7.4 "Nothing
// found" and 7.5). Package V2.
//
// DECISION (V2): the spec's 300 pt sheet is drawn as a panel inside the cover, not a system sheet. It is on screen in
// the same frame as the shutter (spec (h5) step 1), never dismisses by a drag, and leaves the PhotosPicker, Settings
// and the item editor one presenter with no sheet-on-sheet races. It looks as the sheet would: canvas, top corners
// 24, padding 24 20, 300 pt tall (`.medium`, half the screen, at accessibility sizes).

import SwiftUI
import UIKit

// MARK: - Geometry

/// The scan's layout on this screen.
struct ScanMetrics {
    let width: CGFloat
    /// The whole screen, safe areas included.
    let fullHeight: CGFloat
    let safeTop: CGFloat
    let safeBottom: CGFloat
    /// The panel at rest, from the screen's bottom edge: 300 (7.2), or `.medium` (half) at accessibility sizes.
    let compact: CGFloat
    /// The found panel opened up (7.4 `.large`): it stops 8 under the close button.
    let large: CGFloat

    static let compactHeight: CGFloat = 300
    /// The photo runs this far under the panel's rounded top: 600 on an 852 pt phone (7.2).
    static var photoOverlap: CGFloat { PilotRadius.sheet * 2 }
    /// The quiet button's own side padding (12 in PilotButtons), so a quiet "Stop" lines up with the text above it.
    static let quietInset: CGFloat = PilotSpace.m

    init(size: CGSize, insets: EdgeInsets, accessibilityType: Bool) {
        width = size.width
        fullHeight = size.height + insets.top + insets.bottom
        safeTop = insets.top
        safeBottom = insets.bottom
        let largest = max(Self.compactHeight, fullHeight - (insets.top + PilotLayout.navHeight + PilotSpace.s))
        large = largest
        compact = accessibilityType ? min(largest, max(Self.compactHeight, fullHeight / 2)) : Self.compactHeight
    }

    /// The photo's frame: the full width, from the top of the screen to 48 under the panel's top.
    var photoHeight: CGFloat { max(0, fullHeight - compact + Self.photoOverlap) }

    /// The panel's height inside the safe area (its canvas runs on under the home indicator).
    var compactInside: CGFloat { max(0, compact - safeBottom) }
    var largeInside: CGFloat { max(0, large - safeBottom) }
}

// MARK: - The panel

/// Canvas with 24 pt top corners, running under the home indicator.
struct ScanPanelBackground: View {
    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: PilotRadius.sheet, bottomLeadingRadius: 0, bottomTrailingRadius: 0,
                               topTrailingRadius: PilotRadius.sheet, style: .continuous)
            .fill(PilotColor.canvas)
            .ignoresSafeArea(edges: .bottom)
    }
}

/// A message or reading panel: padding 24 20, at least the compact height (300 from the screen's bottom edge, 7.2,
/// 7.3), growing with its content up to `maxHeight` and scrolling beyond (large type). Its content is laid out from
/// the top. It takes the height its content needs, never the height it is offered: `ScanPanelCap` caps what the
/// panel is offered, where a `.frame(maxHeight:)` would grow to all of it (that made it fill the screen).
struct ScanPanel<Content: View>: View {
    let minHeight: CGFloat
    let maxHeight: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScanPanelCap(maxHeight: maxHeight) {
            ViewThatFits(in: .vertical) {
                padded.frame(minHeight: minHeight, alignment: .top)
                ScrollView { padded }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: maxHeight)
            }
            .frame(maxWidth: .infinity)
            .background(alignment: .top) { ScanPanelBackground() }
        }
    }

    private var padded: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, PilotSpace.xl)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.bottom, PilotSpace.l)
    }
}

/// Offers its one subview at most `maxHeight` and takes the size the subview asks for, sitting on the bottom of what
/// it is given. The panel's content picks its height from that (ViewThatFits: the content, or the scrolling content at
/// `maxHeight`); nothing here grows it.
private struct ScanPanelCap: Layout {
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let panel = subviews.first else { return .zero }
        return panel.sizeThatFits(capped(proposal))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let panel = subviews.first else { return }
        panel.place(at: CGPoint(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading, proposal: capped(proposal))
    }

    private func capped(_ proposal: ProposedViewSize) -> ProposedViewSize {
        let height = min(proposal.height ?? maxHeight, maxHeight)
        return ProposedViewSize(width: proposal.width, height: max(0, height))
    }
}

// MARK: - Panel pieces

/// The head (600 22/28) and the meta line at +2 in ink 2. The head cross-fades when it changes (design-system 2.9).
struct ScanPanelHead: View {
    let head: String
    let meta: String

    var body: some View {
        VStack(alignment: .leading, spacing: PilotSpace.xxs) {
            Text(head)
                .pilotText(.head)
                .foregroundStyle(PilotColor.ink)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
            Text(meta)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A head, a meta line and the actions: the first at +20, the rest 10 apart (7.3's rhythm).
struct ScanMessagePanel<Actions: View>: View {
    let head: String
    let meta: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScanPanelHead(head: head, meta: meta)
            VStack(spacing: PilotSpace.s10) { actions() }
                .frame(maxWidth: .infinity)
                .padding(.top, PilotSpace.margin)
        }
    }
}

/// Quiet buttons side by side, centred; stacked when they do not fit (large type).
struct ScanQuietRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PilotSpace.s) { content() }
            VStack(spacing: 0) { content() }
        }
        .frame(maxWidth: .infinity)
    }
}

/// 7.2: the phase, the meter (it moves only when the phase changes), a quiet small "Stop" and the promise.
struct ScanReadingPanel: View {
    let phase: ScanPhase
    /// Several pictures read together ("Sous" round: the photos scan): "Getting your photos ready", "Reading your
    /// kitchen".
    var video: Bool = false
    let onStop: () -> Void

    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScanPanelHead(head: phase.head(video: video), meta: phase.meta(video: video))
            PilotMeter(value: CGFloat(phase.meter))
                .padding(.top, PilotSpace.l)
            Button(ScanText.stop, action: onStop)
                .buttonStyle(.pilotQuiet(.small))
                .padding(.leading, -ScanMetrics.quietInset)
                .padding(.top, PilotSpace.l)
            Text(ScanText.readingCaption)
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, PilotSpace.l)
        }
        .animation(PilotMotion.gated(PilotMotion.fade, effectsOn: effectsOn, reduceMotion: reduceMotion), value: phase)
    }
}

// MARK: - The panel for each stage

/// What the panel shows for the session's stage (all of 7 but the camera and the found items).
struct ScanStagePanel: View {
    let session: ScanSession
    let onOpenSystemSettings: () -> Void

    var body: some View {
        switch session.stage {
        case .starting, .camera, .found:
            EmptyView()
        case .working(let phase):
            ScanReadingPanel(phase: phase, video: session.isVideoScan, onStop: { session.stop() })
        case .stopped:
            ScanStoppedPanel(session: session)
        case .needsKey:
            ScanMessagePanel(head: ScanText.needsKeyHead, meta: ScanText.needsKeyMeta) {
                Button(ScanText.openSettings) { session.openSettings() }.buttonStyle(.pilotKey)
                Button(ScanText.trySample) { session.runSample() }.buttonStyle(.pilotSecondary)
            }
        case .keySaved:
            ScanMessagePanel(head: ScanText.keySavedHead, meta: ScanText.keySavedMeta) {
                Button(ScanText.tryAgain) { session.retry() }.buttonStyle(.pilotKey)
                Button(ScanText.trySample) { session.runSample() }.buttonStyle(.pilotSecondary)
            }
        case .failed(let failure):
            ScanFailedPanel(session: session, failure: failure)
        case .photoProblem(let problem):
            ScanMessagePanel(head: problem.head, meta: problem.meta) {
                Button(problem == .unreadableVideo ? ScanText.recordAgain : ScanText.chooseAnother) {
                    session.chooseAnother()
                }
                .buttonStyle(.pilotKey)
            }
        case .cameraOff:
            ScanMessagePanel(head: ScanText.cameraOffHead, meta: ScanText.cameraOffMeta) {
                Button(ScanText.openSettings, action: onOpenSystemSettings).buttonStyle(.pilotKey)
                Button(ScanText.chooseFromPhotos) { session.chooseFromPhotos() }.buttonStyle(.pilotSecondary)
                Button(ScanText.trySample) { session.runSample() }.buttonStyle(.pilotQuiet())
            }
        case .library:
            ScanMessagePanel(head: ScanText.noCameraHead, meta: ScanText.noCameraMeta) {
                Button(ScanText.chooseFromPhotos) { session.chooseFromPhotos() }.buttonStyle(.pilotKey)
                Button(ScanText.trySample) { session.runSample() }.buttonStyle(.pilotSecondary)
            }
        case .nothingFound:
            ScanMessagePanel(head: ScanText.nothingHead, meta: ScanText.nothingMeta) {
                Button(session.isVideoScan ? ScanText.recordAgain : ScanText.retake) { session.retake() }
                    .buttonStyle(.pilotKey)
                ScanQuietRow {
                    // CEO round: name it yourself, then add it as in the confirm step.
                    Button(ScanText.addMissed) { session.addMissed() }.buttonStyle(.pilotQuiet())
                    Button(ScanText.chooseFromPhotos) { session.chooseFromPhotos() }.buttonStyle(.pilotQuiet())
                }
            }
        }
    }
}

/// 7.2 Stop: "Try again" sends the same JPEG; before there is one, only "Retake".
private struct ScanStoppedPanel: View {
    let session: ScanSession

    /// Photos ("Sous" round): back to the camera with the tray as it was.
    private var retakeTitle: String { session.isVideoScan ? ScanText.recordAgain : ScanText.retake }

    var body: some View {
        ScanMessagePanel(head: ScanText.stoppedHead, meta: ScanText.stoppedMeta) {
            if session.photo != nil {
                Button(ScanText.tryAgain) { session.retry() }.buttonStyle(.pilotKey)
                Button(retakeTitle) { session.retake() }.buttonStyle(.pilotQuiet())
            } else {
                Button(retakeTitle) { session.retake() }.buttonStyle(.pilotKey)
            }
        }
    }
}

/// 7.5 The AI failed: its sentence (KB-22), "Try again" with the same JPEG, "Retake", and "Open Settings" when the
/// key is the trouble.
private struct ScanFailedPanel: View {
    let session: ScanSession
    let failure: AIFailure

    var body: some View {
        ScanMessagePanel(head: session.isVideoScan ? ScanText.failedVideoHead : ScanText.failedHead,
                         meta: failure.message(provider: session.providerLabel)) {
            Button(ScanText.tryAgain) { session.retry() }.buttonStyle(.pilotKey)
            ScanQuietRow {
                Button(session.isVideoScan ? ScanText.recordAgain : ScanText.retake) { session.retake() }
                    .buttonStyle(.pilotQuiet())
                if failure == .noKey || failure == .keyRejected {
                    Button(ScanText.openSettings) { session.openSettings() }.buttonStyle(.pilotQuiet())
                }
            }
        }
    }
}
