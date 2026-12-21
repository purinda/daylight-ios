/// A clipboard that keeps what's written to it, for previews and tests. It
/// never touches the system clipboard.
@MainActor
final class FakeClipboard: ClipboardWriter {
    /// Each text written, in order.
    private(set) var written: [String] = []

    func write(_ text: String) {
        written.append(text)
    }
}
