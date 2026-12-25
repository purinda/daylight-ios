import Foundation

/// Talks to computers running Sunshine or another GameStream host on this
/// network: asks what they are, pairs, and checks who they are.
public struct GameStreamClient: Sendable {
    /// The port a host takes requests on, unless it's set to another.
    public static let port: UInt16 = 47989
    /// How long a host keeps a request to pair while its owner enters the
    /// PIN, as Sunshine does.
    public static let pinTime: Duration = .seconds(300)

    /// What a host that lists devices calls this one while it pairs.
    private let deviceName: String
    let timeout: Duration
    private let pinTime: Duration

    /// `timeout` is how long each request may take. `deviceName` is what a
    /// host that lists the devices asking to pair calls this one.
    public init(deviceName: String, timeout: Duration = .seconds(5)) {
        self.init(deviceName: deviceName, timeout: timeout, pinTime: Self.pinTime)
    }

    init(deviceName: String, timeout: Duration, pinTime: Duration) {
        self.deviceName = deviceName
        self.timeout = timeout
        self.pinTime = pinTime
    }

    /// The address of Sunshine's web page, where its owner enters the PIN.
    /// It's on the port after the one for requests.
    public static func webPage(host: String, port: UInt16) -> String {
        "https://\(host):\(Int(port) + 1)"
    }

    /// Asks the computer at `host` what it is. Nothing proves the answer.
    public func info(host: String, port: UInt16) async throws(GameStreamError) -> HostInfo {
        let answer = try await HostRequest(host: host, port: port).send("/serverinfo", timeout: timeout)
        do throws(HostReplyError) { return try HostInfo(serverInfo: answer.body) } catch { throw GameStreamError(error) }
    }

    /// Pairs with the computer with ID `id`, at `host`, whose owner enters
    /// `pin` there. Returns the pairing once the computer has proved who it
    /// is and that it accepts this device.
    ///
    /// If another computer answers there, it's never asked, and pairing
    /// fails as when nothing does. Cancelling the task withdraws the
    /// request.
    public func pair(with id: UUID, host: String, port: UInt16,
                     pin: String) async throws(GameStreamError) -> PairedComputer {
        // The PIN is already on screen while we check the host and make
        // credentials. Do not restart its clock when we send /pair.
        let pinDeadline = ContinuousClock.now + pinTime
        let info = try await info(host: host, port: port)
        guard info.id == id else { throw .unreachable }
        guard !info.isDaylight else { throw .daylightMac }
        let credentials = try ClientCredentials.make()
        let handshake = try PairingHandshake(credentials: credentials, pin: pin, deviceName: deviceName,
                                             protocolVersion: info.protocolVersion)
        let certificate = try await handshake.run(host: host, port: port, securePort: info.securePort,
                                                  pinDeadline: pinDeadline)
        let computer = PairedComputer(id: id, name: info.name, host: host, port: port,
                                      certificate: certificate, credentials: credentials)
        // Its word that it's paired counts only over the pinned connection.
        let proof = try await prove(computer, host: host, securePort: info.securePort)
        guard !proof.info.isDaylight else { throw .daylightMac }
        return computer.found(proof, host: host, port: port)
    }

    /// Has the computer at `host` prove that it's `computer`, and that it
    /// still accepts this device. Returns the pairing with the name and
    /// address it has now, to be kept in place of this one.
    ///
    /// Throws `unverified` if another computer answers, and `notPaired` if
    /// the computer no longer accepts this device.
    public func check(_ computer: PairedComputer, host: String,
                      port: UInt16) async throws(GameStreamError) -> PairedComputer {
        let info = try await info(host: host, port: port)
        guard info.id == computer.id else { throw .unverified }
        return computer.found(try await prove(computer, host: host, securePort: info.securePort), host: host, port: port)
    }

    /// Looks for `computer` where it was last found: at its host name, then
    /// at the IPv4 address that last answered.
    public func find(_ computer: PairedComputer) async throws(GameStreamError) -> PairedComputer {
        do throws(GameStreamError) {
            return try await check(computer, host: computer.host, port: computer.port)
        } catch {
            guard error != .cancelled, error != .localNetworkDenied,
                  let last = computer.lastIPv4, last != computer.host else { throw error }
            var found = try await check(computer, host: last, port: computer.port)
            found.host = computer.host
            return found
        }
    }

    struct Proof {
        let info: HostInfo
        let address: String?
    }

    /// What `computer` says about itself over a connection that only it can
    /// answer.
    func prove(_ computer: PairedComputer, host: String,
                       securePort: UInt16) async throws(GameStreamError) -> Proof {
        let answer = try await HostRequest(host: host, port: securePort, trust: computer.trust())
            .send("/serverinfo", query: computer.credentials.query(), timeout: timeout)
        let info: HostInfo
        do throws(HostReplyError) { info = try HostInfo(serverInfo: answer.body) } catch { throw GameStreamError(error) }
        guard info.id == computer.id, info.securePort == securePort else { throw .unverified }
        guard info.acceptsDevice else { throw .notPaired }
        return Proof(info: info, address: answer.address)
    }
}

extension ClientCredentials {
    /// What each request from a paired device starts with.
    func query(_ request: UUID = UUID()) -> String {
        "uniqueid=\(uniqueID)&uuid=\(request.uuidString.replacingOccurrences(of: "-", with: ""))"
    }
}

extension PairedComputer {
    /// Trusts this computer alone.
    func trust() throws(GameStreamError) -> HostRequest.Trust {
        HostRequest.Trust(identity: try credentials.identity(), certificate: certificate)
    }
}

private extension PairedComputer {
    func found(_ proof: GameStreamClient.Proof, host: String, port: UInt16) -> PairedComputer {
        updated(name: proof.info.name, host: host, port: port, lastIPv4: proof.address ?? lastIPv4)
    }
}
