import UIKit

extension DeviceKind {
    /// The kind of device the app runs on.
    @MainActor
    static var current: DeviceKind {
        UIDevice.current.userInterfaceIdiom == .pad ? .iPad : .iPhone
    }
}
