import Foundation
import Network
import os
@testable import Daylight
@testable import DaylightAccount

/// An HTTP server on 127.0.0.1 that answers one request on each connection,
/// so that a test's requests cross a real connection without leaving this
/// device.
final class LoopbackServer: Sendable {
    struct Request: Sendable {
        let method: String
        /// The path and query, as sent.
        let target: String
        /// By name in lowercase.
        let headers: [String: String]
        let body: Data
    }

    struct Reply: Sendable {
        var status: Int
        var headers: [String: String] = [:]
        var body = Data()
    }

    let port: UInt16
    private let listener: NWListener

    /// Listens on a free port. `answer` gives each request's reply, or nil
    /// to close the connection without one.
    static func start(answering answer: @escaping @Sendable (Request) async -> Reply?) async throws -> LoopbackServer {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)
        let queue = DispatchQueue(label: "org.nerdstorm.daylight.ios.tests.loopback")
        listener.newConnectionHandler = { connection in
            connection.start(queue: queue)
            read(from: connection, after: Data(), answer)
        }
        let waiting = OSAllocatedUnfairLock<CheckedContinuation<Void, any Error>?>(initialState: nil)
        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, any Error>) in
            waiting.withLock { $0 = ready }
            listener.stateUpdateHandler = { state in
                let outcome: Result<Void, any Error>? = switch state {
                case .ready: .success(())
                case .failed(let error): .failure(error)
                case .cancelled: .failure(CancellationError())
                default: nil
                }
                guard let outcome else { return }
                waiting.withLock { ready in
                    ready?.resume(with: outcome)
                    ready = nil
                }
            }
            listener.start(queue: queue)
        }
        guard let port = listener.port?.rawValue else { throw POSIXError(.EADDRNOTAVAIL) }
        return LoopbackServer(listener: listener, port: port)
    }

    private init(listener: NWListener, port: UInt16) {
        self.listener = listener
        self.port = port
    }

    /// Stops listening, so that the port refuses connections.
    func stop() {
        listener.cancel()
    }

    private static func read(from connection: NWConnection, after earlier: Data,
                             _ answer: @escaping @Sendable (Request) async -> Reply?) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, isComplete, error in
            let received = earlier + (data ?? Data())
            if let request = Request(received) {
                Task {
                    guard let reply = await answer(request) else { return connection.cancel() }
                    connection.send(content: reply.bytes, contentContext: .finalMessage, isComplete: true,
                                    completion: .contentProcessed { _ in connection.cancel() })
                }
            } else if isComplete || error != nil {
                connection.cancel()
            } else {
                read(from: connection, after: received, answer)
            }
        }
    }
}

