import SwiftUI

/// The app's icon and name at the top of Macs, with the gear that opens
/// Settings, and at the top of what shows before Macs can, without it.
struct AppHeader: View {
    var openSettings: (() -> Void)?
    /// The icon beside "Daylight" grows with it.
    @ScaledMetric(relativeTo: .title2) private var iconSize: CGFloat = 36

    var body: some View {
        HStack(spacing: 8) {
            Image(.daylightIcon)
                .resizable()
                .frame(width: iconSize, height: iconSize)
                .accessibilityHidden(true)
            Text("Daylight")
                .daylightFont(.appName)
                .foregroundStyle(Color(.text))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let openSettings {
                Button(action: openSettings) {
                    SymbolIcon("gearshape", size: 22, box: 44)
                }
                .foregroundStyle(Color(.link))
                .accessibilityLabel(Text("Settings"))
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(minHeight: 52)
    }
}
