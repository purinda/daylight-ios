import Testing
@testable import Daylight

/// Each scenario puts the model in the state of the board it stands for,
/// so previews and screenshots show what the canvas shows.
@MainActor
struct ScenarioTests {
    private let studio = SampleMacs.studio

    private func ready(_ scenario: Scenario) async -> AppModel {
        let (model, ready) = scenario.prepare()
        await ready.value
        return model
    }

    @Test func welcomeShowsOnTheFirstRunOnly() async {
        #expect(await ready(.firstRun).showsWelcome)
        #expect(!(await ready(.macFound)).showsWelcome)
    }

    @Test func macsBoards() async {
        let looking = await ready(.looking).macs
        #expect(looking.isLookingOnly)

        let found = await ready(.macFound).macs
        #expect(found.network == .macs([.studio(.notPaired(hostName: "studio.local"))]))
        #expect(found.suggestsEnterAddress)

        let paired = await ready(.paired).macs
        #expect(paired.network == .macs([.studio(.online)]))
        #expect(paired.otherPaired == [.air(.notOnThisNetwork)])
        #expect(paired.account == .hidden)

        let signedIn = await ready(.signedIn).macs
        #expect(signedIn.network == .macs([.studio(.online)]))
        #expect(signedIn.account == .macs([.air(.online)], footnote: .overTheInternet))

        let away = await ready(.away).macs
        #expect(away.network == .noneFound)
        #expect(away.account == .macs([.studio(.online), .air(.notOnline)], footnote: .whileHosting))

        let expired = await ready(.expired).macs
        #expect(expired.network == .macs([.studio(.online)]))
        #expect(expired.account == .expired)

        let unavailable = await ready(.accountUnavailable).macs
        #expect(unavailable.account == .unavailable(retrying: false))

        let none = await ready(.noMacs).macs
        #expect(none.isEmpty)
        #expect(none.suggestsSignIn)

        let localOff = await ready(.localNetworkOff).macs
        #expect(localOff.isLocalNetworkOffOnly)

        let localOffSignedIn = await ready(.localNetworkOffSignedIn).macs
        #expect(localOffSignedIn.network == .localNetworkOff)
        #expect(!localOffSignedIn.isLocalNetworkOffOnly)
        #expect(localOffSignedIn.account == .macs([.studio(.online), .air(.notOnline)], footnote: .whileHosting))
    }

    @Test func pairBoards() async {
        #expect(await ready(.pairStart).pairingStep == .start(studio))

        guard case .pin(let request) = await ready(.pairPIN).pairingStep else {
            Issue.record("Expected the PIN")
            return
        }
        #expect(request.mac == studio)
        // The board's PIN.
        #expect(request.pin == PIN([4, 8, 2, 1]))

        let failed = await ready(.pairFailed)
        #expect(failed.pairingAlert?.failure == .expired)

        #expect(await ready(.pairDone).pairingStep == .paired(studio))
        #expect(await ready(.enterAddress).pairingStep == .address(.editing))
        #expect(await ready(.addressNotFound).addressAlert == AddressAlert(address: "192.168.1.20"))
    }

    @Test func connectionBoards() async {
        #expect(await ready(.connecting).connection == .connecting(.studio))

        let error = await ready(.connectError)
        #expect(error.connection == .idle)
        #expect(error.alert == ConnectionAlert(mac: .studio, reason: .failed(.notFound), device: .current))

        let ended = await ready(.sessionEnded)
        #expect(ended.connection == .ended(.studio))
        #expect(ended.alert == ConnectionAlert(mac: .studio, reason: .ended(.endedByHost), device: .current))
    }
}
