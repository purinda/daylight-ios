import SwiftUI

/// The app's only screen until the screens are built: the Daylight icon
/// and name on the Mac app's panel colour.
struct RootView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(.daylightIcon)
                .resizable()
                .frame(width: 84, height: 84)
                .accessibilityHidden(true)
            Text("Daylight")
                .font(.largeTitle.bold())
                .foregroundStyle(Color(.text))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.panel))
    }
}

#Preview {
    RootView()
}
