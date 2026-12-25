import Foundation

/// Conditions sampled when opening a desktop. The launch rate is a ceiling:
/// the Mac and the system display clock can both run slower than requested.
struct PictureDisplay: Sendable {
    let maximumFramesPerSecond: Int
    let lowPower: Bool
    let thermalState: ProcessInfo.ThermalState

    static let standard = PictureDisplay(maximumFramesPerSecond: PictureSettings.frameRate,
                                         lowPower: false, thermalState: .nominal)

    /// Reserve high refresh for local direct desktops and the normal
    /// bitrate budget for their size. Don't raise a user's bitrate to pay
    /// for more frames. Keep 4K within the existing 60 fps decode budget.
    func frameRate(for picture: PictureSettings, kind: ComputerKind, local: Bool) -> Int {
        guard kind == .mac, local, picture.resolution != .uhd,
              maximumFramesPerSecond >= 120, !lowPower,
              thermalState == .nominal || thermalState == .fair,
              picture.bitrate.isValid, picture.kilobits >= picture.automaticKilobits else {
            return PictureSettings.frameRate
        }
        return 120
    }
}
