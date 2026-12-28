import CoreVideo
import DaylightIdentity
import DaylightMedia
import DaylightPairing
import Foundation
import Network
import os
import SwiftUI
import Testing
import UIKit
@testable import Daylight
@testable import DaylightDirect

/// Opens a desktop of the Mac's own host code with the live connection
/// service and the kit, over 127.0.0.1.
///
/// The host runs in another process, from the Mac app's repository:
/// `OtherClientTests` there hosts a made-up desktop on loopback, and writes
/// down the input it's sent instead of acting on it. The two meet in the
/// empty directory that `DAYLIGHT_OTHER_CLIENT` names, as that test's
/// comment says. `xcodebuild` passes the variable on when it's set as
/// `TEST_RUNNER_DAYLIGHT_OTHER_CLIENT`. Without it, this is skipped.
///
/// The identity, the PIN and the pairing are made here and kept in memory.
/// Internet mode uses only a test-scoped Keychain item, deleted on exit,
/// an isolated account server, and two NATs on loopback.
@MainActor
@Suite(.timeLimit(ProcessInfo.processInfo.environment["DAYLIGHT_BENCHMARK"] == "1" ? .minutes(5) : .minutes(1)))
struct RealHostConnectionTests {
    private struct Meeting: Decodable {
        let id: UUID
        let port, wakePort: UInt16
        let stunPort: UInt16?
    }

    private struct Media: Decodable {
        let desktops, bitrateKbps: Int
    }

    private nonisolated static let meetingPlace = ProcessInfo.processInfo.environment["DAYLIGHT_OTHER_CLIENT"]

