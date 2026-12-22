import CoreGraphics
import Testing
@testable import Daylight

/// The fake desktop session, which screens and the model are tested on.
@MainActor
struct FakeDesktopSessionTests {
    @Test func keepsWhatThePointerSendsWhileItIsOpen() {
        let session = FakeDesktopSession { _ in }
        let sent: [PointerInput] = [.place(x: 0.25, y: 0.5), .button(.primary, pressed: true),
                                    .move(right: 3.5, down: -2), .button(.primary, pressed: false),
                                    .scroll(right: 0, down: 12.5), .scrollNotches(right: 0, down: -1)]
        sent.forEach(session.send)
        session.disconnect()
        session.send(.button(.secondary, pressed: true))
        #expect(session.pointerInputs == sent)
    }

    @Test func aMacThatTakesNoInputGetsNone() {
        let session = FakeDesktopSession { _ in }
        session.takesInput = false
        session.send(.move(right: 1, down: 1))
        session.send(.text("a"))
        #expect(session.pointerInputs.isEmpty)
        #expect(session.inputs.isEmpty)
    }

    @Test func hasThePictureThatWasAskedForAndNoPicturesToShow() async throws {
        let connections = FakeConnectionService()
        var picture = PictureSettings()
        picture.resolution = .qhd
        let session = try await connections.connect(.local(SampleMacs.studio), picture: picture) { _ in }
        let fake = try #require(session as? FakeDesktopSession)
        #expect(fake.pictureSize == CGSize(width: 2560, height: 1440))
        #expect(fake.pictures == nil)
        #expect(fake.takesInput)
    }
}
