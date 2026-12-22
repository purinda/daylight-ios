import SwiftUI

extension View {
    /// Says what the model has to tell about the account, over this screen
    /// while it's `isOnTop`. The screens that can be on top each show it,
    /// since only the one on top can show an alert.
    func accountAlert(_ model: AppModel, isOnTop: Bool) -> some View {
        modifier(AccountAlertModifier(model: model, isOnTop: isOnTop))
    }
}

/// An alert doesn't change once it's on screen. If there's something newer to
/// tell by then, as when a check finds the account gone under the alert that
/// says nobody knows, that shows once the first alert is answered.
private struct AccountAlertModifier: ViewModifier {
    let model: AppModel
    let isOnTop: Bool
    /// What the alert on screen says.
    @State private var shown: AccountAlert?

    /// What there is to tell here.
    private var current: AccountAlert? { isOnTop ? model.accountAlert : nil }

    func body(content: Content) -> some View {
        content
            .alert(shown?.title ?? "",
                   isPresented: Binding(get: { shown != nil }, set: { if !$0 { shown = nil } }),
                   presenting: shown) { alert in
                Button("OK", role: .cancel) { model.dismissAccountAlert(alert) }
            } message: { alert in
                Text(alert.message)
            }
            .onChange(of: current, initial: true) { _, current in
                if shown == nil || current == nil { shown = current }
            }
            .onChange(of: shown) { _, shown in
                if shown == nil { self.shown = current }
            }
    }
}
