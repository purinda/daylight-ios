import Foundation
import Testing
@testable import Daylight

/// What Settings changes: each paired Mac's picture, the pointer mode and
/// sound (section 4.7), kept between launches.
@MainActor
struct SettingsTests {
    @Test func websiteLinksNeedNoAccountOrDeviceInformation() {
        #expect(DaylightWebsite.privacy.absoluteString == "https://nerdstorm.com.au/daylight/privacy")
        #expect(DaylightWebsite.support.absoluteString == "https://nerdstorm.com.au/#contact")
        #expect(DaylightWebsite.sourceCode.absoluteString == "https://github.com/purinda/daylight-ios")
    }

    private let studio = SampleMacs.studio
    private let pairs = [SampleMacs.pairedStudio, SampleMacs.pairedAir]

    @Test func listsPairedMacsOnThisNetworkFirstWithTheirHostNamesThenByName() {
        let mini = NearbyMac(id: MacID("mini"), name: "Mac mini", hostName: "mini.local")
        let harness = Harness(nearby: .found([studio, mini]),
                              pairs: [SampleMacs.pairedAir, SampleMacs.pairedStudio])
        harness.model.becameActive()

        let air = MacSummary(id: SampleMacs.airID, name: "MacBook Air")
        #expect(harness.model.pairedMacs == [.studio, air])
        #expect(harness.model.pairedMac(SampleMacs.studioID) == .studio)
        #expect(harness.model.pairedMac(SampleMacs.airID) == air)
        // Found on this network, but not paired.
        #expect(harness.model.pairedMac(mini.id) == nil)
    }

    @Test func listsPairedMacsByNameAwayFromThem() {
        let harness = Harness(nearby: .found([]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir])
        harness.model.becameActive()

        #expect(harness.model.pairedMacs.map(\.name) == ["MacBook Air", "Studio Mac"])
    }

    @Test func keepsEachMacsPictureSettingsApart() {
        let harness = Harness(pairs: pairs)
        harness.model.setResolution(.uhd, for: SampleMacs.studioID)
        harness.model.setBitrate(.manual(mbps: 40), for: SampleMacs.studioID)

        let changed = PictureSettings(resolution: .uhd, bitrate: .manual(mbps: 40))
        #expect(harness.model.pictureSettings(for: SampleMacs.studioID) == changed)
        #expect(harness.model.pictureSettings(for: SampleMacs.airID) == PictureSettings())
        #expect(harness.preferences.pictureSettings == [SampleMacs.studioID: changed])
    }

    @Test func ignoresABitrateOutsideTheRangeAndMacsThatAreNotPaired() {
        let harness = Harness(pairs: [SampleMacs.pairedStudio])
        harness.model.setBitrate(.manual(mbps: 151), for: SampleMacs.studioID)
        harness.model.setResolution(.hd, for: SampleMacs.airID)

        #expect(harness.model.pictureSettings(for: SampleMacs.studioID).bitrate == .automatic)
        #expect(harness.model.pictureSettings(for: SampleMacs.airID) == PictureSettings())
        #expect(harness.preferences.pictureSettings.isEmpty)
    }

    @Test func readsStoredSettingsAtLaunch() {
        let stored = PictureSettings(resolution: .hd, bitrate: .manual(mbps: 8))
        let harness = Harness(pairs: pairs, pictureSettings: [SampleMacs.studioID: stored],
                              pointerMode: .touch, playsSound: false)
        #expect(harness.model.pictureSettings(for: SampleMacs.studioID) == stored)
        #expect(harness.model.pointerMode == .touch)
        #expect(!harness.model.playsSound)
    }

    @Test func forgettingAMacRemovesItsPairingAndPictureSettings() {
        let stored = PictureSettings(resolution: .hd)
        let harness = Harness(pairs: pairs, pictureSettings: [SampleMacs.studioID: stored,
                                                              SampleMacs.airID: stored])
        harness.model.forget(SampleMacs.studioID)

        #expect(harness.pairing.forgotten == [SampleMacs.studioID])
        #expect(harness.model.pairs == [SampleMacs.pairedAir])
        #expect(harness.preferences.pictureSettings == [SampleMacs.airID: stored])
        #expect(harness.model.pictureSettings(for: SampleMacs.studioID) == PictureSettings())
    }

    @Test func aMacWhosePairingCannotBeRemovedKeepsItsPictureSettings() {
        let stored = PictureSettings(resolution: .hd)
        let harness = Harness(pairs: pairs, pictureSettings: [SampleMacs.studioID: stored])
        harness.pairing.cannotForget = true
        #expect(!harness.model.forget(SampleMacs.studioID))

        #expect(harness.pairing.forgotten == [SampleMacs.studioID])
        #expect(harness.model.pairs == pairs)
        #expect(harness.model.pictureSettings(for: SampleMacs.studioID) == stored)
        #expect(harness.preferences.pictureSettings == [SampleMacs.studioID: stored])

        // Forgetting again, once the pairing can be removed, removes both.
        harness.pairing.cannotForget = false
        #expect(harness.model.forget(SampleMacs.studioID))
        #expect(harness.model.pairs == [SampleMacs.pairedAir])
        #expect(harness.preferences.pictureSettings.isEmpty)
    }

