import SwiftUI

/// The extra key row above the keyboard (DesktopKeyboard): esc, tab, ⌃, ⌥
/// and ⌘, which latch, the arrows or F1 to F12, fn, and Hide Keyboard. The
/// keys scroll sideways when they don't fit, stop with a whole key at the
/// start of the row, and keep their place as its width changes. Like the
/// system keyboard's, its labels stop growing at the largest standard text
/// size, and each key shows in the large content viewer beyond that.
struct KeyRowView: View {
    let row: KeyRow
    let press: (MacKey) -> Void
    let toggle: (KeyModifiers) -> Void
    let toggleFunctionKeys: () -> Void
    let hideKeyboard: () -> Void

    /// The width the keys show in, or zero before the row is laid out.
    @State private var visibleWidth: CGFloat = 0
    /// Where the keys were last scrolled to. It changes with every frame of
    /// scrolling, so it's kept out of the view's updates.
    @State private var scroll = ScrollMemory()

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { scroller in
                ScrollView(.horizontal) {
                    KeyRowLayout(spacing: 6, visibleWidth: visibleWidth) {
                        KeyButton(title: "esc") { press(.escape) }
                        KeyButton(title: "tab") { press(.tab) }
                        modifier("⌃", label: "Control", .control)
                        modifier("⌥", label: "Option", .option)
                        modifier("⌘", label: "Command", .command)
                        if row.showsFunctionKeys {
                            ForEach(1...12, id: \.self) { number in
                                KeyButton(title: "F\(number)") { press(.function(number)) }
                            }
                        } else {
                            KeyButton(title: "←", label: "Left Arrow") { press(.leftArrow) }
                            KeyButton(title: "↑", label: "Up Arrow") { press(.upArrow) }
                            KeyButton(title: "↓", label: "Down Arrow") { press(.downArrow) }
                            KeyButton(title: "→", label: "Right Arrow") { press(.rightArrow) }
                        }
                        KeyButton(title: "fn", label: "Function keys", isOn: row.showsFunctionKeys,
                                  action: toggleFunctionKeys)
                    }
                    .scrollTargetLayout()
                    .id(Self.keys)
                    .onGeometryChange(for: KeyRowScroll.self) { keys in
                        KeyRowScroll(keys, in: .named(Self.scrollView))
                    } action: { scrolled($0) }
                    .padding(.vertical, 6)
                }
                .coordinateSpace(.named(Self.scrollView))
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .scrollTargetBehavior(.viewAligned)
                // fn comes into view, at the row's end, as it turns on. As it
                // turns off, the shorter row keeps fn in view by itself.
                .onChange(of: row.showsFunctionKeys) { _, isOn in
                    if isOn { withAnimation { scroller.scrollTo(Self.keys, anchor: .trailing) } }
                }
                .onChange(of: visibleWidth) {
                    if scroll.goesToEnd { scroller.scrollTo(Self.keys, anchor: .trailing) }
                }
            }
            Button(action: hideKeyboard) {
                SymbolIcon("keyboard.chevron.compact.down", size: 21, box: 26, relativeTo: .subheadline)
                    .foregroundStyle(.primary)
                    .frame(width: 48, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Hide Keyboard"))
            .accessibilityShowsLargeContentViewer {
                Image(systemName: "keyboard.chevron.compact.down")
                Text("Hide Keyboard")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 48)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private static let keys = "keys"
    private nonisolated static let scrollView = "keyRow"

    /// Keeps where the keys are scrolled to and, as the row's width changes,
    /// lays them out for it and decides where the row goes.
    private func scrolled(_ now: KeyRowScroll) {
        let before = scroll.latest
        scroll.latest = now
        guard now.visibleWidth != before?.visibleWidth else { return }
        scroll.goesToEnd = KeyRowScroll.goesToEnd(afterWidthChangeFrom: before,
                                                  showsFunctionKeys: row.showsFunctionKeys)
        visibleWidth = now.visibleWidth
    }

    private func modifier(_ symbol: String, label: LocalizedStringKey, _ modifier: KeyModifiers) -> some View {
        KeyButton(title: symbol, label: label, isOn: row.latched.contains(modifier), font: .body) {
            toggle(modifier)
        }
    }
}

/// How far the key row is scrolled, how wide it shows, and how wide its
/// keys are, with the room after them.
struct KeyRowScroll: Equatable, Sendable {
    var offset: CGFloat
    var visibleWidth: CGFloat
    var contentWidth: CGFloat

    /// From the keys' geometry, and the scroll view's coordinate space.
    init(_ keys: GeometryProxy, in scrollView: NamedCoordinateSpace) {
        let shown = keys.bounds(of: scrollView) ?? .zero
        self.init(offset: shown.minX, visibleWidth: shown.width, contentWidth: keys.size.width)
    }

    init(offset: CGFloat, visibleWidth: CGFloat, contentWidth: CGFloat) {
        self.offset = offset
        self.visibleWidth = visibleWidth
        self.contentWidth = contentWidth
    }

    /// Whether the keys scroll, being wider than the row, and the row shows
    /// their end, to within half a point. Where every key fits, the row is
    /// at its start, as nothing was scrolled to.
    var isAtEnd: Bool {
        contentWidth > visibleWidth + 0.5 && offset + visibleWidth >= contentWidth - 0.5
    }

    /// Whether the row goes to its end as its width changes from
    /// `previous`: as it first gets a width with fn on, and where it was at
    /// its end. Otherwise it keeps its place, with the same key at its
    /// start: a resize isn't the person asking to see fn.
    static func goesToEnd(afterWidthChangeFrom previous: KeyRowScroll?, showsFunctionKeys: Bool) -> Bool {
        guard let previous, previous.visibleWidth > 0 else { return showsFunctionKeys }
        return previous.isAtEnd
    }
}

/// Where the key row's keys were last scrolled to, and where the row goes
/// as its width changes, outside SwiftUI's updates.
@MainActor
private final class ScrollMemory {
    var latest: KeyRowScroll?
    var goesToEnd = false
}

/// Lays the keys out in a row as HStack does and, where they don't all fit
/// in the width the row shows, leaves room after the last, so that the row
/// ends with a whole key at its start, as it stops everywhere else.
struct KeyRowLayout: SwiftUI.Layout {
    let spacing: CGFloat
    /// The width the row shows.
    let visibleWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = sizes(of: subviews, proposal)
        let widths = sizes.map(\.width)
        let keys = widths.reduce(0, +) + spacing * CGFloat(max(widths.count - 1, 0))
        return CGSize(width: keys + Self.room(after: widths, spacing: spacing, visibleWidth: visibleWidth),
                      height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, size) in zip(subviews, sizes(of: subviews, proposal)) {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: size.width, height: proposal.height))
            x += size.width + spacing
        }
    }

    /// The room after keys of these widths for the row to end on a whole
    /// key: what's left of the visible width after the last key and as many
    /// whole keys before it as fit, or none where every key fits.
    static func room(after widths: [CGFloat], spacing: CGFloat, visibleWidth: CGFloat) -> CGFloat {
        var shown: CGFloat = 0
        for (index, width) in widths.reversed().enumerated() {
            let more = index == 0 ? width : shown + spacing + width
            // To a thousandth of a point, so rounding can't push out a key
            // that fits.
            guard more <= visibleWidth + 0.001 else {
                return index == 0 ? 0 : max(visibleWidth - shown, 0)
            }
            shown = more
        }
        return 0
    }

    /// Each key at its own width, as HStack measures them.
    private func sizes(of subviews: Subviews, _ proposal: ProposedViewSize) -> [CGSize] {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height)) }
    }
}

