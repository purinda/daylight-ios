import SwiftUI

/// The extra key row above the keyboard (DesktopKeyboard): esc, tab, ⌃, ⌥
/// and ⌘, which latch, the arrows or F1 to F12, fn, and Hide Keyboard. The
/// keys scroll sideways when they don't fit, and stop with a whole key at
/// the start of the row. Like the system keyboard's,
/// its labels stop growing at the largest standard text size, and each key
/// shows in the large content viewer beyond that.
struct KeyRowView: View {
    let row: KeyRow
    let press: (MacKey) -> Void
    let toggle: (KeyModifiers) -> Void
    let toggleFunctionKeys: () -> Void
    let hideKeyboard: () -> Void

    /// The width the keys show in, or zero before the row is laid out.
    @State private var visibleWidth: CGFloat = 0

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
                    .padding(.vertical, 6)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .scrollTargetBehavior(.viewAligned)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { visibleWidth = $0 }
                // fn stays in view, at the row's end, as the function keys
                // come and go, and while they show.
                .onChange(of: row.showsFunctionKeys) {
                    withAnimation { scroller.scrollTo(Self.keys, anchor: .trailing) }
                }
                .onChange(of: visibleWidth) {
                    if row.showsFunctionKeys { scroller.scrollTo(Self.keys, anchor: .trailing) }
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

    private func modifier(_ symbol: String, label: LocalizedStringKey, _ modifier: KeyModifiers) -> some View {
        KeyButton(title: symbol, label: label, isOn: row.latched.contains(modifier), font: .body) {
            toggle(modifier)
        }
    }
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
