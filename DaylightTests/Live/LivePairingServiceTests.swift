import DaylightIdentity
import DaylightPairing
import Foundation
import GameStream
import Testing
@testable import Daylight

/// Pairing with Macs as `PairingService` says, on stand-ins for
/// DaylightPairing's pairing, this device's pairings and discovery. Nothing
/// here reaches a network.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LivePairingServiceTests {
    private let studio = LivePairing.studio
    private let pairedStudio = LiveDiscovery.pairedStudio
    private let pairedAir = LiveDiscovery.pairedAir

    // MARK: Requests

    @Test func beginsARequestWithANewPINThatExpiresWhenTheMacWithdrawsIt() async throws {
        let live = LivePairing()
        let request = try live.service.begin(with: studio)
        #expect(request.mac == studio)
        #expect(request.expires == live.clock.now.addingTimeInterval(90))
        // Nothing is sent yet.
        #expect(await live.client.requests.isEmpty)
    }

    @Test func cannotBeginWithoutRandomBytesForAPIN() async {
        let live = LivePairing(pins: { () throws(PairingError) in throw .failed })
        #expect(throws: PairingFailure.failed) { try live.service.begin(with: studio) }
    }

    // MARK: Pairing

    @Test func pairsWithTheMacWhereDiscoveryFoundItShowingItsPIN() async throws {
        let live = LivePairing()
        live.discovery.places[studio.id] = ("studio.local", 47990)
        await live.client.pair(as: pairedStudio)
        let request = try live.service.begin(with: studio)
        let paired = try await live.service.pair(request)

        #expect(paired == PairedMac(id: studio.id, name: "Studio Mac"))
        let pin = request.pin.digits.map(String.init).joined()
        #expect(await live.client.requests == [.init(id: LiveDiscovery.studio.id, host: "studio.local", port: 47990,
                                                      pin: pin)])
        #expect(live.pairings.pairedHosts == [pairedStudio])
        #expect(live.service.pairedMacs == [paired])
        // Discovery heard of it once the store kept it.
        #expect(live.discovery.made == [pairedStudio])
        #expect(live.discovery.keptWhenTold == [[pairedStudio]])
    }

    @Test func pairsAtTheMacsHostNameWhenDiscoveryNoLongerListsIt() async throws {
        let live = LivePairing()
        await live.client.pair(as: pairedStudio)
        _ = try await live.service.pair(try live.service.begin(with: studio))
        let sent = try #require(await live.client.requests.first)
        #expect(sent.host == "studio.local" && sent.port == PairingClient.port)
    }

    @Test func savesThePairingInPlaceOfAnEarlierOneWithTheSameMac() async throws {
        let earlier = LiveDiscovery.pairing(with: LiveDiscovery.studio, at: "192.168.1.20", pairID: 9)
        let live = LivePairing(pairings: [earlier, pairedAir])
        await live.client.pair(as: pairedStudio)
        _ = try await live.service.pair(try live.service.begin(with: studio))
        #expect(Set(live.pairings.pairedHosts) == [pairedStudio, pairedAir])
    }

    @Test(arguments: [
        (PairingError.noHost, PairingFailure.notAnswering),
        (.unreachable, .notAnswering),
        (.declined, .declined),
        (.expired, .expired),
        (.busy, .busy),
        (.wrongPIN, .wrongPIN),
        (.unverified, .unverified),
        (.failed, .failed),
    ])
    func saysWhyPairingDidNotFinish(_ error: PairingError, _ failure: PairingFailure) async throws {
        let live = LivePairing()
        await live.client.fail(with: error)
        let request = try live.service.begin(with: studio)
        await #expect(throws: failure) { try await live.service.pair(request) }
        #expect(live.pairings.saved.isEmpty)
        #expect(live.discovery.made.isEmpty)
    }

    @Test func saysWhenLocalNetworkAccessIsDenied() async throws {
        let live = LivePairing()
        await live.client.fail(with: .localNetworkDenied)
        let request = try live.service.begin(with: studio)
        await #expect(throws: LocalNetworkDenied()) { try await live.service.pair(request) }
        #expect(live.pairings.saved.isEmpty)
    }

    @Test func cancellingWithdrawsTheRequest() async throws {
        let live = LivePairing()
        await live.client.pair(as: pairedStudio)
        await live.client.hold()
        let request = try live.service.begin(with: studio)
        let pairing = Task { try await live.service.pair(request) }
        try await live.client.until(.held)
        pairing.cancel()
        await #expect(throws: CancellationError.self) { try await pairing.value }
        try await live.client.until(.cancelled)
        #expect(live.pairings.saved.isEmpty)
        #expect(live.discovery.made.isEmpty)
    }

    @Test func keepsAPairingTheMacSavedJustAsTheRequestWasCancelled() async throws {
        let live = LivePairing()
        await live.client.pair(as: pairedStudio)
        await live.client.hold()
        await live.client.answerEvenIfCancelled()
        let request = try live.service.begin(with: studio)
        let pairing = Task { try await live.service.pair(request) }
        try await live.client.until(.held)
        pairing.cancel()
        // The Mac keeps the pairing, so this device does too.
        #expect(try await pairing.value == PairedMac(id: studio.id, name: "Studio Mac"))
        #expect(live.pairings.pairedHosts == [pairedStudio])
        #expect(live.discovery.made == [pairedStudio])
    }

    @Test func failsWhenThisDeviceCantKeepThePairing() async throws {
        let live = LivePairing()
        live.pairings.refusesToSave = true
        await live.client.pair(as: pairedStudio)
        let request = try live.service.begin(with: studio)
        await #expect(throws: PairingFailure.failed) { try await live.service.pair(request) }
        #expect(live.service.pairedMacs.isEmpty)
        #expect(live.discovery.made.isEmpty)
    }

    @Test func sendsOnlyARequestItMadeAndOnlyOnce() async throws {
        let live = LivePairing()
        await live.client.pair(as: pairedStudio)
        let request = try live.service.begin(with: studio)
        // A request another service made a second later isn't one of this
        // service's, whatever its PIN.
        let elsewhere = LivePairing()
        elsewhere.clock.now = live.clock.now.addingTimeInterval(1)
        let madeElsewhere = try elsewhere.service.begin(with: studio)
        await #expect(throws: PairingFailure.failed) { try await live.service.pair(madeElsewhere) }

        _ = try await live.service.pair(request)
        await #expect(throws: PairingFailure.failed) { try await live.service.pair(request) }
        #expect(await live.client.requests.count == 1)
    }

    @Test func sendsNothingOnceTheRequestHasExpired() async throws {
        let live = LivePairing()
        let request = try live.service.begin(with: studio)
        live.clock.now = request.expires
        await #expect(throws: PairingFailure.expired) { try await live.service.pair(request) }
        #expect(await live.client.requests.isEmpty)
    }

    @Test func forgetsARequestThatExpiredUnsentOnceItBeginsAnother() async throws {
        let live = LivePairing()
        let expired = try live.service.begin(with: studio)
        live.clock.now = expired.expires
        _ = try live.service.begin(with: studio)
        await #expect(throws: PairingFailure.failed) { try await live.service.pair(expired) }
    }

    @Test func pairsOnlyWithAMacNamedByItsHostID() async throws {
        let live = LivePairing()
        let mac = NearbyMac(id: MacID("Studio"), name: "Studio Mac", hostName: "studio.local")
        let request = try live.service.begin(with: mac)
        await #expect(throws: PairingFailure.notAnswering) { try await live.service.pair(request) }
        #expect(await live.client.requests.isEmpty)
    }

    // MARK: Pairings

    @Test func listsThePairingsTheStoreKeeps() {
        let live = LivePairing(pairings: [pairedStudio, pairedAir])
        #expect(live.service.pairedMacs == [PairedMac(id: studio.id, name: "Studio Mac"),
                                            PairedMac(id: MacID(host: LiveDiscovery.air.id), name: "MacBook Air")])
    }

    @Test func forgettingRemovesThePairingAndTellsDiscovery() throws {
        let live = LivePairing(pairings: [pairedStudio, pairedAir])
        try live.service.forget(studio.id)
        #expect(live.pairings.pairedHosts == [pairedAir])
        #expect(live.discovery.removed == [LiveDiscovery.studio.id])
        #expect(live.discovery.keptWhenTold == [[pairedAir]])

        // Forgetting a Mac this device isn't paired with changes nothing.
        try live.service.forget(studio.id)
        try live.service.forget(MacID("Studio"))
        #expect(live.pairings.removed == [LiveDiscovery.studio.id])
        #expect(live.discovery.removed == [LiveDiscovery.studio.id])
    }

    @Test func saysWhenAPairingCantBeRemovedAndKeepsIt() throws {
        let live = LivePairing(pairings: [pairedStudio])
        live.pairings.refusesToRemove = true
        #expect(throws: (any Error).self) { try live.service.forget(studio.id) }
        #expect(live.service.pairedMacs == [PairedMac(id: studio.id, name: "Studio Mac")])
        #expect(live.discovery.removed.isEmpty)

        // Forgetting it again, once it can be removed, tells discovery.
        live.pairings.refusesToRemove = false
        try live.service.forget(studio.id)
        #expect(live.service.pairedMacs.isEmpty)
        #expect(live.discovery.removed == [LiveDiscovery.studio.id])
    }

    @Test func namesThisDeviceAsMacsShowIt() throws {
        let identity = try DeviceIdentity.generate()
        let pairings = StandInPairings([])
        let service = LivePairingService(identity: identity, device: .iPhone, store: pairings,
                                         discovery: StandInPairingDiscovery(pairings))
        #expect(service.nameOnMacs == identity.nameOnMac)
    }

    // MARK: Sunshine

    private let linux = NearbyMac(id: MacID(host: PairedComputer.linuxID), name: "Linux PC", hostName: "linux-pc.local",
                                  kind: .sunshine, port: 48989)

    @Test func pairsWithASunshineComputerAsSunshineAndKeepsThePairing() async throws {
        let live = LivePairing(pairings: [pairedStudio])
        await live.sunshine.proves(.success(.linux))
        let request = try live.service.begin(with: linux)
        // Sunshine keeps a request for 5 minutes.
        #expect(request.expires == live.clock.now.addingTimeInterval(300))
        let paired = try await live.service.pair(request)

        #expect(paired == PairedMac(id: linux.id, name: "Linux PC", kind: .sunshine))
        #expect(live.service.pairedMacs == [PairedMac(id: studio.id, name: "Studio Mac"), paired])
        let pin = request.pin.digits.map(String.init).joined()
        #expect(await live.sunshine.requests == [.init(id: PairedComputer.linuxID, host: "linux-pc.local", port: 48989,
                                                       pin: pin)])
        #expect(await live.client.requests.isEmpty)
        #expect(live.discovery.made == [PairedHost(.linux)])
    }

    @Test func pairsWithASunshineComputerWhereDiscoveryFoundIt() async throws {
        let live = LivePairing()
        live.discovery.places[linux.id] = ("192.168.1.30", 47989)
        await live.sunshine.proves(.success(.linux))
        _ = try await live.service.pair(try live.service.begin(with: linux))
        let sent = try #require(await live.sunshine.requests.first)
        #expect(sent.host == "192.168.1.30" && sent.port == 47989)
    }

    @Test(arguments: [
        (GameStreamError.unreachable, PairingFailure.notAnswering), (.timedOut, .notAnswering),
        (.wrongPIN, .wrongPIN), (.pinExpired, .expired), (.busy, .busy), (.declined, .declined),
        (.unverified, .unverified), (.notPaired, .unverified), (.daylightMac, .outdated),
        (.invalidReply, .failed), (.refused(400), .failed), (.failed, .failed),
    ])
    func saysWhyPairingWithSunshineDidNotFinish(_ error: GameStreamError, _ failure: PairingFailure) async throws {
        let live = LivePairing()
        await live.sunshine.proves(.failure(error))
        await #expect(throws: failure) { try await live.service.pair(live.service.begin(with: linux)) }
        #expect(live.service.pairedMacs.isEmpty && live.discovery.made.isEmpty)
    }

    @Test func saysWhenLocalNetworkIsOffOrPairingWithSunshineIsCancelled() async throws {
        let live = LivePairing()
        await live.sunshine.proves(.failure(.localNetworkDenied))
        await #expect(throws: LocalNetworkDenied.self) { try await live.service.pair(live.service.begin(with: linux)) }
        await live.sunshine.proves(.failure(.cancelled))
        await #expect(throws: CancellationError.self) { try await live.service.pair(live.service.begin(with: linux)) }
    }

    @Test func aSunshinePairingThatCannotBeKeptFails() async throws {
        let live = LivePairing()
        live.pairings.refusesToSave = true
        await live.sunshine.proves(.success(.linux))
        await #expect(throws: PairingFailure.failed) { try await live.service.pair(live.service.begin(with: linux)) }
        #expect(live.discovery.made.isEmpty)
    }

    // MARK: With discovery

    @Test func pairsWhereLiveDiscoveryFoundTheMacWhichThenListsItAsPaired() async throws {
        let found = LiveDiscovery()
        await found.checks.answer(at: "studio.local", with: LiveDiscovery.studio)
        found.start()
        // Bonjour found Studio Mac on a pairing port of its own.
        found.browser.send(.found(LiveDiscovery.studioService),
                           .resolved(LiveDiscovery.studioService, host: "studio.local.", port: 47990, txt: Data([0])))
        try await found.reports.until(1)

        let client = StandInHostPairing()
        let made = PairedHost(certificate: pairedStudio.certificate, pairID: pairedStudio.pairID,
                              hostID: LiveDiscovery.studio.id, name: "Studio Mac",
                              address: HostAddress(host: "studio.local", port: 47990, lastIPv4: "192.168.1.20"))
        await client.pair(as: made)
        let service = LivePairingService(client: client, sunshine: StandInSunshine(), store: found.pairings, discovery: found.service,
                                         nameOnMacs: "Device 1A2B3C4D")
        _ = try await service.pair(try service.begin(with: studio))

        let sent = try #require(await client.requests.first)
        #expect(sent.host == "studio.local" && sent.port == 47990)
        #expect(found.reports.all == [
            .found([NearbyMac(id: studio.id, name: "Studio Mac", hostName: "studio.local", port: 47990)]),
            .found([NearbyMac(id: studio.id, name: "Studio Mac", hostName: "studio.local", isPaired: true, port: 47990)]),
        ])
        found.service.stop()
    }
}
