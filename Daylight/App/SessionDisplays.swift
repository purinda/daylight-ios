import DaylightMedia
import Foundation
import Observation

/// Only pictures from a direct Daylight connection can include a display list.
protocol DisplayPictures: DesktopPictures {
    func followDisplays(_ take: (@Sendable (DesktopDisplays) -> Void)?)
    func chooseDisplay(_ id: UInt8) -> Bool
}

/// One desktop's display choices. The Mac decides the initial selection
/// on every connection. Changes here never write to picture preferences.
@MainActor
@Observable
final class SessionDisplays {
    enum Notice: Equatable {
        case switched(String)
        case disconnected
    }

    @ObservationIgnored private var pictures: (any DisplayPictures)?
    @ObservationIgnored private var awaitingStart = false
    private var latest = DesktopDisplays.empty
    private(set) var switching: UInt8?
    private(set) var failed: UInt8?
    private(set) var notice: Notice?

    var options: [DaylightMedia.DesktopDisplay] { latest.options }
    var active: UInt8 { latest.active }
    var canChoose: Bool { options.count > 1 }

    func title(_ id: UInt8) -> String? {
        options.first { $0.id == id }?.title
    }

    init?(_ pictures: (any DesktopPictures)?) {
        guard let pictures = pictures as? any DisplayPictures else { return nil }
        self.pictures = pictures
        pictures.followDisplays { [weak self] update in
            // The connection and decoder report in order on different
            // threads. Keep that order as we cross to the main actor.
            DispatchQueue.main.async { self?.receive(update) }
        }
    }

    @discardableResult
    func choose(_ id: UInt8) -> Bool {
        guard let pictures, switching == nil, id != active, title(id) != nil else { return false }
        failed = nil
        notice = nil
        // Pause immediately, including input in this same run-loop turn.
        switching = id
        awaitingStart = true
        guard pictures.chooseDisplay(id) else {
            awaitingStart = false
            switching = nil
            failed = id
            return false
        }
        return true
    }

    func dismissFailure() { failed = nil }
    func dismissNotice() { notice = nil }

    func close() {
        pictures?.followDisplays(nil)
        pictures = nil
        latest = .empty
        switching = nil
        failed = nil
        notice = nil
    }

    private func receive(_ update: DesktopDisplays) {
        guard pictures != nil else { return }
        // A list queued before the button press can't reopen input. Every
        // accepted choice reports its start before the result.
        if awaitingStart && update.switching != switching { return }
        awaitingStart = false
        let previous = latest
        latest = update
        switching = update.switching
        if update.failed != previous.failed { failed = update.failed }
        if let failed, title(failed) == nil { self.failed = nil }
        if previous.switching == active, switching == nil, let name = title(active) {
            notice = .switched(name)
        } else if previous.active == active && previous.options.count > options.count {
            notice = .disconnected
        }
    }
}