/// A key in the row: white, or the button colour while it is latched or on.
private struct KeyButton: View {
    let title: String
    var label: LocalizedStringKey?
    /// Set for keys that latch or switch, as ⌘ and fn do.
    var isOn: Bool?
    var font: DaylightFont = .subheadline
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: title)
                .daylightFont(font)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(minWidth: 48, minHeight: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(KeyStyle(isOn: isOn ?? false))
        .accessibilityLabel(label.map { Text($0) } ?? Text(verbatim: title))
        .accessibilityAddTraits(isOn == nil ? [] : .isToggle)
        .accessibilityAddTraits(isOn == true ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(verbatim: title)
        }
    }
}

private struct KeyStyle: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isOn ? Color.white : Color.primary)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isOn ? Color(.button) : Color(configuration.isPressed ? .select : .field))
            }
            .opacity(isOn && configuration.isPressed ? 0.8 : 1)
    }
}

#Preview("Key row", traits: .fixedLayout(width: 874, height: 48)) {
    KeyRowView(row: KeyRow(latched: .command), press: { _ in }, toggle: { _ in },
               toggleFunctionKeys: {}, hideKeyboard: {})
        .background(Color(red: 0xD1 / 255, green: 0xD3 / 255, blue: 0xD9 / 255))
}

#Preview("Function keys", traits: .fixedLayout(width: 874, height: 48)) {
    KeyRowView(row: KeyRow(showsFunctionKeys: true), press: { _ in }, toggle: { _ in },
               toggleFunctionKeys: {}, hideKeyboard: {})
        .background(Color(red: 0xD1 / 255, green: 0xD3 / 255, blue: 0xD9 / 255))
}
