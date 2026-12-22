import SwiftUI

/// Pair, from Enter Address or the first step to the last, over Macs
/// (section 4.2). Each step shows the model's pairing step; Cancel, OK and
/// Done close it.
struct PairFlow: View {
    let model: AppModel
    let openSettings: () -> Void
    /// The last step, still drawn while the screen slides away.
    @State private var shownStep: PairingStep?

    var body: some View {
        let step = model.pairingStep ?? shownStep
        Group {
            switch step {
            case .address(let lookup):
                EnterAddressView(lookup: lookup, onPair: { model.findMac(at: $0) }, onCancel: close)
                    .alert(model.addressAlert?.title ?? "",
                           isPresented: Binding(get: { model.addressAlert != nil }, set: { _ in }),
                           presenting: model.addressAlert) { _ in
                        Button("OK", role: .cancel) { model.dismissAddressAlert() }
                        Button("Try Again") { model.retryAddress() }
                            .keyboardShortcut(.defaultAction)
                    } message: { alert in
                        Text(alert.message)
                    }
            case .start(let mac), .couldNotStart(let mac):
                if model.isPairingAgain(with: mac) {
                    PairAgainView(mac: mac, device: model.device, isOnAccount: model.isOnAccount(mac.id),
                                  onContinue: { model.continuePairing() }, onCancel: close)
                } else {
                    PairStartView(mac: mac, device: model.device, onContinue: { model.continuePairing() },
                                  onCancel: close)
                }
            case .pin(let request), .failed(let request, _, _):
                PairPINView(request: request, failedAt: step?.failedAt, nameOnMacs: model.nameOnMacs,
                            device: model.device, onCancel: close)
            case .paired(let mac):
                PairedView(mac: mac, device: model.device, suggestsSignIn: model.macs.suggestsSignIn,
                           onConnect: { model.connectAfterPairing() }, onDone: close)
            case nil:
                Color(.panel)
            }
        }
        // Over the PIN, or over the first step when there was no PIN.
        .alert(model.pairingAlert?.title ?? "",
               isPresented: Binding(get: { model.pairingAlert != nil }, set: { _ in }),
               presenting: model.pairingAlert) { _ in
            Button("OK", role: .cancel, action: close)
            Button("Try Again") { model.retryPairing() }
                .keyboardShortcut(.defaultAction)
        } message: { alert in
            Text(alert.message)
        }
        .accountAlert(model, isOnTop: model.pairingStep != nil && model.addressAlert == nil
            && model.pairingAlert == nil)
        .onChange(of: model.pairingStep, initial: true) { _, step in
            if let step { shownStep = step }
        }
        // "Daylight Settings" leaves Pair for Settings.
        .environment(\.openURL, OpenURLAction { url in
            guard url == MacsScreen.settingsLink else { return .systemAction }
            close()
            openSettings()
            return .handled
        })
    }

    private func close() {
        model.closePairing()
    }
}

private extension PairingStep {
    /// When pairing failed, if it did: the PIN stops counting down then.
    var failedAt: Date? {
        if case .failed(_, _, let at) = self { at } else { nil }
    }
}
