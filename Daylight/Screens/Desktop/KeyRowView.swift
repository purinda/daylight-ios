import SwiftUI

/// The extra key row above the keyboard (DesktopKeyboard): esc, tab, ⌃, ⌥, ⇧
/// and ⌘, or for a computer running Sunshine ctrl, alt, ⇧ and win, which
/// latch, the arrows or F1 to F12, fn, and Hide Keyboard. The
/// keys scroll sideways when they don't fit, stop with a whole key at the
/// start of the row, and keep their place as its width changes. Like the
/// system keyboard's, its labels stop growing at the largest standard text
/// size, and each key shows in the large content viewer beyond that.
struct KeyRowView: View {
    let row: KeyRow
    /// Whose keys these are: a Mac's, or a PC's.
    var kind = ComputerKind.mac
    let press: (MacKey) -> Void
    let toggle: (KeyModifiers) -> Void
    let toggleFunctionKeys: () -> Void
    let hideKeyboard: () -> Void

    /// The width the keys show in, or zero before the row is laid out.
    @State private var visibleWidth: CGFloat = 0
    /// Where the row keeps its place as its width changes. It's kept out of
    /// the view's updates, since nothing the view draws depends on it.
    @State private var memory = PlaceMemory()

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { scroller in
                ScrollView(.horizontal) {
                    KeyRowLayout(visibleWidth: visibleWidth) {
                        KeyButton(title: "esc") { press(.escape) }
                        KeyButton(title: "tab") { press(.tab) }
                        switch kind {
                        case .mac:
                            modifier("⌃", label: "Control", .control)
                            modifier("⌥", label: "Option", .option)
                            modifier("⇧", label: "Shift", .shift)
                            modifier("⌘", label: "Command", .command)
                        case .sunshine:
                            modifier("ctrl", label: "Control", .control, font: .subheadline)
                            modifier("alt", label: "Alt", .option, font: .subheadline)
                            modifier("⇧", label: "Shift", .shift)
                            modifier("win", label: "Windows", .command, font: .subheadline)
                        }
                        if row.showsFunctionKeys {
                            ForEach(1...12, id: \.self) { number in
                                KeyButton(title: "F\(number)") { press(.function(number)) }
                                    .layoutValue(key: IsFunctionKey.self, value: true)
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
                }
                .coordinateSpace(.named(Self.scrollView))
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .scrollTargetBehavior(.viewAligned)
                .onScrollPhaseChange { oldPhase, newPhase, context in
                    let scroll = KeyRowScroll(context.geometry)
                    if oldPhase == .idle, newPhase != .idle { memory.place.keysStartMoving(at: scroll) }
                    if oldPhase != .idle, newPhase == .idle { memory.place.keysComeToRest(at: scroll) }
                }
                // fn comes into view, at the row's end, as it turns on. As it
                // turns off, the shorter row keeps fn in view by itself.
                .onChange(of: row.showsFunctionKeys) { _, isOn in
                    guard isOn else { return }
                    memory.place.turnFunctionKeysOn()
                    withAnimation { scroller.scrollTo(Self.keys, anchor: .trailing) }
                }
                // As the row's width changes, it keeps to its end, or else
                // keeps the same key at its start, as the scroll view does.
                .onChange(of: visibleWidth) { oldWidth, _ in
                    memory.place.widthChanges(from: oldWidth, showsFunctionKeys: row.showsFunctionKeys)
                    if memory.place.keepsToEnd { scroller.scrollTo(Self.keys, anchor: .trailing) }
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

    /// Notes whether every key fits, and lays the keys out for the row's
    /// width.
    private func scrolled(_ now: KeyRowScroll) {
        memory.place.keysLaidOut(now, forWidth: visibleWidth)
        if now.visibleWidth != visibleWidth { visibleWidth = now.visibleWidth }
    }

    private func modifier(_ title: String, label: LocalizedStringKey, _ modifier: KeyModifiers,
                          font: DaylightFont = .body) -> some View {
        KeyButton(title: title, label: label, isOn: row.latched.contains(modifier), font: font) {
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

    /// From the scroll view's geometry.
    init(_ scrollView: ScrollGeometry) {
        let shown = scrollView.visibleRect
        self.init(offset: shown.minX, visibleWidth: shown.width, contentWidth: scrollView.contentSize.width)
    }

    init(offset: CGFloat, visibleWidth: CGFloat, contentWidth: CGFloat) {
        self.offset = offset
        self.visibleWidth = visibleWidth
        self.contentWidth = contentWidth
    }

    /// Whether the row shows the end of its keys, to within half a point.
    var isAtEnd: Bool {
        offset + visibleWidth >= contentWidth - 0.5
    }
}

/// Where the key row keeps its place as its width changes: at its end, or
/// with the same key at its start. Scrolling the keys and turning fn on
/// change the place. A resize isn't the person asking to see fn, so it
/// keeps the place, however SwiftUI moves the keys while it settles them,
/// unless the row had no width yet, or every key fitted, so that it showed
/// its start and its end at once. The row then shows what opening at the
/// new width shows.
struct KeyRowPlace: Equatable, Sendable {
    /// Whether the row keeps to its end as its width changes, rather than
    /// keeping the same key at its start.
    private(set) var keepsToEnd = false
    /// Whether every key fitted the width they were last laid out for.
    private var everyKeyFits = false
    /// How far the keys were scrolled as they started to move.
    private var startedAt: CGFloat?

    /// As the keys are laid out for the row's width, notes whether every key
    /// fits. A reading at another width comes before they're laid out for it.
    mutating func keysLaidOut(_ scroll: KeyRowScroll, forWidth width: CGFloat) {
        guard scroll.visibleWidth == width else { return }
        everyKeyFits = scroll.contentWidth <= scroll.visibleWidth + 0.5
    }

    /// As the row's width changes from `oldWidth`, it keeps its place,
    /// unless it had no width yet, or every key fitted. It then shows what
    /// opening at the new width shows: its end, with fn in view, with fn
    /// on, and its start with fn off.
    mutating func widthChanges(from oldWidth: CGFloat, showsFunctionKeys: Bool) {
        if oldWidth == 0 || everyKeyFits { keepsToEnd = showsFunctionKeys }
    }

    /// As fn turns on, the row goes to its end.
    mutating func turnFunctionKeysOn() {
        keepsToEnd = true
    }

    /// As the keys start to move, in the person's hand or as the row
    /// scrolls them.
    mutating func keysStartMoving(at scroll: KeyRowScroll) {
        startedAt = scroll.offset
    }

    /// As the keys come to rest, the row keeps to its end if they rest
    /// there, and otherwise keeps the key they rest with at its start. Keys
    /// touched without moving change nothing.
    mutating func keysComeToRest(at scroll: KeyRowScroll) {
        defer { startedAt = nil }
        guard let startedAt, abs(scroll.offset - startedAt) > 0.5 else { return }
        keepsToEnd = scroll.isAtEnd
    }
}

/// Where the key row keeps its place, outside the view's updates.
@MainActor
private final class PlaceMemory {
    var place = KeyRowPlace()
}

/// How wide the row's keys are and how far apart. A key whose label needs
/// more is wider.
struct KeySize: Equatable, Sendable {
    let width: CGFloat
    let spacing: CGFloat

    static let standard = KeySize(width: 48, spacing: 6)
    /// Where standard keys don't all fit, as on iPhone SE with Display Zoom.
    static let narrow = KeySize(width: 44, spacing: 4)

    /// The keys' widths, from the widths their labels need.
    func widths(for labels: [CGFloat]) -> [CGFloat] {
        labels.map { max($0, width) }
    }

    /// The size for a row that shows `visibleWidth`, from the widths its
    /// labels need while the arrows show: standard where every key fits, and
    /// before the row has a width, and narrow otherwise.
    static func fitting(_ labels: [CGFloat], visibleWidth: CGFloat) -> KeySize {
        let gaps = standard.spacing * CGFloat(max(labels.count - 1, 0))
        let row = standard.widths(for: labels).reduce(gaps, +)
        // To a thousandth of a point, as in `KeyRowLayout.room`.
        return visibleWidth == 0 || row <= visibleWidth + 0.001 ? .standard : .narrow
    }
}

/// Marks F1 to F12, which take the arrows' place, for `KeyRowLayout`.
struct IsFunctionKey: LayoutValueKey {
    static let defaultValue = false
}

/// Lays the keys out in a row as HStack does, each as wide as `KeySize`
/// gives it, and, where they don't all fit in the width the row shows,
/// leaves room after the last, so that the row ends with a whole key at its
/// start, as it stops everywhere else.
struct KeyRowLayout: SwiftUI.Layout {
    /// The width the row shows.
    let visibleWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let keys = keys(subviews, proposal)
        let width = keys.widths.reduce(keys.spacing * CGFloat(max(keys.widths.count - 1, 0)), +)
        return CGSize(width: width + Self.room(after: keys.widths, spacing: keys.spacing, visibleWidth: visibleWidth),
                      height: keys.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let keys = keys(subviews, proposal)
        var x = bounds.minX
        for (subview, width) in zip(subviews, keys.widths) {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: width, height: proposal.height))
            x += width + keys.spacing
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

    /// The keys' widths, the space between them and their height. The size
    /// is the one that suits the row with its arrows showing, so fn doesn't
    /// change it: an arrow needs less than the narrowest key at every text
    /// size, so each counts as needing nothing while F1 to F12 show.
    private func keys(_ subviews: Subviews,
                      _ proposal: ProposedViewSize) -> (widths: [CGFloat], spacing: CGFloat, height: CGFloat) {
        let labels = subviews.map { $0.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height)) }
        var withArrows = zip(subviews, labels).filter { !$0.0[IsFunctionKey.self] }.map(\.1.width)
        if withArrows.count < labels.count {
            withArrows += [CGFloat](repeating: 0, count: Self.arrows)
        }
        let size = KeySize.fitting(withArrows, visibleWidth: visibleWidth)
        return (size.widths(for: labels.map(\.width)), size.spacing, labels.map(\.height).max() ?? 0)
    }

    private static let arrows = 4
}

/// A key in the row: white, or the button colour while it is latched or on.
/// It's as wide as its label needs, or as the row makes it.
struct KeyButton: View {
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
                .frame(maxWidth: .infinity, minHeight: 36)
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

/// Draws a key 36 points tall that takes taps over the row's full 48.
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
            .padding(.vertical, 6)
            .contentShape(Rectangle())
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

#Preview("iPhone SE with Display Zoom", traits: .fixedLayout(width: 568, height: 48)) {
    KeyRowView(row: KeyRow(latched: .shift), press: { _ in }, toggle: { _ in },
               toggleFunctionKeys: {}, hideKeyboard: {})
        .background(Color(red: 0xD1 / 255, green: 0xD3 / 255, blue: 0xD9 / 255))
}
