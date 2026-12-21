import SwiftUI

/// A full screen with its content at the top and its actions at the
/// bottom, as on Pair's steps and Enter Address. It scrolls when the
/// content doesn't fit, as at large text sizes or with the keyboard up,
/// and keeps a readable width on wide screens. Its bar, such as Cancel and
/// the title, stays at the top while the rest scrolls, as the system's bars
/// do. From iOS 26 the page scrolls under it, behind the edge the system
/// draws under its own bars; before, up to a plain edge.
struct Page<Bar: View, Content: View, Actions: View>: View {
    @ViewBuilder var bar: Bar
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        Group {
            // A page with no bar, such as Connecting, has no edge to draw.
            if #available(iOS 26, *), Bar.self != EmptyView.self {
                // The edge's style is left to the system, so it matches the
                // system's own bars on each version of iOS.
                scroller
                    .safeAreaBar(edge: .top) { pinnedBar }
            } else {
                VStack(spacing: 0) {
                    pinnedBar
                    scroller
                }
            }
        }
        .background(Color(.panel))
    }

    private var pinnedBar: some View {
        bar
            .frame(maxWidth: Layout.readableWidth)
    }

    private var scroller: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // Each at its full height, so no text is cut short
                    // where space is tight: the page scrolls instead.
                    VStack(spacing: 0) { content }
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 24)
                    actions
                        .fixedSize(horizontal: false, vertical: true)
                        // Above the home indicator, or clear of the
                        // edge where there is none.
                        .padding(.bottom, proxy.safeAreaInsets.bottom > 0 ? 0 : 16)
                }
                .frame(maxWidth: Layout.readableWidth)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

extension Page where Bar == EmptyView {
    /// A page with no bar, as Connecting and the end of Pair have.
    init(@ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.init(bar: { EmptyView() }, content: content, actions: actions)
    }
}

/// The bar at the top of Pair and Enter Address: Cancel and the title.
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
