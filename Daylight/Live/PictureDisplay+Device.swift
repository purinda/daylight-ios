import UIKit

extension PictureDisplay {
    /// Before the desktop has a window, use the foreground app display.
    /// If more than one is active, stay within both displays' limits.
    @MainActor
    static var current: PictureDisplay {
        let screens = UIApplication.shared.connectedScenes.compactMap { scene -> Int? in
            guard let scene = scene as? UIWindowScene, scene.activationState == .foregroundActive,
                  scene.keyWindow != nil else { return nil }
            return scene.screen.maximumFramesPerSecond
        }
        let process = ProcessInfo.processInfo
        return PictureDisplay(maximumFramesPerSecond: screens.min() ?? PictureSettings.frameRate,
                              lowPower: process.isLowPowerModeEnabled, thermalState: process.thermalState)
    }
}
