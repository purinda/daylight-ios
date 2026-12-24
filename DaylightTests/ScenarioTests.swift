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

        let notVerified = await ready(.notVerified).macs
        #expect(notVerified.network == .macs([.studio(.notVerified(isOnlineOnAccount: false))]))
        #expect(notVerified.unverifiedNote == nil)
        #expect(notVerified.account == .hidden && notVerified.otherPaired.isEmpty)

        let online = await ready(.notVerifiedOnline).macs
        #expect(online.network == .macs([.studio(.notVerified(isOnlineOnAccount: true))]))
        #expect(online.unverifiedNote == .one(name: "Studio Mac"))
        #expect(online.account == .macs([.studio(.online)], footnote: .overTheInternet))

        let notOnline = await ready(.notVerifiedNotOnline).macs
        #expect(notOnline.network == .macs([.studio(.notVerified(isOnlineOnAccount: false))]))
        #expect(notOnline.unverifiedNote == .one(name: "Studio Mac"))
        #expect(notOnline.account == .macs([.studio(.notOnline)], footnote: .whileHosting))

        let noList = await ready(.notVerifiedAccountUnavailable).macs
        #expect(noList.network == .macs([.studio(.notVerified(isOnlineOnAccount: false))]))
        #expect(noList.unverifiedNote == nil && noList.account == .unavailable(retrying: false))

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

        let again = await ready(.pairAgain)
        #expect(again.pairingStep == .start(studio) && again.isPairingAgain(with: studio))
        #expect(!again.isOnAccount(studio.id))
        let onAccount = await ready(.pairAgainOnAccount)
        #expect(onAccount.pairingStep == .start(studio) && onAccount.isPairingAgain(with: studio))
        #expect(onAccount.isOnAccount(studio.id))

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

    @Test func sunshineBoards() async {
        let linux = SampleMacs.linux
        let card = { (status: MacCard.Status) in MacCard(id: linux.id, name: "Linux PC", status: status, kind: .sunshine) }
        let found = await ready(.sunshineFound).macs
        #expect(found.network == .macs([card(.notPaired(hostName: "linux-pc.local")),
                                        .studio(.notPaired(hostName: "studio.local"))]))
        #expect(await ready(.pairSunshine).pairingStep == .start(linux))
        let again = await ready(.pairSunshineAgain)
        #expect(again.pairingStep == .start(linux) && again.isPairingAgain(with: linux))
        #expect(again.macs.network == .macs([card(.notVerified(isOnlineOnAccount: false))]))
        guard case .pin(let request) = await ready(.pairSunshinePIN).pairingStep else {
            Issue.record("Expected the PIN")
            return
        }
        #expect(request.mac == linux)
        #expect(await ready(.pairSunshineFailed).pairingAlert?.failure == .wrongPIN)
        #expect(await ready(.pairSunshineDone).pairingStep == .paired(linux))

        // Settings lists it with the Macs, as what it is.
        let settings = await ready(.settingsSunshine).pairedMacs
        #expect(settings.map(\.kind) == [.sunshine, .mac, .mac])
        #expect(await ready(.forgetSunshine).pairedMac(linux.id)
            == MacSummary(id: linux.id, name: "Linux PC", hostName: "linux-pc.local", kind: .sunshine))
    }

    @Test func connectionBoards() async {
        #expect(await ready(.connecting).connection == .connecting(.studio))

        let error = await ready(.connectError)
        #expect(error.connection == .idle)
        #expect(error.alert == ConnectionAlert(mac: .studio, reason: .failed(.notFound), device: .current))

        let noAnswer = await ready(.connectNoAnswer)
        #expect(noAnswer.connection == .idle)
        #expect(noAnswer.alert == ConnectionAlert(mac: .studio, reason: .failed(.noAnswer), device: .current))

        let ended = await ready(.sessionEnded)
        #expect(ended.connection == .ended(.studio))
        #expect(ended.alert == ConnectionAlert(mac: .studio, reason: .ended(.endedByHost), device: .current))
    }

    @Test func settingsBoards() async {
        let air = MacSummary(id: SampleMacs.airID, name: "MacBook Air")
        let signedOut = await ready(.settings)
        #expect(signedOut.account == .signedOut)
        #expect(signedOut.pairedMacs == [.studio, air])
        #expect(signedOut.pointerMode == .trackpad)
        #expect(signedOut.playsSound)
        #expect(await ready(.settingsSignedIn).account == .signedIn)
        #expect(await ready(.deleteAccount).account == .signedIn)
        let deleting = await ready(.settingsDeleting)
        #expect(deleting.account == .signedIn)
        #expect(deleting.deletionStage == .deleting)
        let signInFailed = await ready(.signInFailed)
        #expect(signInFailed.account == .signedOut && signInFailed.accountAlert?.notice == .signInFailed)
        let signInAgainFailed = await ready(.signInAgainFailed)
        #expect(signInAgainFailed.account == .expired && signInAgainFailed.accountAlert?.notice == .signInFailed)
        let deleteFailed = await ready(.deleteFailed)
        #expect(deleteFailed.account == .signedIn && deleteFailed.accountAlert?.notice == .deleteFailed)

        let different = await ready(.deleteWithDifferentAccount)
        #expect(different.account == .signedIn)
        #expect(different.accountAlert?.notice == .deleteConfirmedWithDifferentAccount)
        let unconfirmed = await ready(.deleteUnconfirmed)
        #expect(unconfirmed.account == .signedIn && unconfirmed.accountAlert?.notice == .deleteUnconfirmed)
        let waiting = await ready(.settingsUnconfirmed)
        #expect(waiting.account == .signedIn && waiting.deletionStage == .unconfirmed && waiting.accountAlert == nil)
        // The check as the screen opens doesn't find out either.
        waiting.becameActive()
        await waiting.deletionCheck?.value
        #expect(waiting.deletionStage == .unconfirmed && waiting.accountAlert == nil)
        let stillThere = await ready(.accountStillThere)
        #expect(stillThere.account == .signedIn && stillThere.accountAlert?.notice == .accountStillThere)
        let notSignedIn = await ready(.deleteNotSignedIn)
        #expect(notSignedIn.account == .expired && notSignedIn.accountAlert?.notice == .deleteNotSignedIn)
        let deleted = await ready(.accountDeleted)
        #expect(deleted.account == .signedOut && deleted.accountAlert?.notice == .accountDeleted)
        #expect(!Scenario.accountDeleted.makeNavigation().showsSettings)

        let detail = await ready(.macDetail)
        #expect(detail.pairedMac(SampleMacs.studioID) == .studio)
        #expect(detail.pictureSettings(for: SampleMacs.studioID).summary == "1920 × 1080 · 60 fps · Automatic")
        #expect(await ready(.macDetailManual).pictureSettings(for: SampleMacs.studioID).summary
            == "1920 × 1080 · 60 fps · 20 Mbps")
    }

    @Test func desktopBoards() async {
        #expect(await ready(.desktop).connection == .connected(.studio))
        #expect(await ready(.touchControls).connection == .connected(.studio))
        #expect(Scenario.touchControls.makeNavigation().desktop.sheet == .controls)
        #expect(Scenario.desktop.makeNavigation().desktop.sheet == nil)
        #expect(await ready(.desktopKeyboard).connection == .connected(.studio))
        let typing = Scenario.desktopKeyboard.makeNavigation().desktop
        #expect(typing.isTyping && !typing.showsToolbar && typing.keyRow.latched == .command)
    }

    @Test func toolbarHiddenShowsTheGrabber() async {
        #expect(await ready(.toolbarHidden).connection == .connected(.studio))
        let chrome = Scenario.toolbarHidden.makeNavigation().desktop
        chrome.opened()
        await chrome.hideTask?.value
        #expect(!chrome.showsToolbar && !chrome.showsHint && !chrome.isTyping && chrome.sheet == nil)
    }

    @Test func functionKeysShowsF1ToF12() async {
        #expect(await ready(.functionKeys).connection == .connected(.studio))
        let chrome = Scenario.functionKeys.makeNavigation().desktop
        #expect(chrome.isTyping && chrome.keyRow.showsFunctionKeys && chrome.keyRow.latched.isEmpty)
    }

    @Test func sharingBoard() async {
        let model = await ready(.sharing)
        #expect(model.connection == .connected(.studio))
        #expect(model.sharing?.permissions == .all)
        #expect(model.sharing?.transfers == [Scenario.sending, Scenario.received])
        #expect(Scenario.sharing.makeNavigation().desktop.sheet == .sharing)
    }

    @Test func sharingStatesNoBoardDraws() async {
        for scenario in [Scenario.sharingChecking, .sharingOff, .sharingFromMac, .sharingToMac, .sharingUnreachable,
                         .sharingTransfers, .sharingTransferProblems, .sharingStopped] {
            #expect(scenario.makeNavigation().desktop.sheet == .sharing)
            #expect(await ready(scenario).connection == .connected(.studio))
        }
        #expect(await ready(.sharingChecking).sharing?.permissions == nil)
        #expect(await ready(.sharingOff).sharing?.permissions == [])
        #expect(await ready(.sharingFromMac).sharing?.permissions == [.textFromMac, .filesFromMac])
        #expect(await ready(.sharingToMac).sharing?.permissions == [.textToMac, .filesToMac])
        #expect(await ready(.sharingUnreachable).sharing?.status == .unreachable)
        #expect(await ready(.sharingTransfers).sharing?.transfers == Scenario.otherTransfers)
        #expect(await ready(.sharingTransferProblems).sharing?.transfers == Scenario.transferProblems)
        #expect(await ready(.sharingStopped).sharing?.status == .stopped)
    }

    @Test func settingsBoardsOpenTheirPages() {
        let studio = SampleMacs.studioID
        let settings = Scenario.settings.makeNavigation()
        #expect(settings.showsSettings && settings.settingsPath.isEmpty && settings.settingsConfirmation == nil)
        #expect(Scenario.deleteAccount.makeNavigation().settingsConfirmation == .deleteAccount)
        #expect(Scenario.macDetail.makeNavigation().settingsPath == [.mac(studio)])
        #expect(Scenario.pictureResolution.makeNavigation().settingsPath == [.mac(studio), .resolution(studio)])
        #expect(Scenario.pointer.makeNavigation().settingsPath == [.pointer])
        #expect(Scenario.licences.makeNavigation().settingsPath == [.licences])
        #expect(Scenario.licenceText.makeNavigation().settingsPath == [.licences, .licence(.moonlight)])
        let forget = Scenario.forgetMac.makeNavigation()
        #expect(forget.settingsPath == [.mac(studio)] && forget.settingsConfirmation == .forget(studio))
        #expect(Scenario.forgetFailed.makeNavigation().settingsPath == [.mac(studio)])
        #expect(Scenario.forgetFailed.makeModel().forgetAlert?.mac.id == studio)
        #expect(Scenario.signInFailed.makeNavigation().showsSettings)
        for deletion in [Scenario.deleteFailed, .settingsDeleting, .deleteUnconfirmed, .settingsUnconfirmed,
                         .accountStillThere, .deleteNotSignedIn] {
            #expect(deletion.makeNavigation().showsSettings)
        }
        #expect(Scenario.deleteWithDifferentAccount.makeNavigation().showsSettings)
        #expect(!Scenario.paired.makeNavigation().showsSettings)
    }
}
