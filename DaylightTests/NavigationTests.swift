import Testing
@testable import Daylight

/// Where Settings opens and what closes its pages.
@MainActor
struct NavigationTests {
    private let studio = SampleMacs.studioID
    private let air = SampleMacs.airID

    @Test func opensSettingsAtItsTop() {
        let navigation = AppNavigation(settingsPath: [.mac(studio)], settingsConfirmation: .forget(studio))
        navigation.openSettings()
        #expect(navigation.showsSettings)
        #expect(navigation.settingsPath.isEmpty)
        #expect(navigation.settingsConfirmation == nil)
    }

    @Test func opensSettingsFromPairOnceItHasClosed() {
        let navigation = AppNavigation()
        navigation.openSettingsAfterPair()
        #expect(!navigation.showsSettings)

        navigation.pairClosed()
        #expect(navigation.showsSettings)

        // Pair opens again later and closes with Cancel.
        navigation.showsSettings = false
        navigation.pairClosed()
        #expect(!navigation.showsSettings)
    }

    @Test func goesBackOnePage() {
        let navigation = AppNavigation(showsSettings: true, settingsPath: [.mac(studio), .resolution(studio)])
        navigation.goBack()
        #expect(navigation.settingsPath == [.mac(studio)])
        navigation.goBack()
        navigation.goBack()
        #expect(navigation.settingsPath.isEmpty)
    }

    @Test func closesAForgottenMacsPagesOnly() {
        let navigation = AppNavigation(showsSettings: true, settingsPath: [.mac(studio), .resolution(studio)])
        navigation.closePages(of: air)
        #expect(navigation.settingsPath == [.mac(studio), .resolution(studio)])
        navigation.closePages(of: studio)
        #expect(navigation.settingsPath.isEmpty)
        #expect(navigation.showsSettings)
    }
}
