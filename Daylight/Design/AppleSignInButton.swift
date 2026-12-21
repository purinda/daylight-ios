import AuthenticationServices
import SwiftUI

/// Apple's own Sign in with Apple button. Its tap only calls `action`: the
/// account service runs the sign-in, so it can send the coordinator's
/// one-use nonce (C1), and the fakes never reach Apple.
struct AppleSignInButton: View {
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    /// Apple sizes the button's title to its height, so a taller button
    /// follows the text size.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 44

    var body: some View {
        AppleIDButton(style: colorScheme == .dark ? .white : .black, cornerRadius: height / 2,
                      isEnabled: isEnabled, action: action)
            // The button's style is fixed when it is made.
            .id(colorScheme)
            .frame(height: height)
            // Dimmed as the pill buttons are, since UIKit's control isn't.
            .opacity(isEnabled ? 1 : 0.45)
    }

    private struct AppleIDButton: UIViewRepresentable {
        let style: ASAuthorizationAppleIDButton.Style
        let cornerRadius: CGFloat
        let isEnabled: Bool
        let action: () -> Void

        func makeCoordinator() -> Coordinator {
            Coordinator(action: action)
        }

        func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
            let button = ASAuthorizationAppleIDButton(authorizationButtonType: .signIn, authorizationButtonStyle: style)
            button.cornerRadius = cornerRadius
            button.isEnabled = isEnabled
            button.addTarget(context.coordinator, action: #selector(Coordinator.tapped), for: .touchUpInside)
            return button
        }

        func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {
            button.cornerRadius = cornerRadius
            button.isEnabled = isEnabled
            context.coordinator.action = action
        }

        @MainActor
        final class Coordinator: NSObject {
            var action: () -> Void

            init(action: @escaping () -> Void) {
                self.action = action
            }

            @objc func tapped() {
                action()
            }
        }
    }
}
