import Foundation
import Testing
@testable import Daylight

/// Pairing once on the same network (A4, section 4.2).
@MainActor
struct PairingTests {
    private let studio = SampleMacs.studio
    private let air = SampleMacs.air
    private let request = PairingRequest(mac: SampleMacs.studio, pin: Harness.pin,
                                         expires: Harness.now.addingTimeInterval(90))

    @Test func pairsWithAMacOnThisNetwork() async {
        let harness = Harness(nearby: .found([studio]))
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        #expect(harness.model.pairingStep == .start(studio))

        harness.model.continuePairing()
        #expect(harness.model.pairingStep == .pin(request))
        await harness.model.pairingTask?.value
        // The service's PIN and expiry, and no name: the Mac names the
        // device itself.
        #expect(harness.pairing.requests == [request])
        #expect(harness.model.pairingStep == .paired(studio))
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
        #expect(harness.model.macs.network == .macs([.studio(.online)]))

        harness.model.closePairing()
        #expect(harness.model.pairingStep == nil)
    }

    @Test func showsTheNameMacsShowForThisDevice() {
        let harness = Harness()
        #expect(harness.model.nameOnMacs == "Device 1A2B3C4D")
    }

    @Test func pairsOnlyWithAMacOnThisNetwork() {
        let harness = Harness(nearby: .found([studio]), signedIn: true, accountMacs: .macs([SampleMacs.onAccount(air)]))
        harness.model.becameActive()
        harness.model.startPairing(air.id)
        #expect(harness.model.pairingStep == nil)
    }

    @Test func endsARequestTheServiceNeverAnswersOnceItHasExpired() async {
        let harness = Harness(nearby: .found([studio]), pairingOutcome: .wait, waits: [.pin])
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing()
        let pairing = harness.model.pairingTask
        await harness.model.pinTimer?.value
        // The service says when a request expires. The app waits 10 seconds
        // past that before ending it.
        #expect(harness.sleeps.durations.contains(.seconds(100)))
        #expect(harness.model.pairingStep == .failed(request, .expired, at: Harness.now))
        #expect(harness.model.pairingAlert == PairingAlert(mac: studio, failure: .expired, device: .iPhone))
        #expect(pairing?.isCancelled == true)
        #expect(harness.model.pairs.isEmpty)
    }

    @Test(arguments: [PairingFailure.declined, .expired, .wrongPIN, .notAnswering, .unverified, .busy, .failed])
    func saysWhyPairingDidNotFinishAndTriesAgainWithANewPIN(_ failure: PairingFailure) async {
        let harness = Harness(nearby: .found([studio]), pairingOutcome: .fail(failure))
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing()
        await harness.model.pairingTask?.value
        #expect(harness.model.pairingStep == .failed(request, failure, at: Harness.now))
        #expect(harness.model.pairingAlert == PairingAlert(mac: studio, failure: failure, device: .iPhone))
        #expect(harness.model.pairs.isEmpty)

        harness.model.retryPairing()
        let retry = PairingRequest(mac: studio, pin: Harness.nextPIN, expires: Harness.now.addingTimeInterval(90))
        #expect(harness.model.pairingStep == .pin(retry))
        #expect(harness.model.pairingAlert == nil)
        await harness.model.pairingTask?.value
        #expect(harness.pairing.requests.map(\.pin) == [Harness.pin, Harness.nextPIN])

        // OK returns to Macs.
        harness.model.closePairing()
        #expect(harness.model.pairingStep == nil)
        #expect(harness.model.pairingAlert == nil)
    }

    @Test func saysWhenThisDeviceCannotMakeAPINAndTriesAgain() async {
        let harness = Harness(nearby: .found([studio]))
        harness.pairing.cannotMakePIN = true
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing()
        #expect(harness.model.pairingStep == .couldNotStart(studio))
        #expect(harness.model.pairingAlert == PairingAlert(mac: studio, failure: .failed, device: .iPhone))
        #expect(harness.pairing.requests.isEmpty)
        #expect(harness.model.pairingTask == nil && harness.model.pinTimer == nil)

        harness.pairing.cannotMakePIN = false
        harness.model.retryPairing()
        #expect(harness.model.pairingStep == .pin(request))
        await harness.model.pairingTask?.value
        #expect(harness.model.pairingStep == .paired(studio))
    }

