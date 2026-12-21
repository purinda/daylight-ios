import SwiftUI
import UIKit

/// Brings up this device's keyboard while the desktop is typing, with the
/// key row above it, and passes on what it types (section 4.4).
struct DesktopKeyboard<Row: View>: UIViewRepresentable {
    let isTyping: Bool
    let row: Row
    let type: (String) -> Void
    let deleteBackward: () -> Void
    /// The keyboard went away other than by `isTyping` turning off, as when
    /// iOS hides it.
    let keyboardGone: () -> Void

    func makeUIView(context: Context) -> KeyInputView {
        KeyInputView(row: AnyView(row))
    }

    func updateUIView(_ view: KeyInputView, context: Context) {
        view.typed = type
        view.deleted = deleteBackward
        view.keyboardGone = keyboardGone
        view.row = AnyView(row)
        view.wantsKeyboard = isTyping
    }

    static func dismantleUIView(_ view: KeyInputView, coordinator: ()) {
        view.wantsKeyboard = false
    }
}

/// An invisible view that takes the keyboard's typing while it is first
/// responder, with the key row as the keyboard's accessory, matching the
/// keyboard in either appearance.
final class KeyInputView: UIView, UIKeyInput {
    var typed: (String) -> Void = { _ in }
    var deleted: () -> Void = {}
    var keyboardGone: () -> Void = {}
    var row: AnyView {
        get { rowHost.rootView }
        set { rowHost.rootView = newValue }
    }
    /// Whether the keyboard should be up.
    var wantsKeyboard = false {
        didSet { updateFirstResponder() }
    }

    private let rowHost: UIHostingController<AnyView>
    private let accessory: UIInputView

    init(row: AnyView) {
        rowHost = UIHostingController(rootView: row)
        rowHost.sizingOptions = .intrinsicContentSize
        rowHost.view.backgroundColor = .clear
        accessory = UIInputView(frame: CGRect(x: 0, y: 0, width: 0, height: 48), inputViewStyle: .keyboard)
        accessory.allowsSelfSizing = true
        super.init(frame: .zero)
        isAccessibilityElement = false

        let hosted = rowHost.view!
        hosted.translatesAutoresizingMaskIntoConstraints = false
        accessory.addSubview(hosted)
        NSLayoutConstraint.activate([
            hosted.leadingAnchor.constraint(equalTo: accessory.leadingAnchor),
            hosted.trailingAnchor.constraint(equalTo: accessory.trailingAnchor),
            hosted.topAnchor.constraint(equalTo: accessory.topAnchor),
            hosted.bottomAnchor.constraint(equalTo: accessory.bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyInputView is made in code")
    }

    override var canBecomeFirstResponder: Bool { true }
    override var inputAccessoryView: UIView? { accessory }

    // The keyboard types for a Mac, so iOS leaves the text as typed.
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var autocorrectionType: UITextAutocorrectionType = .no
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var smartInsertDeleteType: UITextSmartInsertDeleteType = .no
    var inlinePredictionType: UITextInlinePredictionType = .no

    /// Always, so Delete reaches the Mac.
    var hasText: Bool { true }

    func insertText(_ text: String) {
        typed(text)
    }

    func deleteBackward() {
        deleted()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned, wantsKeyboard { reportKeyboardGone() }
        return resigned
    }

    private func updateFirstResponder() {
        guard window != nil else { return }
        if wantsKeyboard, !isFirstResponder {
            if !becomeFirstResponder() { reportKeyboardGone() }
        } else if !wantsKeyboard, isFirstResponder {
            _ = resignFirstResponder()
        }
    }

    /// After the update under way, which can't change what it shows.
    private func reportKeyboardGone() {
        Task { @MainActor [weak self] in
            self?.keyboardGone()
        }
    }
}
