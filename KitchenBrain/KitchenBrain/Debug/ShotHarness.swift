// ShotHarness.swift
// Kitchen Brain, direction "Pilot": the screenshot harness (wave-2 plan, "Screenshot shots"). Package V0b. DEBUG only.
//
// CI launches the app once per shot with KB_SHOT=<name>. KitchenBrainApp's DEBUG hook then shows
// `ShotHarness.view(for:)` in place of ContentView:
//
//     if let shot = ShotHarness.requested { ShotHarness.view(for: shot) } else { ContentView(storeOutcome: storeOutcome) }
//
// The component gallery is "gallery-1" to "gallery-5" (PilotGallery.swift). Each screen package adds
// `extension ShotHarness { @MainActor static func shot<ID>(_ name: String) -> AnyView? }` in Debug/Shots<ID>.swift, and
// the integrator makes view(for:) try those first. Any other name, CI's "warmup" launch included, shows a plain
// "Unknown shot <name>" label.

#if DEBUG
import Foundation
import SwiftUI
import UIKit

enum ShotHarness {
    /// The shot this launch asks for: KB_SHOT, trimmed; nil when it is unset, empty or "default".
    static var requested: String? {
        let raw = ProcessInfo.processInfo.environment["KB_SHOT"] ?? ""
        let shot = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return shot.isEmpty || shot == "default" ? nil : shot
    }

    /// One shot's screen: a gallery page, or a plain label naming a shot nobody draws.
    @MainActor @ViewBuilder static func view(for shot: String) -> some View {
        if let page = PilotGallery.Page(rawValue: shot) {
            PilotGallery(page: page)
        } else {
            UnknownShot(name: shot)
        }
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
