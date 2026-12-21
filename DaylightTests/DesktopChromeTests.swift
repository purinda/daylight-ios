import Testing
@testable import Daylight

/// The desktop's toolbar, which hides a few seconds after its last use, its
/// hint, sheets and keyboard (section 4.4).
@MainActor
struct DesktopChromeTests {
    private let sleeps = Sleeps()

    private func makeChrome(sheet: DesktopSheet? = nil) -> DesktopChrome {
        DesktopChrome(sheet: sheet, sleep: { [sleeps] in try await sleeps.sleep($0) })
    }

    @Test func showsTheToolbarAndHintWhenTheDesktopOpensThenHidesThem() async {
        let chrome = makeChrome()
        chrome.opened()
        #expect(chrome.showsToolbar && chrome.showsHint)
        await sleeps.waitUntilStarted(1)
        #expect(sleeps.durations == [DesktopChrome.hideDelay])

        sleeps.endAll()
        await chrome.hideTask?.value
        #expect(!chrome.showsToolbar && !chrome.showsHint)
    }

    @Test func theGrabberBringsTheToolbarBackWithoutTheHint() async {
        let chrome = makeChrome()
        chrome.opened()
        await sleeps.waitUntilStarted(1)
        sleeps.endAll()
        await chrome.hideTask?.value

        chrome.showToolbar()
        #expect(chrome.showsToolbar && !chrome.showsHint)
        await sleeps.waitUntilStarted(2)
        sleeps.endAll()
        await chrome.hideTask?.value
        #expect(!chrome.showsToolbar)
    }

    @Test func usingTheToolbarStartsItsDelayAgain() async {
        let chrome = makeChrome()
        chrome.opened()
        let first = chrome.hideTask
        chrome.used()
        await sleeps.waitUntilStarted(2)

        sleeps.end(0)
        await first?.value
        #expect(chrome.showsToolbar)

        sleeps.endAll()
        await chrome.hideTask?.value
        #expect(!chrome.showsToolbar)
    }

    @Test func staysWhileASheetIsUpAndHidesAfterItHasGone() async {
        let chrome = makeChrome()
        chrome.opened()
        let beforeSheet = chrome.hideTask
        chrome.open(.controls)
        #expect(chrome.sheet == .controls && chrome.isSheetUp && !chrome.showsHint)
        await sleeps.waitUntilStarted(1)

        sleeps.endAll()
        await beforeSheet?.value
        #expect(chrome.showsToolbar)

        chrome.sheetClosed()
        #expect(chrome.sheet == nil && !chrome.isSheetUp)
        await sleeps.waitUntilStarted(2)
        sleeps.endAll()
        await chrome.hideTask?.value
        #expect(!chrome.showsToolbar)
    }

    @Test func theKeyboardTakesTheToolbarsPlaceUntilItGoes() async {
        let chrome = makeChrome()
        chrome.opened()
        chrome.startTyping()
        #expect(chrome.isTyping && !chrome.showsToolbar && !chrome.showsHint)
        chrome.showToolbar()
        #expect(!chrome.showsToolbar)

        chrome.stopTyping()
        #expect(!chrome.isTyping && chrome.showsToolbar && !chrome.showsHint)
        await sleeps.waitUntilStarted(2)
        sleeps.endAll()
        await chrome.hideTask?.value
        #expect(!chrome.showsToolbar)
    }

    @Test func theKeyRowLetsGoWhenTheKeyboardGoes() {
        let chrome = makeChrome()
        chrome.startTyping()
        chrome.toggle(.command)
        chrome.toggleFunctionKeys()
        #expect(chrome.keyRow == KeyRow(latched: .command, showsFunctionKeys: true))
        #expect(chrome.type("c") == .key(.character("c"), .command))
        chrome.toggle(.option)

        chrome.stopTyping()
        #expect(chrome.keyRow == KeyRow())

        chrome.startTyping()
        chrome.toggle(.control)
        chrome.close()
        #expect(chrome.keyRow == KeyRow())
    }

    @Test func closesEverythingWhenTheSessionEnds() {
        let chrome = makeChrome(sheet: .controls)
        chrome.opened()
        chrome.close()
        #expect(chrome.sheet == nil && !chrome.isTyping && !chrome.showsToolbar && !chrome.showsHint)
        // The sheet is still going until it reports that it has gone.
        #expect(chrome.isSheetUp)
        chrome.sheetClosed()
        #expect(!chrome.isSheetUp)
    }

    @Test func holdsTheToolbarWhileVoiceOverOrSwitchControlRuns() async {
        let chrome = makeChrome()
        chrome.holdsToolbar = true
        chrome.opened()
        await sleeps.waitUntilStarted(1)
        sleeps.endAll()
        await chrome.hideTask?.value
        #expect(chrome.showsToolbar && !chrome.showsHint)

        chrome.holdsToolbar = false
        await sleeps.waitUntilStarted(2)
        sleeps.endAll()
        await chrome.hideTask?.value
        #expect(!chrome.showsToolbar)
    }

    @Test func forgetsItsSheetWhenTheDesktopGoes() {
        let chrome = makeChrome(sheet: .controls)
        chrome.opened()
        chrome.desktopGone()
        #expect(chrome.sheet == nil && !chrome.isSheetUp && !chrome.showsToolbar)
    }
}

/// Sleeps that end when a test says.
@MainActor
private final class Sleeps {
    private(set) var durations: [Duration] = []
    private var waiting: [CheckedContinuation<Void, Never>?] = []

    func sleep(_ duration: Duration) async throws {
        durations.append(duration)
        await withCheckedContinuation { waiting.append($0) }
    }

    /// Ends the sleep that started `index`th.
    func end(_ index: Int) {
        waiting[index]?.resume()
        waiting[index] = nil
    }

    func endAll() {
        for index in waiting.indices { end(index) }
    }

    /// Waits until `count` sleeps have started, as tasks run in turn.
    func waitUntilStarted(_ count: Int) async {
        for _ in 0..<1_000 where durations.count < count {
            await Task.yield()
        }
    }
}
