import Foundation
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Daylight

/// Clipboard & Files over a desktop session (section 4.5, A10, A11). The
/// fake session never touches the clipboard or a file.
@MainActor
struct SharingTests {
    private let studio = SampleMacs.studio
    private let file = URL(filePath: "/Fake/Budget 2027.xlsx")
    private let sending = FileTransfer(id: 1, name: "Budget 2027.xlsx", direction: .sending, state: .moving(0.1))

    private func openDesktop(sharing: [SharingUpdate]) async throws -> (Harness, FakeDesktopSession, DesktopSharing) {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.connections.sharing = sharing
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        let session = try #require(harness.connections.session)
        let sharing = try #require(harness.model.sharing)
        return (harness, session, sharing)
    }

    @Test func knowsWhatTheMacAllowsOnceItSays() async throws {
        let (_, session, sharing) = try await openDesktop(sharing: [])
        #expect(sharing.permissions == nil)
        session.report(.permissions([.textFromMac, .filesFromMac]))
        #expect(sharing.permissions == [.textFromMac, .filesFromMac])
        session.report(.permissions(.all))
        #expect(sharing.permissions == .all)
    }

    @Test func triesAgainOnlyOnceSharingCouldntBeReached() async throws {
        let (_, session, sharing) = try await openDesktop(sharing: [])
        sharing.retry()
        #expect(session.sharingRetries == 0)

        session.report(.unreachable)
        #expect(sharing.status == .unreachable && sharing.permissions == nil)
        sharing.retry()
        #expect(sharing.status == .checking)
        sharing.retry()
        #expect(session.sharingRetries == 1)

        session.report(.unreachable)
        sharing.retry()
        session.report(.permissions(.all))
        #expect(session.sharingRetries == 2)
        #expect(sharing.status == .allowed(.all))
    }

    @Test func pastesAndSendsNothingWhileSharingCantBeReached() async throws {
        let (_, session, sharing) = try await openDesktop(sharing: [.permissions(.all), .unreachable])
        sharing.pasteToMac("Hello")
        sharing.sendFile(at: file)
        #expect(session.pastes.isEmpty && session.sentFiles.isEmpty)
    }

    @Test func stoppingCancelsFilesOnTheirWayAndKeepsThoseThatArrived() async throws {
        var arrived = FileTransfer(id: 2, name: "Screenshot 10.42.png", direction: .receiving, state: .done)
        arrived.savedAt = URL(filePath: "/Fake/Received/Screenshot 10.42.png")
        let (_, session, sharing) = try await openDesktop(sharing: [.permissions(.all), .transfer(sending), .transfer(arrived)])

        session.report(.stopped)
        var cancelled = sending
        cancelled.state = .cancelled
        #expect(sharing.status == .stopped && sharing.permissions == nil)
        #expect(sharing.transfers == [cancelled, arrived])

        sharing.pasteToMac("Hello")
        sharing.sendFile(at: file)
        sharing.retry()
        #expect(session.pastes.isEmpty && session.sentFiles.isEmpty && session.sharingRetries == 0)
    }

    @Test func pastesAndSendsOnlyWhatTheMacAllows() async throws {
        let (_, session, sharing) = try await openDesktop(sharing: [.permissions([.textFromMac, .filesFromMac])])
        sharing.pasteToMac("Hello")
        sharing.sendFile(at: file)
        #expect(session.pastes.isEmpty && session.sentFiles.isEmpty)

        session.report(.permissions(.all))
        sharing.pasteToMac("Hello")
        sharing.sendFile(at: file)
        #expect(session.pastes == ["Hello"])
        #expect(session.sentFiles == [file])
    }

    @Test func listsTransfersAsTheyMoveOnInTheOrderTheyStarted() async throws {
        let received = FileTransfer(id: 2, name: "Screenshot 10.42.png", direction: .receiving, state: .moving(0.5))
        let (_, session, sharing) = try await openDesktop(sharing: [.permissions(.all), .transfer(sending)])
        session.report(.transfer(received))
        var moved = sending
        moved.state = .moving(0.62)
        session.report(.transfer(moved))
        #expect(sharing.transfers == [moved, received])
    }

    @Test(.serialized, arguments: [DeviceKind.iPhone, .iPad])
    func showsTheFinderFolderOnlyOnceTheMacConfirmsSaving(_ device: DeviceKind) async throws {
        var transfer = sending
        transfer.state = .moving(1)
        let (_, session, sharing) = try await openDesktop(sharing: [.permissions([.filesToMac, .filesFromMac]),
                                                                   .transfer(transfer), .transfer(Scenario.received)])
        session.report(.transfer(FileTransfer(id: 3, name: "Draft.key", direction: .sending, state: .cancelled)))
        for problem in Scenario.transferProblems { session.report(.transfer(problem)) }
        let sheet = SharingSheet(sharing: sharing, macName: "Studio Mac", device: device)
        let size = device == .iPad ? CGSize(width: 600, height: 680) : CGSize(width: 540, height: 382)
        let (window, _) = try window(showing: sheet, size: size)
        defer { window.isHidden = true }
        try await until { window.spokenElements.contains { $0.name.contains("Sending") } }
        #expect(!window.spokenElements.contains { $0.name.contains("Finder") })

        transfer.state = .done
        session.report(.transfer(transfer))
        try await until { window.spokenElements.contains { $0.name.contains("Sent to Studio Mac") } }
        let rows = window.spokenElements.filter { $0.name.contains("Finder") }
        #expect(rows.count == 1)
        let row = try #require(rows.first)
        #expect(row.name.contains(transfer.name))
        #expect(row.name.contains("Sent to Studio Mac"))
        #expect(row.name.contains("open Downloads, then Daylight"))
    }

