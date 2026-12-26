import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// Remembers what the desktop screen asked of the device's orientation, and
/// turns nothing. The real lock turns the simulator, and with it the
/// windows other suites have open.
@MainActor
final class StandInOrientation: OrientationHolding {
    enum Ask { case holdLandscape, release }
    private(set) var asks: [Ask] = []

    func holdLandscape() { asks.append(.holdLandscape) }
    func release() { asks.append(.release) }
}

/// Whether the app is in front, as the desktop screen is told.
@MainActor
@Observable
final class StandInPhase {
    var phase = ScenePhase.active
}

/// The desktop screen as the app shows it: with the alerts about the
/// account over it. Nothing slides or fades, so that what shows is what is
/// meant to.
private struct DesktopScreen: View {
    let model: AppModel
    let chrome: DesktopChrome
    let orientation: StandInOrientation
    let phase: StandInPhase

    var body: some View {
        DesktopView(model: model, chrome: chrome, orientation: orientation)
            .accountAlert(model, isOnTop: !chrome.isSheetUp)
            .environment(\.scenePhase, phase.phase)
            .transaction { $0.disablesAnimations = true }
    }
}

/// Studio Mac's desktop open on the screen, in a window 800 by 400 points
/// unless told otherwise, and the session it sends to. The sample picture
/// is 16:9, so it is 711 points wide in the middle of the window.
@MainActor
func desktop(on device: DeviceKind = .iPhone, pointerMode: PointerMode = .trackpad, pictures: (any DesktopPictures)? = nil,
             orientation: StandInOrientation = StandInOrientation(), phase: StandInPhase = StandInPhase(),
             size: CGSize = CGSize(width: 800, height: 400))
    async throws -> (UIWindow, Harness, DesktopChrome, FakeDesktopSession) {
    let harness = Harness(device: device, nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio],
                          pointerMode: pointerMode)
    harness.connections.desktopPictures = pictures
    harness.model.becameActive()
    harness.model.connect(to: SampleMacs.studio.id)
    await harness.model.connectTask?.value
    let session = try #require(harness.connections.session)
    let chrome = DesktopChrome(sleep: { _ in try await suspendUntilCancelled() })
    let screen = DesktopScreen(model: harness.model, chrome: chrome, orientation: orientation, phase: phase)
    let (window, _) = try window(showing: screen, size: size)
    return (window, harness, chrome, session)
}

extension UIView {
    /// This view, or the first in it, that is a `kind` and not one of its
    /// subclasses.
    func first<Kind: UIView>(_ kind: Kind.Type) -> Kind? {
        if type(of: self) == kind { return self as? Kind }
        return subviews.lazy.compactMap { $0.first(kind) }.first
    }
}
