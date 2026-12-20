// KBDesign.swift
// Kitchen Brain: the design switch. Yolk is the app's design; Pilot stays a choice in Settings ("Design").
//
//     KBDesign.current            .yolk (the default for new and existing installs) or .pilot
//     KBDesign.isYolk             shorthand for `KBDesign.current == .yolk`
//     KBDesign.set(.pilot)        writes UserDefaults "kb.design"; the app root re-renders at once (KBDesignRoot)
//
// Every token (PilotColor, PilotRadius, PilotShadow, PilotTextStyle, PilotFont faces, PersonTint colours) reads
// `KBDesign.current` when it is read, so the screens get Yolk with no change of their own. Components whose shape
// differs in Yolk (keys, chips, segments, the decision key, cards, the tab bar, people, dish tiles, the mark) branch
// inside the component. A screen that needs its own Yolk layout branches on `KBDesign.isYolk` in its body.
//
// DEBUG: the launch environment KB_DESIGN=yolk|pilot overrides the saved choice for that launch (CI screenshots);
// without it, a KB_SHOT name that starts with "pilot-" draws that shot in Pilot (ShotHarness strips the prefix).
// A switch made in Settings during such a launch still takes effect.

import Foundation
import SwiftUI

enum KBDesign: String, CaseIterable, Identifiable {
    case yolk, pilot

    /// UserDefaults key of the saved choice (a raw value). Absent: Yolk.
    static let defaultsKey = "kb.design"

    var id: String { rawValue }

    /// The name shown in Settings.
    var title: String {
        switch self {
        case .yolk: return "Yolk"
        case .pilot: return "Pilot"
        }
    }

    /// The one line under the name in Settings (as the web app's design cards).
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
        return KBDesign(rawValue: defaults.string(forKey: defaultsKey) ?? "") ?? .yolk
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
