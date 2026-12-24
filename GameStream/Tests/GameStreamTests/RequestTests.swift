import Foundation
import Network
import Security
import Testing
@testable import GameStream

@Suite(.timeLimit(.minutes(1)))
struct RequestTests {
    @Test func credentialsWorkWithoutTheKeychain() throws {
        let credentials = try ClientCredentials.make()
        #expect(credentials.uniqueID.count == 32)
        #expect(credentials.uniqueID.allSatisfy { $0.isASCII && ($0.isNumber || $0.isLetter) })
        var certificate: SecCertificate?
        #expect(SecIdentityCopyCertificate(try credentials.identity(), &certificate) == errSecSuccess)
        let der = try #require(certificate.map { SecCertificateCopyData($0) as Data })
        #expect(der == ClientCredentials.certificateDER(credentials.certificate))
        #expect(try ClientCredentials.make().privateKey != credentials.privateKey)
        // A key with another's certificate isn't an identity.
        let mixed = ClientCredentials(id: UUID(), certificate: try ClientCredentials.make().certificate,
                                      privateKey: credentials.privateKey)
        #expect(throws: GameStreamError.failed) { try mixed.identity() }
    }

    @Test func readsOneCertificateOnly() throws {
        let pem = try ClientCredentials.make().certificate
        #expect(ClientCredentials.certificateDER(pem) != nil)
        #expect(ClientCredentials.certificateDER(pem + pem) == nil)
        #expect(ClientCredentials.certificateDER(Data("-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----".utf8)) == nil)
        #expect(ClientCredentials.certificateDER(Data()) == nil)
    }

    @Test(arguments: [Data(), Data([0x30]), Data([0x30, 0x82]), Data([0x30, 0x80, 0, 0]), Data([0x30, 0x05, 0x02, 0x01]),
                      Data([0x30, 0x84, 0xFF, 0xFF, 0xFF, 0xFF]), Data([0x30, 0x03, 0x02, 0x01, 0x01])])
    func refusesABrokenKey(_ wrapped: Data) {
        #expect(PrivateKeyInfo.rsaKey(in: wrapped) == nil)
    }

    @Test func givesUpInTimeOnASilentHost() async throws {
        let server = try LoopbackServer(queue: DispatchQueue(label: "test.silent")) { _, _ in nil }
        await #expect(throws: GameStreamError.timedOut) {
            try await HostRequest(host: "127.0.0.1", port: server.port).send("/serverinfo", timeout: .milliseconds(200))
        }
        withExtendedLifetime(server) {}
    }

    @Test func saysAtOnceThatNothingListens() async throws {
        var server: LoopbackServer? = try LoopbackServer(queue: DispatchQueue(label: "test.gone")) { _, _ in nil }
        let port = try #require(server?.port)
        server = nil
        let start = ContinuousClock.now
        await #expect(throws: GameStreamError.unreachable) {
            try await HostRequest(host: "127.0.0.1", port: port).send("/serverinfo", timeout: .seconds(20))
        }
        #expect(start.duration(to: .now) < .seconds(10))
    }

    @Test(arguments: [tls_protocol_version_t.TLSv12, .TLSv13])
    func showsItsCertificateOnlyToTheRightHost(_ version: tls_protocol_version_t) async throws {
        let host = try ClientCredentials.make(), device = try ClientCredentials.make(), other = try ClientCredentials.make()
        let der = try #require(ClientCredentials.certificateDER(device.certificate))
        let seen = Seen()
        let server = try LoopbackServer(queue: DispatchQueue(label: "test.tls"), identity: host.identity(), version: version,
                                        accepts: { seen.add($0); return $0 == der }, handle: { _, _ in "<root/>" })
        func ask(_ certificate: Data, as credentials: ClientCredentials) async throws -> HostRequest.Answer {
            let trust = HostRequest.Trust(identity: try credentials.identity(),
                                          certificate: try #require(ClientCredentials.certificateDER(certificate)))
            return try await HostRequest(host: "127.0.0.1", port: server.port, trust: trust).send("/x", timeout: .seconds(5))
        }
        await #expect(throws: GameStreamError.unverified) { try await ask(other.certificate, as: device) }
        #expect(seen.certificates.isEmpty)
        let answer = try await ask(host.certificate, as: device)
        #expect(answer.body == Data("<root/>".utf8) && answer.address == "127.0.0.1")
        // The right host, which doesn't know this device.
        await #expect(throws: GameStreamError.notPaired) { try await ask(host.certificate, as: other) }
    }

    @Test(arguments: ["HTTP/1.1 302 Found\r\n\r\n", "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n",
                      "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nContent-Length: 2\r\n\r\nab",
                      "HTTP/1.1 200 OK\r\nContent-Length: 1\r\n\r\nab", "HTTP/1.1 200 OK\r\nContent-Encoding: gzip\r\n\r\n",
                      "HTTP/1.1 200 OK\r\nContent-Length: 9999999\r\n\r\n", "HTTP/1.1 200 OK\r\nbroken\r\n\r\n", "SSH-2.0\r\n\r\n"])
    func refusesRepliesNoHostSends(_ text: String) {
        #expect(throws: GameStreamError.invalidReply) {
            var reply = HTTPReply()
            _ = try reply.receive(Data(text.utf8), isEnd: false)
        }
    }

    @Test func readsAReplyInPieces() throws {
        var reply = HTTPReply()
        for byte in Data("HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\na".utf8) {
            #expect(try reply.receive(Data([byte]), isEnd: false) == nil)
        }
        #expect(try reply.receive(Data("b".utf8), isEnd: false) == Data("ab".utf8))
        // Without a length, the end of the connection ends the body.
        var open = HTTPReply()
        #expect(try open.receive(Data("HTTP/1.0 200 OK\r\n\r\nab".utf8), isEnd: false) == nil)
        #expect(try open.receive(nil, isEnd: true) == Data("ab".utf8))
        var cut = HTTPReply()
        #expect(throws: GameStreamError.invalidReply) {
            _ = try cut.receive(Data("HTTP/1.1 200 OK\r\nContent-Length: 3\r\n\r\nab".utf8), isEnd: true)
        }
        var gone = HTTPReply()
        #expect(throws: GameStreamError.unreachable) { _ = try gone.receive(nil, isEnd: true) }
        var refused = HTTPReply()
        #expect(throws: GameStreamError.notPaired) {
            _ = try refused.receive(Data("HTTP/1.1 401 Unauthorized\r\n\r\n".utf8), isEnd: false)
        }
    }
}

private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [Data] = []
    var certificates: [Data] { lock.withLock { all } }
    func add(_ certificate: Data) { lock.withLock { all.append(certificate) } }
}
