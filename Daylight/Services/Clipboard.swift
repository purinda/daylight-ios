import UIKit
import UniformTypeIdentifiers

/// This device's clipboard, as text copied on the Mac reaches it (A10).
@MainActor
protocol ClipboardWriter: AnyObject {
    /// Puts `text` on the clipboard for this device only, so Universal
    /// Clipboard doesn't pass it on to other devices, the Mac included.
    func write(_ text: String)
}

/// The system clipboard. It only ever writes: reading it would ask
/// permission to paste.
@MainActor
final class SystemClipboard: ClipboardWriter {
    private let pasteboard: UIPasteboard

    init(_ pasteboard: UIPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    func write(_ text: String) {
        pasteboard.setItems([[UTType.utf8PlainText.identifier: text]], options: [.localOnly: true])
    }
}
