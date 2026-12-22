import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// The views that read a keyboard joined to this device, and the desktop
/// screen with them: made-up presses go in, and what reaches the Mac comes
/// out.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct HardwareKeyboardTests {
    /// Which of the two views reads the keys: the one for when no keyboard
    /// is on screen, or the on-screen keyboard's.
    enum Reader: CaseIterable { case alone, withOnScreenKeyboard }

    /// What the views passed on, in order.
    private final class Sent {
        var inputs: [KeyboardInput] = []
        var typed: [String] = []
        var deletes = 0
    }

    /// The view that `KeyReadingView` lies in, which is given whatever that
    /// passes on.
    private final class Above: UIView {
        var presses: [String: Set<UIPress>] = [:]

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            self.presses["began"] = presses
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            self.presses["ended"] = presses
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            self.presses["cancelled"] = presses
        }
    }

    private static let a = UIKeyboardHIDUsage.keyboardA
    private static let c = UIKeyboardHIDUsage.keyboardC
    private static let shift = UIKeyboardHIDUsage.keyboardLeftShift
    private static let command = UIKeyboardHIDUsage.keyboardLeftGUI

    private let sent = Sent()

    private func down(_ usage: UIKeyboardHIDUsage, _ modifiers: KeyModifiers = []) -> KeyboardInput {
        .hardwareKey(usage: usage.rawValue, pressed: true, modifiers: modifiers)
    }

    private func up(_ usage: UIKeyboardHIDUsage, _ modifiers: KeyModifiers = []) -> KeyboardInput {
        .hardwareKey(usage: usage.rawValue, pressed: false, modifiers: modifiers)
    }

    /// One of the views in a window, reading keys for a desktop in front.
    private func view(_ reader: Reader) async throws -> (UIWindow, Above, KeyReadingView) {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.isHidden = false
        let keys = DesktopKeys()
        keys.send = { [sent] in sent.inputs.append($0) }
        keys.isInFront = true
        let above = Above(frame: window.bounds)
        window.addSubview(above)
        let view: KeyReadingView
        switch reader {
        case .alone:
            view = KeyReadingView()
        case .withOnScreenKeyboard:
            let input = KeyInputView(row: AnyView(EmptyView()))
            input.typed = { [sent] in sent.typed.append($0) }
            input.deleted = { [sent] in sent.deletes += 1 }
            view = input
        }
        view.keys = keys
        view.wantsKeyboard = true
        above.addSubview(view)
        try await until { view.isFirstResponder }
        return (window, above, view)
    }

    // MARK: The views

    /// A key that went on up from the view would reach iOS's text input,
    /// which types it with `insertText`.
    @Test(arguments: Reader.allCases)
    func aKeyIsSentOnceAndGoesNoFurther(_ reader: Reader) async throws {
        let (window, above, view) = try await view(reader)
        defer { window.isHidden = true }
        for usage in [Self.a, .keyboardReturnOrEnter, .keyboardDeleteOrBackspace, .keyboardTab] {
            sent.inputs = []
            view.pressesBegan([StandInPress(usage)], with: nil)
            #expect(sent.inputs == [down(usage)])
            view.pressesEnded([StandInPress(usage)], with: nil)
            #expect(sent.inputs == [down(usage), up(usage)])
        }
        #expect(above.presses.isEmpty)
        #expect(sent.typed.isEmpty && sent.deletes == 0)
    }

    @Test(arguments: Reader.allCases)
    func aCancelledPressIsARelease(_ reader: Reader) async throws {
        let (window, above, view) = try await view(reader)
        defer { window.isHidden = true }
        view.pressesBegan([StandInPress(Self.a)], with: nil)
        view.pressesCancelled([StandInPress(Self.a)], with: nil)
        #expect(sent.inputs == [down(Self.a), up(Self.a)])
        #expect(above.presses.isEmpty)
    }

    /// iOS can report a second press beside a key's, which has no key.
    @Test(arguments: Reader.allCases)
    func aPressThatIsNotAKeyIsLeftToTheSystem(_ reader: Reader) async throws {
        let (window, above, view) = try await view(reader)
        defer { window.isHidden = true }
        let button = StandInPress(nil)
        view.pressesBegan([button, StandInPress(Self.a)], with: nil)
        view.pressesEnded([button, StandInPress(Self.a)], with: nil)
        view.pressesCancelled([button], with: nil)
        #expect(above.presses == ["began": [button], "ended": [button], "cancelled": [button]])
        #expect(sent.inputs == [down(Self.a), up(Self.a)])
    }

    @Test func keysPressedAtOnceAreSentInTheOrderTheyWentDown() async throws {
        let (window, _, view) = try await view(.alone)
        defer { window.isHidden = true }
        view.pressesBegan([StandInPress(Self.c, .command, time: 2), StandInPress(Self.command, .command, time: 1)],
                          with: nil)
        #expect(sent.inputs == [down(Self.command, .command), down(Self.c, .command)])
    }

    @Test(arguments: Reader.allCases)
    func aViewThatLosesTheKeyboardLetsGo(_ reader: Reader) async throws {
        let (window, _, view) = try await view(reader)
        defer { window.isHidden = true }
        view.pressesBegan([StandInPress(Self.a)], with: nil)
        #expect(view.resignFirstResponder())
        #expect(sent.inputs == [down(Self.a), up(Self.a)])
        // The key comes up after that.
        view.pressesEnded([StandInPress(Self.a)], with: nil)
        #expect(sent.inputs.count == 2)
    }

    @Test func readsOnlyTheModifiersAMacKeyboardHas() {
        #expect(KeyModifiers([.shift, .control, .alternate, .command]) == [.shift, .control, .option, .command])
        #expect(KeyModifiers([.alphaShift, .numericPad]) == [])
        #expect(KeyModifiers(UIKeyModifierFlags.alternate) == .option)
    }

    // MARK: The desktop screen

    /// The view that the keys go to on the desktop screen, once it has them.
    private func reader<Kind: KeyReadingView>(_ kind: Kind.Type, in window: UIWindow) async throws -> Kind {
        try await until { window.first(kind)?.isFirstResponder == true }
        return try #require(window.first(kind))
    }

    @Test func aKeyReachesTheMacWithNoKeyboardOnScreen() async throws {
        let (window, _, chrome, session) = try await desktop()
        defer { window.isHidden = true }
        let view = try await reader(KeyReadingView.self, in: window)
        #expect(session.inputs.isEmpty)
        view.pressesBegan([StandInPress(Self.a)], with: nil)
        view.pressesEnded([StandInPress(Self.a)], with: nil)
        #expect(session.inputs == [down(Self.a), up(Self.a)])
        #expect(!chrome.isTyping && chrome.showsToolbar)
    }

    @Test func theKeysGoToTheOnScreenKeyboardWhileItIsUp() async throws {
        let (window, _, chrome, session) = try await desktop()
        defer { window.isHidden = true }
        let alone = try await reader(KeyReadingView.self, in: window)
        chrome.startTyping()
        let input = try await reader(KeyInputView.self, in: window)
        #expect(!alone.isFirstResponder)
        input.pressesBegan([StandInPress(Self.a)], with: nil)
        input.pressesEnded([StandInPress(Self.a)], with: nil)
        #expect(session.inputs == [down(Self.a), up(Self.a)])
        // And back again when it goes.
        chrome.stopTyping()
        _ = try await reader(KeyReadingView.self, in: window)
        #expect(!chrome.isTyping)
        #expect(session.inputs.count == 2)
    }

    @Test func aModifierLatchedInTheKeyRowGoesWithTheNextKeyOnly() async throws {
        let (window, _, chrome, session) = try await desktop()
        defer { window.isHidden = true }
        chrome.startTyping()
        let view = try await reader(KeyInputView.self, in: window)
        chrome.toggle(.command)
        // Shift doesn't use it up: Command-Shift-C.
        view.pressesBegan([StandInPress(Self.shift, .shift)], with: nil)
        #expect(chrome.keyRow.latched == .command)
        view.pressesBegan([StandInPress(Self.c, .shift)], with: nil)
        #expect(chrome.keyRow.latched == [])
        view.pressesEnded([StandInPress(Self.c, .shift)], with: nil)
        view.pressesEnded([StandInPress(Self.shift)], with: nil)
        view.pressesBegan([StandInPress(Self.c)], with: nil)
        view.pressesEnded([StandInPress(Self.c)], with: nil)
        #expect(session.inputs == [
            down(Self.shift, .shift), down(Self.c, [.command, .shift]), up(Self.c, [.command, .shift]),
            up(Self.shift), down(Self.c), up(Self.c)
        ])
    }

    @Test func theOnScreenKeyboardTypesWithNoHardwareModifierDown() async throws {
        let (window, _, chrome, session) = try await desktop()
        defer { window.isHidden = true }
        chrome.startTyping()
        let view = try await reader(KeyInputView.self, in: window)
        view.pressesBegan([StandInPress(Self.command, .command)], with: nil)
        view.insertText("hello")
        view.deleteBackward()
        view.pressesEnded([StandInPress(Self.command)], with: nil)
        let command = down(Self.command, .command), noCommand = up(Self.command)
        #expect(session.inputs == [command, noCommand, .text("hello"), command, noCommand, .key(.delete, []), command,
                                   noCommand])
    }

    /// The Mac adds the modifiers of the keys it holds to a click.
    @Test func aModifierKeyIsDownOnTheMacBeforeAClick() async throws {
        let (window, _, _, session) = try await desktop()
        defer { window.isHidden = true }
        let view = try await reader(KeyReadingView.self, in: window)
        try await until { window.touchSurface?.pointing?.pointer?.viewport.frame != nil }
        let surface = try #require(window.touchSurface)
        view.pressesBegan([StandInPress(Self.shift, .shift)], with: nil)
        #expect(session.inputs == [down(Self.shift, .shift)] && session.pointerInputs.isEmpty)
        let finger = StandInTouch(at: CGPoint(x: 300, y: 250), time: 3)
        surface.touchesBegan([finger], with: nil)
        surface.touchesEnded([finger.moved(to: CGPoint(x: 300, y: 250), time: 3.1)], with: nil)
        #expect(session.pointerInputs.suffix(2) == [.button(.primary, pressed: true), .button(.primary, pressed: false)])
        // Still down: the click didn't let go of it.
        #expect(session.inputs.count == 1)
        view.pressesEnded([StandInPress(Self.shift)], with: nil)
        #expect(session.inputs == [down(Self.shift, .shift), up(Self.shift)])
    }

    @Test func aSheetReleasesTheKeysAndTakesTheKeyboardUntilItGoes() async throws {
        let (window, _, chrome, session) = try await desktop()
        defer { window.isHidden = true }
        let view = try await reader(KeyReadingView.self, in: window)
        view.pressesBegan([StandInPress(Self.command, .command)], with: nil)
        view.pressesBegan([StandInPress(Self.c, .command)], with: nil)
        chrome.open(.controls)
        try await until { !view.isFirstResponder }
        #expect(session.inputs == [down(Self.command, .command), down(Self.c, .command), up(Self.c, .command),
                                   up(Self.command)])
        // They are typed over the sheet, as into a text field of its own.
        view.pressesEnded([StandInPress(Self.c, .command)], with: nil)
        view.pressesBegan([StandInPress(Self.a, .command)], with: nil)
        view.pressesEnded([StandInPress(Self.a, .command)], with: nil)
        #expect(session.inputs.count == 4)

        // Once it's up. The keys come back only when it has gone.
        try await until { window.rootViewController?.presentedViewController?.isBeingPresented == false }
        chrome.sheet = nil
        try await until { !chrome.isSheetUp }
        _ = try await reader(KeyReadingView.self, in: window)
        view.pressesBegan([StandInPress(Self.a)], with: nil)
        #expect(session.inputs.suffix(1) == [down(Self.a)])
    }

    /// It closed before the screen was drawn again, so there was never a
    /// sheet to see go.
    @Test func theKeysComeBackAfterASheetThatNeverCameOnScreen() async throws {
        let (window, _, chrome, session) = try await desktop()
        defer { window.isHidden = true }
        let view = try await reader(KeyReadingView.self, in: window)
        chrome.open(.sharing)
        chrome.sheet = nil
        try await until { !chrome.isSheetUp && view.isFirstResponder }
        view.pressesBegan([StandInPress(Self.a)], with: nil)
        #expect(session.inputs == [down(Self.a)])
    }

    @Test(arguments: Reader.allCases)
    func anAlertReleasesTheKeysAndTakesTheKeyboardUntilItIsAnswered(_ kind: Reader) async throws {
        let (window, harness, chrome, session) = try await desktop()
        defer { window.isHidden = true }
        if kind == .withOnScreenKeyboard { chrome.startTyping() }
        let view: KeyReadingView
        switch kind {
        case .alone: view = try await reader(KeyReadingView.self, in: window)
        case .withOnScreenKeyboard: view = try await reader(KeyInputView.self, in: window)
        }
        view.pressesBegan([StandInPress(Self.a)], with: nil)
        harness.account.signInResult = .failure(.failed)
        await harness.model.signIn()
        let alert = try #require(harness.model.accountAlert)
        try await until { window.rootViewController?.presentedViewController is UIAlertController }
        try await until { session.inputs.count == 2 }
        #expect(session.inputs == [down(Self.a), up(Self.a)])
        view.pressesBegan([StandInPress(Self.c)], with: nil)
        view.pressesEnded([StandInPress(Self.c)], with: nil)
        #expect(session.inputs.count == 2)

        // OK.
        harness.model.dismissAccountAlert(alert)
        try await until { window.rootViewController?.presentedViewController == nil }
        let readers = [window.first(KeyReadingView.self), window.first(KeyInputView.self)]
            .compactMap { $0 as KeyReadingView? }
        try await until { readers.contains { $0.isFirstResponder } }
        let reading = readers.first { $0.isFirstResponder }
        let after = try #require(reading)
        after.pressesBegan([StandInPress(Self.c)], with: nil)
        #expect(session.inputs.suffix(1) == [down(Self.c)])
    }

    @Test(arguments: [ScenePhase.inactive, .background])
    func theAppLeavingTheFrontReleasesTheKeys(_ gone: ScenePhase) async throws {
        let phase = StandInPhase()
        let (window, _, _, session) = try await desktop(phase: phase)
        defer { window.isHidden = true }
        let view = try await reader(KeyReadingView.self, in: window)
        // Command-Tab: iOS takes the Tab, and Command never comes up here.
        view.pressesBegan([StandInPress(Self.command, .command)], with: nil)
        phase.phase = gone
        try await until { session.inputs.count == 2 }
        #expect(session.inputs == [down(Self.command, .command), up(Self.command)])
        phase.phase = .active
        _ = try await reader(KeyReadingView.self, in: window)
        view.pressesBegan([StandInPress(Self.a)], with: nil)
        #expect(session.inputs.suffix(1) == [down(Self.a)])
    }

    /// The Mac lets go of everything held when a session ends, however it
    /// does. Here, nothing of it is kept for the next desktop.
    @Test func nothingIsHeldOnceTheSessionEnds() async throws {
        let (window, _, _, session) = try await desktop()
        defer { window.isHidden = true }
        let view = try await reader(KeyReadingView.self, in: window)
        view.pressesBegan([StandInPress(Self.a)], with: nil)
        let keys = try #require(view.keys)
        session.end(.endedByHost)
        try await until { !view.isFirstResponder }
        #expect(!keys.isInFront && keys.held == HardwareKeys())
        view.pressesBegan([StandInPress(Self.c)], with: nil)
        #expect(keys.held == HardwareKeys())
    }

    @Test func nothingIsHeldOnceTheScreenGoes() async throws {
        let (window, _, _, session) = try await desktop()
        defer { window.isHidden = true }
        let view = try await reader(KeyReadingView.self, in: window)
        view.pressesBegan([StandInPress(Self.a)], with: nil)
        let screen = try #require(window.rootViewController as? UIHostingController<AnyView>)
        screen.rootView = AnyView(Color.black)
        try await until { session.inputs.count == 2 }
        #expect(session.inputs == [down(Self.a), up(Self.a)])
    }
}
