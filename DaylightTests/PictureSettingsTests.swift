import Foundation
import Testing
@testable import Daylight

/// A Mac's picture settings, as section 4.7 and MacDetail describe them.
struct PictureSettingsTests {
    @Test func startsAt1080pWithAutomaticBitrate() {
        let settings = PictureSettings()
        #expect(settings.resolution == .fullHD)
        #expect(settings.bitrate == .automatic)
        #expect(settings.summary == "1920 × 1080 · 60 fps · Automatic")
    }

    @Test func summarisesAManualBitrateInMbps() {
        let settings = PictureSettings(resolution: .uhd, bitrate: .manual(mbps: 150))
        #expect(settings.summary == "3840 × 2160 · 60 fps · 150 Mbps")
    }

    @Test func namesEachResolutionAsTheBoardDoes() {
        #expect(Resolution.allCases.map(\.name) == ["720p HD", "1080p Full HD", "1440p QHD", "4K UHD (2160p)"])
        #expect(Resolution.allCases.map { "\($0.width)×\($0.height)" }
            == ["1280×720", "1920×1080", "2560×1440", "3840×2160"])
    }

    @Test(arguments: [(4, false), (5, true), (20, true), (150, true), (151, false), (-1, false)])
    func takesWholeMbpsFrom5To150(_ mbps: Int, _ valid: Bool) {
        #expect(Bitrate.manual(mbps: mbps).isValid == valid)
        #expect(Bitrate.automatic.isValid)
    }

    @Test func survivesBeingStored() throws {
        let settings = PictureSettings(resolution: .qhd, bitrate: .manual(mbps: 40))
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(PictureSettings.self, from: data) == settings)
    }
}