    @Test func showsLocalNetworkInsteadOfAnAlertWhenPairingIsDeniedIt() async {
        let harness = Harness(nearby: .found([studio]), pairingOutcome: .localNetworkDenied)
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing()
        let pinTimer = harness.model.pinTimer
        await harness.model.pairingTask?.value
        #expect(harness.model.pairingStep == nil)
        #expect(harness.model.pairingAlert == nil)
        #expect(pinTimer?.isCancelled == true)
        #expect(harness.model.macs.network == .localNetworkOff)
    }

    @Test func cancelStopsWaitingForTheMacWithNoAlert() async {
        let harness = Harness(nearby: .found([studio]), pairingOutcome: .wait)
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing()
        let pairing = harness.model.pairingTask
        let pinTimer = harness.model.pinTimer
        harness.model.closePairing()
        await pairing?.value
        #expect(pairing?.isCancelled == true)
        #expect(pinTimer?.isCancelled == true)
        #expect(harness.model.pairingStep == nil)
        #expect(harness.model.pairingAlert == nil)
        #expect(harness.model.pairs.isEmpty)
    }

    @Test func connectNowOpensTheDesktop() async {
        let harness = Harness(nearby: .found([studio]))
        harness.model.becameActive()
        harness.model.startPairing(studio.id)
        harness.model.continuePairing()
        await harness.model.pairingTask?.value

        harness.model.connectAfterPairing()
        #expect(harness.model.pairingStep == nil)
        #expect(harness.model.connection == .connecting(.studio))
        await harness.model.connectTask?.value
        #expect(harness.model.connection == .connected(.studio))
        #expect(harness.connections.routes == [.local(studio.proved)])
    }

    @Test func forgettingRemovesOnlyThisDevicesPairing() {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio, SampleMacs.pairedAir])
        harness.model.becameActive()
        harness.model.forget(SampleMacs.airID)
        #expect(harness.pairing.forgotten == [SampleMacs.airID])
        #expect(harness.model.pairs == [SampleMacs.pairedStudio])
    }

    @Test func aPINsDigitsNeverReachText() {
        let pin = PIN([0, 4, 2, 1])
        #expect(pin.digits == [0, 4, 2, 1])
        #expect("\(pin)" == "PIN(••••)")
        #expect(String(reflecting: pin) == "PIN(••••)")
        let request = PairingRequest(mac: studio, pin: pin, expires: Harness.now)
        var dumped = ""
        dump(request, to: &dumped)
        for text in [String(describing: request), String(reflecting: request), dumped] {
            #expect(text.contains("PIN(••••)"))
            #expect(!text.contains("0421") && !text.contains("digits"))
        }
    }
}

/// Enter Address, for a Mac that doesn't advertise itself (section 4.2).
@MainActor
struct EnterAddressTests {
    private let address = SampleMacs.address
    private let studio = SampleMacs.studioAtAddress

    @Test func findsTheMacAtAnAddressThenPairsAndConnects() async {
        let harness = Harness(nearby: .found([]), macsAtAddresses: [address: studio])
        harness.model.becameActive()
        harness.model.enterAddress()
        #expect(harness.model.pairingStep == .address(.editing))

        harness.model.findMac(at: " \(address)\n")
        #expect(harness.model.pairingStep == .address(.lookingUp(address)))
        await harness.model.lookupTask?.value
        #expect(harness.discovery.lookups == [address])
        #expect(harness.model.pairingStep == .start(studio))
        // Found at its address, it is on this network from then on.
        #expect(harness.model.macs.network == .macs([.studio(.notPaired(hostName: address))]))

        harness.model.continuePairing()
        await harness.model.pairingTask?.value
        #expect(harness.model.pairingStep == .paired(studio))
        harness.model.connectAfterPairing()
        await harness.model.connectTask?.value
        #expect(harness.connections.routes == [.local(studio.proved)])
    }

