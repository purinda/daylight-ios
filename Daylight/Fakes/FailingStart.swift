import Foundation
import Security

extension AppStart {
    /// A start that fails as `problem` says, and goes on failing, for
    /// previews and renders. Starting again fails too, and `step` opens its
    /// alert.
    static func failing(_ problem: StartProblem, step: StartAgainAlert.Step? = nil) -> AppStart {
        let error = problem.error
        let start = AppStart(makeModel: { throw error }, removeDamagedRecord: { throw error })
        start.start()
        switch step {
        case .asks: start.askToStartAgain()
        case .failed: start.startAgain()
        case nil: break
        }
        return start
    }
}

private extension StartProblem {
    /// What this device's record fails with.
    var error: DeviceIdentityError {
        switch self {
        case .notUnlocked: .notUnlocked
        case .refused: .keychain(errSecNotAvailable)
        case .damaged: .invalidRecord
        case .cannotMakeKey: .cannotMakeIdentity
        }
    }
}
