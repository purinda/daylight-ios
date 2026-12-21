import SwiftUI

/// A type size from the canvas. Each scales with Dynamic Type from the size
/// it has at the default setting, like the text style it is closest to.
struct DaylightFont: Sendable {
    let size: CGFloat
    let lineHeight: CGFloat
    let weight: Font.Weight
    /// Letter spacing at `size`, as the canvas sets it.
    let tracking: CGFloat
    /// The text style it scales like.
    let textStyle: Font.TextStyle

    /// Welcome's "Daylight": 34/41 bold.
    static let largeTitle = DaylightFont(size: 34, lineHeight: 41, weight: .bold, tracking: -0.8, textStyle: .largeTitle)
    /// A screen's heading, such as "Studio Mac is paired": 27/32 bold.
    static let title = DaylightFont(size: 27, lineHeight: 32, weight: .bold, tracking: -0.65, textStyle: .title)
    /// "Daylight" at the top of Macs: 23/28 bold.
    static let appName = DaylightFont(size: 23, lineHeight: 28, weight: .bold, tracking: -0.6, textStyle: .title2)
    /// A Mac's name on a large card: 21/26 bold.
    static let cardTitle = DaylightFont(size: 21, lineHeight: 26, weight: .bold, tracking: -0.4, textStyle: .title3)
    /// 17/22 semibold.
    static let headline = DaylightFont(size: 17, lineHeight: 22, weight: .semibold, tracking: 0, textStyle: .headline)
    /// 17/22.
    static let body = DaylightFont(size: 17, lineHeight: 22, weight: .regular, tracking: 0, textStyle: .body)
    /// 15/20.
    static let subheadline = DaylightFont(size: 15, lineHeight: 20, weight: .regular, tracking: 0, textStyle: .subheadline)
    /// 13/18.
    static let footnote = DaylightFont(size: 13, lineHeight: 18, weight: .regular, tracking: 0, textStyle: .footnote)
    /// The PIN's digits: 42 medium.
    static let pin = DaylightFont(size: 42, lineHeight: 50, weight: .medium, tracking: 0, textStyle: .largeTitle)
    /// The labels in the desktop's toolbar: 11/13.
    static let caption2 = DaylightFont(size: 11, lineHeight: 13, weight: .regular, tracking: 0, textStyle: .caption2)
    /// The numbers in Pair's steps: 14 semibold.
    static let stepNumber = DaylightFont(size: 14, lineHeight: 18, weight: .semibold, tracking: 0, textStyle: .footnote)

    /// The same size with another weight.
    func weight(_ weight: Font.Weight) -> DaylightFont {
        DaylightFont(size: size, lineHeight: lineHeight, weight: weight, tracking: tracking, textStyle: textStyle)
    }
}

extension View {
    /// Sets the canvas's type size, scaled for the person's text size.
    func daylightFont(_ font: DaylightFont) -> some View {
        modifier(DaylightFontModifier(font: font))
    }
}

private struct DaylightFontModifier: ViewModifier {
    let font: DaylightFont
    @ScaledMetric private var size: CGFloat

    init(font: DaylightFont) {
        self.font = font
        _size = ScaledMetric(wrappedValue: font.size, relativeTo: font.textStyle)
    }

    func body(content: Content) -> some View {
        let scale = size / font.size
        // The system font's lines are 1.19 times its size; the rest of the
        // canvas's line height goes between lines.
        let spacing = max(0, font.lineHeight - font.size * 1.19) * scale
        content
            .font(.system(size: size, weight: font.weight))
            .kerning(font.tracking * scale)
            .lineSpacing(spacing)
    }
}
