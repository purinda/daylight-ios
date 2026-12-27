import Testing
import UIKit
@testable import Daylight

/// No camera, desktop or production storage. Every frame is synthetic.
@MainActor
struct LastScreensTests {
    private let studio = SampleMacs.studioID

    @Test func onlyTrustedCardsOfThePairedKindShowTheImage() async throws {
        let screens = LastScreens()
        screens.synchronize([SampleMacs.pairedStudio, SampleMacs.pairedLinux])
        #expect(screens.enabled(for: studio))
        #expect(screens.enabled(for: SampleMacs.linuxID))
        #expect(screens.begin(SampleMacs.airID) == nil)
        let session = try #require(screens.begin(studio))
        session.submitted(try madeUpPicture(width: 64, height: 36))
        #expect(screens.image(for: studio) == nil)
        await screens.finish(session)?.value
        #expect(screens.image(for: MacCard.studio(.online)) != nil)
        #expect(screens.image(for: MacCard.studio(.notOnThisNetwork)) != nil)
        #expect(screens.image(for: MacCard.studio(.notVerified(isOnlineOnAccount: true))) == nil)
        #expect(screens.image(for: MacCard.studio(.notPaired(hostName: "studio.local"))) == nil)
        var anotherKind = MacCard.studio(.online)
        anotherKind.kind = .sunshine
        #expect(screens.image(for: anotherKind) == nil)
        screens.setEnabled(false, for: studio)
        #expect(screens.image(for: studio) == nil)
        #expect(screens.begin(studio) == nil)
        let sunshine = try #require(screens.begin(SampleMacs.linuxID))
        sunshine.submitted(try madeUpPicture(width: 32, height: 18))
        await screens.finish(sunshine)?.value
        #expect(screens.image(for: SampleMacs.linuxID) != nil)
        #expect(screens.image(for: studio) == nil)
    }

    @Test func emptySessionsPreserveThePreviousPictureAndDisabledWritesCannotComeBack() async throws {
        let screens = LastScreens()
        screens.synchronize([SampleMacs.pairedStudio])
        let first = try #require(screens.begin(studio))
        first.submitted(try madeUpPicture(width: 64, height: 36))
        await screens.finish(first)?.value
        let previous = try #require(screens.image(for: studio))
        let empty = try #require(screens.begin(studio))
        await screens.finish(empty)?.value
        #expect(screens.image(for: studio) === previous)
        let stale = try #require(screens.begin(studio))
        stale.submitted(try madeUpPicture(width: 48, height: 27))
        let current = try #require(screens.begin(studio))
        await screens.finish(stale)?.value
        #expect(screens.image(for: studio) === previous)
        current.submitted(try madeUpPicture(width: 128, height: 72))
        let pending = screens.finish(current)
        screens.setEnabled(false, for: studio)
        screens.setEnabled(true, for: studio)
        await pending?.value
        #expect(screens.image(for: studio) == nil)
    }

    @Test func relaunchRestoresOnlyMatchingPairingsAndOptOutLastsUntilForget() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let folder = FileManager.default.temporaryDirectory.appending(component: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        let store = StandInPairings([LiveDiscovery.pairedStudio])
        let id = MacID(host: LiveDiscovery.studio.id)
        let pairs = [PairedMac(id: id, name: "Studio")]
        func launch() -> LastScreens {
            let screens = LastScreens(store: store, defaults: defaults, folder: folder)
            screens.synchronize(pairs)
            return screens
        }
        let initial = launch()
        let session = try #require(initial.begin(id))
        session.submitted(try madeUpPicture(width: 64, height: 36))
        await initial.finish(session)?.value
        let restored = launch()
        try await until { restored.image(for: id) != nil }
        #expect(restored.image(for: id)?.size.width == 64)
        store.pairedHosts = [LiveDiscovery.pairing(with: LiveDiscovery.studio, at: "studio.local", pairID: 2)]
        let replacement = launch()
        try await until { (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) == [] }
        #expect(replacement.image(for: id) == nil)
        replacement.setEnabled(false, for: id)
        store.pairedHosts = [LiveDiscovery.pairedStudio]
        let disabled = launch()
        #expect(!disabled.enabled(for: id))
        disabled.synchronize([])
        disabled.synchronize(pairs)
        #expect(disabled.enabled(for: id))
        #expect(disabled.image(for: id) == nil)
    }

    @Test func unreadableImagesFallBackAndOptingOutDeletesTheProtectedFile() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let folder = FileManager.default.temporaryDirectory.appending(component: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        let store = StandInPairings([LiveDiscovery.pairedStudio])
        let id = MacID(host: LiveDiscovery.studio.id)
        func launch() -> LastScreens {
            let screens = LastScreens(store: store, defaults: defaults, folder: folder)
            screens.synchronize([PairedMac(id: id, name: "Studio")])
            return screens
        }
        func write(_ screens: LastScreens) async throws -> URL {
            let session = try #require(screens.begin(id))
            session.submitted(try madeUpPicture(width: 64, height: 36))
            await screens.finish(session)?.value
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            #expect(files.count == 1)
            return try #require(files.first)
        }
        let invalid = try await write(launch())
        try Data([0xff, 0xd8, 0xff]).write(to: invalid)
        let restored = launch()
        try await until { !FileManager.default.fileExists(atPath: invalid.path) }
        #expect(restored.image(for: id) == nil)
        let valid = try await write(restored)
        restored.setEnabled(false, for: id)
        try await until { !FileManager.default.fileExists(atPath: valid.path) }
        #expect(restored.image(for: id) == nil)
        #expect(!launch().enabled(for: id))
    }

    @Test func onlySuccessfulForgetDeletesTheThumbnail() async throws {
        let harness = Harness(pairs: [SampleMacs.pairedStudio])
        let screens = harness.model.lastScreens
        let session = try #require(screens.begin(studio))
        session.submitted(try madeUpPicture(width: 64, height: 36))
        await screens.finish(session)?.value
        harness.pairing.cannotForget = true
        #expect(!harness.model.forget(studio))
        #expect(screens.image(for: studio) != nil)
        harness.pairing.cannotForget = false
        #expect(harness.model.forget(studio))
        #expect(screens.image(for: studio) == nil)
        #expect(!screens.enabled(for: studio))
    }

    @Test func disconnectSavesTheFrameAndRevocationClearsIt() async throws {
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio])
        harness.connections.desktopPictures = StandInPictures()
        let model = harness.model
        model.becameActive()
        model.connect(to: studio)
        await model.connectTask?.value
        #if DAYLIGHT_REFERENCE_STREAM
        #expect(model.desktop?.lastScreen == nil)
        #else
        let session = try #require(model.desktop?.lastScreen)
        session.submitted(try madeUpPicture(width: 64, height: 36))
        model.disconnect()
        try await until { model.lastScreens.image(for: studio) != nil }
        model.connect(to: studio)
        await model.connectTask?.value
        let next = try #require(model.desktop?.lastScreen)
        next.submitted(try madeUpPicture(width: 128, height: 72))
        harness.connections.session?.end(.revoked)
        #expect(model.lastScreens.image(for: studio) == nil)
        #endif
    }
}
