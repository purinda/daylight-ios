import Foundation
import GameStreamCore

/// One thing for the streaming library to send.
enum InputEvent: Equatable, Sendable {
    case move(right: Int16, down: Int16)
    case place(column: Int16, row: Int16, width: Int16, height: Int16)
    case button(DesktopInput.Button, pressed: Bool)
    case scroll(up: Int16)
    case scrollAcross(right: Int16)
    case key(HostKey, pressed: Bool, DesktopInput.Modifiers)
    case text(String)

    enum Outcome: Sendable {
        case taken
        /// It has as much waiting as it takes. It may take this later.
        case full
        /// It isn't connected, and won't take anything.
        case closed
    }

    /// Has the library send it.
    func send() -> Outcome {
        let code: Int32 = switch self {
        case .move(let right, let down): LiSendMouseMoveEvent(right, down)
        case .place(let column, let row, let width, let height): LiSendMousePositionEvent(column, row, width, height)
        case .button(let button, let pressed):
            LiSendMouseButtonEvent(CChar(pressed ? BUTTON_ACTION_PRESS : BUTTON_ACTION_RELEASE), button.rawValue)
        case .scroll(let up): LiSendHighResScrollEvent(up)
        case .scrollAcross(let right): LiSendHighResHScrollEvent(right)
        case .key(let key, let pressed, let modifiers):
            // The high bit says that the code is for a US keyboard.
            LiSendKeyboardEvent(Int16(key.code) | Int16.min, CChar(pressed ? KEY_ACTION_DOWN : KEY_ACTION_UP),
                                CChar(modifiers.rawValue) | (key.isExtended ? CChar(MODIFIER_EXTENDED) : 0))
        case .text(let text):
            Array(text.utf8).withUnsafeBytes {
                LiSendUtf8TextEvent($0.bindMemory(to: CChar.self).baseAddress, UInt32($0.count))
            }
        }
        return switch code {
        case 0: .taken
        case 2: .full // LBQ_BOUND_EXCEEDED
        default: .closed
        }
    }
}

/// Sends what a person does, in order and off the caller's thread.
///
/// It knows which keys and buttons it holds down on the computer, and lets
/// go of each. A release that the library has no room for is tried again
/// before anything after it, and so is a character of text.
final class InputSender: @unchecked Sendable {
    /// Who holds a key down: the person, on a keyboard joined to this
    /// device, or one chord.
    private enum Holder: Equatable { case person, chord(Int) }

    private enum Step {
        /// Sent once, or not at all.
        case once(InputEvent)
        case press(HostKey, Holder, DesktopInput.Modifiers)
        case release(HostKey, Holder, DesktopInput.Modifiers)
        case pressButton(DesktopInput.Button)
        case releaseButton(DesktopInput.Button)
        case type(InputEvent)
        /// Lets the library send what it has, in the middle of text.
        case rest
    }

    /// How much may wait here before moves and scrolls are dropped.
    private static let limit = 256
    /// How long letting go of everything may take in all.
    private static let closing: DispatchTimeInterval = .milliseconds(150)

    private let sendEvent: @Sendable (InputEvent) -> InputEvent.Outcome
    // The rest belongs to `queue`.
    private let queue = DispatchQueue(label: "org.nerdstorm.daylight.ios.input", qos: .userInteractive)
    private var isOpen = false
    private var waiting: [Step] = []
    private var isResting = false
    private var retryDelay = 2
    private var chords = 0
    /// In the order they went down.
    private var keys: [(key: HostKey, holder: Holder)] = []
    private var buttons: [DesktopInput.Button] = []

    init(send: @escaping @Sendable (InputEvent) -> InputEvent.Outcome) {
        sendEvent = send
    }

    /// Sends from now on. Anything before this is dropped.
    func open() {
        queue.async { self.isOpen = true }
    }

    func send(_ input: DesktopInput) {
        queue.async { [self] in
            guard isOpen else { return }
            add(input)
            if !isResting { goOn() }
        }
    }

    /// Drops what waits, lets go of everything held, and sends nothing
    /// more. Without a connection there is nobody to let go for.
    func close(isConnected: Bool) async {
        await withCheckedContinuation { done in
            queue.async { [self] in
                isOpen = false
                // A letter of text whose key is still down.
                var typed: InputEvent?
                if case .type(let event)? = waiting.first, case .key(_, false, _) = event { typed = event }
                waiting = []
                if isConnected { letGo(typed) }
                (keys, buttons) = ([], [])
                done.resume()
            }
        }
    }

    private func letGo(_ typed: InputEvent?) {
        let deadline = DispatchTime.now() + Self.closing
        func send(_ event: InputEvent) {
            while sendEvent(event) == .full, .now() < deadline { usleep(5000) }
        }
        if let typed { send(typed) }
        for button in buttons.reversed() { send(.button(button, pressed: false)) }
        while let last = keys.popLast() { send(.key(last.key, pressed: false, held)) }
    }