    @Test func saysWhenAMacCannotBeForgottenUntilAnswered() throws {
        let harness = Harness(pairs: pairs)
        harness.model.forget(SampleMacs.airID)
        #expect(harness.model.forgetAlert == nil)

        harness.pairing.cannotForget = true
        harness.model.forget(SampleMacs.studioID)
        let alert = try #require(harness.model.forgetAlert)
        #expect(alert.mac.id == SampleMacs.studioID)
        #expect(alert.title == "Couldn’t forget Studio Mac")
        #expect(alert.message == "Studio Mac is still paired with this iPhone. "
            + "Try again, or restart this iPhone if it keeps happening.")
        #expect(ForgetAlert(mac: alert.mac, device: .iPad).message == "Studio Mac is still paired with this iPad. "
            + "Try again, or restart this iPad if it keeps happening.")

        harness.model.dismissForgetAlert()
        #expect(harness.model.forgetAlert == nil)
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
    }

    @Test func connectsWithTheMacsPictureSettings() async {
        let chosen = PictureSettings(resolution: .qhd, bitrate: .manual(mbps: 60))
        let harness = Harness(nearby: .found([studio]), pairs: pairs, pictureSettings: [SampleMacs.studioID: chosen])
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value

        #expect(harness.connections.pictures == [chosen])
    }

    @Test func eachDesktopOpensInSettingsPointerModeUntilSwitched() async {
        let harness = Harness(nearby: .found([studio]), pairs: pairs, pointerMode: .touch)
        harness.model.becameActive()
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        #expect(harness.model.desktopPointerMode == .touch)

        harness.model.switchDesktopPointerMode(to: .trackpad)
        #expect(harness.model.desktopPointerMode == .trackpad)
        #expect(harness.model.pointerMode == .touch)
        #expect(harness.preferences.pointerMode == .touch)

        harness.model.disconnect()
        harness.model.connect(to: studio.id)
        #expect(harness.model.desktopPointerMode == .touch)
    }

    @Test func savesThePointerModeAndSound() {
        let harness = Harness()
        harness.model.setPointerMode(.touch)
        harness.model.setPlaysSound(false)

        #expect(harness.model.pointerMode == .touch)
        #expect(!harness.model.playsSound)
        #expect(harness.preferences.pointerMode == .touch)
        #expect(!harness.preferences.playsSound)
    }

    @Test func storesSettingsInUserDefaults() throws {
        let suite = "SettingsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let fresh = StoredPreferences(defaults)
        #expect(fresh.pointerMode == .trackpad)
        #expect(fresh.playsSound)
        #expect(fresh.pictureSettings.isEmpty)

        let chosen = PictureSettings(resolution: .uhd, bitrate: .manual(mbps: 5))
        fresh.pointerMode = .touch
        fresh.playsSound = false
        fresh.pictureSettings = [SampleMacs.studioID: chosen]

        let relaunched = StoredPreferences(defaults)
        #expect(relaunched.pointerMode == .touch)
        #expect(!relaunched.playsSound)
        #expect(relaunched.pictureSettings == [SampleMacs.studioID: chosen])
    }

    @Test func fallsBackToTheDefaultsWhenStoredSettingsCannotBeRead() throws {
        let suite = "SettingsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(Data("not settings".utf8), forKey: "pictureSettings")
        defaults.set("joystick", forKey: "pointerMode")
        let preferences = StoredPreferences(defaults)
        #expect(preferences.pictureSettings.isEmpty)
        #expect(preferences.pointerMode == .trackpad)
    }
}

/// Typing a paired Mac's Mbps. What's typed is a draft, saved only when
/// typing ends: on leaving the field with Done or a tap elsewhere, or on
/// leaving the Mac's page or Settings while typing. All of these end it
/// through `finishTypingBitrate`.
@MainActor
struct BitrateTypingTests {
    private let id = SampleMacs.studioID

    @Test(arguments: [
        // 50, type 200, typing ends: 50 stays saved and shown.
        ("200", 50, "50"),
        // 50, type 120, typing ends: 120 is saved.
        ("120", 120, "120"),
        // Leaving while 80 is typed: 80 is saved.
        ("80", 80, "80"),
        // Leaving while 2 is typed: 50 stays.
        ("2", 50, "50"),
    ])
    func savesWhatWasTypedOnlyWhenTypingEndsIfItIsValid(_ typed: String, _ savedMbps: Int, _ shown: String) {
        let harness = Harness(pairs: [SampleMacs.pairedStudio],
                              pictureSettings: [id: PictureSettings(bitrate: .manual(mbps: 50))])
        var draft = BitrateDraft(harness.model.pictureSettings(for: id).bitrate)
        // A keystroke at a time, which saves nothing, though "20" and "12"
        // are valid on the way.
        for end in typed.indices {
            draft.text = String(typed[...end])
        }
        #expect(harness.model.pictureSettings(for: id).bitrate == .manual(mbps: 50))

        harness.model.finishTypingBitrate(&draft, for: id)
        #expect(harness.model.pictureSettings(for: id).bitrate == .manual(mbps: savedMbps))
        #expect(harness.preferences.pictureSettings[id]?.bitrate == .manual(mbps: savedMbps))
        #expect(draft.text == shown)
    }

    @Test func choosingAutomaticWhileTypingSavesNothingTyped() {
        let harness = Harness(pairs: [SampleMacs.pairedStudio],
                              pictureSettings: [id: PictureSettings(bitrate: .manual(mbps: 50))])
        var draft = BitrateDraft(harness.model.pictureSettings(for: id).bitrate)
        draft.text = "80"
        harness.model.setBitrate(.automatic, for: id)
        harness.model.finishTypingBitrate(&draft, for: id)
        #expect(harness.model.pictureSettings(for: id).bitrate == .automatic)
    }
}
