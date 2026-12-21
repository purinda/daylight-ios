import DaylightAccount
import Foundation
import ObjectiveC
import Testing

/// The tests reach daylight-kit through the app they run inside: the test
/// target depends on the kit's libraries without linking them, so the kit's
/// code exists once, in the app's own binary, as in the app people run. If
/// the kit were linked into the tests as well, or built as frameworks, the
/// tests would reach it somewhere else and this would fail. Xcode's editor
/// could make either change if it rewrote the test target's dependencies.
struct KitLinkingTests {
    @Test func reachesTheKitInTheAppsOwnBinary() throws {
        let image = try #require(class_getImageName(AccountSessionClient.self))
        let binary = URL(filePath: String(cString: image)).resolvingSymlinksInPath()
        let app = Bundle.main.bundleURL.resolvingSymlinksInPath()
        // The app's code is in Daylight.debug.dylib in Debug builds, and in
        // the Daylight executable otherwise.
        let appBinaries = ["Daylight.debug.dylib", "Daylight"].map { app.appending(path: $0) }

        #expect(appBinaries.map(\.standardizedFileURL).contains(binary.standardizedFileURL))
    }
}
