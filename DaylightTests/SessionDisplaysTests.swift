import CoreVideo
import DaylightMedia
import os
import Testing
@testable import Daylight

/// The display updates and pictures of a Mac with two identical monitors.
final class DisplayStandIn: DisplayPictures {
    static let both: [DaylightMedia.DesktopDisplay] = [
        .init(id: 1, title: "BenQ MA270U (1)"), .init(id: 2, title: "BenQ MA270U (2)")
    ]

    private let listener = OSAllocatedUnfairLock<(@Sendable (DesktopDisplays) -> Void)?>(initialState: nil)
    private let state = OSAllocatedUnfairLock(initialState: DesktopDisplays(options: both, active: 1))
    let accepts = OSAllocatedUnfairLock(initialState: true)
    let pictures = StandInPictures()

    var listening: Bool { listener.withLock { $0 != nil } }

    func show(_ show: (@Sendable (CVPixelBuffer) -> Void)?) { pictures.show(show) }

    func followDisplays(_ take: (@Sendable (DesktopDisplays) -> Void)?) {
        listener.withLock { $0 = take }
        take?(state.withLock { $0 })
    }

    func chooseDisplay(_ id: UInt8) -> Bool {
        guard accepts.withLock({ $0 }) else { return false }
        let current = state.withLock { $0 }
        push(.init(options: current.options, active: current.active, switching: id))
        return true
    }

    func push(_ value: DesktopDisplays) {
        state.withLock { $0 = value }
        listener.withLock { $0 }?(value)
    }
}

@MainActor
struct SessionDisplaysTests {
    @Test func waitsForVideoBeforeChangingDisplaysOrSendingMoreInput() async throws {
        let h = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio])
        let source = DisplayStandIn()
        h.connections.desktopPictures = source
        h.model.becameActive()
        h.model.connect(to: SampleMacs.studio.id)
        await h.model.connectTask?.value
        let session = try #require(h.connections.session)
        let displays = try #require(h.model.displays)
        try await until { displays.canChoose }
        #expect(displays.active == 1)
        #expect(!displays.choose(1))
        #expect(!displays.choose(42))
        #expect(displays.choose(2))
        #expect(displays.switching == 2)
        #expect(!displays.choose(2))
        h.model.send(.text("before"))
        h.model.send(.move(right: 5, down: 1))
        #expect(session.inputs.isEmpty && session.pointerInputs.isEmpty)
        source.push(.init(options: DisplayStandIn.both, active: 2))
        try await until { displays.switching == nil }
        #expect(displays.active == 2)
        #expect(displays.notice == .switched("BenQ MA270U (2)"))
        h.model.send(.text("after"))
        h.model.send(.move(right: 5, down: 1))
        #expect(session.inputs == [.text("after")])
        #expect(session.pointerInputs == [.move(right: 5, down: 1)])
        source.push(.init(options: DisplayStandIn.both, active: 1))
        h.model.disconnect()
        #expect(!source.listening && h.model.displays == nil)
        await Task.yield()
        #expect(displays.options.isEmpty && !displays.choose(2))
    }

    @Test func rejectedChoiceCanBeRetriedAndRemovalHidesThePicker() async throws {
        let source = DisplayStandIn()
        let displays = try #require(SessionDisplays(source))
        defer { displays.close() }
        try await until { displays.canChoose }
        source.accepts.withLock { $0 = false }
        #expect(!displays.choose(2))
        #expect(displays.failed == 2 && displays.switching == nil && displays.active == 1)
        source.accepts.withLock { $0 = true }
        #expect(displays.choose(2))
        source.push(.init(options: DisplayStandIn.both, active: 1, failed: 2))
        try await until { displays.failed == 2 }
        #expect(displays.active == 1 && displays.switching == nil)
        displays.dismissFailure()
        #expect(displays.failed == nil)
        source.push(.init(options: [DisplayStandIn.both[0]], active: 1))
        try await until { !displays.canChoose }
        #expect(displays.notice == .disconnected)
        #expect(!displays.choose(2))
    }

    @Test func noDisplayControlOnOtherConnections() {
        #expect(SessionDisplays(nil) == nil)
        #expect(SessionDisplays(StandInPictures()) == nil)
    }
}
