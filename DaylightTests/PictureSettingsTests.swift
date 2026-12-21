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

    @Test func draftsTheSavedMbpsOrWhereManualStarts() {
        #expect(BitrateDraft(.automatic).text == "20")
        #expect(BitrateDraft(.manual(mbps: 40)).text == "40")
    }

    @Test(arguments: [("20", Bitrate?.some(.manual(mbps: 20))), ("5", .manual(mbps: 5)), ("150", .manual(mbps: 150)),
                      ("4", nil), ("151", nil), ("", nil), ("2a", nil), (" 20", nil), ("-5", nil), ("٢٠", nil),
                      ("99999999999999999999", nil)])
    func takesOnlyWholeMbpsFrom5To150AsTyped(_ text: String, _ bitrate: Bitrate?) {
        var draft = BitrateDraft(.automatic)
        draft.text = text
        #expect(draft.bitrate == bitrate)
    }

    @Test func choosingManualKeepsValidTypingOrStartsAt20() {
        var typed = BitrateDraft(.automatic)
        typed.text = "40"
        #expect(typed.chooseManual() == .manual(mbps: 40))
        #expect(typed.text == "40")

        var invalid = BitrateDraft(.automatic)
        invalid.text = "200"
        #expect(invalid.chooseManual() == .manual(mbps: 20))
        #expect(invalid.text == "20")
    }

    @Test func typingThatIsNotValidGoesBackToTheSavedMbpsWhenItEnds() {
        var draft = BitrateDraft(.manual(mbps: 40))
        draft.text = "4"
        #expect(draft.finishTyping(saved: .manual(mbps: 40)) == nil)
        #expect(draft.text == "40")
    }

    @Test func validTypingIsSavedWhenItEndsAsItWillBeShown() {
        var draft = BitrateDraft(.manual(mbps: 40))
        draft.text = "060"
        #expect(draft.finishTyping(saved: .manual(mbps: 40)) == .manual(mbps: 60))
        #expect(draft.text == "60")

        // Nothing to save when it's what's saved.
        draft.text = "60"
        #expect(draft.finishTyping(saved: .manual(mbps: 60)) == nil)
        #expect(draft.text == "60")
    }

    @Test func survivesBeingStored() throws {
        let settings = PictureSettings(resolution: .qhd, bitrate: .manual(mbps: 40))
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(PictureSettings.self, from: data) == settings)
    }
}