    @Test func cancelsOnlyATransferOnItsWay() async throws {
        var failed = sending
        failed.state = .failed
        let (_, session, sharing) = try await openDesktop(sharing: [.permissions(.all), .transfer(failed)])
        sharing.cancel(failed.id)
        #expect(session.cancelledTransfers.isEmpty)
        #expect(sharing.transfers == [failed])
    }

    @Test func cancelsATransferOnItsWayAndKeepsItCancelled() async throws {
        var arrived = FileTransfer(id: 2, name: "Screenshot 10.42.png", direction: .receiving, state: .done)
        arrived.savedAt = URL(filePath: "/Fake/Received/Screenshot 10.42.png")
        let (_, session, sharing) = try await openDesktop(sharing: [.permissions(.all), .transfer(sending), .transfer(arrived)])

        sharing.cancel(arrived.id)
        #expect(session.cancelledTransfers.isEmpty)
        sharing.cancel(sending.id)
        #expect(session.cancelledTransfers == [sending.id])
        var cancelled = sending
        cancelled.state = .cancelled
        #expect(sharing.transfers == [cancelled, arrived])

        sharing.cancel(sending.id)
        #expect(session.cancelledTransfers == [sending.id])
    }

    @Test(.timeLimit(.minutes(1)))
    func pasteToMacPassesOnTheTextThePasteButtonGives() async throws {
        // Item providers made here, as the paste button would give them.
        // Nothing reads the clipboard.
        let image = NSItemProvider(item: Data([0x89, 0x50]) as NSData, typeIdentifier: UTType.png.identifier)
        let pasted = Promise<String>()
        PasteTarget { pasted.fulfil($0) }
            .paste(itemProviders: [image, NSItemProvider(object: "Hello" as NSString)])
        #expect(try await pasted.value == "Hello")
    }

    @Test func putsTextCopiedOnTheMacOnThisDevicesClipboard() async throws {
        let (harness, session, _) = try await openDesktop(sharing: [.permissions(.all)])
        session.report(.textFromMac("Hello from the Mac"))
        #expect(harness.clipboard.written == ["Hello from the Mac"])
    }

    @Test func leavesTheClipboardAloneUnlessTheMacAllowsItsText() async throws {
        let (harness, session, _) = try await openDesktop(sharing: [])
        session.report(.textFromMac("Before the Mac says"))
        session.report(.permissions([.textToMac, .filesToMac, .filesFromMac]))
        session.report(.textFromMac("Not allowed"))
        #expect(harness.clipboard.written.isEmpty)
    }

    /// The Mac sends text only when it's copied there anew, so the same
    /// text copied again replaces what was copied here since.
    @Test func writesTextCopiedOnTheMacAgainOverTextCopiedHere() async throws {
        let (harness, session, _) = try await openDesktop(sharing: [.permissions(.all)])
        session.report(.textFromMac("A"))
        harness.clipboard.copyOnThisDevice("Copied on the iPhone")
        session.report(.textFromMac("A"))
        #expect(harness.clipboard.contents == "A")
        #expect(harness.clipboard.written == ["A", "A"])

        // And in a later session.
        harness.model.disconnect()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        harness.clipboard.copyOnThisDevice("Copied on the iPhone")
        try #require(harness.connections.session).report(.textFromMac("A"))
        #expect(harness.clipboard.contents == "A")
        #expect(harness.clipboard.written == ["A", "A", "A"])
    }

    @Test func sharingEndsWithTheSession() async throws {
        let (harness, session, _) = try await openDesktop(sharing: [.permissions(.all)])
        session.end(.endedByHost)
        #expect(harness.model.sharing == nil)

        harness.model.dismissAlert()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        #expect(harness.model.sharing?.permissions == .all)
        harness.model.disconnect()
        #expect(harness.model.sharing == nil)
    }
}

/// The system clipboard, on a pasteboard of the tests' own rather than the
/// one this device shares.
@MainActor
struct SystemClipboardTests {
    @Test func writesPlainText() throws {
        let name = UIPasteboard.Name("app.daylight.tests.\(UUID().uuidString)")
        let pasteboard = try #require(UIPasteboard(name: name, create: true))
        defer { UIPasteboard.remove(withName: name) }

        SystemClipboard(pasteboard).write("Hello from the Mac")
        #expect(pasteboard.string == "Hello from the Mac")
        #expect(pasteboard.types == [UTType.utf8PlainText.identifier])
    }
}
