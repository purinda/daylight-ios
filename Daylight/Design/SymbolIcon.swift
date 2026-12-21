import SwiftUI

/// A system symbol in a square box, both scaled with Dynamic Type, for the
/// line icons the canvas draws. Decorative: VoiceOver skips it.
struct SymbolIcon: View {
    let systemName: String
    var weight: Font.Weight = .regular
    @ScaledMetric private var size: CGFloat
    @ScaledMetric private var box: CGFloat

    /// A symbol drawn at `size` points in a `box`-point square.
    init(_ systemName: String, size: CGFloat, box: CGFloat, weight: Font.Weight = .regular,
         relativeTo textStyle: Font.TextStyle = .body) {
        self.systemName = systemName
        self.weight = weight
        _size = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
        _box = ScaledMetric(wrappedValue: box, relativeTo: textStyle)
    }

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size, weight: weight))
            .frame(width: box, height: box)
            .accessibilityHidden(true)
    }
}
