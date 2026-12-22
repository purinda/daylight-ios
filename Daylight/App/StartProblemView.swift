import SwiftUI

/// What shows in place of Macs while Daylight can't start: why, and Try
/// Again, or Start Again if the pairing record is damaged (section 4.8).
struct StartProblemView: View {
    let start: AppStart
    let problem: StartProblem
    var device: DeviceKind = .current

    var body: some View {
        let message = StartMessage(problem: problem, device: device)
        VStack(spacing: 0) {
            AppHeader()
            ScrollView {
                MessageCard(title: Text(message.title)) {
                    SymbolIcon(problem == .notUnlocked ? "lock" : "exclamationmark.triangle", size: 34, box: 44,
                               weight: .light)
                } message: {
                    ForEach(message.paragraphs, id: \.self) { Text($0) }
                } actions: {
                    action
                        .padding(.top, 6)
                }
                .padding(.horizontal, 16)
                .padding(.top, 22)
                .frame(maxWidth: Layout.readableWidth)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
        }
        .background(Color(.panel))
        .alert(asks.title, isPresented: shows(.asks)) {
            Button("Cancel", role: .cancel) { start.dismissStartAgain() }
            Button("Start Again", role: .destructive) { start.startAgain() }
        } message: {
            Text(asks.message)
        }
        .alert(failed.title, isPresented: shows(.failed)) {
            Button("OK", role: .cancel) { start.dismissStartAgain() }
            Button("Try Again") { start.startAgain() }
                .keyboardShortcut(.defaultAction)
        } message: {
            Text(failed.message)
        }
    }

    @ViewBuilder
    private var action: some View {
        switch problem {
        case .notUnlocked, .refused, .cannotMakeKey:
            Button("Try Again") { start.start() }
                .buttonStyle(.pill(padding: 28))
        case .damaged:
            // It doesn't stand out, since it gives up every pairing.
            Button("Start Again…") { start.askToStartAgain() }
                .buttonStyle(.pill(.regular, .secondary, padding: 28))
        }
    }

    private var asks: StartAgainAlert { StartAgainAlert(step: .asks, device: device) }
    private var failed: StartAgainAlert { StartAgainAlert(step: .failed, device: device) }

    private func shows(_ step: StartAgainAlert.Step) -> Binding<Bool> {
        Binding(get: { start.startAgainStep == step }, set: { _ in })
    }
}
