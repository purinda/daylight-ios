import CommonCrypto
import CryptoKit
import Foundation
import Security
@testable import GameStream

/// A GameStream host for tests, on this device alone. It does the host's
/// half of pairing as Sunshine does, checking what the client sends.
final class StandInHost: @unchecked Sendable {
    enum Behavior: Equatable, Sendable {
        case normal
        /// Someone entered another PIN.
        case wrongPIN
        /// Nobody has entered the PIN yet.
        case waitsForPIN
        /// Sunshine may close the connection without returning a status.
        case dropsPINRequest(lookupDelay: TimeInterval)
        /// It answers a request to pair with this status.
        case refusesPairing(Int)
        /// It can't prove that the certificate it sent is its own.
        case badSignature
        /// It gives another ID over TLS than it does before pairing.
        case changesID
        /// It no longer accepts this device, and says so in its reply.
        case removedDevice
        /// As above, but with a refusal.
        case refusesDevice
        /// It's a Mac with a Daylight that says so only once paired.
        case olderDaylight
        /// It's a Mac with a Daylight that says so to anyone.
        case daylight
    }

    /// What it does once paired, when asked for its desktop.
    struct Desktop: Sendable {
        /// Each application's name and ID, as the host writes them.
        var apps = [("Steam", "7"), ("Desktop", "42")]
        var running = 0
        /// What is running once its applications were listed.
        var runningAfterList: Int?
        var codecs = "769"
        var version = "7.1.431.-1"
        var launchStatus = 200
        /// What a launch says apart from its status.
        var launchReply: String?
        /// It starts the desktop, but the answer never arrives.
        var losesLaunchReply = false
    }

    let id = UUID()
    let deviceName = "Daylight on iPhone"
    let pin = "4821"
    private let queue = DispatchQueue(label: "test.gamestream")
    private let credentials: ClientCredentials
    private var http: LoopbackServer!
    private var https: LoopbackServer!

    // These belong to `queue`.
    private var behavior: Behavior = .normal
    private var desktop = Desktop()
    private var requests: [String] = []
    private var launches: [[String: String]] = []
    private var devices: [String] = []
    private var clientID: String?
    private var clientCertificate = Data()
    private var isPaired = false
    private var key = Data()
    private var clientHash = Data()
    private let challenge = Data(repeating: 7, count: 16)
    private let secret = Data(repeating: 8, count: 16)
    private let waiting = AsyncStream<Void>.makeStream()

    /// `swapsCertificate` has it use another certificate over TLS than the
    /// one it sent while pairing.
    init(swapsCertificate: Bool = false) throws {
        credentials = try .make()
        let secure = swapsCertificate ? try ClientCredentials.make() : credentials
        https = try LoopbackServer(queue: queue, identity: secure.identity(), accepts: { [weak self] certificate in
            self?.isPaired == true && certificate == self?.clientCertificate
        }, handle: { [weak self] path, query in try self?.answer(path, query, isSecure: true) })
        http = try LoopbackServer(queue: queue) { [weak self] path, query in
            try self?.answer(path, query, isSecure: false)
        }
    }

    var port: UInt16 { http.port }
    /// Each request it had, "TLS" first for those over TLS.
    var history: [String] { queue.sync { requests } }
    /// The names the device gave while pairing.
    var deviceNames: Set<String> { queue.sync { Set(devices) } }

    func behave(_ behavior: Behavior) {
        queue.sync { self.behavior = behavior }
    }

    /// What each request to start or resume the desktop asked for.
    var launchQueries: [[String: String]] { queue.sync { launches } }

    func setDesktop(_ change: @Sendable (inout Desktop) -> Void) {
        queue.sync { change(&desktop) }
    }

    /// Returns once a request to pair waits for its PIN.
    func untilWaitingForPIN() async {
        for await _ in waiting.stream { return }
    }

    func pair(id: UUID? = nil, pin: String? = nil, pinTime: Duration = .seconds(10)) async throws(GameStreamError) -> PairedComputer {
        try await GameStreamClient(deviceName: deviceName, timeout: .seconds(5), pinTime: pinTime)
            .pair(with: id ?? self.id, host: "127.0.0.1", port: port, pin: pin ?? self.pin)
    }

