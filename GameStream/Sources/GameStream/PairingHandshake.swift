import Foundation
import GameStreamCore

/// Pairing with one host, step by step. The streaming library makes each
/// request and checks each reply, and this sends them.
final class PairingHandshake {
    private let credentials: ClientCredentials
    private let context: OpaquePointer

    init(credentials: ClientCredentials, pin: String, deviceName: String,
         protocolVersion: String) throws(GameStreamError) {
        // The library puts the name into the request as it is.
        guard let name = deviceName.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { throw .failed }
        let context = pin.withCString { pin in
            name.withCString { name in
                credentials.uniqueID.withCString { id in
                    protocolVersion.withCString { version in
                        (credentials.certificate + Data([0])).withUnsafeBytes { certificate in
                            (credentials.privateKey + Data([0])).withUnsafeBytes { key in
                                // The library keeps its own copy of each.
                                var config = PAIRING_CONFIG()
                                config.pin = pin
                                config.clientCertPem = certificate.bindMemory(to: CChar.self).baseAddress
                                config.clientKeyPem = key.bindMemory(to: CChar.self).baseAddress
                                config.uniqueId = id
                                config.clientDeviceName = name
                                config.appVersion = version
                                return LiAllocatePairingContext(&config)
                            }
                        }
                    }
                }
            }
        }
        guard let context else { throw .failed }
        self.context = context
        self.credentials = credentials
    }

    deinit {
        LiFreePairingContext(context)
    }

    /// Pairs with the host at `host`, whose owner has until `pinDeadline` to enter
    /// the PIN there. Returns the certificate the host proved is its own.
    ///
    /// Whenever it fails after the host heard of it, or is cancelled, it
    /// asks the host to forget the request.
    func run(host: String, port: UInt16, securePort: UInt16,
             pinDeadline: ContinuousClock.Instant) async throws(GameStreamError) -> Data {
        let identity = try credentials.identity()
        var certificate: Data?
        var reply: Data?
        var failure: GameStreamError?
        while true {
            if Task.isCancelled {
                reply = nil
                failure = .cancelled
            }
            var next: PHTTP_REQUEST_DATA?
            let status = if let reply {
                reply.withUnsafeBytes {
                    LiNextPairingStep(context, &next, $0.bindMemory(to: UInt8.self).baseAddress, $0.count)
                }
            } else {
                LiNextPairingStep(context, &next, nil, 0)
            }
            guard status == LI_PS_SEND_REQ, let next else {
                if let failure { throw failure }
                guard status == LI_PS_OK, let certificate else { throw Self.error(status) }
                return certificate
            }
            defer { LiFreeHttpRequestData(next) }
            let step = next.pointee
            let path = String(cString: step.path)
            let query = step.query.map { String(cString: $0) } ?? ""
            reply = nil
            if path == "/unpair" {
                // Cleaning up has to work in a cancelled task too. A host
                // that doesn't know this request refuses it, and forgets
                // the pairing by itself in a while.
                _ = await Task.detached {
                    try? await HostRequest(host: host, port: port).send(path, query: query, timeout: .seconds(1))
                }.value
                continue
            }
            let waitsForPIN = step.timeoutMs == 0
            let timeout: Duration
            if waitsForPIN {
                timeout = ContinuousClock.now.duration(to: pinDeadline)
                // This is the first request. If it never goes out, there
                // is nothing to withdraw with /unpair.
                guard timeout > .zero else { throw .pinExpired }
            } else {
                timeout = .milliseconds(Int(step.timeoutMs))
            }
            do throws(GameStreamError) {
                var request = HostRequest(host: host, port: port)
                if step.useHttps {
                    guard let pem = step.unverifiedCertPem,
                          let der = ClientCredentials.certificateDER(Data(bytes: pem, count: strlen(pem)))
                    else { throw .invalidReply }
                    request = HostRequest(host: host, port: securePort,
                                          trust: HostRequest.Trust(identity: identity, certificate: der))
                    certificate = der
                }
                let answer = try await request.send(
                    path, query: query, post: step.postBody.map { Data(bytes: $0, count: step.postBodyLength) },
                    contentType: step.contentType.map { String(cString: $0) },
                    timeout: timeout
                )
                try Self.check(answer.body)
                reply = answer.body
            } catch {
                failure = waitsForPIN ? error.waitingForPIN(until: pinDeadline) : error
            }
        }
    }

    /// Refuses a reply the library shouldn't go on with.
    private static func check(_ body: Data) throws(GameStreamError) {
        let reply: HostReply
        do throws(HostReplyError) { reply = try HostReply(body) } catch {
            throw switch error {
            case .refused(408): .pinExpired
            case .refused(409), .refused(503): .busy
            case .refused: .declined
            case .invalid: .invalidReply
            }
        }
        guard reply.apps.isEmpty, let paired = reply.fields["paired"], paired == "0" || paired == "1" else {
            throw .invalidReply
        }
    }

    private static func error(_ status: Int32) -> GameStreamError {
        switch status {
        case LI_PS_INCORRECT_PIN: .wrongPIN
        case LI_PS_ALREADY_IN_PROGRESS: .busy
        // What the host sent didn't prove that it has its certificate's key.
        case LI_PS_CRYPTO_ERROR: .unverified
        case LI_PS_INVALID_RESP, LI_PS_MISSING_RESP: .invalidReply
        default: .declined
        }
    }
}

extension GameStreamError {
    /// Sunshine can close an unanswered request without a reply before
    /// the local timeout callback runs. An earlier drop is a network failure.
    func waitingForPIN(until deadline: ContinuousClock.Instant) -> Self {
        switch self {
        case .timedOut: .pinExpired
        case .unreachable where ContinuousClock.now >= deadline: .pinExpired
        default: self
        }
    }
}
