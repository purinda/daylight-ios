import Foundation

/// What a GameStream host says about itself to any device that asks. Over
/// plain HTTP nothing proves it, so it only decides what the app offers.
public struct HostInfo: Equatable, Sendable {
    public let id: UUID
    public let name: String
    /// The port for requests over TLS, from devices it's paired with.
    public let securePort: UInt16
    /// The host's version of the GameStream protocol, such as 7.1.431.-1,
    /// which the streaming library needs. It isn't Sunshine's own version.
    public let protocolVersion: String
    /// The application that is running, if any.
    public let runningApp: Int32?
    /// Whether this is Daylight on a Mac, which has its own connection. A
    /// Mac with Daylight 1.3.0 or older says so only to its paired devices,
    /// so it can't be told from another GameStream host.
    public let isDaylight: Bool
    /// Whether the host says it accepts the device that asked. It means
    /// something only over TLS, where the device says who it is.
    let acceptsDevice: Bool
    /// The codecs it can send, as the streaming library's SCM flags.
    let codecs: UInt32?
    /// The version of NVIDIA's software it stands in for.
    let gfeVersion: String?

    /// Reads a host's reply to `/serverinfo`.
    public init(serverInfo data: Data) throws(HostReplyError) {
        let fields = try HostReply(data).fields
        guard let id = fields["uniqueid"].flatMap(UUID.init(uuidString:)),
              let port = fields["HttpsPort"].flatMap({ UInt16($0) }), port != 0,
              let version = fields["appversion"], Self.isProtocolVersion(version),
              let app = fields["currentgame"].flatMap({ Int32($0) }), app >= 0,
              let name = fields["hostname"], !name.isEmpty, name.utf8.count <= 255,
              !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else { throw .invalid }
        self.id = id
        self.name = name
        securePort = port
        protocolVersion = version
        runningApp = app == 0 ? nil : app
        isDaylight = fields["DaylightHostVersion"] != nil
        acceptsDevice = fields["PairStatus"] == "1"
        codecs = fields["ServerCodecModeSupport"].flatMap { UInt32($0) }
        gfeVersion = fields["GfeVersion"]
    }

    /// Four numbers, the first at least 7: the oldest this client speaks.
    private static func isProtocolVersion(_ version: String) -> Bool {
        let numbers = version.split(separator: ".", omittingEmptySubsequences: false).map { Int32($0) }
        guard version.utf8.count <= 64, numbers.count == 4, !numbers.contains(nil), let major = numbers[0] else {
            return false
        }
        return major >= 7
    }
}
