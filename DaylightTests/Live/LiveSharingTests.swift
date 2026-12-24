import DaylightDirect
import Foundation
import Testing
@testable import Daylight

@MainActor
struct LiveSharingTests {
    @Test func mapsEachGrantFromTheClientsPerspective() {
        #expect(SharingPermissions(SharingDirections.sendFiles) == .filesToMac)
        #expect(SharingPermissions(SharingDirections.receiveFiles) == .filesFromMac)
        #expect(SharingPermissions(SharingDirections.sendText) == .textToMac)
        #expect(SharingPermissions(SharingDirections.receiveText) == .textFromMac)
        #expect(SharingPermissions(SharingDirections.all) == .all)
        #expect(SharingPermissions(SharingDirections()) == [])
    }

    @Test(arguments: [true, false])
    func sharingEndsWithTheDesktopAndIgnoresQueuedUpdates(_ hostStopped: Bool) async throws {
        let rig = ConnectionRig()
        let session = try await rig.connect()
        let clipboard = FakeClipboard()
        let model = DesktopSharing(session: session, clipboard: clipboard)
        let channel = try #require(rig.dialer.desktops.first?.sharing)
        let url = URL(fileURLWithPath: "/unused/example.txt")
        channel.update(.permissions([.filesToMac, .textFromMac]))
        channel.update(.textFromMac("hello"))
        model.pasteToMac("not allowed")
        model.sendFile(at: url)
        channel.update(.transfer(FileTransfer(id: 7, name: "example.txt", direction: .sending, state: .moving(0.5))))
        model.cancel(7)
        channel.update(.permissions([.textToMac]))
        model.pasteToMac("hello back")
        model.sendFile(at: url)
        channel.update(.textFromMac("no longer allowed"))
        if hostStopped {
            rig.dialer.end(.hostStopped)
            _ = try await rig.ends.next()
        } else {
            session.disconnect()
        }
        session.disconnect()
        channel.update(.permissions(.all))
        channel.update(.textFromMac("too late"))
        model.pasteToMac("too late")
        #expect(clipboard.written == ["hello"])
        #expect(channel.actions == [.file(url), .cancel(7), .text("hello back"), .stop])
    }
}
