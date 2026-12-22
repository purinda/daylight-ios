import DaylightAccount
import Foundation
import Testing
@testable import Daylight

/// Where the account's service is comes from the build alone, and a build
/// without one has no account.
struct AccountOriginTests {
    @Test func readsTheServiceTheAppWasBuiltFor() throws {
        let origin = try #require(CoordinatorOrigin(builtInto: ["DaylightAccountOrigin": "https://daylight.example"]))
        #expect(origin.url.absoluteString == "https://daylight.example")
    }

    @Test func isNotSetUpWithoutAnAddress() {
        #expect(CoordinatorOrigin(builtInto: nil) == nil)
        #expect(CoordinatorOrigin(builtInto: [:]) == nil)
        #expect(CoordinatorOrigin(builtInto: ["DaylightAccountOrigin": ""]) == nil)
        let url = URL(string: "https://daylight.example")!
        #expect(CoordinatorOrigin(builtInto: ["DaylightAccountOrigin": url]) == nil)
        // Only this key names it.
        #expect(CoordinatorOrigin(builtInto: ["DAYLIGHT_ACCOUNT_ORIGIN": "https://daylight.example"]) == nil)
    }

    /// The kit decides which addresses a build may name, and tests each.
    @Test(arguments: ["http://daylight.example", "http://127.0.0.1:47993", "https://daylight.example/",
                      "https://daylight.example:8443", "https://daylight.example/v1", "$(DAYLIGHT_ACCOUNT_ORIGIN)"])
    func isNotSetUpWithAnAddressWrittenAnotherWay(_ text: String) {
        #expect(CoordinatorOrigin(builtInto: ["DaylightAccountOrigin": text]) == nil)
    }

    /// The build setting reaches the app's Info.plist. The project leaves it
    /// empty, and a build that sets it must name an address the app accepts.
    @Test func theAppCarriesTheBuildsAddress() throws {
        let text = try #require(Bundle.main.object(forInfoDictionaryKey: CoordinatorOrigin.infoKey) as? String)
        #expect(text.isEmpty || CoordinatorOrigin(builtInto: Bundle.main.infoDictionary) != nil)
    }
}
