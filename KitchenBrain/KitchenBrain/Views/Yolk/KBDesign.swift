// KBDesign.swift
// Kitchen Brain: the design switch. Pilot is the app's only shipped design; Yolk stays in the code as a Debug-only
// override (KB_DESIGN=yolk) and is never offered to the cook.
//
//     KBDesign.current            .pilot (fresh and upgraded installs); .yolk only under the DEBUG override
//     KBDesign.isYolk             shorthand for `KBDesign.current == .yolk`
//     KBDesign.migrateToPilotOnce()   at launch: an install that saved "yolk" is moved to Pilot, once
//
// Every token (PilotColor, PilotRadius, PilotShadow, PilotTextStyle, PilotFont faces, PersonTint colours) reads
// `KBDesign.current` when it is read. Components whose shape differs in Yolk branch inside the component.
//
// DEBUG: the launch environment KB_DESIGN=yolk|pilot overrides the design for that launch (CI screenshots). A KB_SHOT
// name that starts with "pilot-" still works (ShotHarness strips the prefix) but changes nothing, as Pilot is the
// default.

import Foundation
import SwiftUI

enum KBDesign: String, CaseIterable, Identifiable {
    case yolk, pilot

    /// UserDefaults key of the saved choice (a raw value). Absent: Pilot.
    static let defaultsKey = "kb.design"

    /// Set once `migrateToPilotOnce()` has run, so a later explicit choice (Debug) is never overwritten.
    static let pilotMigratedKey = "kb.design.pilotMigrated"

    /// Pilot is the only shipped look. An install that saved "yolk" (the earlier default and Settings choice) is
    /// moved to Pilot once, at launch, before anything reads `current`.
    static func migrateToPilotOnce(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: pilotMigratedKey) else { return }
        if defaults.string(forKey: defaultsKey) == KBDesign.yolk.rawValue {
            defaults.set(KBDesign.pilot.rawValue, forKey: defaultsKey)
        }
        defaults.set(true, forKey: pilotMigratedKey)
        lock.lock()
        cached = nil
        lock.unlock()
    }

    var id: String { rawValue }

    /// The design's name (Debug only; Settings no longer offers a choice).
    var title: String {
        switch self {
        case .yolk: return "Yolk"
        case .pilot: return "Pilot"
        }
    }

    /// One line about the design (Debug only).
    var detail: String {
        switch self {
        case .yolk: return "Ink and a warm yolk yellow."
        case .pilot: return "White kitchen, black keys, one red light."
        }
    }

    /// The design on screen. Read on every token access, so it is cached; `set(_:)` updates the cache first.
    static var current: KBDesign {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let resolved = resolve()
        cached = resolved
        return resolved
    }

    static var isYolk: Bool { current == .yolk }

    /// Saves `design` and makes it current. KBDesignRoot hears `didChange` and re-renders the whole app, so
    /// nothing needs a relaunch. The tab on screen and an open Settings sheet come back after the re-render.
    @MainActor
    static func set(_ design: KBDesign, defaults: UserDefaults = .standard) {
        guard design != current else { return }
        let restore = PilotRouter.live.map { Restore(tab: $0.tab, showsSettings: $0.showsSettings) }
        lock.lock()
        cached = design
        pendingRestore = restore
        lock.unlock()
        defaults.set(design.rawValue, forKey: defaultsKey)
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    /// Posted by `set(_:)` after the choice changes; KBDesignRoot re-renders the app on it.
    static let didChange = Notification.Name("KBDesign.didChange")

    /// What the re-rendered app opens on after a switch (the tab, and Settings when it was open). Read once.
    struct Restore {
        let tab: AppTab
        let showsSettings: Bool
    }

    /// ContentView reads it in init (which SwiftUI may run more than once) and clears it as it appears.
    static func peekRestore() -> Restore? {
        lock.lock()
        defer { lock.unlock() }
        return pendingRestore
    }

    static func clearRestore() {
        lock.lock()
        pendingRestore = nil
        lock.unlock()
    }

    // MARK: Private

    private static let lock = NSLock()
    private static var cached: KBDesign?
    private static var pendingRestore: Restore?

    private static func resolve(defaults: UserDefaults = .standard) -> KBDesign {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["KB_DESIGN"]?.trimmingCharacters(in: .whitespaces).lowercased(),
           let forced = KBDesign(rawValue: raw) {
            return forced
        }
        // A shot named "pilot-<shot>" (KB_SHOT) draws <shot> in Pilot, so CI can take both designs from one list.
        if let shot = ProcessInfo.processInfo.environment["KB_SHOT"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           shot.hasPrefix(ShotDesignPrefix.pilot) {
            return .pilot
        }
        #endif
        // Release builds always draw Pilot; a saved "yolk" from an older build is ignored (and migrated at launch).
        return .pilot
    }
}

/// Wraps the app's root: re-renders everything under it when the design changes (`.id(design)`), so every token is
/// read again. KitchenBrainApp puts it around the first-run gate and the DEBUG shot harness.
///
/// It listens for `KBDesign.didChange` rather than watching UserDefaults: an `@AppStorage` here re-ran this body on
/// every UserDefaults write, and a screen that saves to UserDefaults while it is built (the DEBUG shots' sample
/// household) then rebuilt itself without end.
struct KBDesignRoot<Content: View>: View {
    @State private var design = KBDesign.current
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .id(design)
            .onReceive(NotificationCenter.default.publisher(for: KBDesign.didChange)) { _ in
                design = KBDesign.current
            }
    }
}

#if DEBUG
/// The KB_SHOT prefix that asks for a shot in Pilot ("pilot-home" is the "home" shot in Pilot).
enum ShotDesignPrefix {
    static let pilot = "pilot-"
}
#endif
