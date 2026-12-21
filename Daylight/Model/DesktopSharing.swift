import Foundation
import Observation

/// What a Mac allows this device to share during a session, in the Mac's
/// four directions (section 4.5).
struct SharingPermissions: OptionSet, Hashable, Sendable {
    let rawValue: Int

    /// Paste to Mac sends this device's text.
    static let textToMac = SharingPermissions(rawValue: 1 << 0)
    /// Text copied on the Mac arrives on this device (A10).
    static let textFromMac = SharingPermissions(rawValue: 1 << 1)
    /// Send a File sends this device's files.
    static let filesToMac = SharingPermissions(rawValue: 1 << 2)
    /// Files sent from the Mac arrive on this device (A11).
    static let filesFromMac = SharingPermissions(rawValue: 1 << 3)

    /// Clipboard and files both ways.
    static let all: SharingPermissions = [.textToMac, .textFromMac, .filesToMac, .filesFromMac]
}

/// Where files from the Mac are saved: Received, in the app's Documents
/// folder, which Files shows as On My iPhone › Daylight › Received (A11).
/// Files shows everything in Documents, so nothing else goes there: other
/// data lives in Application Support or the Keychain.
enum ReceivedFolder {
    static var url: URL {
        URL.documentsDirectory.appending(path: "Received", directoryHint: .isDirectory)
    }
}

/// A file on its way to or from the Mac.
struct FileTransfer: Identifiable, Hashable, Sendable {
    enum Direction: Hashable, Sendable {
        case sending
        case receiving
    }

    enum State: Hashable, Sendable {
        /// On its way, with the fraction that has arrived.
        case moving(Double)
        /// Arrived.
        case done
        /// Cancelled on its way, here or on the Mac.
        case cancelled
        /// Stopped on its way by a problem, such as the connection.
        case failed
        /// Turned down by the Mac. Only a file sent to the Mac can be.
        case declined
    }

    let id: Int
    let name: String
    let direction: Direction
    var state: State
    /// Where a received file was saved, in `ReceivedFolder`.
    var savedAt: URL?
}

/// A change in what a desktop session shares with its Mac.
enum SharingUpdate: Equatable, Sendable {
    /// What the Mac allows this device, as first said or since changed.
    case permissions(SharingPermissions)
    /// A transfer started, moved on, arrived, or ended without arriving.
    case transfer(FileTransfer)
    /// Text was copied on the Mac, for this device's clipboard (A10). The
    /// Mac sends text only when something new is copied on it, never what
    /// was there as sharing started, so each is written, even text written
    /// before: it may have been copied on the Mac again since something
    /// else was copied here.
    case textFromMac(String)
    /// Sharing couldn't be reached as it started, or on Try Again, though
    /// the desktop is still connected.
    case unreachable
    /// Sharing stopped for the rest of the session, though the desktop
    /// stays connected. Files still on their way are cancelled with it.
    case stopped
}

/// What the open desktop shares with its Mac, for Clipboard & Files
/// (section 4.5): where sharing stands, the files on their way or arrived
/// this session, and text copied on the Mac, which it puts on this
/// device's clipboard.
@MainActor
@Observable
final class DesktopSharing {
    /// Where sharing stands with the Mac.
    enum Status: Equatable {
        /// Until the Mac says what it allows, as sharing starts or on Try
        /// Again.
        case checking
        /// What the Mac allows: all of it, some, or nothing.
        case allowed(SharingPermissions)
        /// Sharing couldn't be reached, though the desktop is still
        /// connected.
        case unreachable
        /// Sharing stopped until the desktop connects again.
        case stopped
    }

    private(set) var status = Status.checking
    /// The files on their way or arrived this session, oldest first.
    private(set) var transfers: [FileTransfer] = []

    @ObservationIgnored private let session: any DesktopSession
    @ObservationIgnored private let clipboard: any ClipboardWriter

    init(session: any DesktopSession, clipboard: any ClipboardWriter) {
        self.session = session
        self.clipboard = clipboard
        session.startSharing { [weak self] update in
            self?.apply(update)
        }
    }

    /// What the Mac allows, or nil while it hasn't said, can't be reached
    /// or has stopped sharing.
    var permissions: SharingPermissions? {
        if case .allowed(let permissions) = status { permissions } else { nil }
    }

    /// Paste to Mac, with the text the system paste button gave.
    func pasteToMac(_ text: String) {
        guard permissions?.contains(.textToMac) == true else { return }
        session.pasteToMac(text)
    }

    /// The file chosen after Send a File.
    func sendFile(at url: URL) {
        guard permissions?.contains(.filesToMac) == true else { return }
        session.sendFile(at: url)
    }

    /// The cancel button of a transfer on its way.
    func cancel(_ id: FileTransfer.ID) {
        guard let transfer = transfers.first(where: { $0.id == id }), case .moving = transfer.state else { return }
        session.cancelTransfer(id)
    }

    /// Try Again, once sharing couldn't be reached.
    func retry() {
        guard status == .unreachable else { return }
        status = .checking
        session.retrySharing()
    }

    private func apply(_ update: SharingUpdate) {
        switch update {
        case .permissions(let permissions):
            status = .allowed(permissions)
        case .unreachable:
            status = .unreachable
        case .stopped:
            status = .stopped
            for index in transfers.indices {
                if case .moving = transfers[index].state { transfers[index].state = .cancelled }
            }
        case .transfer(let transfer):
            if let index = transfers.firstIndex(where: { $0.id == transfer.id }) {
                transfers[index] = transfer
            } else {
                transfers.append(transfer)
            }
        case .textFromMac(let text):
            guard permissions?.contains(.textFromMac) == true else { return }
            clipboard.write(text)
        }
    }
}
