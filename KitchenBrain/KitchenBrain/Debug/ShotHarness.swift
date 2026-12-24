// ShotHarness.swift
// Kitchen Brain, direction "Pilot": the screenshot harness (wave-2 plan, "Screenshot shots"). Package V0b. DEBUG only.
//
// CI launches the app once per shot with KB_SHOT=<name>. KitchenBrainApp's DEBUG hook then shows
// `ShotHarness.view(for:)` in place of the first-run gate and ContentView:
//
//     if let shot = ShotHarness.requested { ShotHarness.view(for: shot) } else { FirstRunGate { ContentView(storeOutcome: storeOutcome) } }
//
// The component gallery is "gallery-1" to "gallery-5" (PilotGallery.swift). Each screen package adds
// `extension ShotHarness { @MainActor static func shot<ID>(_ name: String) -> AnyView? }` in Debug/Shots<ID>.swift
// (nil for a name it does not draw), and view(for:) tries those first (Sous, V1 to V6, Setup, Groceries), then the
// gallery pages. Any other name,
// CI's "warmup" launch included, shows a plain "Unknown shot <name>" label. CI takes the names from .github/shots.txt.

#if DEBUG
import Foundation
import SwiftUI
import UIKit

enum ShotHarness {
    /// The shot this launch asks for: KB_SHOT, trimmed; nil when it is unset, empty or "default".
    static var requested: String? {
        let raw = ProcessInfo.processInfo.environment["KB_SHOT"] ?? ""
        var shot = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // "pilot-<shot>": the same shot in Pilot (KBDesign reads the prefix); the ready file keeps the full name.
        if shot.hasPrefix(ShotDesignPrefix.pilot) { shot = String(shot.dropFirst(ShotDesignPrefix.pilot.count)) }
        return shot.isEmpty || shot == "default" ? nil : shot
    }

    /// One shot's screen: a screen package's shot (V1 to V6, each answers only its own names), a gallery page, or a
    /// plain label naming a shot nobody draws.
    @MainActor static func view(for shot: String) -> AnyView {
        if let screen = screenShot(shot) { return screen }
        if let page = PilotGallery.Page(rawValue: shot) { return AnyView(PilotGallery(page: page)) }
        return AnyView(UnknownShot(name: shot))
    }

    /// The first screen package that draws `shot`. Each Shots<ID>.swift switches on the name before doing anything,
    /// so asking a package about another package's name has no side effect.
    @MainActor private static func screenShot(_ shot: String) -> AnyView? {
        if let view = shotSous(shot) { return view }
        if let view = shotV1(shot) { return view }
        if let view = shotV2(shot) { return view }
        if let view = shotV3(shot) { return view }
        if let view = shotV4(shot) { return view }
        if let view = shotV5(shot) { return view }
        if let view = shotV6(shot) { return view }
        // "Sous" round: each package's own file (ShotsSetup.swift, ShotsGroceries.swift).
        if let view = shotSetup(shot) { return view }
        if let view = shotGroceries(shot) { return view }
        if let view = shotPhotos(shot) { return view }
        return nil
    }
}

/// "Unknown shot warmup": plain system text on the system background, nothing else.
private struct UnknownShot: View {
    let name: String

    var body: some View {
        Text(verbatim: "Unknown shot \(name)")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground))
    }
}
#endif
