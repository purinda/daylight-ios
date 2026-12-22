import DaylightDirect
import DaylightIdentity
import DaylightInput
import DaylightMedia
import DaylightPairing
import Network

/// Opens a paired Mac's desktop over the network: a direct connection that
/// proves both ends with DaylightDirect, a launch over it, and then
/// DaylightMedia plays what the Mac sends.
///
/// Each step gives up when the task is cancelled, and a step that fails
/// closes the connection, so nothing is left running after `open` throws.
struct DirectDialer: DesktopDialing {
    /// Opens the connection to a Mac at an address on this network.
    typealias Connecting = @Sendable (DirectConnector, IPv4Address) async throws(DirectConnectionError) -> DirectLink

    private let identity: DeviceIdentity
    private let connect: Connecting

    /// Connects as this device, with the identity it paired with. Only
    /// tests give `connect`, to reach a host that listens on a port of its
    /// own.
    init(identity: DeviceIdentity,
         connect: @escaping Connecting = { connector, address throws(DirectConnectionError) in
             try await connector.connect(onLocalNetworkAt: address)
         }) {
        self.identity = identity
        self.connect = connect
    }

    func open(_ request: LaunchRequest, on host: PairedHost, at address: IPv4Address,
              ended: @escaping @Sendable (EndReason) -> Void) async throws(DialFailure) -> any OpenDesktop {
        let connector: DirectConnector
        do {
            connector = try DirectConnector(to: host.hostID, certificate: host.certificate, as: identity)
        } catch {
            throw .identity
        }
        let link: DirectLink
        do {
            link = try await connect(connector, address)
        } catch {
            throw .connection(error)
        }
        do {
            let session = try await DirectSession.launch(request, over: link)
            return PlayingDesktop(session: session, media: try await DesktopMedia.play(session, ended: ended))
        } catch {
            throw .launch(error)
        }
    }
}

/// A desktop that DaylightMedia plays.
private struct PlayingDesktop: OpenDesktop {
    let session: DirectSession
    /// Its pictures.
    let media: DesktopMedia

    func send(_ input: [InputMessage]) -> Bool {
        session.send(input)
    }

    func stop() {
        session.stop()
    }
}
