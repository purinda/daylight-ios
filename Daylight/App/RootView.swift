import SwiftUI

/// Welcome on the first launch, then Macs. Tells the model when the app
/// becomes active or moves to the background.
struct RootView: View {
    let model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if model.showsWelcome {
                WelcomeView(device: model.device) { model.finishWelcome() }
            } else {
                // Settings arrives with the next milestone.
                MacsScreen(model: model, openSettings: {})
            }
        }
        .fullScreenCover(isPresented: Binding(get: { model.pairingStep != nil },
                                              set: { if !$0 { model.closePairing() } })) {
            PairFlow(model: model, openSettings: {})
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: model.becameActive()
            case .background: model.movedToBackground()
            default: break
            }
        }
    }
}

#Preview("First run") {
    RootView(model: Scenario.firstRun.makeModel())
}
