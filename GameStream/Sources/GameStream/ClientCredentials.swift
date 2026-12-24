import Foundation
import GameStreamCore
import Security

/// The key, certificate and ID this device uses with one GameStream host.
///
/// Each pairing has its own, so hosts can't tell that they know the same
/// device, and an attempt nobody answered can't be mistaken for the next
/// one by a host that still remembers it.
struct ClientCredentials: Codable, Equatable, Sendable {
    let id: UUID
    /// In PEM, as the streaming library reads them.
    let certificate: Data
    let privateKey: Data

    /// The ID as the protocol writes it.
    var uniqueID: String { id.uuidString.replacingOccurrences(of: "-", with: "") }

    /// Makes new credentials: RSA-2048, which every GameStream host takes.
    static func make() throws(GameStreamError) -> ClientCredentials {
        let pair = "Daylight".withCString { name in
            "RSA".withCString { algorithm in
                "2048".withCString { bits in
                    var config = CLIENT_KEYPAIR_CONFIG()
                    config.commonName = name
                    config.algorithm = algorithm
                    config.parameter = bits
                    return LiGenerateClientKeyPair(&config)
                }
            }
        }
        guard let pair else { throw .failed }
        defer { LiFreeClientKeyPair(pair) }
        guard let certificate = pair.pointee.clientCertPem, let key = pair.pointee.clientKeyPem else { throw .failed }
        return ClientCredentials(id: UUID(), certificate: Data(bytes: certificate, count: strlen(certificate)),
                                 privateKey: Data(bytes: key, count: strlen(key)))
    }

    /// The key and certificate as TLS presents them. Nothing goes to the
    /// Keychain.
    func identity() throws(GameStreamError) -> SecIdentity {
        let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPrivate]
        guard let wrapped = PEM.contents(of: privateKey, labelled: "PRIVATE KEY"),
              let bytes = PrivateKeyInfo.rsaKey(in: wrapped),
              let key = SecKeyCreateWithData(bytes as CFData, attributes as CFDictionary, nil),
              let der = Self.certificateDER(certificate),
              let parsed = SecCertificateCreateWithData(nil, der as CFData),
              let identity = SecIdentityCreate(nil, parsed, key) else { throw .failed }
        return identity
    }

    /// The certificate in `pem`, or nil unless it holds exactly one.
    static func certificateDER(_ pem: Data) -> Data? {
        guard let der = PEM.contents(of: pem, labelled: "CERTIFICATE"),
              SecCertificateCreateWithData(nil, der as CFData) != nil else { return nil }
        return der
    }
}

/// PEM text with one item.
enum PEM {
    static func contents(of pem: Data, labelled label: String) -> Data? {
        let lines = String(decoding: pem, as: UTF8.self).split(whereSeparator: \.isNewline)
        guard lines.count >= 3, lines.first == "-----BEGIN \(label)-----", lines.last == "-----END \(label)-----"
        else { return nil }
        return Data(base64Encoded: lines.dropFirst().dropLast().joined())
    }
}

/// PKCS #8, which wraps the key that the library makes. iOS reads only the
/// RSA key inside it.
enum PrivateKeyInfo {
    static func rsaKey(in wrapped: Data) -> Data? {
        // SEQUENCE { INTEGER version, SEQUENCE algorithm, OCTET STRING key }
        var outer = wrapped[...]
        guard var fields = next(0x30, in: &outer), outer.isEmpty,
              let version = next(0x02, in: &fields), version.elementsEqual([0]),
              next(0x30, in: &fields) != nil,
              let key = next(0x04, in: &fields) else { return nil }
        return Data(key)
    }

    /// The contents of the DER item that `bytes` starts with, if it has
    /// `tag`. Leaves `bytes` after it.
    private static func next(_ tag: UInt8, in bytes: inout Data) -> Data? {
        guard bytes.popFirst() == tag, let first = bytes.popFirst() else { return nil }
        var length = Int(first)
        if first >= 0x80 {
            let size = Int(first & 0x7F)
            guard (1...3).contains(size), bytes.count >= size else { return nil }
            length = bytes.prefix(size).reduce(0) { $0 << 8 | Int($1) }
            bytes = bytes.dropFirst(size)
        }
        guard bytes.count >= length else { return nil }
        defer { bytes = bytes.dropFirst(length) }
        return bytes.prefix(length)
    }
}
