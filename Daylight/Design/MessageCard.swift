import SwiftUI

/// A card in place of what a screen can't show: an icon, what's wrong, what
/// to do about it, and the actions that do it.
struct MessageCard<Icon: View, Message: View, Actions: View>: View {
    let title: Text
    @ViewBuilder let icon: Icon
    /// The text under the title, a paragraph to a view.
    @ViewBuilder let message: Message
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 10) {
            icon
                .foregroundStyle(Color(.detail))
            title
                .daylightFont(.cardTitle)
                .foregroundStyle(Color(.text))
                .accessibilityAddTraits(.isHeader)
            message
                .daylightFont(.subheadline)
                .foregroundStyle(Color(.detail))
            actions
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 28, leading: 20, bottom: 18, trailing: 20))
        .card()
    }
}
