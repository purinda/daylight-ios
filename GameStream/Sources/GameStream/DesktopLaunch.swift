import Foundation
import GameStreamCore
import Security

/// The picture and sound to ask a computer for.
public struct DesktopRequest: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let frameRate: Int
    public let kilobits: Int
    public let allowsHEVC: Bool
    /// Whether sound plays here. If not, the computer keeps playing it.
    public let playsSound: Bool

    public init(width: Int, height: Int, frameRate: Int, kilobits: Int, allowsHEVC: Bool, playsSound: Bool) {
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.kilobits = kilobits
        self.allowsHEVC = allowsHEVC
        self.playsSound = playsSound
    }

    /// Whether the streaming library and the decoder can take it.
    var isSupported: Bool {
        [width, height].allSatisfy { (2...4096).contains($0) && $0.isMultiple(of: 2) }
            && (1...240).contains(frameRate) && (1...500_000).contains(kilobits)
    }
}

/// A desktop the computer has started, and what the streaming library needs
/// to join it. The key is for this one time.
struct DesktopLaunch: Sendable {
    /// Where the computer proved who it is.
    let address: String
    let securePort: UInt16
    let protocolVersion: String
    let gfeVersion: String?
    /// The codecs it can send, as SCM flags.
    let codecs: UInt32
    let sessionURL: String?
    let key: Data
    let iv: Data
    let request: DesktopRequest
    /// Whether this started the desktop, rather than returned to it.
    let isFresh: Bool
}

/// Never prints the key.
extension DesktopLaunch: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "DesktopLaunch" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [], displayStyle: .struct) }
}

extension GameStreamClient {
    /// Has `computer` start its desktop, or return to it if it's running.
    ///
    /// The request to start is sent once. If its answer is lost the desktop
    /// may be running, and the next try returns to it.
    func launchDesktop(on computer: PairedComputer, _ request: DesktopRequest,
                       timeout: Duration = .seconds(30)) async throws(DesktopError) -> DesktopLaunch {
        guard request.isSupported else { throw .didNotStart(.unsupported) }
        let trust = try hosted { () throws(GameStreamError) in try computer.trust() }
        let proof = try await reach(computer)
        let secure = HostRequest(host: proof.host, port: proof.info.securePort, trust: trust)
        try Self.checkSupport(proof.info)

        let desktop = try await desktopID(secure, computer)
        var status = proof.info
        if let running = status.runningApp {
            guard running == desktop else { throw .otherAppRunning }
            // A computer resumes whatever is running, so look again before
            // sending it any keys.
            do throws(GameStreamError) {
                status = try await prove(computer, host: proof.host, securePort: status.securePort).info
            } catch { throw .host(error) }
            try Self.checkSupport(status)
            guard status.runningApp == nil || status.runningApp == desktop else { throw .otherAppRunning }
        }

        let isFresh = status.runningApp == nil
        let (key, keyID) = try Self.newKey()
        let hex = key.map { String(format: "%02x", $0) }.joined()
        let query = computer.credentials.query()
            + "&appid=\(desktop)&mode=\(request.width)x\(request.height)x\(request.frameRate)"
            + "&additionalStates=1&sops=0&rikey=\(hex)&rikeyid=\(keyID)"
            + "&localAudioPlayMode=\(request.playsSound ? 0 : 1)&surroundAudioInfo=196610&hdrMode=0"
            + "&remoteControllersBitmap=0&gcmap=0&gcpersist=0"
            + String(cString: LiGetLaunchUrlQueryParameters())
        let sessionURL: String?
        do throws(GameStreamError) {
            let answer = try await secure.send(isFresh ? "/launch" : "/resume", query: query, timeout: timeout)
            do throws(HostReplyError) {
                sessionURL = try HostReply(answer.body).sessionURL(isFresh: isFresh)
            } catch { throw GameStreamError(error) }
        } catch { throw DesktopError(starting: error) }
        return DesktopLaunch(address: proof.host, securePort: status.securePort,
                             protocolVersion: status.protocolVersion, gfeVersion: status.gfeVersion,
                             codecs: status.codecs ?? 0, sessionURL: sessionURL, key: key,
                             // The library reads the key's ID back from here.
                             iv: withUnsafeBytes(of: keyID.bigEndian) { Data($0) } + Data(count: 12),
                             request: request, isFresh: isFresh)
    }

