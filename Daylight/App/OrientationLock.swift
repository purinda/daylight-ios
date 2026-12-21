import UIKit

/// The orientations the app allows (A3). Lists and Settings follow the
/// device; on iPhone the desktop holds landscape while it is open.
@MainActor
final class OrientationLock {
    static let shared = OrientationLock()

    /// What the app delegate reports to iOS.
    private(set) var allowed: UIInterfaceOrientationMask = OrientationLock.free

    /// Every orientation the app's lists take: all on iPad, and all but
    /// upside down on iPhone, as in the bundle's settings.
    private static var free: UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }

    /// The desktop has opened. On iPhone it turns to landscape and stays
    /// there; on iPad it follows the device.
    func holdLandscape() {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        update(.landscape)
    }

    /// The desktop has closed: the app follows the device again.
    func release() {
        update(Self.free)
    }

    private func update(_ orientations: UIInterfaceOrientationMask) {
        guard allowed != orientations else { return }
        allowed = orientations
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientations))
        }
    }
}

/// Reports the orientations `OrientationLock` allows.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationLock.shared.allowed
    }
}
