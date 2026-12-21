import SwiftUI

/// The app once it has started. Until then the launch screen's plain colour
/// stays up, and each time the app comes to the front, or leaves it, it
/// tries to start again.
struct StartView: View {
    let start: AppStart
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let model = start.model {
                RootView(model: model, navigation: start.navigation)
            } else {
                Color(.panel).ignoresSafeArea()
            }
        }
        .onChange(of: scenePhase, initial: true) { start.start() }
    }
}
