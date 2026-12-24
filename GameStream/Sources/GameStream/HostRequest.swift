import Foundation
import Network
import Security

/// Where a request goes, and what secures it.
struct HostRequest: Sendable {
    /// Whom TLS trusts, and who this device is. It accepts only the host
    /// with `certificate`, and shows this device's own to no other.
    struct Trust: @unchecked Sendable {
        // A SecIdentity never changes once made.
        let identity: SecIdentity
        let certificate: Data
    }

    struct Answer: Sendable {
        let body: Data
        /// The IPv4 address that answered.
        let address: String?
    }

    let host: String
    let port: UInt16
    /// Nil for a request over plain HTTP.
    var trust: Trust?

    /// Sends one request on a connection of its own, and returns the
    /// answer. It's sent at most once, whatever happens to the connection,
    /// since some requests start or stop things on the host.
    func send(_ path: String, query: String = "", post: Data? = nil, contentType: String? = nil,
              timeout: Duration) async throws(GameStreamError) -> Answer {
        let target = query.isEmpty ? path : "\(path)?\(query)"
        var head = "\(post == nil ? "GET" : "POST") \(target) HTTP/1.1\r\n"
        head += "Host: \(host):\(port)\r\nConnection: close\r\nAccept-Encoding: identity\r\n"
        if let post {
            head += "Content-Length: \(post.count)\r\n"
            if let contentType { head += "Content-Type: \(contentType)\r\n" }
        }
        let message = Data((head + "\r\n").utf8) + (post ?? Data())
        let exchange = Exchange(message)
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { exchange.start(to: self, timeout: timeout, $0) }
        } onCancel: {
            exchange.cancel()
        }
        return try result.get()
    }
}

/// One request and its answer. Everything it keeps belongs to its queue.
private final class Exchange: @unchecked Sendable {
    typealias Outcome = Result<HostRequest.Answer, GameStreamError>

    private let queue = DispatchQueue(label: "org.nerdstorm.daylight.ios.gamestream")
    private let message: Data
    private var connection: NWConnection?
    private var continuation: CheckedContinuation<Outcome, Never>?
    private var outcome: Outcome?
    private var timer: DispatchWorkItem?
    private var reply = HTTPReply()
    private var hasSent = false
    private var address: String?
    /// Whether the host showed the certificate it should have, and then
    /// asked for this device's. TLS isn't accepted without both.
    private var isTrusted = false
    private var askedForIdentity = false

    init(_ message: Data) {
        self.message = message
    }

    func start(to request: HostRequest, timeout: Duration, _ continuation: CheckedContinuation<Outcome, Never>) {
        queue.async { [self] in
            if let outcome { return continuation.resume(returning: outcome) }
            self.continuation = continuation
            guard let port = NWEndpoint.Port(rawValue: request.port), request.port != 0 else {
                return finish(.failure(.unreachable))
            }
            var tls: NWProtocolTLS.Options?
            if let trust = request.trust {
                guard let options = options(for: trust) else { return finish(.failure(.failed)) }
                tls = options
            }
            let tcp = NWProtocolTCP.Options()
            tcp.noDelay = true
            let parameters = NWParameters(tls: tls, tcp: tcp)
            // A private address could have a route over the mobile network,
            // where nobody would answer.
            parameters.prohibitedInterfaceTypes = [.cellular]
            (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
            let connection = NWConnection(host: NWEndpoint.Host(request.host), port: port, using: parameters)
            self.connection = connection
            let isSecure = tls != nil
            connection.stateUpdateHandler = { [weak self] in self?.changed(to: $0, isSecure: isSecure) }
            let timer = DispatchWorkItem { [weak self] in
                guard let self else { return }
                finish(.failure(isLocalNetworkDenied ? .localNetworkDenied : .timedOut))
            }
            self.timer = timer
            queue.asyncAfter(deadline: .now() + timeout.dispatchInterval, execute: timer)
            connection.start(queue: queue)
        }
    }

    func cancel() {
        queue.async { [self] in finish(.failure(.cancelled)) }
    }

    private func options(for trust: HostRequest.Trust) -> NWProtocolTLS.Options? {
        guard let identity = sec_identity_create(trust.identity) else { return nil }
        let options = NWProtocolTLS.Options()
        let security = options.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(security, .TLSv12)
        // Each connection proves both ends afresh.
        sec_protocol_options_set_tls_resumption_enabled(security, false)
        sec_protocol_options_set_tls_tickets_enabled(security, false)
        sec_protocol_options_set_verify_block(security, { [weak self] _, peer, accept in
            let chain = SecTrustCopyCertificateChain(sec_trust_copy_ref(peer).takeRetainedValue()) as? [SecCertificate]
            let matches = chain?.first.map { SecCertificateCopyData($0) as Data } == trust.certificate
            self?.isTrusted = matches
            accept(matches)
            if !matches { self?.finish(.failure(.unverified)) }
        }, queue)
        sec_protocol_options_set_challenge_block(security, { [weak self] _, answer in
            guard let self, isTrusted else { return answer(nil) }
            askedForIdentity = true
            answer(identity)
        }, queue)
        return options
    }

    private var isLocalNetworkDenied: Bool {
        connection?.currentPath?.unsatisfiedReason == .localNetworkDenied
    }

    private func changed(to state: NWConnection.State, isSecure: Bool) {
        guard outcome == nil else { return }
        switch state {
        case .ready where !hasSent:
            guard !isSecure || (isTrusted && askedForIdentity) else { return finish(.failure(.unverified)) }
            hasSent = true
            if case .hostPort(.ipv4(let ip), _) = connection?.currentPath?.remoteEndpoint {
                address = ip.rawValue.map(String.init).joined(separator: ".")
            }
            connection?.send(content: message, completion: .contentProcessed { [weak self] error in
                if let error { self?.fail(error) }
            })
            receive()
        case .waiting(let error):
            // The system may be asking about Local Network access, or a
            // route may be on its way. Nothing else changes by waiting, and
            // a request that was sent is never sent again.
            let isFinal = switch error {
            case .tls, .posix(.ECONNREFUSED): true
            default: hasSent
            }
            if isFinal, !isLocalNetworkDenied { return fail(error) }
            // Another try has to prove both ends again.
            if isSecure { (isTrusted, askedForIdentity) = (false, false) }
        case .failed(let error):
            fail(error)
        default:
            break
        }
    }

    private func receive() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 32 * 1024) { [weak self] data, _, isEnd, error in
            guard let self, outcome == nil else { return }
            do throws(GameStreamError) {
                if let body = try reply.receive(data, isEnd: isEnd && error == nil) {
                    return finish(.success(HostRequest.Answer(body: body, address: address)))
                }
            } catch {
                return finish(.failure(error))
            }
            if let error { fail(error) } else { receive() }
        }
    }

    private func fail(_ error: NWError) {
        if isLocalNetworkDenied { return finish(.failure(.localNetworkDenied)) }
        // The right host asked who this is, and didn't like the answer.
        if case .tls = error, isTrusted, askedForIdentity { return finish(.failure(.notPaired)) }
        finish(.failure(GameStreamError(error)))
    }

    private func finish(_ result: Outcome) {
        guard outcome == nil else { return }
        outcome = result
        timer?.cancel()
        timer = nil
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        continuation?.resume(returning: result)
        continuation = nil
    }
}

private extension Duration {
    var dispatchInterval: DispatchTimeInterval {
        let (seconds, attoseconds) = components
        return .nanoseconds(Int(seconds) * 1_000_000_000 + Int(attoseconds / 1_000_000_000))
    }
}
