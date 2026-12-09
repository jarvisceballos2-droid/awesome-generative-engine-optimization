import SwiftUI
import UIKit

// The SwiftUI side of `Effects` (spec (f6)); the rules are in Services/EffectsRules.swift.

extension Effects {
    /// For `.sensoryFeedback(trigger:_:)` closures. nil when the setting is off.
    /// primary → .impact(weight: .medium); selection → .selection; light → .impact(weight: .light);
    /// success → .success; error → .error.
    static func feedback(_ haptic: Haptic) -> SensoryFeedback? {
        guard isOn() else { return nil }
        switch haptic {
        case .primary:
            return .impact(weight: .medium)
        case .selection:
            return .selection
        case .light:
            return .impact(weight: .light)
        case .success:
            return .success
        case .error:
            return .error
        }
    }

    /// For moments with no SwiftUI trigger. Does nothing when the setting is off. UIKit feedback generators.
    @MainActor static func play(_ haptic: Haptic) {
        guard isOn() else { return }
        switch haptic {
        case .primary:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .selection:
            UISelectionFeedbackGenerator().selectionChanged()
        case .light:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .success:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .error:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    /// `motion` when the setting is on and Reduce Motion is off; otherwise `.easeInOut(duration: 0.15)` (a short fade
    /// length, no movement implied).
    static func animation(_ motion: Animation, reduceMotion: Bool) -> Animation {
        isOn() && !reduceMotion ? motion : .easeInOut(duration: 0.15)
    }

    /// Presses: `.spring(duration: 0.2, bounce: 0)`.
    static var press: Animation { .spring(duration: 0.2, bounce: 0) }
}

/// Buttons and cards scale to `Effects.pressScale` while pressed; nothing moves when the setting is off or Reduce
/// Motion is on. Reads both through a private inner View (`@AppStorage(Effects.settingKey)` default true,
/// `@Environment(\.accessibilityReduceMotion)`).
struct PressEffectStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressEffectLabel(configuration: configuration)
    }
}

/// The pressed label. Reads the setting and Reduce Motion as a view of its own, so both apply as soon as they change.
private struct PressEffectLabel: View {
    let configuration: ButtonStyleConfiguration
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moves = effectsOn && !reduceMotion
        let scale: CGFloat = moves && configuration.isPressed ? CGFloat(Effects.pressScale) : 1
        return configuration.label
            .scaleEffect(scale)
            .animation(moves ? Effects.press : nil, value: configuration.isPressed)
    }
}