    /// The modifiers held down on the computer.
    private var held: DesktopInput.Modifiers {
        keys.reduce(into: []) { $0.formUnion($1.key.modifier) }
    }

    private func add(_ input: DesktopInput) {
        switch input {
        case .move(let right, let down): addOnce(.move(right: right, down: down))
        case .place(let column, let row, let width, let height):
            addOnce(.place(column: column, row: row, width: width, height: height))
        case .scroll(let up, let right):
            if up != 0 { addOnce(.scroll(up: up)) }
            if right != 0 { addOnce(.scrollAcross(right: right)) }
        case .button(let button, let pressed): waiting.append(pressed ? .pressButton(button) : .releaseButton(button))
        case .key(let usage, let pressed, let modifiers):
            guard let key = HostKey(usage: usage) else { return }
            waiting.append(pressed ? .press(key, .person, modifiers) : .release(key, .person, modifiers))
        case .press(let usage, let modifiers):
            if let key = HostKey(usage: usage) { addChord(key, modifiers) }
        case .shortcut(let character, let modifiers):
            guard let (key, shift) = HostKey.typing(character) else { return }
            // Ctrl with a capital C is still Ctrl-C.
            addChord(key, shift && !character.isLetter ? modifiers.union(.shift) : modifiers)
        case .text(let text): addText(text)
        }
    }

    private func addOnce(_ event: InputEvent) {
        if waiting.count < Self.limit { waiting.append(.once(event)) }
    }

    private func addChord(_ key: HostKey, _ modifiers: DesktopInput.Modifiers) {
        chords += 1
        let all = HostKey.modifiers.filter { modifiers.contains($0.flag) }.map(\.key) + [key]
        waiting += all.map { .press($0, .chord(chords), []) }
        waiting += all.reversed().map { .release($0, .chord(chords), []) }
    }

    /// Types what a US keyboard has as its keys, since on Linux Sunshine
    /// types other text through a shortcut that some apps don't take.
    private func addText(_ text: String) {
        guard !text.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else { return }
        var others = ""
        func addOthers() {
            if !others.isEmpty { waiting += [.type(.text(others)), .rest] }
            others = ""
        }
        for character in text {
            guard let (key, shift) = HostKey.typing(character) else {
                others.append(character)
                continue
            }
            addOthers()
            let modifiers: DesktopInput.Modifiers = shift ? .shift : []
            waiting += [.type(.key(key, pressed: true, modifiers)), .type(.key(key, pressed: false, modifiers)), .rest]
        }
        addOthers()
    }

    /// Does what waits, as far as the library has room.
    private func goOn() {
        isResting = false
        var done = 0
        defer { waiting.removeFirst(done) }
        while done < waiting.count {
            let step = waiting[done]
            if case .rest = step {
                done += 1
                // Nothing is left to wait for after the last.
                guard done < waiting.count else { return }
                return rest(2)
            }
            guard perform(step) else {
                rest(retryDelay)
                retryDelay = min(retryDelay * 2, 64)
                return
            }
            retryDelay = 2
            done += 1
        }
    }

    private func rest(_ milliseconds: Int) {
        isResting = true
        queue.asyncAfter(deadline: .now() + .milliseconds(milliseconds)) { [weak self] in self?.goOn() }
    }

    /// False if it has to be done later.
    private func perform(_ step: Step) -> Bool {
        switch step {
        case .rest: break
        case .once(let event): _ = sendEvent(event)
        case .type(let event): return sendEvent(event) != .full
        case .pressButton(let button):
            guard !buttons.contains(button) else { break }
            if sendEvent(.button(button, pressed: true)) == .taken { buttons.append(button) }
        case .releaseButton(let button):
            guard buttons.contains(button) else { break }
            if sendEvent(.button(button, pressed: false)) == .full { return false }
            buttons.removeAll { $0 == button }
        case .press(let key, let holder, let modifiers):
            // It may be down already, and then it stays whoever's it was.
            guard !keys.contains(where: { $0.key == key }), !isBroken(holder) else { break }
            keys.append((key, holder))
            if sendEvent(.key(key, pressed: true, held.union(modifiers))) != .taken {
                keys.removeLast()
                if case .chord(let chord) = holder { brokenChord = chord }
            }
        case .release(let key, let holder, let modifiers):
            guard let index = keys.lastIndex(where: { $0.key == key && $0.holder == holder }) else { break }
            let entry = keys.remove(at: index)
            if sendEvent(.key(key, pressed: false, held.union(modifiers))) == .full {
                keys.insert(entry, at: index)
                return false
            }
        }
        return true
    }

    /// The last chord that had a key refused. The rest of it isn't pressed,
    /// or it would type a letter where a shortcut was meant.
    private var brokenChord: Int?
    private func isBroken(_ holder: Holder) -> Bool {
        if case .chord(let chord) = holder { chord == brokenChord } else { false }
    }
}