    @Test(.enabled(if: meetingPlace != nil, "Runs when DAYLIGHT_OTHER_CLIENT names where a Mac's host code waits"))
    func opensADesktopOfTheMacsOwnHostControlsItAndEndsIt() async throws {
        let directory = URL(fileURLWithPath: try #require(Self.meetingPlace), isDirectory: true)
        defer { FileManager.default.createFile(atPath: directory.appendingPathComponent("done").path, contents: nil) }
        let meeting = try await value(of: "host.json", in: directory, as: Meeting.self) { _ in true }

        // Pairs as someone would, with the Mac's owner entering the PIN.
        let identity = try DeviceIdentity.generate()
        let pin = try PairingPIN.random()
        try Data(pin.digits.utf8).write(to: directory.appendingPathComponent("pin"), options: .atomic)
        let made = try await PairingClient(identity: identity)
            .pair(with: meeting.id, host: "127.0.0.1", port: meeting.port, pin: pin)
        // Discovery's check keeps the address the Mac proved itself from.
        let paired = PairedHost(certificate: made.certificate, pairID: made.pairID, hostID: made.hostID,
                                name: made.name,
                                address: HostAddress(host: "127.0.0.1", port: meeting.port, lastIPv4: "127.0.0.1"))

        // This host hears requests to connect on a port of its own.
        let wakePort = meeting.wakePort
        let received = directory.appending(component: "Received", directoryHint: .isDirectory)
        let internet = ProcessInfo.processInfo.environment["DAYLIGHT_OTHER_CLIENT_INTERNET"] == "1"
        let rig = internet ? try await AccountRig.start() : nil
        defer { rig?.remove() }
        let account = rig?.launch()
        let route: ConnectionRoute
        let dialer: DirectDialer
        if let rig, let account {
            let stunPort = try #require(meeting.stunPort)
            rig.coordinator.rendezvous = rendezvous(meeting.id, in: directory)
            try await account.signIn()
            route = .internet(AccountMac(id: MacID(host: meeting.id), name: paired.name, isOnline: true))
            dialer = DirectDialer(identity: identity, device: .current, receivedFolder: received, remote: {
                connector, directory throws(DirectConnectionError) in
                try await connector.connect(overInternetVia: directory, observing: .loopback(stunPort))
            }, connect: { _, _ throws(DirectConnectionError) in
                Issue.record("An internet request tried to use the Mac's LAN address")
                throw .unreachable
            })
        } else {
            let mac = NearbyMac(id: MacID(host: meeting.id), name: paired.name, hostName: "127.0.0.1", isPaired: true)
            route = .local(mac)
            dialer = DirectDialer(identity: identity, device: .current, receivedFolder: received, connect: {
                connector, address throws(DirectConnectionError) in
                try await connector.connect(onLocalNetworkAt: address, port: wakePort)
            })
        }
        let output = StandInOutput()
        let sound = DesktopSound(output: output, center: NotificationCenter())
        #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
        if ProcessInfo.processInfo.environment["DAYLIGHT_REFERENCE_STREAM"] == "1" {
            let test = LiveConnectionService(store: StandInPairings([paired]), dialer: dialer, account: account,
                                             sound: sound, playsSound: { true }, allowsHEVC: true)
            try await checkFieldSession(test, route: route, directory: directory)
            return
        }
        #endif
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        if ProcessInfo.processInfo.environment["DAYLIGHT_BENCHMARK"] == "1" {
            try #require(internet)
            // The simulator can run the HEVC decoder in software. Request
            // the same codec and frame rate on every synthetic network.
            let bench = LiveConnectionService(store: StandInPairings([paired]), dialer: dialer, account: account,
                                              sound: sound, playsSound: { true }, allowsHEVC: true,
                                              display: { .standard })
            try await DesktopBenchmark.run(bench, route: route, directory: directory)
            return
        }
        #endif
        let service = LiveConnectionService(store: StandInPairings([paired]), dialer: dialer, account: account,
                                            sound: sound, playsSound: { true })
        let ends = Reports<SessionEnd>()

        // Returns once the first picture is decoded, so there is one to
        // show at once, at the size asked for.
        #if DAYLIGHT_SESSION_DIAGNOSTICS
        let trace = ConnectionTrace()
        let traceID = trace.begin()
        trace.dialing(route)
        let connected = try await SessionLog.$attemptID.withValue(traceID) {
            try await service.connect(route, picture: PictureSettings(resolution: .hd), ended: ends.report)
        }
        trace.record(.connected)
        #else
        let connected = try await service.connect(route, picture: PictureSettings(resolution: .hd),
                                                  ended: ends.report)
        #endif
        let session = try #require(connected as? LiveDesktopSession)
        // The test Mac supplies silence. Check that audio was negotiated
        // and the app took the output, without interrupting other apps.
        await sound.untilIdle()
        #expect(output.log == ["activate"])
        let media = try await value(of: "media.json", in: directory, as: Media.self) { $0.desktops == 1 }
        #expect(media.bitrateKbps > 0 && media.bitrateKbps <= 9_000)
        #expect(session.takesInput && session.pictureSize == CGSize(width: 1280, height: 720))
        let shown = OSAllocatedUnfairLock(initialState: [CGSize]())
        session.pictures?.show { pixels in
            let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
            shown.withLock { $0.append(size) }
        }
        #expect(shown.withLock { $0.first } == CGSize(width: 1280, height: 720))
        session.pictures?.show(nil)

        // The desktop screen draws it: whole, in the middle, with black
        // above and below on an iPhone held upright.
        let space = CGSize(width: 402, height: 874)
        let (window, screen) = try window(showing: DesktopBackdrop(desktop: DesktopDisplay(session), isOpen: true,
                                                                   macName: paired.name), size: space)
        defer { window.isHidden = true }
        try await until { Self.sizeOfThePicture(drawnIn: screen.view) == CGSize(width: 1280, height: 720) }
        let frame = try #require(PictureFit(picture: session.pictureSize, in: space).frame)
        try await until { !Screenshot(of: window).shade(at: CGPoint(x: frame.midX, y: frame.midY)).isNear(.black) }
        let drawn = Screenshot(of: window)
        #expect(drawn.shade(at: CGPoint(x: frame.midX, y: frame.minY - 4)) == .black)
        #expect(drawn.shade(at: CGPoint(x: frame.midX, y: frame.maxY + 4)) == .black)
        try Screenshot.png(of: window).write(to: directory.appendingPathComponent("picture.png"))

        // The Mac says where its pointer is as soon as it's asked. The
        // made-up desktop's is in the middle until something moves it.
        let direct = try #require(session.pictures as? any CursorPictures)
        let cursor = OSAllocatedUnfairLock<DesktopCursor?>(initialState: nil)
        direct.followCursor { report in cursor.withLock { $0 = report } }
        try await until { cursor.withLock { $0 != nil } }
        let first = try #require(cursor.withLock { $0 })
        #expect(first.visible && first.shape == .arrow)
        #expect(first.displayWidth == 1280 && first.displayHeight == 720)
        #expect(first.acknowledgedInputs == 0)
        let places = OSAllocatedUnfairLock(initialState: [ReportedPointer]())
        session.pictures?.followPointer { place in places.withLock { $0.append(place) } }
        try await until { !places.withLock(\.isEmpty) }
        #expect(Self.isNear(places.withLock(\.last), x: 640, y: 360), "\(places.withLock(\.self))")

        session.send(.text("Héllo, 你好"))
        session.send(.key(.character("c"), .command))
        session.send(.key(.returnKey, []))
        // The host writes a key as whether it went down (1) or up (2), then
        // its code: 91 is Command and 13 is Return. With Command held, it
        // finds the key that types the character.
        let input = try await lines(of: "input", in: directory) { $0.count >= 6 }
        let heard = input.map { $0.hasPrefix("text") ? $0 : $0.split(separator: " ").prefix(2).joined(separator: " ") }
        #expect(heard == ["text Héllo, 你好", "1 91", "text c", "2 91", "1 13", "2 13"])

        session.send(.place(x: 0.5, y: 0.5))
        session.send(.button(.primary, pressed: true))
        session.send(.button(.primary, pressed: false))
        session.send(.move(right: 5, down: -7))
        session.send(.scroll(right: 0, down: 10))
        session.send(.scrollNotches(right: 1, down: 0))
        // The host writes each as its kind, three fields the pointer
        // doesn't use except for a button's number, then x and y, and for a
        // place the last pixel on each side. It goes to the middle, clicks,
        // moves 5 right and 7 up, scrolls what is under it 10 points down
        // (3 units to the point), and one notch to the right (120 units,
        // and to the right is negative).
        let pointed = try await lines(of: "input", in: directory) { $0.count >= input.count + 6 }
        #expect(Array(pointed.dropFirst(input.count)) == [
            "3 0 0 0 640 360 1279 719", "5 1 0 0 0 0 0 0", "6 1 0 0 0 0 0 0", "4 0 0 0 5 -7 0 0",
            "7 0 0 0 0 30 0 0", "8 0 0 0 -120 0 0 0"
        ])

