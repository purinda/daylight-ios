import AuthenticationServices
import UIKit

/// Why Apple's sheet gave no code.
enum AppleSheetError: Error, Equatable, Sendable {
    /// The person closed the sheet.
    case cancelled
    /// The sheet couldn't open, or Apple gave nothing to sign in with.
    case failed
}

extension AppleSheetError {
    /// How the sheet ended, from the error Apple reports.
    init(_ error: any Error) {
        self = (error as? ASAuthorizationError)?.code == .canceled ? .cancelled : .failed
    }
}

/// Sign in with Apple's sheet, where the person signs in, or confirms
/// deleting their account.
@MainActor
protocol AppleSheet: AnyObject {
    /// Shows the sheet once, with the nonce the account's service gave for
    /// it, exactly as it is. Returns Apple's code, which that service redeems
    /// once. Throws `AppleSheetError.cancelled` when the person closes the
    /// sheet.
    func code(nonce: String) async throws(AppleSheetError) -> Data
}

/// Apple's own sheet, over the window the person is using.
///
/// It asks Apple for no scopes, so Apple gives neither a name nor an email
/// address. Only Apple's code leaves the app: the identity token that comes
/// with it is never read.
@MainActor
final class SystemAppleSheet: AppleSheet {
    /// The sheet that is open. One opens at a time.
    private var showing: Showing?

    func code(nonce: String) async throws(AppleSheetError) -> Data {
        guard showing == nil, let window = Self.activeWindow() else { throw .failed }
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = []
        request.nonce = nonce
        let controller = ASAuthorizationController(authorizationRequests: [request])
        let outcome = await withCheckedContinuation { ended in
            // The controller keeps neither of these, and itself until it ends.
            let showing = Showing(over: window, ended: ended)
            controller.delegate = showing
            controller.presentationContextProvider = showing
            self.showing = showing
            controller.performRequests()
        }
        showing = nil
        return try outcome.get()
    }

    /// The window the person is using.
    private static func activeWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
    }
}

/// One showing of Apple's sheet, which hears how it ends.
@MainActor
private final class Showing: NSObject, ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {
    private let window: UIWindow
    private var ended: CheckedContinuation<Result<Data, AppleSheetError>, Never>?

    init(over window: UIWindow, ended: CheckedContinuation<Result<Data, AppleSheetError>, Never>) {
        self.window = window
        self.ended = ended
    }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        let code = (authorization.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode
        end(code.map { .success($0) } ?? .failure(.failed))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        end(.failure(AppleSheetError(error)))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        window
    }

    /// Apple reports once. Anything after that changes nothing.
    private func end(_ outcome: Result<Data, AppleSheetError>) {
        ended?.resume(returning: outcome)
        ended = nil
    }
}
