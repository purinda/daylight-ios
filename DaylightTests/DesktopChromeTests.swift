import Testing
@testable import Daylight

/// The desktop's toolbar, which hides a few seconds after its last use, its
/// hint, sheets and keyboard (section 4.4). Every wait here ends when the
/// test is cancelled, so the time limit fails a lost wake-up rather than
/// stalling the run.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DesktopChromeTests {
    private let sleeps = Sleeps()

    private func makeChrome(sheet: DesktopSheet? = nil) -> DesktopChrome {
        DesktopChrome(sheet: sheet, sleep: { [sleeps] in try await sleeps.sleep($0) })
    }

    /// Waits for a hide task to end, cancelling it if the test is
    /// cancelled meanwhile.
    private func finish(_ task: Task<Void, Never>?) async {
        guard let task else { return }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    @Test func showsTheToolbarAndHintWhenTheDesktopOpensThenHidesThem() async throws {
        let chrome = makeChrome()
        chrome.opened()
        #expect(chrome.showsToolbar && chrome.showsHint)
        try await sleeps.waitUntilStarted(1)
        #expect(sleeps.durations == [DesktopChrome.hideDelay])

        sleeps.endAll()
        await finish(chrome.hideTask)
        #expect(!chrome.showsToolbar && !chrome.showsHint)
    }

    @Test func theGrabberBringsTheToolbarBackWithoutTheHint() async throws {
        let chrome = makeChrome()
        chrome.opened()
        try await sleeps.waitUntilStarted(1)
        sleeps.endAll()
        await finish(chrome.hideTask)

        chrome.showToolbar()
        #expect(chrome.showsToolbar && !chrome.showsHint)
        try await sleeps.waitUntilStarted(2)
        sleeps.endAll()
        await finish(chrome.hideTask)
        #expect(!chrome.showsToolbar)
    }

    @Test func usingTheToolbarStartsItsDelayAgain() async throws {
        let chrome = makeChrome()
        chrome.opened()
        let first = chrome.hideTask
        chrome.used()
        // Its delay cancelled, the first ends by itself, without hiding.
        await finish(first)
        #expect(chrome.showsToolbar)

        try await sleeps.waitUntilStarted(2)
        #expect(sleeps.durations == [DesktopChrome.hideDelay, DesktopChrome.hideDelay])
        sleeps.endAll()
        await finish(chrome.hideTask)
        #expect(!chrome.showsToolbar)
    }

    @Test func staysWhileASheetIsUpAndHidesAfterItHasGone() async throws {
        let chrome = makeChrome()
        chrome.opened()
        let beforeSheet = chrome.hideTask
        chrome.open(.controls)
        #expect(chrome.sheet == .controls && chrome.isSheetUp && !chrome.showsHint)
        await finish(beforeSheet)
        #expect(chrome.showsToolbar)

        chrome.sheetClosed()
        #expect(chrome.sheet == nil && !chrome.isSheetUp)
        try await sleeps.waitUntilStarted(2)
        sleeps.endAll()
        await finish(chrome.hideTask)
        #expect(!chrome.showsToolbar)
    }

    @Test func theKeyboardTakesTheToolbarsPlaceUntilItGoes() async throws {
        let chrome = makeChrome()
        chrome.opened()
        chrome.startTyping()
        #expect(chrome.isTyping && !chrome.showsToolbar && !chrome.showsHint)
        chrome.showToolbar()
        #expect(!chrome.showsToolbar)

        chrome.stopTyping()
        #expect(!chrome.isTyping && chrome.showsToolbar && !chrome.showsHint)
        try await sleeps.waitUntilStarted(2)
        sleeps.endAll()
        await finish(chrome.hideTask)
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

    @Test func holdsTheToolbarWhileVoiceOverOrSwitchControlRuns() async throws {
        let chrome = makeChrome()
        chrome.holdsToolbar = true
        chrome.opened()
        try await sleeps.waitUntilStarted(1)
        sleeps.endAll()
        await finish(chrome.hideTask)
        #expect(chrome.showsToolbar && !chrome.showsHint)

        chrome.holdsToolbar = false
        try await sleeps.waitUntilStarted(2)
        sleeps.endAll()
        await finish(chrome.hideTask)
        #expect(!chrome.showsToolbar)
    }

    @Test func forgetsItsSheetWhenTheDesktopGoes() {
        let chrome = makeChrome(sheet: .controls)
        chrome.opened()
        chrome.desktopGone()
        #expect(chrome.sheet == nil && !chrome.isSheetUp && !chrome.showsToolbar)
    }
}

/// Sleeps that end when a test says or, as `Task.sleep` does, with
/// `CancellationError` once their task is cancelled, before or during the
/// sleep.
@MainActor
private final class Sleeps {
    /// How long each sleep was for, in the order they started.
    private(set) var durations: [Duration] = []
    private var sleeps: [Promise<Void>] = []
    /// Waits for a number of sleeps to have started.
    private var starts: [(count: Int, started: Promise<Void>)] = []

    func sleep(_ duration: Duration) async throws {
        let sleep = Promise<Void>()
        sleeps.append(sleep)
        durations.append(duration)
        for start in starts where durations.count >= start.count {
            start.started.fulfil(())
        }
        starts.removeAll { durations.count >= $0.count }
        try await sleep.value
    }

    /// Ends every sleep still going.
    func endAll() {
        for sleep in sleeps { sleep.fulfil(()) }
    }

    /// Returns once `count` sleeps have started, whichever task started
    /// them.
    func waitUntilStarted(_ count: Int) async throws {
        guard durations.count < count else { return }
        let started = Promise<Void>()
        starts.append((count, started))
        try await started.value
    }
}