private extension LoopbackServer.Request {
    /// The request in `bytes`, once all of it is there.
    init?(_ bytes: Data) {
        guard let end = bytes.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        var lines = String(decoding: bytes[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let line = lines.removeFirst().split(separator: " ")
        guard line.count == 3 else { return nil }
        var headers: [String: String] = [:]
        for header in lines {
            let parts = header.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { return nil }
            headers[parts[0].lowercased()] = parts[1].trimmingCharacters(in: .whitespaces)
        }
        let body = bytes[end.upperBound...]
        guard body.count >= Int(headers["content-length"] ?? "0") ?? 0 else { return nil }
        self.init(method: String(line[0]), target: String(line[1]), headers: headers, body: Data(body))
    }
}

private extension LoopbackServer.Reply {
    var bytes: Data {
        var head = "HTTP/1.1 \(status) Answer\r\nContent-Length: \(body.count)\r\nConnection: close\r\n"
        for (name, value) in headers { head += "\(name): \(value)\r\n" }
        return Data((head + "\r\n").utf8) + body
    }
}

/// A stand-in for Daylight's account service on 127.0.0.1, with one made-up
/// account. It answers as `docs/apple-auth.md` in the coordinator's
/// repository says the service does, unless a test tells it to fail, and it
/// never contacts Apple: the two codes below are all it knows of Apple.
@MainActor
final class LoopbackCoordinator {
    enum Route: Hashable, Sendable, CaseIterable {
        case nonce, exchange, session, signOut, delete, hosts

        init?(method: String, target: String) {
            switch (method, target) {
            case ("POST", "/v1/auth/apple/native/start"): self = .nonce
            case ("POST", "/v1/auth/apple/native/exchange"): self = .exchange
            case ("GET", "/v1/auth/session"): self = .session
            case ("DELETE", "/v1/auth/session"): self = .signOut
            case ("POST", "/v1/auth/account/delete"): self = .delete
            case ("GET", "/v1/hosts"): self = .hosts
            default: return nil
            }
        }
    }

    /// What a request gets in place of the service's own answer. Nothing
    /// changes at the service.
    enum Fault: Sendable {
        /// This status with no body, as from a proxy or a failing service.
        case status(Int, headers: [String: String] = [:])
        /// The connection closes with no answer.
        case hangUp
    }

    /// A request as it arrived.
    struct Request: Sendable {
        /// Nil for a request the service has no route for.
        let route: Route?
        let target: String
        /// The session token it carried, if any.
        let token: String?
        let body: Data
    }

    /// The code Apple's sheet gives for the Apple Account that this account
    /// belongs to, and the code for another Apple Account.
    static let ownCode = Data("code-for-this-apple-account".utf8)
    static let otherCode = Data("code-for-another-apple-account".utf8)

    let origin: CoordinatorOrigin
    /// Every request, in the order they arrived.
    private(set) var requests: [Request] = []
    /// The sessions the service accepts, by token, with when each expires.
    private(set) var sessions: [String: Int64] = [:]
    /// The Macs on the account that are hosting.
    var hosts: [(id: UUID, name: String)] = []
    /// Optional authenticated requests for a cross-process desktop test.
    var rendezvous: ((LoopbackServer.Request) -> LoopbackServer.Reply)?
    private var nonces: Set<String> = []
    private var faults: [Route: [Fault]] = [:]
    private let gates = Dictionary(uniqueKeysWithValues: Route.allCases.map { ($0, Gate()) })
    private var minted = 0
    private var server: LoopbackServer?

    static func start() async throws -> LoopbackCoordinator {
        let answers = Answers()
        let server = try await LoopbackServer.start { await answers.coordinator?.answer($0) }
        let origin = try CoordinatorOrigin(URL(string: "http://127.0.0.1:\(server.port)")!)
        let coordinator = LoopbackCoordinator(origin: origin, server: server)
        await answers.connect(to: coordinator)
        return coordinator
    }

    private init(origin: CoordinatorOrigin, server: LoopbackServer) {
        self.origin = origin
        self.server = server
    }

    /// Stops the service, so that nothing answers at its address.
    func stop() {
        server?.stop()
        server = nil
        for gate in gates.values {
            gate.holds = false
            gate.letGo()
        }
    }

    /// Where a request on `route` waits before it's answered, while the
    /// gate holds.
    func gate(_ route: Route) -> Gate {
        gates[route]!
    }

    /// Answers the next requests on `route` with `faults`, one each in the
    /// order they arrive, and after those as the service does.
    func fail(_ route: Route, with faults: Fault...) {
        self.faults[route, default: []] += faults
    }

    /// Fails every request on `route` from now on.
    func keepFailing(_ route: Route, with fault: Fault) {
        faults[route] = Array(repeating: fault, count: 1000)
    }

    /// Answers requests on `route` as the service does again.
    func stopFailing(_ route: Route) {
        faults[route] = nil
    }

    /// Accepts `session` as one of the account's, though the service didn't
    /// make it.
    func accept(_ session: AccountSession) {
        sessions[session.token.value] = Int64(session.expiresAt.timeIntervalSince1970)
    }

    /// Ends every session, as deleting the account does.
    func endSessions() {
        sessions = [:]
    }

    /// The requests that arrived on `route`.
    func requests(on route: Route) -> [Request] {
        requests.filter { $0.route == route }
    }

    fileprivate func answer(_ request: LoopbackServer.Request) async -> LoopbackServer.Reply? {
        let route = Route(method: request.method, target: request.target)
        let token = request.headers["authorization"].flatMap { $0.hasPrefix("Bearer ") ? String($0.dropFirst(7)) : nil }
        requests.append(Request(route: route, target: request.target, token: token, body: request.body))
        guard let route else {
            guard let rendezvous else { return .init(status: 404) }
            guard token.flatMap({ sessions[$0] }) != nil else { return .init(status: 401) }
            return rendezvous(request)
        }
        let fault = faults[route]?.isEmpty == false ? faults[route]?.removeFirst() : nil
        await gate(route).pass()
        switch fault {
        case .hangUp: return nil
        case .status(let status, let headers): return .init(status: status, headers: headers)
        case nil: break
        }
        let accepted = token.flatMap { sessions[$0] }
        switch route {
        case .nonce:
            let nonce = mint()
            nonces.insert(nonce)
            return .json(["nonce": nonce])
        case .exchange:
            guard redeem(request.body) == Self.ownCode else { return .init(status: 400) }
            let token = mint()
            let expires = Int64(Date().timeIntervalSince1970) + 30 * 24 * 60 * 60
            sessions[token] = expires
            return .json(["token": token, "expires_at": expires])
        case .session:
            return accepted.map { .json(["expires_at": $0]) } ?? .init(status: 401)
        case .signOut:
            guard let token, accepted != nil else { return .init(status: 401) }
            sessions[token] = nil
            return .init(status: 204)
        case .delete:
            guard accepted != nil else { return .init(status: 401) }
            switch redeem(request.body) {
            case Self.ownCode:
                endSessions()
                return .init(status: 204)
            case Self.otherCode:
                return .init(status: 403)
            default:
                return .init(status: 400)
            }
        case .hosts:
            guard accepted != nil else { return .init(status: 401) }
            return .json(["hosts": hosts.map { ["id": $0.id.uuidString.lowercased(), "name": $0.name] }])
        }
    }

    /// Spends the nonce in a sign-in's `body`, and returns the code that
    /// came with it. Nil if the nonce isn't one that waits to be spent.
    private func redeem(_ body: Data) -> Data? {
        guard let fields = try? JSONSerialization.jsonObject(with: body) as? [String: String],
              let nonce = fields["nonce"], let code = fields["code"],
              nonces.remove(nonce) != nil else { return nil }
        return Data(code.utf8)
    }

    /// The next nonce or token: 64 lowercase hexadecimal characters.
    private func mint() -> String {
        minted += 1
        let digits = String(minted, radix: 16)
        return String(repeating: "0", count: 64 - digits.count) + digits
    }
}

/// Hands the server's requests to the coordinator, which is made after the
/// server has its port.
private actor Answers {
    private(set) weak var coordinator: LoopbackCoordinator?

    func connect(to coordinator: LoopbackCoordinator) {
        self.coordinator = coordinator
    }
}

extension LoopbackServer.Reply {
    static func json(_ fields: [String: Any]) -> Self {
        // The fields are text and whole numbers, which always encode.
        Self(status: 200, headers: ["Content-Type": "application/json"],
             body: (try? JSONSerialization.data(withJSONObject: fields)) ?? Data())
    }
}
