import DaylightAccount
import Foundation

extension CoordinatorOrigin {
    /// The Info.plist key that names the account's service. The build
    /// setting `DAYLIGHT_ACCOUNT_ORIGIN` fills it in, and is empty unless a
    /// build sets it.
    static let infoKey = "DaylightAccountOrigin"

    /// The account's service this app was built for, from its Info.plist:
    /// `https://` and a host name, and nothing else. Nil if the app was
    /// built without one, or with one written any other way. Signing in
    /// isn't set up then, and nothing is contacted.
    init?(builtInto info: [String: Any]?) {
        guard let text = info?[Self.infoKey] as? String,
              let origin = try? CoordinatorOrigin(configured: text) else { return nil }
        self = origin
    }
}
