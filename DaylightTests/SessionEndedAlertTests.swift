import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// "Session ended" shows over the desktop whenever a session ends, whatever
/// a sheet over it is doing. The desktop is black by then, so nothing else
/// says what happened.
@MainActor
@Suite(.serialized)
struct SessionEndedAlertTests {
    /// What a sheet is doing as the session ends.
    enum Moment: CaseIterable {
        case noSheet
        /// Its button was tapped, and the screen hasn't been drawn since.
        case notDrawnYet
        /// As above, with the tap after the session's end.
        case tappedAfterTheEnd
        case opening
        case open
        /// The sheet has something open over it, as Clipboard & Files has
        /// while a file is chosen.
        case underAnother
        case closing
    }

    @Test(arguments: Moment.allCases, [true, false])
    func showsWhateverASheetIsDoing(_ moment: Moment, animated: Bool) async throws {
        let harness = Harness(nearby: .found([SampleMacs.studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.becameActive()
        harness.model.connect(to: SampleMacs.studio.id)
        await harness.model.connectTask?.value
        let session = try #require(harness.connections.session)
        let chrome = DesktopChrome(sleep: { _ in try await suspendUntilCancelled() })
        let root = RootView(model: harness.model, navigation: AppNavigation(desktop: chrome),
                            orientation: StandInOrientation())
            .environment(\.scenePhase, .active)
            .transaction { if !animated { $0.disablesAnimations = true } }
        let (window, screen) = try window(showing: root, size: CGSize(width: 800, height: 400))
        defer { window.isHidden = true }
        // The desktop reads the keys once it is on screen.
        try await until { window.first(KeyReadingView.self)?.isFirstResponder == true }

        switch moment {
        case .noSheet:
            session.end(.endedByHost)
        case .notDrawnYet:
            chrome.open(.controls)
            session.end(.endedByHost)
        case .tappedAfterTheEnd:
            session.end(.endedByHost)
            chrome.open(.controls)
        case .opening:
            chrome.open(.controls)
            try await until { screen.presentedViewController != nil }
            #expect(!animated || screen.presentedViewController?.isBeingPresented == true)
            session.end(.endedByHost)
        case .open:
            chrome.open(.controls)
            try await until { screen.presentedViewController?.isBeingPresented == false }
            session.end(.endedByHost)
        case .underAnother:
            chrome.open(.sharing)
            try await until { screen.presentedViewController?.isBeingPresented == false }
            let sheet = try #require(screen.presentedViewController)
            sheet.present(UIViewController(), animated: animated)
            try await until { sheet.presentedViewController?.isBeingPresented == false }
            session.end(.endedByHost)
        case .closing:
            chrome.open(.controls)
            try await until { screen.presentedViewController?.isBeingPresented == false }
            chrome.sheet = nil
            try await until { screen.presentedViewController?.isBeingDismissed == true }
            session.end(.endedByHost)
        }

        try await until { screen.presentedViewController is UIAlertController }
        #expect(screen.presentedViewController?.title == "Session ended")
        #expect(chrome.sheet == nil && !chrome.isSheetUp)
    }
}
