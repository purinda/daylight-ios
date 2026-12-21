import SwiftUI

extension View {
    /// Says why signing in or deleting the account didn't work, over this
    /// screen. Sign in with Apple is in Settings and on Macs, so each shows
    /// it while it's `isOnTop`: only the screen on top can show an alert.
    func accountAlert(_ model: AppModel, isOnTop: Bool = true) -> some View {
        alert(model.accountAlert?.title ?? "",
              isPresented: Binding(get: { isOnTop && model.accountAlert != nil }, set: { _ in }),
              presenting: model.accountAlert) { _ in
            Button("OK", role: .cancel) { model.dismissAccountAlert() }
        } message: { alert in
            Text(alert.message)
        }
    }
}
