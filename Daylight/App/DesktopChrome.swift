import Observation

/// What the desktop shows over the Mac's picture (section 4.4): the
/// toolbar, which hides a few seconds after its last use, the hint shown
/// when the desktop opens, the keyboard and the sheet over it.
@MainActor
@Observable
final class DesktopChrome {
    /// How long the toolbar stays after its last use.
    static let hideDelay: Duration = .seconds(4)

    private(set) var showsToolbar = true
    private(set) var showsDisplays = false
    /// "Drag with two fingers to scroll · Pinch to zoom", with the toolbar
    /// when the desktop opens.
    private(set) var showsHint = true
    /// Whether the system keyboard and its extra key row are up.
    private(set) var isTyping = false
    /// The key row's latched modifiers and fn, until the keyboard goes.
    private(set) var keyRow: KeyRow
    /// The sheet over the desktop. Set it to open one; `sheetShown()` once
    /// it is on screen, and `sheetClosed()` once it has gone.
    var sheet: DesktopSheet?
    /// Whether a sheet came on screen and hasn't gone. SwiftUI tells of a
    /// sheet going only if it had put it on screen, so one that closes
    /// before that, as when the session ends just as its button is tapped,
    /// has nothing to wait for.
    private var isSheetShown = false
    /// Whether a sheet is up, from opening until it has gone, so nothing
    /// else presents over the desktop meanwhile.
    var isSheetUp: Bool { sheet != nil || isSheetShown }
    /// Whether the toolbar stays rather than hiding, as it does while
    /// VoiceOver or Switch Control runs. The hint still goes.
    var holdsToolbar = false {
        didSet {
            if oldValue && !holdsToolbar { scheduleHide() }
        }
    }

    /// Hides the toolbar after the delay.
    @ObservationIgnored private(set) var hideTask: Task<Void, Never>?
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void

    init(sheet: DesktopSheet? = nil, isTyping: Bool = false, keyRow: KeyRow = KeyRow(),
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.sheet = sheet
        self.isTyping = isTyping
        self.keyRow = keyRow
        showsToolbar = !isTyping
        showsHint = !isTyping
        self.sleep = sleep
    }

    /// The desktop has opened: the toolbar and the hint show, then hide.
    func opened() {
        if !isTyping {
            showsToolbar = true
            showsHint = sheet == nil
        }
        scheduleHide()
    }

    /// The grabber brings the toolbar back, without the hint.
    func showToolbar() {
        guard !isTyping else { return }
        showsToolbar = true
        scheduleHide()
    }

    /// A toolbar button was used, so the toolbar stays a while longer.
    func used() {
        scheduleHide()
    }

    /// A menu attached to a disappearing toolbar must stay until dismissed.
    func openDisplays() {
        guard showsToolbar, !isSheetUp, !isTyping else { return }
        showsDisplays = true
        hideTask?.cancel()
    }

    func closeDisplays() {
        guard showsDisplays else { return }
        showsDisplays = false
        showsHint = false
        scheduleHide()
    }

    /// Opens a sheet, which takes the hint's place. The toolbar shows
    /// again once the sheet has gone.
    func open(_ sheet: DesktopSheet) {
        self.sheet = sheet
        showsHint = false
        hideTask?.cancel()
    }

    /// The sheet has come on screen.
    func sheetShown() {
        isSheetShown = true
    }

    /// The sheet has gone, by Done or by a swipe.
    func sheetClosed() {
        sheet = nil
        isSheetShown = false
        scheduleHide()
    }

    /// Keyboard in the toolbar: the keyboard comes up and the toolbar goes.
    func startTyping() {
        isTyping = true
        showsToolbar = false
        showsDisplays = false
        showsHint = false
        hideTask?.cancel()
    }

    /// The keyboard has gone: the toolbar comes back, then hides, and the
    /// key row lets go of its modifiers and fn.
    func stopTyping() {
        guard isTyping else { return }
        isTyping = false
        keyRow = KeyRow()
        showsToolbar = true
        scheduleHide()
    }

    /// ⌃, ⌥ or ⌘ in the key row.
    func toggle(_ modifier: KeyModifiers) {
        keyRow.toggle(modifier)
    }

    /// fn in the key row.
    func toggleFunctionKeys() {
        keyRow.toggleFunctionKeys()
    }

    /// What a key from the row, or Delete from the keyboard, sends.
    func press(_ key: MacKey) -> KeyboardInput {
        keyRow.press(key)
    }

    /// What the keyboard's typing sends.
    func type(_ text: String) -> KeyboardInput {
        keyRow.type(text)
    }

    /// The key row's latched modifiers, for a key on a keyboard joined to
    /// this device. They then let go.
    func takeLatched() -> KeyModifiers {
        // The row is drawn again only if something in it changes.
        keyRow.latched.isEmpty ? [] : keyRow.takeLatched()
    }

    /// The session has ended: the toolbar, the sheet and the keyboard
    /// close, so the alert that says why can show once the sheet has gone.
    func close() {
        hideTask?.cancel()
        sheet = nil
        isTyping = false
        keyRow = KeyRow()
        showsToolbar = false
        showsDisplays = false
        showsHint = false
    }

    /// The desktop has gone, and any sheet over it with it.
    func desktopGone() {
        close()
        isSheetShown = false
    }

    private func scheduleHide() {
        hideTask?.cancel()
        guard sheet == nil, !isTyping, !showsDisplays, showsToolbar else { return }
        hideTask = Task { [weak self, sleep] in
            do { try await sleep(Self.hideDelay) } catch { return }
            guard !Task.isCancelled, let self else { return }
            showsHint = false
            if !holdsToolbar { showsToolbar = false }
        }
    }
}

/// A sheet over the desktop.
enum DesktopSheet: String, Identifiable, Sendable {
    /// Clipboard & Files (Sharing).
    case sharing
    /// Touch Controls (Gestures).
    case controls

    var id: String { rawValue }
}
