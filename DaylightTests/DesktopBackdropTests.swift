import SwiftUI
import Testing
import UIKit
@testable import Daylight

/// What the desktop screen shows of its Mac: its picture while the session
/// is open, and never after.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct DesktopBackdropTests {
    private static let size = CGSize(width: 400, height: 300)
    private static let middle = CGPoint(x: 200, y: 150)

    private func display(_ pictures: StandInPictures?) -> DesktopDisplay {
        DesktopDisplay(pictureSize: CGSize(width: 320, height: 180), pictures: pictures, takesInput: true)
    }

    @Test func showsTheMacsPictureWhileItsSessionIsOpen() async throws {
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .green))
        let (window, screen) = try window(showing: DesktopBackdrop(desktop: display(pictures), isOpen: true,
                                                                   macName: "Studio Mac"), size: Self.size)
        defer { window.isHidden = true }

        try await until { Screenshot(of: window).shade(at: Self.middle).isNear(.green) }
        #expect(pictures.isShowing)
        #expect(screen.view.pictureHost?.accessibilityLabel == "Desktop of Studio Mac")
        // Whole, with black above and below it.
        #expect(Screenshot(of: window).shade(at: CGPoint(x: 200, y: 20)) == .black)
    }

    @Test func showsNothingOfTheDesktopOnceItsSessionHasEnded() async throws {
        let pictures = StandInPictures()
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .green))
        let display = display(pictures)
        let (window, screen) = try window(showing: DesktopBackdrop(desktop: display, isOpen: true,
                                                                   macName: "Studio Mac"), size: Self.size)
        defer { window.isHidden = true }
        try await until { Screenshot(of: window).shade(at: Self.middle).isNear(.green) }

        // The session ends. The model keeps what it had of the desktop
        // until the alert is answered.
        screen.rootView = AnyView(DesktopBackdrop(desktop: display, isOpen: false, macName: "Studio Mac")
            .ignoresSafeArea())
        try await until { !pictures.isShowing }
        #expect(pictures.stops == 1)
        #expect(screen.view.pictureHost == nil)
        try await until { Screenshot(of: window).shade(at: Self.middle) == .black }

        // A picture that comes late isn't shown.
        pictures.send(try madeUpPicture(width: 320, height: 180, shade: .red))
        #expect(!pictures.isShowing)
        #expect(Screenshot(of: window).shade(at: Self.middle) == .black)
    }

    @Test(arguments: [true, false])
    func showsTheArtworkForASessionWithNoPictures(isOpen: Bool) async throws {
        let (window, screen) = try window(showing: DesktopBackdrop(desktop: display(nil), isOpen: isOpen,
                                                                   macName: "Studio Mac"), size: Self.size)
        defer { window.isHidden = true }

        try await until { !Screenshot(of: window).shade(at: Self.middle).isNear(.black) }
        #expect(screen.view.pictureHost == nil)
    }

    @Test func showsTheArtworkBeforeADesktopHasOpened() async throws {
        let (window, screen) = try window(showing: DesktopBackdrop(desktop: nil, isOpen: false,
                                                                   macName: "Studio Mac"), size: Self.size)
        defer { window.isHidden = true }

        try await until { !Screenshot(of: window).shade(at: Self.middle).isNear(.black) }
        #expect(screen.view.pictureHost == nil)
    }
}
