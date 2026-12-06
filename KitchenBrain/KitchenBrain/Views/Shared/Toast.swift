import SwiftUI

/// A short confirmation that slides up from the bottom and disappears on its own.
struct ToastModifier: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let message {
                    Text(message)
                        .font(Brand.font(15, .semibold))
                        .foregroundStyle(Theme.bg)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(Theme.text, in: Capsule())
                        .shadow(color: Color.black.opacity(0.35), radius: 16, y: 6)
                        .padding(.bottom, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: message)
            .task(id: message) {
                guard message != nil else { return }
                try? await Task.sleep(for: .seconds(2.2))
                message = nil
            }
    }
}

extension View {
    func toast(_ message: Binding<String?>) -> some View {
        modifier(ToastModifier(message: message))
    }
}
