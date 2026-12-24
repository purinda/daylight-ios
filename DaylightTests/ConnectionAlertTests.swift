import Testing
@testable import Daylight

/// The wording of section 4.6's endings and recovery, as the canvas sets it.
struct ConnectionAlertTests {
    struct Row: Sendable, CustomTestStringConvertible {
        let reason: ConnectionAlert.Reason
        let title: String
        let message: String
        let retry: ConnectionAlert.Retry?
        var testDescription: String { "\(reason)" }
    }

    static let rows: [Row] = [
        Row(reason: .failed(.notFound), title: "Couldn’t connect to Studio Mac",
            message: "Check that Studio Mac is still hosting and on the same Wi‑Fi as this iPhone, then try again.",
            retry: .tryAgain),
        Row(reason: .failed(.noAnswer), title: "Couldn’t connect to Studio Mac",
            message: "Studio Mac is on this network, but it didn’t answer. On Studio Mac, open Paired Devices and check Allow Connections for this iPhone, then make sure Daylight is up to date.",
            retry: .tryAgain),
        Row(reason: .failed(.notOnline), title: "Couldn’t connect to Studio Mac",
            message: "Check that Studio Mac is hosting and both devices are online on the same account.",
            retry: .tryAgain),
        Row(reason: .failed(.busy), title: "Couldn’t connect to Studio Mac",
            message: "Another device is connected. Wait for it to disconnect and try again.",
            retry: nil),
        Row(reason: .failed(.blocked), title: "Couldn’t connect to Studio Mac",
            message: "On Studio Mac, open Paired Devices and check Allow Connections for this iPhone.",
            retry: nil),
        Row(reason: .failed(.incompatible), title: "Couldn’t connect to Studio Mac",
            message: "Update Daylight on Studio Mac and this iPhone, then try again.",
            retry: nil),
        Row(reason: .failed(.unsupported), title: "Couldn’t connect to Studio Mac",
            message: "Choose a supported resolution and bitrate for Studio Mac in Settings.",
            retry: nil),
        Row(reason: .failed(.noPath), title: "Couldn’t connect to Studio Mac",
            message: "Check that Studio Mac is still hosting. If the problem continues, try another network.",
            retry: .tryAgain),
        Row(reason: .ended(.endedByHost), title: "Session ended",
            message: "Studio Mac ended the session.",
            retry: .reconnect),
        Row(reason: .ended(.revoked), title: "Session ended",
            message: "On Studio Mac, open Paired Devices and check Allow Connections for this iPhone.",
            retry: nil),
        Row(reason: .ended(.hostStopped), title: "Session ended",
            message: "Check that Studio Mac is hosting and both devices are online on the same account.",
            retry: nil),
        Row(reason: .ended(.lost), title: "Connection lost",
            message: "Check that Studio Mac is still hosting. If the problem continues, try another network.",
            retry: .reconnect),
        Row(reason: .ended(.background), title: "Disconnected",
            message: "Daylight disconnected from Studio Mac while it was in the background.",
            retry: .reconnect),
    ]

    @Test(arguments: rows)
    func saysWhatTheDesignSays(_ row: Row) {
        let alert = ConnectionAlert(mac: .studio, reason: row.reason, device: .iPhone)
        #expect(alert.title == row.title)
        #expect(alert.message == row.message)
        #expect(alert.retry == row.retry)
    }

    static let sunshineRows: [Row] = [
        Row(reason: .failed(.notFound), title: "Couldn’t connect to Linux PC",
            message: "Check that Sunshine is running on Linux PC and that it’s on the same Wi‑Fi as this iPhone, then try again.",
            retry: .tryAgain),
        Row(reason: .failed(.otherAppRunning), title: "Couldn’t connect to Linux PC",
            message: "Another app is running in Sunshine on Linux PC. Close it there, then try again.",
            retry: .tryAgain),
        Row(reason: .failed(.desktopDidNotStart), title: "Couldn’t connect to Linux PC",
            message: "Sunshine couldn’t start the desktop. Check that Linux PC’s display is on and that Sunshine’s Applications has one named Desktop.",
            retry: .tryAgain),
        Row(reason: .failed(.notPaired), title: "Couldn’t connect to Linux PC",
            message: "Linux PC no longer accepts this iPhone. Forget Linux PC in Settings, then pair with it again.",
            retry: nil),
        Row(reason: .ended(.lost), title: "Connection lost",
            message: "Check that Sunshine is running on Linux PC and that it’s on the same Wi‑Fi as this iPhone, then try again.",
            retry: .reconnect),
    ]

    @Test(arguments: sunshineRows)
    func speaksOfSunshineWhereItRuns(_ row: Row) {
        let linux = MacSummary(id: SampleMacs.linuxID, name: "Linux PC", kind: .sunshine)
        let alert = ConnectionAlert(mac: linux, reason: row.reason, device: .iPhone)
        #expect(alert.title == row.title)
        #expect(alert.message == row.message)
        #expect(alert.retry == row.retry)
    }

    @Test func namesTheIPadOnAnIPad() {
        let blocked = ConnectionAlert(mac: .studio, reason: .failed(.blocked), device: .iPad)
        #expect(blocked.message == "On Studio Mac, open Paired Devices and check Allow Connections for this iPad.")
        let notFound = ConnectionAlert(mac: .studio, reason: .failed(.notFound), device: .iPad)
        #expect(notFound.message == "Check that Studio Mac is still hosting and on the same Wi‑Fi as this iPad, then try again.")
        let noAnswer = ConnectionAlert(mac: .studio, reason: .failed(.noAnswer), device: .iPad)
        #expect(noAnswer.message == "Studio Mac is on this network, but it didn’t answer. On Studio Mac, open Paired Devices and check Allow Connections for this iPad, then make sure Daylight is up to date.")
    }
}
