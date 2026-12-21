import SwiftUI
import UIKit

/// Paste to Mac: the system's paste button, which reads the clipboard only
/// when it's tapped, without asking (A10), drawn as the board's pill: the
/// card's width, at least 44 points tall, white on the button colour. The
/// system draws its label, "Paste", and greys it out while the clipboard
/// has no text. SwiftUI's PasteButton keeps a smaller size of its own.
struct PasteToMacButton: UIViewRepresentable {
    let paste: @MainActor (String) -> Void

    func makeCoordinator() -> PasteTarget {
        PasteTarget(paste: paste)
    }

    func makeUIView(context: Context) -> UIPasteControl {
        let configuration = UIPasteControl.Configuration()
        configuration.displayMode = .iconAndLabel
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = UIColor(resource: .button)
        configuration.baseForegroundColor = .white
        let control = UIPasteControl(configuration: configuration)
        control.target = context.coordinator
        return control
    }

    func updateUIView(_ control: UIPasteControl, context: Context) {
        context.coordinator.paste = paste
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView control: UIPasteControl, context: Context) -> CGSize? {
        let fitting = control.intrinsicContentSize
        let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? fitting.width
        return CGSize(width: max(offered, fitting.width), height: max(44, fitting.height))
    }
}

/// Takes the text the paste button gives and passes it on.
final class PasteTarget: NSObject, UIPasteConfigurationSupporting {
    var pasteConfiguration: UIPasteConfiguration? = UIPasteConfiguration(forAccepting: NSString.self)
    var paste: @MainActor (String) -> Void

    init(paste: @escaping @MainActor (String) -> Void) {
        self.paste = paste
    }

    func paste(itemProviders: [NSItemProvider]) {
        guard let provider = itemProviders.first(where: { $0.canLoadObject(ofClass: String.self) }) else { return }
        let paste = self.paste
        _ = provider.loadObject(ofClass: String.self) { text, _ in
            guard let text else { return }
            Task { @MainActor in paste(text) }
        }
    }
}
