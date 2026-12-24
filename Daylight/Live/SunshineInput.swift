import GameStream

/// Turns what one desktop's pointer and keyboards send into what a computer
/// running Sunshine takes, and keeps what is too small to send for the
/// next.
struct SunshineInput {
    /// What a point of scrolling is, where 120 is a notch of a wheel.
    private static let unitsPerPoint = 3.0
    private static let unitsPerNotch = 120.0
    /// The left Windows key, where a Mac's keyboard has Command.
    private static let windowsKey = 0xE3

    private let width: Int
    private let height: Int
    // The parts of a point, or of a unit of scrolling, that haven't been
    // sent.
    private var right = 0.0
    private var down = 0.0
    private var scrollRight = 0.0
    private var scrollUp = 0.0
    /// The Command keys that are down on a keyboard joined to this device.
    private var commands: Set<Int> = []
    /// Whether the computer's Windows key is down for one.
    private var holdsWindows = false

    /// For a desktop whose picture is `width` by `height` pixels.
    init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    mutating func inputs(for input: PointerInput) -> [DesktopInput] {
        switch input {
        case .move(let right, let down):
            guard right.isFinite, down.isFinite else { return [] }
            let dx = PointerMessages.whole(&self.right, adding: right)
            let dy = PointerMessages.whole(&self.down, adding: down)
            return dx == 0 && dy == 0 ? [] : [.move(right: dx, down: dy)]
        case .place(let x, let y):
            guard x.isFinite, y.isFinite, let width = Int16(exactly: width), let height = Int16(exactly: height),
                  width > 0, height > 0 else { return [] }
            // The last pixel on each side is where 1 is.
            return [.place(column: Int16((min(max(x, 0), 1) * Double(width - 1)).rounded()),
                           row: Int16((min(max(y, 0), 1) * Double(height - 1)).rounded()), width: width, height: height)]
        case .button(let button, let pressed):
            return [.button(DesktopInput.Button(button), pressed: pressed)]
        case .scroll(let right, let down): return scroll(right: right, down: down, Self.unitsPerPoint)
        case .scrollNotches(let right, let down): return scroll(right: right, down: down, Self.unitsPerNotch)
        }
    }

    /// A wheel turned up moves what is under the pointer down, and one
    /// turned to the right moves it to the left.
    private mutating func scroll(right: Double, down: Double, _ units: Double) -> [DesktopInput] {
        guard right.isFinite, down.isFinite else { return [] }
        let up = PointerMessages.whole(&scrollUp, adding: down * units)
        let across = PointerMessages.whole(&scrollRight, adding: -right * units)
        return up == 0 && across == 0 ? [] : [.scroll(up: up, right: across)]
    }

    mutating func inputs(for input: KeyboardInput) -> [DesktopInput] {
        switch input {
        case .text(let text): return [.text(text)]
        case .key(.character(let character), let modifiers): return [.shortcut(character, .init(modifiers))]
        case .key(let key, let modifiers): return key.usage.map { [.press(usage: $0, .init(modifiers))] } ?? []
        case .hardwareKey(let usage, let pressed, let modifiers):
            return key(usage, pressed: pressed, modifiers)
        }
    }

    /// Command is the Windows key, which opens a menu when it's pressed
    /// alone. iOS keeps some of Command's shortcuts to itself, such as
    /// Command-Tab, and only Command is seen of those. So it goes down with
    /// the key it's used with, and not before.
    private mutating func key(_ usage: Int, pressed: Bool, _ modifiers: KeyModifiers) -> [DesktopInput] {
        let kind = HardwareKeys.modifier(of: usage)
        var others = modifiers
        others.remove(.command)
        let isCommand = kind == .command
        if isCommand {
            if pressed { commands.insert(usage) } else { commands.remove(usage) }
        }
        var inputs: [DesktopInput] = []
        if pressed, kind == nil, modifiers.contains(.command), !holdsWindows {
            holdsWindows = true
            inputs.append(.key(usage: Self.windowsKey, pressed: true, .init(others)))
        }
        if !isCommand { inputs.append(.key(usage: usage, pressed: pressed, .init(others))) }
        // One latched in the key row, with no key of its own, goes with the
        // key it was used with.
        if !pressed, isCommand || kind == nil, commands.isEmpty, holdsWindows {
            holdsWindows = false
            inputs.append(.key(usage: Self.windowsKey, pressed: false, .init(others)))
        }
        return inputs
    }
}

extension DesktopInput.Button {
    init(_ button: PointerButton) {
        switch button {
        case .primary: self = .left
        case .secondary: self = .right
        case .middle: self = .middle
        case .back: self = .back
        case .forward: self = .forward
        }
    }
}

extension DesktopInput.Modifiers {
    /// Option is a PC's Alt, and Command its Windows key.
    init(_ modifiers: KeyModifiers) {
        self = []
        if modifiers.contains(.shift) { insert(.shift) }
        if modifiers.contains(.control) { insert(.control) }
        if modifiers.contains(.option) { insert(.alt) }
        if modifiers.contains(.command) { insert(.windows) }
    }
}