        // Its pointer went where it was sent, and it said so.
        try await until { Self.isNear(places.withLock(\.last), x: 645, y: 353) }
        // Keys, pointer and scroll commands all share one ordered count.
        try await until { cursor.withLock { $0?.acknowledgedInputs == UInt32(pointed.count) } }
        direct.followCursor(nil)
        let drags = try await pinchAndDrag(session, isAt: CGPoint(x: 645, y: 353), in: directory,
                                           after: pointed.count)
        // Whoever asked first heard nothing more once another did.
        #expect(Self.isNear(places.withLock(\.last), x: 645, y: 353))

        // Both choices use the existing session. The cursor must follow
        // the display only after the new picture has decoded and the host
        // has received the confirmation. Each handoff releases held input.
        let displays = try #require(SessionDisplays(session.pictures))
        defer { displays.close() }
        try await until { displays.canChoose }
        #expect(displays.options.map(\.title) == ["Laptop", "Studio"])
        #expect(displays.active == 2)
        direct.followCursor { report in cursor.withLock { $0 = report } }
        defer { direct.followCursor(nil) }
        for next: UInt8 in [1, 2] {
            if next == 2 { try await Task.sleep(for: .milliseconds(250)) }
            try #require(displays.choose(next))
            try await until { displays.switching == nil }
            try #require(displays.active == next && displays.failed == nil)
            try await until { cursor.withLock { $0?.displayWidth == (next == 1 ? 1440 : 1280) } }
            session.send(.text("Screen-\(next)"))
            _ = try await lines(of: "input", in: directory) { $0.last == "text Screen-\(next)" }
        }
        #expect(output.log == ["activate"])

