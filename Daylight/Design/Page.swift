import SwiftUI

/// A full screen with its content at the top and its actions at the
/// bottom, as on Pair's steps and Enter Address. It scrolls when the content doesn't fit,
/// as at large text sizes, and keeps a readable width on wide screens.
struct Page<Content: View, Actions: View>: View {
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    content
                    Spacer(minLength: 24)
                    actions
                        // Above the home indicator, or clear of the edge
                        // where there is none.
                        .padding(.bottom, proxy.safeAreaInsets.bottom > 0 ? 0 : 16)
                }
                .frame(maxWidth: Layout.readableWidth)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color(.panel))
    }
}

/// The row at the top of Pair and Enter Address: Cancel and the title.
/// Like the system's bars, it stops growing at the largest standard text
/// size, and Cancel shows in the large content viewer beyond that.
struct NavigationRow: View {
    let title: Text
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            cancelButton
            title
                .daylightFont(.headline)
                .foregroundStyle(Color(.text))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            // Keeps the title in the middle.
            cancelButton
                .hidden()
        }
        .frame(minHeight: 44)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var cancelButton: some View {
        Button("Cancel", action: cancel)
            .buttonStyle(.text(.body, padding: 16))
            .accessibilityShowsLargeContentViewer()
    }
}
