import SwiftUI

/// The canvas's rounded buttons: white on the button colour, text on the
/// select colour for a secondary action such as Cancel, or the link colour
/// on a tint of it, as Send a File is.
struct PillButtonStyle: ButtonStyle {
    enum Size {
        /// 44 points tall, 15-point semibold: Pair, Connect, Try Again.
        case regular
        /// 44 points tall, 17-point semibold, as under On Your Account.
        case medium
        /// 50 points tall, 17-point semibold: Continue, Connect Now.
        case large
    }

    enum Kind {
        case prominent
        case secondary
        case tinted
    }

    var size: Size = .regular
    var kind: Kind = .prominent
    /// The space either side of the title, for a button as wide as its
    /// title. Nil makes the button as wide as it can be.
    var horizontalPadding: CGFloat? = 24

    func makeBody(configuration: Configuration) -> some View {
        PillButton(configuration: configuration, style: self)
    }

    private struct PillButton: View {
        let configuration: Configuration
        let style: PillButtonStyle
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .daylightFont(style.size == .regular ? .subheadline.weight(.semibold) : .headline)
                .foregroundStyle(foreground)
                .multilineTextAlignment(.center)
                .padding(.horizontal, style.horizontalPadding ?? 16)
                .padding(.vertical, 6)
                .frame(maxWidth: style.horizontalPadding == nil ? .infinity : nil)
                .frame(minHeight: style.size == .large ? 50 : 44)
                .background(Capsule().fill(background))
                .contentShape(Capsule())
                .opacity(configuration.isPressed ? 0.7 : isEnabled ? 1 : 0.45)
        }

        private var foreground: Color {
            switch style.kind {
            case .prominent: .white
            case .secondary: Color(.text)
            case .tinted: Color(.link)
            }
        }

        private var background: Color {
            switch style.kind {
            case .prominent: Color(.button)
            case .secondary: Color(.select)
            // #E6EFFA on a white card, as drawn.
            case .tinted: Color(.link).opacity(0.1)
            }
        }
    }
}

/// A button drawn as link-coloured text, at least 44 points tall: Enter
/// Address…, Done, Open Settings.
struct TextButtonStyle: ButtonStyle {
    var font: DaylightFont = .subheadline.weight(.medium)
    var horizontalPadding: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .daylightFont(font)
            .foregroundStyle(Color(.link))
            .padding(.horizontal, horizontalPadding)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    /// A rounded button with the button colour.
    static func pill(_ size: PillButtonStyle.Size = .regular, _ kind: PillButtonStyle.Kind = .prominent,
                     padding: CGFloat? = 24) -> PillButtonStyle {
        PillButtonStyle(size: size, kind: kind, horizontalPadding: padding)
    }
}

extension ButtonStyle where Self == TextButtonStyle {
    static var text: TextButtonStyle { TextButtonStyle() }

    static func text(_ font: DaylightFont, padding: CGFloat = 12) -> TextButtonStyle {
        TextButtonStyle(font: font, horizontalPadding: padding)
    }
}
