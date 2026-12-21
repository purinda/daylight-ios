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
    /// Where the row keeps its place as its width changes. It's kept out of
    /// the view's updates, since before iOS 18 it notes every frame of
    /// scrolling.
    @State private var memory = PlaceMemory()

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
                .modifier(KeysMoving(memory: memory))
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

    /// Notes whether every key fits and, before iOS 18, how far the keys are
    /// scrolled, and lays them out for the row's width.
    private func scrolled(_ now: KeyRowScroll) {
        memory.place.keysLaidOut(now, forWidth: visibleWidth)
        if #unavailable(iOS 18.0) { memory.place.note(now) }
        if now.visibleWidth != visibleWidth { visibleWidth = now.visibleWidth }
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

    /// From the scroll view's geometry.
    @available(iOS 18.0, *)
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
    /// The latest reading, before iOS 18.
    private var latest: KeyRowScroll?
    /// Whether, before iOS 18, the row's and keys' widths have held since
    /// the reading after they last changed.
    private var widthsHeld = false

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

    /// Before iOS 18, which doesn't say when the keys start to move or come
    /// to rest, the row notes every reading instead. A change in how far the
    /// keys are scrolled counts as scrolling only once the row's and keys'
    /// widths have held for a reading, since SwiftUI moves the keys in the
    /// reading after either changes, as it settles them.
    mutating func note(_ now: KeyRowScroll) {
        defer { latest = now }
        guard let latest, now.visibleWidth == latest.visibleWidth,
              now.contentWidth == latest.contentWidth else {
            widthsHeld = false
            return
        }
        guard widthsHeld else {
            widthsHeld = true
            return
        }
        if now.offset != latest.offset { keepsToEnd = now.isAtEnd }
    }
}

/// Where the key row keeps its place, outside the view's updates.
@MainActor
private final class PlaceMemory {
    var place = KeyRowPlace()
}

/// Tells the key row's place as its keys start to move and come to rest.
/// Before iOS 18, which doesn't say, the row notes how far they're
/// scrolled instead.
private struct KeysMoving: ViewModifier {
    let memory: PlaceMemory

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { oldPhase, newPhase, context in
                let scroll = KeyRowScroll(context.geometry)
                if oldPhase == .idle, newPhase != .idle { memory.place.keysStartMoving(at: scroll) }
                if oldPhase != .idle, newPhase == .idle { memory.place.keysComeToRest(at: scroll) }
            }
        } else {
            content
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
