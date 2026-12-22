import SwiftUI

/// The app once it has started, or why it can't start. Until it has tried,
/// the launch screen's plain colour stays up. Each time the app comes to the
/// front, or leaves it, it tries again.
struct StartView: View {
    let start: AppStart
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let model = start.model {
                RootView(model: model, navigation: start.navigation)
            } else if let problem = start.problem {
                StartProblemView(start: start, problem: problem)
            } else {
                Color(.panel).ignoresSafeArea()
            }
        }
        .onChange(of: scenePhase, initial: true) { start.start() }
    }
}

#Preview("Not unlocked since a restart") {
    StartView(start: .failing(.notUnlocked))
}

#Preview("The Keychain refuses") {
    StartView(start: .failing(.refused))
}

#Preview("Damaged record") {
    StartView(start: .failing(.damaged))
}

#Preview("No key on the first launch") {
    StartView(start: .failing(.cannotMakeKey))
}
