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
                MacsPlaceholder()
            }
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

/// Stands in for Macs until its screen is built.
private struct MacsPlaceholder: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(.daylightIcon)
                .resizable()
                .frame(width: 84, height: 84)
                .accessibilityHidden(true)
            Text("Daylight")
                .daylightFont(.largeTitle)
                .foregroundStyle(Color(.text))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.panel))
    }
}

#Preview("First run") {
    RootView(model: Scenario.firstRun.makeModel())
}
