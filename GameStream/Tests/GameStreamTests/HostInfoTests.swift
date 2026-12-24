import Foundation
@testable import GameStream
import Testing

struct HostInfoTests {
    private static let id = "6F0E6E0C-6C1D-4B52-9D0B-0D2B6A3C9E11"

    /// What Sunshine sends a device it isn't paired with, with made-up
    /// addresses.
    private static func reply(status: Int = 200, name: String = "den-pc", port: String = "47984",
                              version: String = "7.1.431.-1", app: String = "0", extra: String = "") -> Data {
        Data("""
        <?xml version="1.0" encoding="utf-8"?>
        <root status_code="\(status)"><hostname>\(name)</hostname><appversion>\(version)</appversion>\
        <GfeVersion>3.23.0.74</GfeVersion><uniqueid>\(id)</uniqueid><HttpsPort>\(port)</HttpsPort>\
        <ExternalPort>47989</ExternalPort><mac>00:00:00:00:00:00</mac><LocalIP>192.0.2.7</LocalIP>\
        <ServerCodecModeSupport>769</ServerCodecModeSupport><PairStatus>0</PairStatus>\
        <currentgame>\(app)</currentgame><state>SUNSHINE_SERVER_FREE</state>\(extra)</root>
        """.utf8)
    }

    @Test func readsASunshineComputer() throws {
        let info = try HostInfo(serverInfo: Self.reply())
        #expect(info.id == UUID(uuidString: Self.id))
        #expect(info.name == "den-pc")
        #expect(info.securePort == 47984)
        #expect(info.protocolVersion == "7.1.431.-1")
        #expect(info.runningApp == nil)
        #expect(!info.isDaylight)
    }

    @Test func saysWhichApplicationIsRunning() throws {
        #expect(try HostInfo(serverInfo: Self.reply(app: "881448767")).runningApp == 881_448_767)
    }

    @Test func tellsADaylightMacApart() throws {
        let mac = Self.reply(extra: "<DaylightHostVersion>1</DaylightHostVersion>")
        #expect(try HostInfo(serverInfo: mac).isDaylight)
    }

    @Test(arguments: [
        reply(port: "0"), reply(port: "65536"), reply(version: "6.0.0.0"), reply(version: "7.1.431"),
        reply(version: "7.1.x.0"), reply(app: "-1"), reply(app: ""), reply(name: ""), reply(name: "a\nb"),
        reply(name: String(repeating: "a", count: 256)),
        // A field said twice, one inside another, and text between them.
        reply(extra: "<hostname>other</hostname>"), reply(extra: "<a><b>1</b></a>"), reply(extra: "text"),
        Data(), Data("<html></html>".utf8), Data(reply().dropLast(8)),
        // Well formed, but with a document type, or in another encoding.
        Data(String(decoding: reply(name: "&a;"), as: UTF8.self)
            .replacing("?>", with: "?><!DOCTYPE root [<!ENTITY a \"den-pc\">]>", maxReplacements: 1).utf8),
        Data("<?xml version=\"1.0\" encoding=\"utf-16\"?><root status_code=\"200\"></root>".utf8),
    ])
    func refusesWhatNoHostSends(_ reply: Data) {
        #expect(throws: HostReplyError.invalid) { try HostInfo(serverInfo: reply) }
    }

    @Test func saysWhyAHostRefused() {
        #expect(throws: HostReplyError.refused(401)) { try HostInfo(serverInfo: Self.reply(status: 401)) }
    }
}
