import Foundation
import Testing
@testable import Daylight

/// Welcome on the first launch only, then looking for Macs (section 4.1,
/// A14).
@MainActor
struct WelcomeTests {
    @Test func looksForMacsOnlyAfterWelcome() {
        let harness = Harness(nearby: .found([SampleMacs.studio]), signedIn: true, accountMacs: .macs([]),
                              seenWelcome: false)
        #expect(harness.model.showsWelcome)

        // iOS asks for Local Network access when looking starts, so not yet.
        harness.model.becameActive()
        #expect(!harness.discovery.isLooking)
        #expect(!harness.account.isWatching)

        harness.model.finishWelcome()
        #expect(!harness.model.showsWelcome)
        #expect(harness.preferences.hasSeenWelcome)
        #expect(harness.discovery.isLooking)
        #expect(harness.account.isWatching)
        #expect(harness.model.macs.network == .macs([.studio(.notPaired(hostName: "studio.local"))]))
    }

    @Test func waitsUntilActiveToLookAfterWelcome() {
        let harness = Harness(nearby: .found([SampleMacs.studio]), seenWelcome: false)
        harness.model.finishWelcome()
        #expect(!harness.discovery.isLooking)
        harness.model.becameActive()
        #expect(harness.discovery.isLooking)
    }

    @Test func skipsWelcomeOnceSeen() {
        let harness = Harness(nearby: .found([SampleMacs.studio]))
        #expect(!harness.model.showsWelcome)
        harness.model.becameActive()
        #expect(harness.discovery.isLooking)
    }

    @Test func macDownloadIsThePublicLandingPage() {
        #expect(DaylightWebsite.macDownload.absoluteString == "https://daylight-rd.app/")
    }

    @Test func sunshineHelpReturnsToWelcomeBeforeDiscovery() {
        let navigation = Scenario.sunshineSetup.makeNavigation()
        let model = Scenario.sunshineSetup.makeModel()
        model.becameActive()
        #expect(navigation.showsSunshineSetup)
        #expect(!navigation.showsSettings)
        #expect(model.showsWelcome)
        navigation.showsSunshineSetup = false
        #expect(model.showsWelcome)
        model.finishWelcome()
        #expect(!model.showsWelcome)
        #expect(model.macs.network == .macs([.studio(.notPaired(hostName: "studio.local"))]))
    }

    @Test func setupGuideReturnsToSettingsWithBothPairings() async {
        let navigation = Scenario.setupGuide.makeNavigation()
        let (model, ready) = Scenario.setupGuide.prepare()
        await ready.value
        #expect(!model.showsWelcome)
        #expect(navigation.showsSettings)
        #expect(navigation.settingsPath == [.setupGuide])
        #expect(!navigation.showsSunshineSetup)
        #expect(navigation.settingsPath.first?.macID == nil)
        let paired = model.pairedMacs
        #expect(paired.map(\.id) == [SampleMacs.studioID, SampleMacs.airID])
        navigation.goBack()
        #expect(navigation.showsSettings)
        #expect(navigation.settingsPath.isEmpty)
        #expect(!model.showsWelcome)
        #expect(model.pairedMacs == paired)
    }

    @Test func remembersWelcomeBetweenLaunches() throws {
        let suite = "WelcomeTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(!StoredPreferences(defaults).hasSeenWelcome)
        StoredPreferences(defaults).hasSeenWelcome = true
        #expect(StoredPreferences(defaults).hasSeenWelcome)
    }
}
