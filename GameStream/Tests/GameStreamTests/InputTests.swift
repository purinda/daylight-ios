import Foundation
import os
import Testing
@testable import GameStream

@Suite(.timeLimit(.minutes(1)))
struct InputTests {
    /// Takes what is sent, or refuses it as `refuses` says for each try.
    private final class Computer: Sendable {
        private let state = OSAllocatedUnfairLock(initialState: (tries: 0, taken: [InputEvent]()))
        let sender: InputSender

        init(refuses: @escaping @Sendable (Int) -> InputEvent.Outcome = { _ in .taken }) {
            sender = InputSender { [state] event in
                state.withLock { state in
                    state.tries += 1
                    let outcome = refuses(state.tries)
                    if outcome == .taken { state.taken.append(event) }
                    return outcome
                }
            }
        }

        var tries: Int { state.withLock { $0.tries } }
        var taken: [InputEvent] { state.withLock { $0.taken } }

        /// Sends `input`, and returns once `count` were taken and no more
        /// come.
        func take(_ input: [DesktopInput], count: Int) async throws -> [InputEvent] {
            sender.open()
            for one in input { sender.send(one) }
            while taken.count < count { try await Task.sleep(for: .milliseconds(1)) }
            try await Task.sleep(for: .milliseconds(20))
            return taken
        }
    }

    private static let c = HostKey(0x43)

