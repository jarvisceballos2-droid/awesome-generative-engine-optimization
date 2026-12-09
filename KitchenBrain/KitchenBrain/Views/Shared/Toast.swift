import SwiftUI

/// A short confirmation that rises from the bottom and disappears on its own: the Pilot toast (design-system.md
/// 3.21, `.pilotToast`), driven by the old string binding. The ink capsule, its 2.2 s, the hold under a finger, the
/// VoiceOver announcement and the gated motion are PilotToastModifier's. Setting `message` shows it; when it goes,
/// `message` is set back to nil; setting `message` to nil takes it away.
struct ToastModifier: ViewModifier {
    @Binding var message: String?
    @State private var item: PilotToastItem? = nil

    func body(content: Content) -> some View {
        content
            .pilotToast($item)
            .onChange(of: message, initial: true) { _, text in show(text) }
            .onChange(of: item) { _, now in
                if now == nil, message != nil { message = nil }
            }
    }

    private func show(_ text: String?) {
        guard let text else {
            if item != nil { item = nil }
            return
        }
        if item?.text != text { item = PilotToastItem(text: text) }
    }
}

extension View {
    func toast(_ message: Binding<String?>) -> some View {
        modifier(ToastModifier(message: message))
    }
}