        if ProcessInfo.processInfo.environment["DAYLIGHT_OTHER_CLIENT_SHARING"] == "1" {
            try await share(session, in: directory, received: received)
        }

        // The desktop closes, and its picture leaves the screen.
        screen.rootView = AnyView(DesktopBackdrop(desktop: DesktopDisplay(session), isOpen: false,
                                                  macName: paired.name).ignoresSafeArea())
        try await until { screen.view.pictureHost == nil }
        try await until { Screenshot(of: window).shade(at: CGPoint(x: frame.midX, y: frame.midY)) == .black }

        // The Mac hears that the desktop ended, and lets go of what was held.
        session.disconnect()
        await sound.untilIdle()
        #expect(output.log == ["activate", "deactivate"])
        let after = try await lines(of: "input", in: directory) { $0.last == "release" }
        #expect(after.count == pointed.count + drags + 5)
        #expect(Array(after.suffix(5)) == ["release", "text Screen-1", "release", "text Screen-2", "release"])
        await mainActorCatchesUp()
        #expect(ends.count == 0)
    }

    /// In Trackpad mode a pinch zooms in on the Mac's pointer, at `place`
    /// in the picture's pixels, and the view then follows it as a finger
    /// moves it. Gives how many more lines of input the host wrote.
    private func pinchAndDrag(_ session: LiveDesktopSession, isAt place: CGPoint, in directory: URL,
                              after written: Int) async throws -> Int {
        // The picture fills its space, a point for each of its pixels.
        let pointing = DesktopPointing()
        let glyph = DesktopCursorView()
        pointing.cursorView = glyph
        pointing.send = { session.send($0) }
        pointing.show(picture: session.pictureSize, in: session.pictureSize, mode: .trackpad)
        // The Mac is asked again, and answers at once though nothing moved.
        pointing.follow(session.pictures)
        try await until { pointing.reported != nil && !glyph.isHidden }
        #expect(Self.isNear(pointing.reported, x: place.x, y: place.y), "\(String(describing: pointing.reported))")

        pointing.touchesBegan([(1, CGPoint(x: 200, y: 200)), (2, CGPoint(x: 300, y: 200))], time: 0)
        pointing.touchesMoved([1: CGPoint(x: 190, y: 200), 2: CGPoint(x: 310, y: 200)], time: 0.1)
        pointing.touchesMoved([1: CGPoint(x: 130, y: 200), 2: CGPoint(x: 370, y: 200)], time: 0.2)
        pointing.touchesEnded([1, 2], time: 0.3)
        let pinched = try #require(pointing.pointer?.viewport)
        #expect(abs(pinched.zoom - 2) < 1e-9)
        guard case .shown(let start)? = pointing.reported else { throw NeverHappened() }
        let stayed = try #require(pinched.point(of: start))
        #expect(abs(stayed.x - place.x) <= 1 && abs(stayed.y - place.y) <= 1)

        // A slow finger moves the Mac's pointer from the middle, where the
        // first touch puts it, 500 points to the right.
        pointing.touchesBegan([(3, CGPoint(x: 100, y: 100))], time: 1)
        pointing.touchesMoved([3: CGPoint(x: 111, y: 100)], time: 1.5)
        pointing.touchesMoved([3: CGPoint(x: 610, y: 100)], time: 11.5)
        pointing.touchesEnded([3], time: 12)
        try await until { Self.isNear(pointing.reported, x: 1140, y: 360) }
        guard case .shown(let end)? = pointing.reported else { throw NeverHappened() }
        let followed = try #require(pointing.pointer?.viewport)
        // It would be past the space's edge had the view stayed.
        #expect(try #require(pinched.point(of: end)).x > session.pictureSize.width)
        #expect(abs(try #require(followed.point(of: end)).x - (session.pictureSize.width - 64)) < 0.001)
        #expect(pointing.magnification == followed.magnification)
        let hotSpot = try #require(followed.point(of: end))
        #expect(abs(glyph.frame.minX + glyph.hotSpot.x - hotSpot.x) < 0.01)
        #expect(abs(glyph.frame.minY + glyph.hotSpot.y - hotSpot.y) < 0.01)

        let input = try await lines(of: "input", in: directory) { $0.count >= written + 3 }
        #expect(Array(input.dropFirst(written)) == [
            "3 0 0 0 640 360 1279 719", "4 0 0 0 1 0 0 0", "4 0 0 0 499 0 0 0"
        ])
        pointing.close()
        #expect(glyph.isHidden)
        #expect(pointing.reported == nil)
        return 3
    }

    /// Whether the pointer is within a pixel of `x` and `y` in the picture,
    /// which is 1280 by 720.
    private static func isNear(_ pointer: ReportedPointer?, x: Double, y: Double) -> Bool {
        guard case .shown(let place)? = pointer else { return false }
        return abs(place.x * 1280 - x) <= 1 && abs(place.y * 720 - y) <= 1
    }

    /// A directory that passes only the opaque signed invitation and answer
    /// to the Mac fixture. No media, input or shared items take this path.
    private func rendezvous(_ mac: UUID, in folder: URL) -> (LoopbackServer.Request) -> LoopbackServer.Reply {
        let path = "/v1/hosts/\(mac.uuidString.lowercased())/requests"
        let receipt = UUID().uuidString.lowercased()
        let invitation = folder.appending(component: "invitation")
        let acceptance = folder.appending(component: "acceptance")
        return { request in
            switch (request.method, request.target) {
            case ("POST", path):
                guard let json = try? JSONDecoder().decode([String: Data].self, from: request.body),
                      let payload = json["request"], payload.count == 356,
                      (try? payload.write(to: invitation, options: .atomic)) != nil else { return .init(status: 400) }
                var reply = LoopbackServer.Reply.json(["id": receipt, "expires_in": 30])
                reply.status = 202
                return reply
            case ("GET", path + "/\(receipt)/answer?wait=3"):
                guard let payload = try? Data(contentsOf: acceptance) else { return .init(status: 204) }
                return .json(["answer": payload.base64EncodedString()])
            default: return .init(status: 404)
            }
        }
    }

    /// Both ends use private pasteboards and synthetic files. Only completion
    /// markers use the meeting directory as a side channel.
    private func share(_ session: LiveDesktopSession, in directory: URL, received: URL) async throws {
        let name = UIPasteboard.Name("app.daylight.tests.\(UUID().uuidString)")
        let pasteboard = try #require(UIPasteboard(name: name, create: true))
        defer { UIPasteboard.remove(withName: name) }
        let sharing = DesktopSharing(session: session, clipboard: SystemClipboard(pasteboard))
        try await until { sharing.status != .checking }
        try #require(sharing.permissions == .all)
        sharing.pasteToMac("Hello from iOS 🌏")
        let source = directory.appending(component: "From-iOS.bin")
        try Data(repeating: 0x5a, count: 262_145).write(to: source, options: .withoutOverwriting)
        sharing.sendFile(at: source)
        try await until { FileManager.default.fileExists(atPath: directory.appending(component: "sharing-received").path) }
        try await until { FileManager.default.fileExists(atPath: directory.appending(component: "sharing-sent").path) }
        try await until { sharing.transfers.filter { $0.state == .done }.count == 2 }
        #expect(pasteboard.string == "Hello from Mac ☀️")
        let outgoing = try #require(sharing.transfers.first { $0.direction == .sending })
        let incoming = try #require(sharing.transfers.first { $0.direction == .receiving })
        #expect(outgoing.name == "From-iOS.bin" && outgoing.savedAt == nil)
        #expect(outgoing.id != incoming.id && incoming.name == "From-Mac.bin")
        let saved = try #require(incoming.savedAt)
        #expect(saved.path == received.appending(component: "From-Mac.bin").path)
        #expect(try Data(contentsOf: saved) == Data(repeating: 0xc3, count: 262_147))
        #expect(sharing.status == .allowed(.all))
    }

    /// The size of the picture that the display layer in `view` shows, if
    /// it shows one.
    private static func sizeOfThePicture(drawnIn view: UIView) -> CGSize? {
        let layerView = view.pictureHost?.subviews.first as? PictureLayerView
        return layerView?.displayLayer.sampleBufferRenderer.displayedPixelBuffer().map {
            CGSize(width: CVPixelBufferGetWidth($0), height: CVPixelBufferGetHeight($0))
        }
    }

    /// What `name` holds once it can be read as `type` and `isReady`.
    private func value<Value: Decodable>(of name: String, in directory: URL, as type: Value.Type,
                                         isReady: (Value) -> Bool) async throws -> Value {
        let file = directory.appendingPathComponent(name)
        while true {
            if let data = try? Data(contentsOf: file), let value = try? JSONDecoder().decode(type, from: data),
               isReady(value) {
                return value
            }
            // The host writes when it's ready: this only looks again.
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    /// The lines of `name` once `isReady`.
    private func lines(of name: String, in directory: URL,
                       isReady: ([String]) -> Bool) async throws -> [String] {
        let file = directory.appendingPathComponent(name)
        while true {
            let lines = (try? String(contentsOf: file, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
            if isReady(lines) { return lines }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}

#if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
extension RealHostConnectionTests {
    /// The same diagnostic connection as the physical app, with a short
    /// timer and a synthetic Mac on loopback. The host checks the request.
    private func checkFieldSession(_ service: LiveConnectionService, route: ConnectionRoute,
                                   directory: URL) async throws {
        let trace = ConnectionTrace()
        let ends = Reports<SessionEnd>()
        var desktop: (any DesktopSession)?
        var timedOut = false
        let recorder = DeviceBenchmark(directory: directory, duration: .seconds(5)) {
            timedOut = true
            desktop?.disconnect()
            desktop = nil
        }
        trace.benchmark = recorder
        let id = trace.begin()
        trace.dialing(route)
        let session = try await trace.duringAttempt(id) {
            try await service.connect(route, picture: DeviceBenchmark.picture, ended: ends.report)
        }
        desktop = session
        defer { desktop?.disconnect(); desktop = nil }
        trace.record(.connected)
        #expect(!session.takesInput)
        #expect(session.pictureSize == CGSize(width: 1920, height: 1080))
        let (window, _) = try window(showing: DesktopBackdrop(desktop: DesktopDisplay(session), isOpen: true,
                                                              macName: "Test desktop"),
                                     size: CGSize(width: 800, height: 450))
        defer { window.isHidden = true }
        // A readable enqueue marker alone cannot prove a visible picture.
        try await until { !Screenshot(of: window).shade(at: CGPoint(x: 400, y: 225)).isNear(.black) }
        try Screenshot.png(of: window).write(to: directory.appending(component: "field-picture.png"))
        try await until { timedOut || ends.count > 0 }
        try #require(timedOut)
        let log = directory.appending(component: id.uuidString + ".json")
        let data = try Data(contentsOf: log)
        struct Reading: Decodable { let outcome: String; let submitted: Int }
        let reading = try JSONDecoder().decode(Reading.self, from: data)
        #expect(reading.outcome == "shortRun")
        #expect(reading.submitted > 1)
        try FileManager.default.moveItem(at: log, to: directory.appending(component: "field-client.json"))
    }
}
#endif
