/// Puts text copied on the Mac on this device's clipboard as it arrives
/// (A10). It never reads the clipboard, which would ask permission to
/// paste. Instead it remembers what it last wrote, while the app runs, and
/// writes only text that differs, so the same text arriving again, in this
/// session or a later one, doesn't replace what was copied here since.
@MainActor
final class MacClipboard {
    private let writer: any ClipboardWriter
    private var lastWritten: String?

    init(writer: any ClipboardWriter) {
        self.writer = writer
    }

    /// Text copied on the Mac has arrived.
    func receive(_ text: String) {
        guard text != lastWritten else { return }
        writer.write(text)
        lastWritten = text
    }
}
