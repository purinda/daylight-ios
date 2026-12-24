import CoreGraphics
import Foundation
import GameStream
import os
import UIKit
@testable import Daylight

/// What happened, in order.
class StandInLog: @unchecked Sendable {
    private let lines = OSAllocatedUnfairLock(initialState: [String]())
    var log: [String] { lines.withLock { $0 } }
    func note(_ line: String) { lines.withLock { $0.append(line) } }
}

final class StandInSound: StandInLog, SoundStream, @unchecked Sendable {
    func start() -> Bool {
        note("start")
        return true
    }

    func stop() { note("stop") }
}

final class StandInOutput: StandInLog, SoundOutput, @unchecked Sendable {
    private let failing = OSAllocatedUnfairLock(initialState: false)
    var fails: Bool {
        get { failing.withLock { $0 } }
        set { failing.withLock { $0 = newValue } }
    }

    func activate() throws {
        if fails { throw CocoaError(.featureUnsupported) }
        note("activate")
    }

    func deactivate() { note("deactivate") }
}

@MainActor
final class StandInTime: BackgroundTime {
    private(set) var begun = 0
    private(set) var ended = 0
    private var expired: (@MainActor @Sendable () -> Void)?

    func begin(expired: @escaping @MainActor @Sendable () -> Void) -> UIBackgroundTaskIdentifier {
        begun += 1
        self.expired = expired
        return UIBackgroundTaskIdentifier(rawValue: begun)
    }

    func end(_ task: UIBackgroundTaskIdentifier) { ended += 1 }
    func expire() { expired?() }
}

/// Opens desktops as a test says, in place of GameStream.
@MainActor
final class StandInDesktops: SunshineDesktopOpening {
    enum Answer {
        case open, hold, openWhenCancelled
        case fail(DesktopError)
    }

    final class Desktop: OpenSunshineDesktop {
        let pictureSize: CGSize
        let pictures: any DesktopPictures = StandInPictures()
        let audio = StandInSound()
        let sound: (any SoundStream)?
        private let state = OSAllocatedUnfairLock(initialState: (sent: [DesktopInput](), stops: 0))
        var sent: [DesktopInput] { state.withLock { $0.sent } }
        var stops: Int { state.withLock { $0.stops } }

        init(_ request: DesktopRequest) {
            pictureSize = CGSize(width: request.width, height: request.height)
            sound = request.playsSound ? audio : nil
        }

        func send(_ input: DesktopInput) { state.withLock { $0.sent.append(input) } }
        func stop() { state.withLock { $0.stops += 1 } }
    }

    var answer = Answer.open
    /// Whether a desktop's turn comes at once.
    var begins = true
    private(set) var calls: [(computer: PairedComputer, request: DesktopRequest)] = []
    private(set) var opened: [Desktop] = []
    private var ended: (@Sendable (DesktopEnd) -> Void)?

    func open(_ computer: PairedComputer, _ request: DesktopRequest, began: @escaping @Sendable () -> Void,
              ended: @escaping @Sendable (DesktopEnd) -> Void) async throws(DesktopError) -> any OpenSunshineDesktop {
        calls.append((computer, request))
        self.ended = ended
        if begins { began() }
        switch answer {
        case .open: break
        case .fail(let error): throw error
        case .hold, .openWhenCancelled:
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
            if case .hold = answer { throw .host(.cancelled) }
        }
        let desktop = Desktop(request)
        opened.append(desktop)
        return desktop
    }

    func end(_ end: DesktopEnd) { ended?(end) }

    /// Every desktop has ended once each was stopped.
    func untilIdle() async {
        while opened.contains(where: { $0.stops == 0 }) { await Task.yield() }
    }
}