    @Test func sendsThePointer() async throws {
        let taken = try await Computer().take([
            .move(right: -3, down: 4), .place(column: 5, row: 6, width: 7, height: 8), .button(.back, pressed: true),
            .button(.back, pressed: false), .scroll(up: 120, right: 0), .scroll(up: -1, right: 2),
        ], count: 7)
        #expect(taken == [
            .move(right: -3, down: 4), .place(column: 5, row: 6, width: 7, height: 8), .button(.back, pressed: true),
            .button(.back, pressed: false), .scroll(up: 120), .scroll(up: -1), .scrollAcross(right: 2),
        ])
    }

    @Test func pressesAChordInOrder() async throws {
        let taken = try await Computer().take([.press(usage: 0x4C, [.control, .alt, .shift, .windows])], count: 10)
        let delete = HostKey(0x2E, extended: true)
        #expect(taken == [
            .key(.control, pressed: true, .control), .key(.alt, pressed: true, [.control, .alt]),
            .key(.shift, pressed: true, [.control, .alt, .shift]),
            .key(.windows, pressed: true, [.control, .alt, .shift, .windows]),
            .key(delete, pressed: true, [.control, .alt, .shift, .windows]),
            .key(delete, pressed: false, [.control, .alt, .shift, .windows]),
            .key(.windows, pressed: false, [.control, .alt, .shift]), .key(.shift, pressed: false, [.control, .alt]),
            .key(.alt, pressed: false, .control), .key(.control, pressed: false, []),
        ])
    }

    @Test(arguments: [("c", .control, .control), ("C", .control, .control), ("c", [.control, .shift], [.control, .shift])]
        as [(Character, DesktopInput.Modifiers, DesktopInput.Modifiers)])
    func ignoresTheCaseOfAShortcut(_ character: Character, _ asked: DesktopInput.Modifiers,
                                   _ with: DesktopInput.Modifiers) async throws {
        let count = 2 * (1 + (with.contains(.shift) ? 2 : 1))
        let taken = try await Computer().take([.shortcut(character, asked)], count: count)
        #expect(taken.count == count && taken.contains(.key(Self.c, pressed: true, with)))
    }

    @Test func addsTheShiftASignNeeds() async throws {
        let taken = try await Computer().take([.shortcut("?", .control), .shortcut("é", .control)], count: 6)
        #expect(taken.count == 6 && taken.contains(.key(HostKey(0xBF), pressed: true, [.control, .shift])))
    }

    @Test func pressesAHardwareKeyWithTheRowsModifiers() async throws {
        // Ctrl is latched in the key row, so no key of its own goes down.
        let taken = try await Computer().take([
            .key(usage: 0x06, pressed: true, .control), .key(usage: 0x06, pressed: true, .control),
            .key(usage: 0x06, pressed: false, .control), .key(usage: 0x06, pressed: false, .control),
            .key(usage: 0xFFFF, pressed: true, []),
        ], count: 2)
        #expect(taken == [.key(Self.c, pressed: true, .control), .key(Self.c, pressed: false, .control)])
    }

    @Test func leavesAKeyThePersonHoldsDown() async throws {
        let taken = try await Computer().take([.key(usage: 0xE0, pressed: true, .control), .press(usage: 0x06, .control)],
                                              count: 3)
        #expect(taken == [.key(.control, pressed: true, .control), .key(Self.c, pressed: true, .control),
                          .key(Self.c, pressed: false, .control)])
    }

    @Test func typesKeysAndOnlyTheRestAsText() async throws {
        let taken = try await Computer().take([.text("Hé 🙂é!")], count: 8)
        let (h, space, one) = (HostKey(0x48), HostKey(0x20), HostKey(0x31))
        #expect(taken == [
            .key(h, pressed: true, .shift), .key(h, pressed: false, .shift), .text("é"),
            .key(space, pressed: true, []), .key(space, pressed: false, []), .text("🙂é"),
            .key(one, pressed: true, .shift), .key(one, pressed: false, .shift),
        ])
    }

    @Test func typesNoControlCharacters() async throws {
        let taken = try await Computer().take([.text("ls\n"), .text("\u{1B}"), .text(""), .move(right: 1, down: 0)], count: 1)
        #expect(taken == [.move(right: 1, down: 0)])
    }

    @Test func everySignOnAUSKeyboardHasItsKey() {
        let keys = (UInt8(0x20)...0x7E).compactMap { HostKey.typing(Character(UnicodeScalar($0))) }
        #expect(keys.count == 95)
        // 47 keys with two signs each, and the space bar.
        #expect(Set(keys.map { "\($0.key.code) \($0.shift)" }).count == 95)
        #expect(HostKey.typing(" ")?.shift == false && HostKey.typing("\r\n") == nil)
    }

    @Test(arguments: [(0x28, 0x0D, false), (0x58, 0x0D, true), (0x2A, 0x08, false), (0x4F, 0x27, true), (0x52, 0x26, true),
                      (0x3A, 0x70, false), (0x45, 0x7B, false), (0x27, 0x30, false), (0x62, 0x60, false), (0x5F, 0x67, false),
                      (0x38, 0xBF, false), (0x54, 0x6F, true), (0xE3, 0x5B, true), (0xE4, 0xA3, true), (0xE6, 0xA5, true)]
        as [(Int, UInt8, Bool)])
    func namesKeysAsAPCDoes(usage: Int, code: UInt8, extended: Bool) {
        #expect(HostKey(usage: usage) == HostKey(code, extended: extended))
    }

    @Test func triesAReleaseUntilItIsTaken() async throws {
        // The second to the fifth tries find no room.
        let computer = Computer { (2...5).contains($0) ? .full : .taken }
        let taken = try await computer.take([.key(usage: 0x06, pressed: true, []), .key(usage: 0x06, pressed: false, []),
                                             .key(usage: 0x06, pressed: true, [])], count: 3)
        #expect(taken.map { $0 == .key(Self.c, pressed: true, []) } == [true, false, true])
    }

    @Test func pressesNoLetterWithoutItsModifier() async throws {
        let computer = Computer { $0 == 1 ? .full : .taken }
        let taken = try await computer.take([.press(usage: 0x06, [.control, .shift]), .press(usage: 0x06, [])], count: 2)
        #expect(taken == [.key(Self.c, pressed: true, []), .key(Self.c, pressed: false, [])])
    }

    @Test func losesNoLetterOfALongText() async throws {
        let computer = Computer { $0 % 7 == 0 ? .full : .taken }
        let text = String(repeating: "abc", count: 60)
        let taken = try await computer.take([.text(text)], count: 360)
        let typed = taken.compactMap { event -> UInt8? in
            if case .key(let key, true, _) = event { key.code } else { nil }
        }
        #expect(typed == Array(text.uppercased().utf8))
    }

    @Test func closesInTheMiddleOfText() async throws {
        let computer = Computer()
        _ = try await computer.take([.text(String(repeating: "a", count: 5000))], count: 2)
        await computer.sender.close(isConnected: true)
        let count = computer.taken.count
        #expect(count < 5000 && count.isMultiple(of: 2))
        computer.sender.send(.move(right: 1, down: 1))
        try await Task.sleep(for: .milliseconds(30))
        #expect(computer.taken.count == count)
    }

    @Test func closesBetweenALettersPressAndRelease() async throws {
        // There's no room for the release until it closes.
        let isClosing = OSAllocatedUnfairLock(initialState: false)
        let computer = Computer { $0 == 1 || isClosing.withLock { $0 } ? .taken : .full }
        _ = try await computer.take([.text("cc")], count: 1)
        isClosing.withLock { $0 = true }
        await computer.sender.close(isConnected: true)
        #expect(computer.taken == [.key(Self.c, pressed: true, []), .key(Self.c, pressed: false, [])])
    }

    @Test func dropsWhatComesBeforeItOpens() async throws {
        let computer = Computer()
        computer.sender.send(.move(right: 9, down: 9))
        #expect(try await computer.take([.move(right: 1, down: 1)], count: 1) == [.move(right: 1, down: 1)])
    }
}
