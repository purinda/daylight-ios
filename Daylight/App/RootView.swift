import SwiftUI

/// Welcome on the first launch, then Macs, Connecting or the desktop, with
/// Pair and Settings over Macs and the alert that says why a connection
/// failed or a session ended. Tells the model when the app becomes active
/// or moves to the background.
struct RootView: View {
    let model: AppModel
    @Bindable var navigation: AppNavigation
    /// Holds landscape on iPhone while the desktop is on screen.
    var orientation: any OrientationHolding = OrientationLock.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch screen {
            case .welcome:
                WelcomeView(device: model.device, showsSunshineSetup: $navigation.showsSunshineSetup) {
                    model.finishWelcome()
                }
            case .macs:
                MacsScreen(model: model, openSettings: { navigation.openSettings() })
            case .connecting(let mac):
                ConnectingView(mac: mac) { model.cancelConnecting() }
            case .desktop:
                DesktopView(model: model, chrome: navigation.desktop, orientation: orientation)
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: screen)
        .fullScreenCover(isPresented: Binding(get: { model.pairingStep != nil },
                                              set: { if !$0 { model.closePairing() } }),
                         onDismiss: { navigation.pairClosed() }) {
            PairFlow(model: model, openSettings: { navigation.openSettingsAfterPair() })
        }
        .sheet(isPresented: $navigation.showsSettings) {
            SettingsScreen(model: model, navigation: navigation)
        }
        // Waits for a sheet over the desktop to go, since only one can show.
        .alert(model.alert?.title ?? "",
               isPresented: Binding(get: { model.alert != nil && !navigation.desktop.isSheetUp }, set: { _ in }),
               presenting: model.alert) { alert in
            Button("OK", role: .cancel) { model.dismissAlert() }
            switch alert.retry {
            case .tryAgain:
                Button("Try Again") { model.retryAfterAlert() }
                    .keyboardShortcut(.defaultAction)
            case .reconnect:
                Button("Reconnect") { model.retryAfterAlert() }
                    .keyboardShortcut(.defaultAction)
            case nil:
                EmptyView()
            }
        } message: { alert in
            Text(alert.message)
        }
        // Over whichever of these screens is open. Settings and Pair show it
        // themselves.
        .accountAlert(model, isOnTop: !navigation.showsSettings && model.pairingStep == nil && model.alert == nil
            && !navigation.desktop.isSheetUp)
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        // A queued alert can wait behind a sheet. Record when the binding
        // actually offers it to SwiftUI, including on return to the app.
        .onChange(of: navigation.desktop.isSheetUp || scenePhase != .active ? nil : model.alert,
                  initial: true) { _, alert in
            if let alert { model.trace.record(.alertOffered, alert: alert) }
        }
        #endif
        .onChange(of: scenePhase, initial: true) { _, phase in
            #if DAYLIGHT_SESSION_DIAGNOSTICS
            switch phase {
            case .active: model.trace.record(.active)
            case .inactive: model.trace.record(.inactive)
            case .background: model.trace.record(.background)
            @unknown default: break
            }
            #endif
            switch phase {
            case .active: model.becameActive()
            case .background: model.movedToBackground()
            default: break
            }
        }
    }

    /// What fills the screen.
    private var screen: Screen {
        if model.showsWelcome { return .welcome }
        switch model.connection {
        case .idle: return .macs
        case .connecting(let mac): return .connecting(mac)
        // The desktop screen stays behind the alert that says why its
        // session ended. Nothing of the Mac's desktop is on it by then.
        case .connected, .ended: return .desktop
        }
    }

    private enum Screen: Equatable {
        case welcome
        case macs
        case connecting(MacSummary)
        case desktop
    }
}

#Preview("First run") {
    RootView(model: Scenario.firstRun.makeModel(), navigation: Scenario.firstRun.makeNavigation())
}