    /// Ends a desktop that `launch` started, as when nobody got to see it.
    /// It's sent even if the task was cancelled, and may not arrive.
    func quitDesktop(_ launch: DesktopLaunch, on computer: PairedComputer,
                     timeout: Duration = .seconds(3)) async {
        await Task {
            guard let trust = try? computer.trust() else { return }
            _ = try? await HostRequest(host: launch.address, port: launch.securePort, trust: trust)
                .send("/cancel", query: computer.credentials.query(), timeout: timeout)
        }.value
    }

    private struct Reached {
        /// The address that answered. The rest goes there, not to a name
        /// that could lead elsewhere.
        let host: String
        let info: HostInfo
    }

    /// Has the computer prove who it is, at the address that last answered
    /// or else at its name.
    private func reach(_ computer: PairedComputer) async throws(DesktopError) -> Reached {
        guard let last = computer.lastIPv4, last != computer.host else {
            return try await reach(computer, at: computer.host)
        }
        do throws(DesktopError) {
            return try await reach(computer, at: last)
        } catch {
            switch error {
            case .host(.unreachable), .host(.timedOut), .host(.unverified):
                return try await reach(computer, at: computer.host)
            default: throw error
            }
        }
    }

    private func reach(_ computer: PairedComputer, at host: String) async throws(DesktopError) -> Reached {
        do throws(GameStreamError) {
            let info = try await info(host: host, port: computer.port)
            guard info.id == computer.id else { throw .unverified }
            let proof = try await prove(computer, host: host, securePort: info.securePort)
            return Reached(host: proof.address ?? host, info: proof.info)
        } catch { throw .host(error) }
    }

    private func desktopID(_ secure: HostRequest, _ computer: PairedComputer) async throws(DesktopError) -> Int32 {
        let reply: HostReply
        do throws(GameStreamError) {
            let answer = try await secure.send("/applist", query: computer.credentials.query(), timeout: timeout)
            do throws(HostReplyError) { reply = try HostReply(answer.body) } catch { throw GameStreamError(error) }
        } catch { throw .host(error) }
        return try reply.desktopID()
    }

    private func hosted<T>(_ work: () throws(GameStreamError) -> T) throws(DesktopError) -> T {
        do throws(GameStreamError) { return try work() } catch { throw .host(error) }
    }

    private static func checkSupport(_ info: HostInfo) throws(DesktopError) {
        // The library refuses hosts older than 7.1.431.
        let version = info.protocolVersion.split(separator: ".").prefix(3).compactMap { Int32($0) }
        guard let codecs = info.codecs, codecs & UInt32(SCM_H264) != 0,
              !version.lexicographicallyPrecedes([7, 1, 431]) else { throw .didNotStart(.unsupported) }
    }

    private static func newKey() throws(DesktopError) -> (Data, Int32) {
        var key = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, key.count, &key) == errSecSuccess else { throw .host(.failed) }
        return (Data(key), .random(in: .min ... .max))
    }
}

private extension HostReply {
    /// The one application named Desktop, which shows the whole screen.
    func desktopID() throws(DesktopError) -> Int32 {
        var desktops: [Int32] = []
        var ids: Set<Int32> = []
        for app in apps {
            guard let title = app["AppTitle"], let id = app["ID"].flatMap({ Int32($0) }), id > 0,
                  ids.insert(id).inserted else { throw .didNotStart(.invalidReply) }
            if title.caseInsensitiveCompare("Desktop") == .orderedSame { desktops.append(id) }
        }
        guard desktops.count == 1 else { throw .didNotStart(.noDesktop) }
        return desktops[0]
    }

    /// Where the stream is set up, if the host says. The library takes only
    /// the port from it, and whether it's encrypted.
    func sessionURL(isFresh: Bool) throws(HostReplyError) -> String? {
        guard fields[isFresh ? "gamesession" : "resume"] == "1" else { throw .invalid }
        guard let url = fields["sessionUrl0"] else { return nil }
        guard url.utf8.count <= 255, url.utf8.allSatisfy({ (33...126).contains($0) }),
              let parts = URLComponents(string: url), ["rtsp", "rtspenc"].contains(parts.scheme),
              parts.host?.isEmpty == false, let port = parts.port, (1...65535).contains(port),
              parts.user == nil, parts.password == nil, parts.path.isEmpty,
              parts.query == nil, parts.fragment == nil else { throw .invalid }
        return url
    }
}
