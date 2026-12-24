import Foundation
import Network
import Security

enum FixtureError: Error { case server, request, crypto, dropConnection }

/// An HTTP server for tests, on a port of its own that only this device can
/// reach.
final class LoopbackServer: @unchecked Sendable {
    /// Answers a request, or returns nil to leave it waiting.
    typealias Handler = @Sendable (_ path: String, _ query: [String: String]) throws -> String?

    private let listener: NWListener
    private let queue: DispatchQueue
    private let handle: Handler
    // Belongs to `queue`.
    private var waiting: [NWConnection] = []

    var port: UInt16 { listener.port?.rawValue ?? 0 }

    /// Serves over TLS as `identity`, to the clients whose certificates
    /// `accepts` takes, or over plain HTTP without one.
    init(queue: DispatchQueue, identity: SecIdentity? = nil, version: tls_protocol_version_t = .TLSv13,
         accepts: @escaping @Sendable (Data) -> Bool = { _ in false }, handle: @escaping Handler) throws {
        self.queue = queue
        self.handle = handle
        var tls: NWProtocolTLS.Options?
        if let identity {
            guard let local = sec_identity_create(identity) else { throw FixtureError.crypto }
            let options = NWProtocolTLS.Options()
            let security = options.securityProtocolOptions
            sec_protocol_options_set_max_tls_protocol_version(security, version)
            sec_protocol_options_set_local_identity(security, local)
            sec_protocol_options_set_peer_authentication_required(security, true)
            sec_protocol_options_set_verify_block(security, { _, peer, accept in
                let chain = SecTrustCopyCertificateChain(sec_trust_copy_ref(peer).takeRetainedValue()) as? [SecCertificate]
                accept(chain?.first.map { accepts(SecCertificateCopyData($0) as Data) } == true)
            }, queue)
            tls = options
        }
        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = {
            switch $0 {
            case .ready, .failed: ready.signal()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: queue)
            self?.read(connection, Data())
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, port != 0 else { throw FixtureError.server }
    }

    deinit {
        listener.cancel()
        for connection in waiting { connection.cancel() }
    }

    private func read(_ connection: NWConnection, _ received: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, isEnd, error in
            guard let self, let data, error == nil else { return connection.cancel() }
            let received = received + data
            guard received.range(of: Data("\r\n\r\n".utf8)) != nil else {
                return isEnd || received.count > 32 * 1024 ? connection.cancel() : read(connection, received)
            }
            let body: String
            do {
                guard let reply = try answer(received) else { return waiting.append(connection) }
                body = reply
            } catch {
                return connection.cancel()
            }
            let head = "HTTP/1.1 200 OK\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
            connection.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }

    private func answer(_ request: Data) throws -> String? {
        let line = String(decoding: request, as: UTF8.self).split(separator: " ", maxSplits: 2)
        guard line.count == 3, line[0] == "GET", let parts = URLComponents(string: String(line[1])) else {
            throw FixtureError.request
        }
        var query: [String: String] = [:]
        for item in parts.queryItems ?? [] {
            guard query.updateValue(item.value ?? "", forKey: item.name) == nil else { throw FixtureError.request }
        }
        return try handle(parts.path, query)
    }
}