    private func answer(_ path: String, _ query: [String: String], isSecure: Bool) throws -> String? {
        requests.append((isSecure ? "TLS " : "") + path)
        if isSecure {
            guard query["uniqueid"] == clientID, query["uuid"]?.count == 32 else { throw FixtureError.request }
            if behavior == .refusesDevice { return #"<root status_code="401" status_message="anything"/>"# }
        }
        let fields: String
        switch (isSecure, path) {
        case (_, "/serverinfo"):
            if case .dropsPINRequest(let delay) = behavior { Thread.sleep(forTimeInterval: delay) }
            let id = isSecure && behavior == .changesID ? UUID() : id
            let isDaylight = behavior == .daylight || (isSecure && behavior == .olderDaylight)
            fields = """
                <hostname>gaming-pc</hostname><uniqueid>\(id)</uniqueid><HttpsPort>\(https.port)</HttpsPort>
                <PairStatus>\(isSecure && behavior != .removedDevice ? 1 : 0)</PairStatus>
                <appversion>\(desktop.version)</appversion><GfeVersion>3.23.0.74</GfeVersion>
                <ServerCodecModeSupport>\(desktop.codecs)</ServerCodecModeSupport>
                <currentgame>\(desktop.running)</currentgame>
                <state>SUNSHINE_SERVER_\(desktop.running == 0 ? "FREE" : "BUSY")</state>
                \(isDaylight ? "<DaylightHostVersion>1</DaylightHostVersion>" : "")
                """
        case (false, "/pair"):
            switch behavior {
            case .dropsPINRequest: throw FixtureError.dropConnection
            case .waitsForPIN:
                waiting.continuation.yield()
                return nil
            case .refusesPairing(let status): return #"<root status_code="\#(status)"/>"#
            default: fields = try pair(query)
            }
        case (false, "/unpair"): return #"<root status_code="404"/>"#
        case (true, "/pair"):
            guard query["phrase"] == "pairchallenge" else { throw FixtureError.request }
            fields = "<paired>1</paired>"
        case (true, "/applist"):
            fields = desktop.apps.map { "<App><AppTitle>\($0.0)</AppTitle><ID>\($0.1)</ID></App>" }.joined()
            if let running = desktop.runningAfterList { desktop.running = running }
        case (true, "/launch"), (true, "/resume"):
            launches.append(query)
            guard desktop.launchStatus == 200 else { return #"<root status_code="\#(desktop.launchStatus)"/>"# }
            desktop.running = Int(query["appid"] ?? "") ?? 0
            if desktop.losesLaunchReply { return nil }
            fields = desktop.launchReply ?? (path == "/launch" ? "<gamesession>1</gamesession>" : "<resume>1</resume>")
                + "<sessionUrl0>rtsp://127.0.0.1:48010</sessionUrl0>"
        case (true, "/cancel"):
            desktop.running = 0
            fields = "<cancel>1</cancel>"
        default: throw FixtureError.request
        }
        return #"<?xml version="1.0" encoding="utf-8"?><root status_code="200">\#(fields)</root>"#
    }

    private func pair(_ query: [String: String]) throws -> String {
        guard query["updateState"] == "1", let device = query["devicename"], let id = query["uniqueid"], !id.isEmpty else {
            throw FixtureError.request
        }
        devices.append(device)
        let paired = "<paired>1</paired>"
        if query["phrase"] == "getservercert" {
            clientID = id
            isPaired = false
            guard let certificate = ClientCredentials.certificateDER(try Data(hex: query["clientcert"])) else {
                throw FixtureError.request
            }
            clientCertificate = certificate
            let entered = behavior == .wrongPIN ? "0000" : pin
            key = Data(SHA256.hash(data: try Data(hex: query["salt"]) + Data(entered.utf8)).prefix(16))
            return paired + "<plaincert>\(credentials.certificate.hex)</plaincert>"
        }
        guard id == clientID, let own = ClientCredentials.certificateDER(credentials.certificate) else {
            throw FixtureError.request
        }
        if let sent = query["clientchallenge"] {
            // A certificate ends with its 256-byte signature.
            let digest = SHA256.hash(data: try crypt(Data(hex: sent), kCCDecrypt) + own.suffix(256) + secret)
            return paired + "<challengeresponse>\(try crypt(Data(digest) + challenge, kCCEncrypt).hex)</challengeresponse>"
        }
        if let sent = query["serverchallengeresp"] {
            clientHash = try crypt(Data(hex: sent), kCCDecrypt)
            var privateKey: SecKey?
            guard try SecIdentityCopyPrivateKey(credentials.identity(), &privateKey) == errSecSuccess, let privateKey,
                  var signature = SecKeyCreateSignature(privateKey, .rsaSignatureMessagePKCS1v15SHA256,
                                                        secret as CFData, nil) as Data? else { throw FixtureError.crypto }
            if behavior == .badSignature { signature[0] ^= 1 }
            return paired + "<pairingsecret>\((secret + signature).hex)</pairingsecret>"
        }
        let signed = try Data(hex: query["clientpairingsecret"])
        let nonce = signed.prefix(16)
        guard let certificate = SecCertificateCreateWithData(nil, clientCertificate as CFData),
              let publicKey = SecCertificateCopyKey(certificate),
              SecKeyVerifySignature(publicKey, .rsaSignatureMessagePKCS1v15SHA256, nonce as CFData,
                                    Data(signed.dropFirst(16)) as CFData, nil),
              Data(SHA256.hash(data: challenge + clientCertificate.suffix(256) + nonce)) == clientHash
        else { throw FixtureError.crypto }
        isPaired = true
        return paired
    }

    private func crypt(_ bytes: Data, _ operation: Int) throws -> Data {
        var output = [UInt8](repeating: 0, count: bytes.count)
        var written = 0
        let status = key.withUnsafeBytes { key in
            bytes.withUnsafeBytes { input in
                CCCrypt(CCOperation(operation), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode),
                        key.baseAddress, key.count, nil, input.baseAddress, input.count, &output, input.count, &written)
            }
        }
        guard status == kCCSuccess, written == bytes.count else { throw FixtureError.crypto }
        return Data(output)
    }
}

extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }

    init(hex: String?) throws {
        guard let hex, hex.utf8.count.isMultiple(of: 2) else { throw FixtureError.request }
        self.init()
        var rest = hex[...]
        while !rest.isEmpty {
            guard let byte = UInt8(rest.prefix(2), radix: 16) else { throw FixtureError.request }
            append(byte)
            rest = rest.dropFirst(2)
        }
    }
}
