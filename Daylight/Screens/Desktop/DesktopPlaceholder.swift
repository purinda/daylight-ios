import SwiftUI

/// Stands in for the Mac's desktop, with the artwork as its picture, until
/// the desktop and its toolbar are built.
struct DesktopPlaceholder: View {
    var body: some View {
        MacArtwork()
            .ignoresSafeArea()
            .background(.black)
    }
}

#Preview("Session ended") { RootView(model: Scenario.sessionEnded.makeModel(), navigation: Scenario.sessionEnded.makeNavigation()) }
