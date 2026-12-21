/// A clipboard that keeps what's written to it, for previews and tests. It
/// never touches the system clipboard.
@MainActor
final class FakeClipboard: ClipboardWriter {
    /// Each text written, in order.
    private(set) var written: [String] = []
    /// What's on the clipboard: the text last written, or copied here.
    private(set) var contents: String?

    func write(_ text: String) {
        written.append(text)
        contents = text
    }

    /// Copies `text` on this device, as the person would in another app.
    func copyOnThisDevice(_ text: String) {
        contents = text
    }
}
