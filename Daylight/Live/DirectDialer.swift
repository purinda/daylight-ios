import CoreGraphics
import CoreVideo
import DaylightAccount
import DaylightDirect
import DaylightIdentity
import DaylightInput
import DaylightMedia
import DaylightPairing
import DaylightSharing
import Foundation
import Network

extension DeviceKind {
    /// Only the Files location is advertised, never a device name or a sandbox URL.
    var fileDestination: FileDestination {
        switch self {
        case .iPhone: .iPhoneReceived
        case .iPad: .iPadReceived
        }
    }
}

/// Opens a paired Mac's desktop over the network: a direct connection that
/// proves both ends with DaylightDirect, a launch over it, and then
/// DaylightMedia plays what the Mac sends.
///
/// Each step gives up when the task is cancelled, and a step that fails
/// closes the connection, so nothing is left running after `open` throws.
struct DirectDialer: DesktopDialing {
    /// Opens the connection to a Mac at an address on this network.
    typealias Connecting = @Sendable (DirectConnector, IPv4Address) async throws(DirectConnectionError) -> DirectLink

    typealias RemoteConnecting = @Sendable (DirectConnector, DirectoryClient) async throws(DirectConnectionError) -> DirectLink

    private let identity: DeviceIdentity
    private let fileDestination: FileDestination
    private let receivedFolder: URL
    private let connect: Connecting
    private let remote: RemoteConnecting

    /// Connects as this device, with the identity it paired with. Only
    /// tests substitute the host's LAN port or the address of a loopback
    /// STUN server. Both routes still require the paired Mac to authenticate.
    init(identity: DeviceIdentity, device: DeviceKind, receivedFolder: URL = ReceivedFolder.url,
         remote: @escaping RemoteConnecting = { connector, directory throws(DirectConnectionError) in
             try await connector.connect(overInternetVia: directory)
         },
         connect: @escaping Connecting = { connector, address throws(DirectConnectionError) in
             try await connector.connect(onLocalNetworkAt: address)
         }) {
        self.identity = identity
        fileDestination = device.fileDestination
        self.receivedFolder = receivedFolder
        self.connect = connect
        self.remote = remote
    }

    func open(_ request: LaunchRequest, on host: PairedHost, via endpoint: DesktopEndpoint,
              ended: @escaping @Sendable (EndReason) -> Void) async throws(DialFailure) -> any OpenDesktop {
        let connector: DirectConnector
        do {
            connector = try DirectConnector(to: host.hostID, certificate: host.certificate, as: identity)
        } catch {
            throw .identity
        }
        let link: DirectLink
        do {
            switch endpoint {
            case .local(let address):
                link = try await connect(connector, address)
            case .internet(let directory):
                link = try await remote(connector, directory)
            }
        } catch {
            throw .connection(error)
        }
        do throws(LaunchError) {
            let session = try await DirectSession.launch(request, over: link, fileDestination: fileDestination)
            #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
            if let benchmark = DeviceBenchmark.active {
                let reply = session.reply
                guard request == DeviceBenchmark.request, reply.width == request.width,
                      reply.height == request.height, reply.frameRate == request.frameRate,
                      reply.codec == .hevc, reply.startBitrate == request.startBitrate,
                      reply.maximumBitrate == request.maximumBitrate, !reply.inputAllowed,
                      reply.sharing.isEmpty else {
                    session.stop()
                    throw LaunchError.refused(.invalidRequest)
                }
                await benchmark.negotiated(audio: reply.audio, for: SessionLog.attemptID)
            }
            #endif
            let media = try await DesktopMedia.play(session, localCursor: session.reply.inputAllowed, ended: ended)
            let pictures = PlayingPictures(media, frameRate: session.reply.frameRate,
                                           size: CGSize(width: session.reply.width, height: session.reply.height))
            return PlayingDesktop(session: session, pictures: pictures,
                                  sound: media.sound, receivedFolder: receivedFolder)
        } catch {
            throw .launch(error)
        }
    }
}

extension MacSound: SoundStream {}

/// A desktop that DaylightMedia plays.
private struct PlayingDesktop: OpenDesktop {
    let session: DirectSession
    let pictures: any DesktopPictures
    let sound: (any SoundStream)?
    let receivedFolder: URL

    @MainActor
    func openSharing(_ update: @escaping @MainActor @Sendable (SharingUpdate) -> Void) -> any SharingChannel {
        DesktopFileSharing(session: session, receivedFolder: receivedFolder) { update(SharingUpdate($0)) }
    }

    /// The size the Mac said it sends, which is the size asked for unless
    /// the Mac chose another.
    var pictureSize: CGSize {
        CGSize(width: session.reply.width, height: session.reply.height)
    }

    var takesInput: Bool {
        session.reply.inputAllowed
    }

    func send(_ input: [InputMessage]) -> Bool {
        session.send(input)
    }

    func stop() {
        session.stop()
    }
}

/// The pictures of a desktop that DaylightMedia plays, as the app shows
/// them.
private final class PlayingPictures: TimedDesktopPictures, CursorPictures, DisplayPictures {
    let cursor: LocalCursor
    #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
    private let benchmark = DeviceBenchmark.active
    private let attemptID = SessionLog.attemptID
    #endif
    private let media: DesktopMedia
    let frameRate: Int

    init(_ media: DesktopMedia, frameRate: Int, size: CGSize) {
        cursor = LocalCursor(picture: size)
        self.frameRate = frameRate
        self.media = media
    }

    func showTimed(_ show: (@Sendable (CVPixelBuffer, PictureStamp) -> Void)?) {
        guard let show else { return media.show(nil) }
        media.show { show($0.pixels, PictureStamp(number: $0.number, ticks: $0.ticks)) }
    }

    func followDisplays(_ take: (@Sendable (DesktopDisplays) -> Void)?) {
        media.followDisplays(take)
    }

    func chooseDisplay(_ id: UInt8) -> Bool {
        media.chooseDisplay(id)
    }

    func followCursor(_ take: (@Sendable (DesktopCursor) -> Void)?) {
        media.followCursor(take)
    }

    func followPointer(_ take: (@Sendable (ReportedPointer) -> Void)?) {
        guard let take else { return media.followPointer(nil) }
        media.followPointer { take(ReportedPointer($0)) }
    }
}

#if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
extension PlayingPictures: BenchmarkPictures {
    @MainActor func observe(_ pacer: PicturePacer) {
        if let attemptID { benchmark?.attach(pacer, attemptID: attemptID) }
    }
}
#endif

extension ReportedPointer {
    /// What the kit read from the Mac, as the app has it.
    init(_ place: PointerPlace) {
        switch place {
        case .shown(let x, let y): self = .shown(PicturePlace(x: x, y: y))
        case .elsewhere: self = .elsewhere
        }
    }
}
