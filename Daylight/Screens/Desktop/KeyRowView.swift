import SwiftUI

/// The extra key row above the keyboard (DesktopKeyboard): esc, tab, ⌃, ⌥
/// and ⌘, which latch, the arrows or F1 to F12, fn, and Hide Keyboard. The
/// keys scroll sideways when they don't fit. Like the system keyboard's,
/// its labels stop growing at the largest standard text size, and each key
/// shows in the large content viewer beyond that.
struct KeyRowView: View {
    let row: KeyRow
    let press: (MacKey) -> Void
    let toggle: (KeyModifiers) -> Void
    let toggleFunctionKeys: () -> Void
    let hideKeyboard: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { scroller in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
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
                            .id(Self.functionKey)
                    }
                    .padding(.vertical, 6)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                // fn stays in view as the function keys come and go, and
                // while they show.
                .onChange(of: row.showsFunctionKeys) {
                    withAnimation { scroller.scrollTo(Self.functionKey, anchor: .trailing) }
                }
                .onAppear {
                    if row.showsFunctionKeys { scroller.scrollTo(Self.functionKey, anchor: .trailing) }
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

    private static let functionKey = "fn"

    private func modifier(_ symbol: String, label: LocalizedStringKey, _ modifier: KeyModifiers) -> some View {
        KeyButton(title: symbol, label: label, isOn: row.latched.contains(modifier), font: .body) {
            toggle(modifier)
        }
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
