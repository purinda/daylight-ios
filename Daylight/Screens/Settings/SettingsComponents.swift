import SwiftUI

/// A group in Settings: its heading, a card of rows and a line of small
/// print under it, spaced as the boards space them. Rows are separated
/// with `RowDivider`.
struct SettingsSection<Rows: View>: View {
    let title: LocalizedStringKey?
    var footer: Text?
    /// The space above the heading, or above the card when there is none.
    var top: CGFloat = 18
    @ViewBuilder let rows: Rows

    var body: some View {
        VStack(spacing: 0) {
            if let title {
                SectionHeader(title: title, top: top, bottom: 7)
            } else {
                Color.clear.frame(height: top)
            }
            VStack(spacing: 0) {
                rows
            }
            .card(cornerRadius: 13)
            .padding(.horizontal, 16)
            if let footer {
                Footnote(footer, top: 7)
            }
        }
    }
}

/// The line between two rows of a card.
struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color(.line))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// A row of a Settings card, at least 44 points tall, with a chevron when
/// it opens a page.
struct SettingsRow<Content: View>: View {
    var showsChevron = false
    var minHeight: CGFloat = 44
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 8) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
            if showsChevron {
                SymbolIcon("chevron.forward", size: 14, box: 14, weight: .semibold)
                    .foregroundStyle(Color(uiColor: .systemGray))
            }
        }
        .daylightFont(.body)
        .foregroundStyle(Color(.text))
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(minHeight: minHeight)
        .contentShape(Rectangle())
    }
}

/// A row that opens a page in the browser.
struct WebsiteRow: View {
    let title: LocalizedStringKey
    let destination: URL

    var body: some View {
        Link(destination: destination) {
            SettingsRow {
                HStack {
                    Text(title)
                    Spacer()
                    SymbolIcon("arrow.up.right", size: 14, box: 16, weight: .semibold)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color(.link))
            }
        }
        .buttonStyle(.settingsRow)
        .accessibilityHint("Opens in your browser")
    }
}

/// A row's label and its value after it, such as "Pointer" and
/// "Trackpad". At the accessibility text sizes the value goes under the
/// label, so neither is cut short. VoiceOver reads them together.
struct LabeledValue: View {
    let label: Text
    let value: Text
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ label: Text, value: Text) {
        self.label = label
        self.value = value
    }

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            label
                .frame(maxWidth: stacked ? nil : .infinity, alignment: .leading)
            value
                .foregroundStyle(Color(.detail))
                .multilineTextAlignment(stacked ? .leading : .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A list of choices with a checkmark by the chosen one, as Resolution
/// shows them.
struct SettingsChoices<Choice: Hashable>: View {
    let choices: [Choice]
    let chosen: Choice
    let name: (Choice) -> String
    var footer: Text?
    let choose: (Choice) -> Void

    var body: some View {
        ScrollView {
            SettingsSection(title: nil, footer: footer, top: 22) {
                ForEach(Array(choices.enumerated()), id: \.element) { index, choice in
                    if index > 0 {
                        RowDivider()
                    }
                    Button {
                        choose(choice)
                    } label: {
                        SettingsRow {
                            HStack(spacing: 8) {
                                Text(name(choice))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if choice == chosen {
                                    SymbolIcon("checkmark", size: 17, box: 20, weight: .semibold)
                                        .foregroundStyle(Color(.link))
                                }
                            }
                        }
                    }
                    .buttonStyle(.settingsRow)
                    .accessibilityAddTraits(choice == chosen ? .isSelected : [])
                }
            }
            .frame(maxWidth: Layout.readableWidth)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 24)
        }
        .background(Color(.panel))
    }
}

/// A row that acts when tapped, shaded while pressed as list rows are, and
/// dimmed while it can't be chosen, as pill buttons are.
struct SettingsRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SettingsRowButton(configuration: configuration)
    }

    private struct SettingsRowButton: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .opacity(isEnabled ? 1 : 0.45)
                .background(configuration.isPressed ? Color(.select) : .clear)
        }
    }
}

extension ButtonStyle where Self == SettingsRowButtonStyle {
    static var settingsRow: SettingsRowButtonStyle { SettingsRowButtonStyle() }
}
