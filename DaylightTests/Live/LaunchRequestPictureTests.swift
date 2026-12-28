import DaylightDirect
import Testing
@testable import Daylight

/// The desktop a Mac is asked for, from the picture settings chosen for it.
struct LaunchRequestPictureTests {
    @Test(arguments: [(Resolution.hd, 1280, 720, 9_000), (.fullHD, 1920, 1080, 20_000),
                      (.qhd, 2560, 1440, 36_000), (.uhd, 3840, 2160, 80_000)])
    func automaticAsksForABitrateInProportionToThePixels(_ resolution: Resolution, _ width: Int, _ height: Int,
                                                         _ kilobits: Int) throws {
        let request = try #require(LaunchRequest(PictureSettings(resolution: resolution), allowsHEVC: true, playsSound: true))
        #expect(request.width == width && request.height == height && request.frameRate == 60)
        #expect(request.startBitrate == kilobits && request.maximumBitrate == kilobits)
    }

    @Test(arguments: [5, 20, 47, 150])
    func manualAsksForTheBitrateChosen(_ mbps: Int) throws {
        let picture = PictureSettings(resolution: .qhd, bitrate: .manual(mbps: mbps))
        let request = try #require(LaunchRequest(picture, allowsHEVC: false, playsSound: false))
        #expect(request.width == 2560 && request.height == 1440 && request.frameRate == 60)
        #expect(request.startBitrate == mbps * 1000 && request.maximumBitrate == mbps * 1000)
    }

    @Test(arguments: [0, 4, 151, 1000, -5])
    func aBitrateOutsideWhatManualAllowsAsksForNothing(_ mbps: Int) {
        #expect(LaunchRequest(PictureSettings(bitrate: .manual(mbps: mbps)), allowsHEVC: true, playsSound: true) == nil)
    }

    @Test(arguments: [true, false])
    func allowsHEVCOnlyWhereThisDeviceDecodesIt(_ allowsHEVC: Bool) throws {
        let request = try #require(LaunchRequest(PictureSettings(), allowsHEVC: allowsHEVC, playsSound: true))
        #expect(request.allowsHEVC == allowsHEVC)
    }

    @Test func fileLocationMatchesTheReceivingDevice() {
        #expect(DeviceKind.iPhone.fileDestination == .iPhoneReceived)
        #expect(DeviceKind.iPad.fileDestination == .iPadReceived)
    }

    @Test(arguments: [true, false])
    func asksForSharingInBothDirectionsAndHonoursSound(_ playsSound: Bool) throws {
        let request = try #require(LaunchRequest(PictureSettings(), allowsHEVC: true, playsSound: playsSound))
        #expect(request.audio == playsSound && request.sharing == .all)
    }

    @Test func aRemoteMacStaysAt60OnAHighRefreshDisplay() throws {
        let display = PictureDisplay(maximumFramesPerSecond: 120, lowPower: false, thermalState: .nominal)
        let request = try #require(LaunchRequest(PictureSettings(), allowsHEVC: true, playsSound: true,
                                                display: display, local: false))
        #expect(request.frameRate == 60)
        #expect(request.maximumBitrate == 20_000)
    }

    @Test func automaticStaysWithinWhatManualAllows() {
        for resolution in Resolution.allCases {
            let megabits = PictureSettings(resolution: resolution).kilobits / 1000
            #expect(Bitrate.manualRange.contains(megabits))
        }
    }
}
