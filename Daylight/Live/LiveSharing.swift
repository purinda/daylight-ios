import DaylightDirect
import DaylightSharing
import Foundation

/// A single sharing stream per desktop. The session stops it synchronously
/// before releasing the desktop, including when the last owner goes away.
protocol SharingChannel: Sendable {
    func sendText(_ text: String)
    func sendFile(at url: URL)
    func cancel(_ id: Int)
    func retry()
    func stop()
}

extension DesktopFileSharing: SharingChannel {}

extension SharingUpdate {
    init(_ update: ShareUpdate) {
        switch update {
        case .permissions(let directions): self = .permissions(SharingPermissions(directions))
        case .textFromMac(let text): self = .textFromMac(text)
        case .unreachable: self = .unreachable
        case .stopped: self = .stopped
        case .transfer(let file):
            let state: FileTransfer.State = switch file.state {
            case .moving(let progress): .moving(progress)
            case .done: .done
            case .cancelled: .cancelled
            case .failed: .failed
            case .declined: .declined
            }
            let direction: FileTransfer.Direction = switch file.direction {
            case .sending: .sending
            case .receiving: .receiving
            }
            self = .transfer(FileTransfer(id: file.id, name: file.name, direction: direction,
                                          state: state, savedAt: file.savedAt))
        }
    }
}

extension SharingPermissions {
    /// The kit has already intersected both ends' grants. These directions
    /// are relative to the iPhone or iPad, even when the Mac initiated a file.
    init(_ directions: SharingDirections) {
        self = []
        if directions.contains(.sendText) { insert(.textToMac) }
        if directions.contains(.receiveText) { insert(.textFromMac) }
        if directions.contains(.sendFiles) { insert(.filesToMac) }
        if directions.contains(.receiveFiles) { insert(.filesFromMac) }
    }
}