    @Test func returnsToMacsWhenTheAddressIsAPairedMac() async {
        let harness = Harness(nearby: .found([]), macsAtAddresses: [address: studio], pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.enterAddress()
        harness.model.findMac(at: address)
        await harness.model.lookupTask?.value
        #expect(harness.model.pairingStep == nil)
        #expect(harness.model.macs.network == .macs([.studio(.online)]))
        #expect(harness.pairing.requests.isEmpty)
    }

    @Test func findsNoMacWhereAPairedMacCannotProveItUntilItIsForgotten() async {
        let harness = Harness(nearby: .found([]), macsAtAddresses: [address: studio], pairs: [SampleMacs.pairedStudio],
                              waits: [.search])
        // Studio Mac removed this device, so it can't prove the pairing.
        harness.pairing.removedThisDevice = [studio.id]
        harness.model.becameActive()
        await harness.model.searchTimer?.value
        harness.model.enterAddress()
        harness.model.findMac(at: address)
        await harness.model.lookupTask?.value
        // Nothing is offered for pairing, and Studio Mac stays not found.
        #expect(harness.model.pairingStep == .address(.noAnswer(address)))
        #expect(harness.model.addressAlert == AddressAlert(address: address))
        #expect(harness.model.macs.network == .noneFound)
        #expect(harness.model.macs.otherPaired == [.studio(.notOnThisNetwork)])

        // OK, Cancel, then Settings › Studio Mac › Forget. What answered
        // wasn't kept, so it isn't listed.
        harness.model.dismissAddressAlert()
        harness.model.closePairing()
        harness.model.forget(studio.id)
        #expect(harness.model.macs.network == .noneFound)

        // Entering the address again offers pairing.
        harness.model.enterAddress()
        harness.model.findMac(at: address)
        await harness.model.lookupTask?.value
        #expect(harness.model.pairingStep == .start(studio))
    }

    @Test func saysWhenNothingAnswersAtTheAddress() async {
        let harness = Harness(nearby: .found([]), macsAtAddresses: [address: studio])
        harness.model.becameActive()
        harness.model.enterAddress()
        harness.model.findMac(at: "10.0.0.9")
        await harness.model.lookupTask?.value
        #expect(harness.model.pairingStep == .address(.noAnswer("10.0.0.9")))
        #expect(harness.model.addressAlert == AddressAlert(address: "10.0.0.9"))

        // OK returns to the address, to correct it.
        harness.model.dismissAddressAlert()
        #expect(harness.model.pairingStep == .address(.editing))
        #expect(harness.model.addressAlert == nil)
    }

    @Test func tryAgainLooksUpTheSameAddressAgain() async {
        let harness = Harness(nearby: .found([]), macsAtAddresses: [:])
        harness.model.becameActive()
        harness.model.enterAddress()
        harness.model.findMac(at: address)
        await harness.model.lookupTask?.value
        #expect(harness.model.pairingStep == .address(.noAnswer(address)))

        // Daylight opens on Studio Mac.
        harness.discovery.macsAtAddresses = [address: studio]
        harness.model.retryAddress()
        #expect(harness.model.pairingStep == .address(.lookingUp(address)))
        #expect(harness.model.addressAlert == nil)
        await harness.model.lookupTask?.value
        #expect(harness.discovery.lookups == [address, address])
        #expect(harness.model.pairingStep == .start(studio))
    }

    @Test func showsLocalNetworkInsteadOfNoMacFoundWhenLookingUpIsDeniedIt() async {
        let harness = Harness(nearby: .found([]), macsAtAddresses: [address: studio])
        harness.model.becameActive()
        harness.model.enterAddress()
        harness.discovery.report(.localNetworkDenied)
        harness.model.findMac(at: address)
        await harness.model.lookupTask?.value
        #expect(harness.model.pairingStep == nil)
        #expect(harness.model.addressAlert == nil)
        #expect(harness.model.macs.network == .localNetworkOff)
    }

    @Test func needsAnAddress() {
        let harness = Harness(nearby: .found([]))
        harness.model.becameActive()
        harness.model.enterAddress()
        harness.model.findMac(at: " \n ")
        #expect(harness.model.pairingStep == .address(.editing))
        #expect(harness.discovery.lookups.isEmpty)
    }

    @Test func cancelStopsLookingUpTheAddress() async {
        let harness = Harness(nearby: .found([]), macsAtAddresses: [address: studio])
        harness.discovery.lookupWaits = true
        harness.model.becameActive()
        harness.model.enterAddress()
        harness.model.findMac(at: address)
        let lookup = harness.model.lookupTask
        harness.model.closePairing()
        await lookup?.value
        #expect(lookup?.isCancelled == true)
        #expect(harness.model.pairingStep == nil)
    }
}

/// The wording of pairing failures, as section 4.2's table and the canvas
/// set it.
struct PairingAlertTests {
    struct Row: Sendable, CustomTestStringConvertible {
        let failure: PairingFailure
        let message: String
        var testDescription: String { "\(failure)" }
    }

