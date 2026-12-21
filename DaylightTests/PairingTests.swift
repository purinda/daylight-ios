import Testing
@testable import Daylight

/// Pairing once on the same network (A4, section 4.2).
@MainActor
struct PairingTests {
    private let studio = SampleMacs.studio
    private let air = SampleMacs.air

    @Test func pairsWithAMacOnThisNetwork() async {
        let harness = Harness(nearby: .found([studio]))
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        #expect(harness.model.pairingStep == .start(.studio, search: .found(studio)))

        harness.model.continuePairing(deviceName: "  Kitchen iPhone ")
        #expect(harness.model.pairingStep == .pin(.studio, Harness.pin, expires: Harness.now.addingTimeInterval(90)))
        await harness.model.pairingTask?.value
        #expect(harness.pairing.requests == [.init(mac: studio, pin: Harness.pin, deviceName: "Kitchen iPhone")])
        #expect(harness.model.pairingStep == .paired(.studio))
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        harness.model.closePairing()
        #expect(harness.model.pairingStep == nil)
    }

    @Test(arguments: [DeviceKind.iPhone, .iPad])
    func anEmptyNameOnTheMacIsTheDevicesKind(_ device: DeviceKind) async {
        let harness = Harness(device: device, nearby: .found([studio]))
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing(deviceName: " \n ")
        await harness.model.pairingTask?.value
        #expect(harness.pairing.requests.map(\.deviceName) == [device.rawValue])
    }

    @Test func thePINExpiresAfterItsTime() async {
        let harness = Harness(nearby: .found([studio]), pairingOutcome: .wait, waits: [.pin])
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing(deviceName: "iPhone")
        let request = harness.model.pairingTask
        await harness.model.pinTimer?.value
        #expect(harness.model.pairingStep == .failed(.studio, .expired))
        #expect(request?.isCancelled == true)
        #expect(harness.model.pairs.isEmpty)
    }

    @Test(arguments: [PairingFailure.declined, .unreachable])
    func showsWhyPairingDidNotFinishAndCanTryAgain(_ failure: PairingFailure) async {
        let harness = Harness(nearby: .found([studio]), pairingOutcome: .fail(failure))
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing(deviceName: "iPhone")
        await harness.model.pairingTask?.value
        #expect(harness.model.pairingStep == .failed(.studio, failure))
        #expect(harness.model.pairs.isEmpty)

        harness.model.retryPairing()
        #expect(harness.model.pairingStep == .start(.studio, search: .found(studio)))
    }

    @Test func cancelStopsWaitingForTheMac() async {
        let harness = Harness(nearby: .found([studio]), pairingOutcome: .wait)
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing(deviceName: "iPhone")
        let request = harness.model.pairingTask
        harness.model.closePairing()
        await request?.value
        #expect(request?.isCancelled == true)
        #expect(harness.model.pairingStep == nil)
        #expect(harness.model.pairs.isEmpty)
    }

    @Test func looksForAnAccountMacThatIsNotOnThisNetworkYet() {
        let harness = Harness(signedIn: true, accountMacs: .macs([SampleMacs.onAccount(air)]))
        harness.model.becameActive()
        harness.model.startPairing(air.id)
        #expect(harness.model.pairingStep == .start(.airOnAccount, search: .looking))

        harness.discovery.report(.found([air]))
        #expect(harness.model.pairingStep == .start(.air, search: .found(air)))
    }

    @Test func suggestsTheSameWiFiWhenTheMacIsNotFound() async {
        let harness = Harness(signedIn: true, accountMacs: .macs([SampleMacs.onAccount(air)]), waits: [.pairingSearch])
        harness.model.becameActive()
        harness.model.startPairing(air.id)
        await harness.model.pairingSearchTimer?.value
        #expect(harness.model.pairingStep == .start(.airOnAccount, search: .notFound))
        // Continue needs the Mac on this network.
        harness.model.continuePairing(deviceName: "iPhone")
        #expect(harness.model.pairingStep == .start(.airOnAccount, search: .notFound))

        harness.model.retryPairing()
        #expect(harness.model.pairingStep == .start(.airOnAccount, search: .looking))
        await harness.model.pairingSearchTimer?.value

        // Joining the Mac's Wi‑Fi later still finds it.
        harness.discovery.report(.found([air]))
        #expect(harness.model.pairingStep == .start(.air, search: .found(air)))
    }

    @Test func connectNowOpensTheDesktop() async {
        let harness = Harness(nearby: .found([studio]))
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing(deviceName: "iPhone")
        await harness.model.pairingTask?.value

        harness.model.connectAfterPairing()
        #expect(harness.model.pairingStep == nil)
        #expect(harness.model.connection == .connecting(.studio))
        await harness.model.connectTask?.value
        #expect(harness.model.connection == .connected(.studio))
        #expect(harness.connections.routes == [.local(studio)])
    }

    @Test func forgettingRemovesOnlyThisDevicesPairing() {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir])
        harness.model.becameActive()
        harness.model.forget(SampleMacs.airID)
        #expect(harness.pairing.forgotten == [SampleMacs.airID])
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
    }

    @Test func pinsAreFourDigits() {
        for _ in 0..<100 {
            let pin = PIN.random()
            #expect(pin.digits.count == 4)
            #expect(pin.digits.allSatisfy { (0...9).contains($0) })
        }
        #expect(PIN([0, 4, 2, 1]).description == "0421")
    }
}
