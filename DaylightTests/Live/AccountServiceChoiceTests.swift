import Foundation
import Testing
@testable import Daylight

/// Which account the app starts with: the live one at the service its build
/// names, or none. No test signs in with the live one, so nothing is
/// contacted, and the address is made up. The live one looks for its session
/// under a Keychain name of the test's own, never under the app's.
@MainActor
struct AccountServiceChoiceTests {
    @Test func aBuildThatNamesAServiceHasTheLiveAccount() {
        let account = AppModel.accountService(builtInto: ["DaylightAccountOrigin": "https://daylight.example"],
                                              keptUnder: "org.nerdstorm.daylight.ios.tests.\(UUID().uuidString)")
        #expect(account is LiveAccountService)
        // Nobody has signed in under that name.
        #expect(!account.isSignedIn && !account.hasUnconfirmedDeletion)
    }

    @Test(arguments: [nil, "", "http://daylight.example", "https://daylight.example/v1", "http://127.0.0.1:47993"])
    func aBuildThatNamesNoServiceItAcceptsHasNoAccount(_ address: String?) async {
        let info: [String: Any] = address.map { ["DaylightAccountOrigin": $0] } ?? [:]
        let account = AppModel.accountService(builtInto: info)
        #expect(!(account is LiveAccountService) && !account.isSignedIn)
        // As before there was an account: signing in fails, and stays so.
        await #expect(throws: AccountError.failed) { try await account.signIn() }
        #expect(!account.isSignedIn)
    }

    /// The session is kept apart from this device's pairing record.
    @Test func theAppsSessionIsKeptUnderItsOwnName() {
        #expect(LiveAccountService.appService == "org.nerdstorm.daylight.ios.account")
        #expect(LiveAccountService.appService != DeviceKeychainStorage.appService)
    }
}
