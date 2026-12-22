#if targetEnvironment(simulator)
import Foundation
import MachO
import Testing

/// The app is allowed to show Sign in with Apple. A simulator build carries
/// its entitlements in the app's executable, where a test can read them. A
/// build for a device has them in its signature, which only iOS reads, so
/// these tests are for the simulator.
struct AppleSignInEntitlementTests {
    @Test func theAppMayShowSignInWithApple() throws {
        #expect(try entitlements()["com.apple.developer.applesignin"] as? [String] == ["Default"])
    }

    /// Nothing else is asked for, apart from what Xcode adds to name the app.
    @Test func theAppAsksForNothingElse() throws {
        #expect(try Set(entitlements().keys).subtracting(["application-identifier"])
            == ["com.apple.developer.applesignin"])
    }

    /// The entitlements of the app the tests run in.
    private func entitlements() throws -> [String: Any] {
        // Of everything loaded, only the app itself is a program.
        let app = (0..<_dyld_image_count()).lazy.compactMap { _dyld_get_image_header($0) }
            .first { $0.pointee.filetype == MH_EXECUTE }
        var size: UInt = 0
        let section = try #require(app).withMemoryRebound(to: mach_header_64.self, capacity: 1) {
            getsectiondata($0, "__TEXT", "__entitlements", &size)
        }
        let list = try PropertyListSerialization.propertyList(
            from: Data(bytes: #require(section), count: Int(size)), format: nil)
        return try #require(list as? [String: Any])
    }
}
#endif