    static let rows: [Row] = [
        Row(failure: .declined, message: "Studio Mac declined the request."),
        Row(failure: .expired, message: "The PIN expired before Studio Mac confirmed it. Try again for a new PIN."),
        Row(failure: .wrongPIN, message: "The PIN entered on Studio Mac didn’t match. Try again for a new PIN."),
        Row(failure: .notAnswering,
            message: "Check that Studio Mac is still hosting and on the same Wi‑Fi as this iPhone, then try again."),
        Row(failure: .unverified,
            message: "Studio Mac couldn’t be verified. Pair only on a network you trust, such as your home Wi‑Fi."),
        Row(failure: .busy, message: "Studio Mac is already pairing with another device. Try again in a moment."),
        Row(failure: .outdated, message: "Update Daylight on Studio Mac and this iPhone, then try again."),
        Row(failure: .failed, message: "This iPhone couldn’t finish pairing. Try again."),
    ]

    /// Those with other words for a computer running Sunshine.
    static let sunshineRows: [Row] = [
        Row(failure: .expired,
            message: "The PIN expired before it was entered in Sunshine. Try again for a new PIN."),
        Row(failure: .wrongPIN, message: "The PIN entered in Sunshine didn’t match. Try again for a new PIN."),
        Row(failure: .notAnswering,
            message: "Check that Sunshine is running on Linux PC and that it’s on the same Wi‑Fi as this iPhone, "
                + "then try again."),
        Row(failure: .busy, message: "Linux PC is already pairing with another device. Try again in a moment."),
        Row(failure: .outdated, message: "Update Daylight on Linux PC and this iPhone, then try again."),
    ]

    @Test(arguments: sunshineRows)
    func saysWhatToDoInSunshine(_ row: Row) {
        let alert = PairingAlert(mac: SampleMacs.linux, failure: row.failure, device: .iPhone)
        #expect(alert.title == "Couldn’t pair with Linux PC")
        #expect(alert.message == row.message)
    }

    @Test func namesSunshinesPageAndThisDeviceThere() {
        #expect(SampleMacs.linux.sunshinePage == "https://linux-pc.local:47990")
        #expect(DeviceKind.iPhone.nameInSunshine == "Daylight on iPhone")
        #expect(DeviceKind.iPad.nameInSunshine == "Daylight on iPad")
    }

    @Test(arguments: rows)
    func saysWhatTheDesignSays(_ row: Row) {
        let alert = PairingAlert(mac: SampleMacs.studio, failure: row.failure, device: .iPhone)
        #expect(alert.title == "Couldn’t pair with Studio Mac")
        #expect(alert.message == row.message)
    }

    @Test func namesTheIPadOnAnIPad() {
        let alert = PairingAlert(mac: SampleMacs.studio, failure: .notAnswering, device: .iPad)
        #expect(alert.message == "Check that Studio Mac is still hosting and on the same Wi‑Fi as this iPad, then try again.")
        #expect(PairingAlert(mac: SampleMacs.studio, failure: .failed, device: .iPad).message
            == "This iPad couldn’t finish pairing. Try again.")
    }

    @Test func namesTheAddressWhereNothingAnswered() {
        let alert = AddressAlert(address: "192.168.1.20")
        #expect(alert.title == "Nothing Found at 192.168.1.20")
        #expect(alert.message == "Check the address. On a Mac, Daylight must be open with Host This Mac turned on. "
            + "On another computer, Sunshine must be running.")
    }
}
