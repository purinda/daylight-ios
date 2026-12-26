import SwiftUI

/// The Display button's position in the toolbar, whichever label layout fits.
struct DisplayButtonAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if let next = nextValue() { value = next }
    }
}

/// Over the picture, so the desktop keeps the same size while the menu is up.
/// A tap outside the list dismisses it without sending a click to the Mac.
struct DisplayMenu: View {
    let displays: SessionDisplays
    let anchor: Anchor<CGRect>
    let close: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let button = proxy[anchor]
            let width = min(290, max(0, proxy.size.width - 16))
            let left = min(max(8, button.midX - width / 2), proxy.size.width - width - 8)
            let top = button.maxY + 12
            ZStack(alignment: .topLeading) {
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                    .accessibilityHidden(true)
                ViewThatFits(in: .vertical) {
                    list.fixedSize(horizontal: false, vertical: true)
                    ScrollView { list }
                }
                .frame(width: width)
                .foregroundStyle(.white)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                    shape.fill(Color(white: 0.15))
                        .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.7) }
                        .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
                }
                .frame(maxHeight: max(0, proxy.size.height - top - 8), alignment: .top)
                .offset(x: left, y: top)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Display"))
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Display")
                .daylightFont(.footnote)
                .foregroundStyle(.white.opacity(0.75))
                .padding(.top, 8)
                .padding(.horizontal, 12)
                .accessibilityHidden(true)
            ForEach(displays.options) { option in
                let selected = option.id == displays.active
                Button {
                    close()
                    if !selected { displays.choose(option.id) }
                } label: {
                    HStack(spacing: 8) {
                        SymbolIcon("checkmark", size: 13, box: 16)
                            .opacity(selected ? 1 : 0)
                        SymbolIcon("display", size: 16, box: 18)
                        Text(verbatim: option.title)
                            .daylightFont(.body)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: option.title))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(5)
    }
}

struct DisplayProgress: View {
    let title: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            HStack(spacing: 10) {
                ProgressView().tint(.white).accessibilityHidden(true)
                Text("Switching to \(title)…")
                    .daylightFont(.subheadline)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(Color(white: 0.15), in: RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isModal)
    }
}

struct DisplayNotice: View {
    let notice: SessionDisplays.Notice

    var body: some View {
        HStack(spacing: 6) {
            switch notice {
            case .switched(let title):
                Image(systemName: "checkmark").accessibilityHidden(true)
                Text(verbatim: title)
            case .disconnected:
                Text("The other display disconnected.")
            }
        }
        .daylightFont(.subheadline)
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(white: 0.1), in: Capsule())
        .padding(.horizontal)
        .padding(.bottom, 22)
        .allowsHitTesting(false)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}
