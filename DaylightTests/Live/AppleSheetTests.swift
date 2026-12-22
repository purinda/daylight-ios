import AuthenticationServices
import Foundation
import Testing
@testable import Daylight

/// How Apple's sheet ended, as the account service hears it. The sheet
/// itself needs a person and an Apple Account, so no test opens it.
struct AppleSheetTests {
    @Test func closingTheSheetIsCancelling() {
        #expect(AppleSheetError(ASAuthorizationError(.canceled)) == .cancelled)
        // As Apple's delegate gives it.
        let reported = NSError(domain: ASAuthorizationErrorDomain, code: ASAuthorizationError.canceled.rawValue)
        #expect(AppleSheetError(reported) == .cancelled)
    }

    @Test(arguments: [ASAuthorizationError.unknown, .invalidResponse, .notHandled, .failed, .notInteractive])
    func anyOtherEndingFromAppleIsAFailure(_ code: ASAuthorizationError.Code) {
        #expect(AppleSheetError(ASAuthorizationError(code)) == .failed)
    }

    @Test func anErrorThatIsntApplesIsAFailure() {
        #expect(AppleSheetError(URLError(.notConnectedToInternet)) == .failed)
        // Another framework's 1001 isn't Apple's cancelled.
        #expect(AppleSheetError(NSError(domain: NSCocoaErrorDomain, code: 1001)) == .failed)
        #expect(AppleSheetError(CancellationError()) == .failed)
    }
}
