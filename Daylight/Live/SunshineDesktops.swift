import CoreGraphics
import GameStream

/// A desktop of a computer running Sunshine that is open and has shown its
/// first picture. It ends when nobody holds it.
protocol OpenSunshineDesktop: AnyObject, Sendable {
    var pictureSize: CGSize { get }
    var pictures: any DesktopPictures { get }
    /// Its sound, if any was asked for.
    var sound: (any SoundStream)? { get }
    func send(_ input: DesktopInput)
    func stop()
}

/// Sound that comes from a computer, and plays once it's told to.
protocol SoundStream: AnyObject, Sendable {
    /// Plays from now on, afresh if it already did. False if it can't.
    func start() -> Bool
    func stop()
}

/// Opens those desktops, as GameStream does over the network. Tests use a
/// stand-in.
protocol SunshineDesktopOpening: Sendable {
    /// As `DesktopStreams.open`.
    func open(_ computer: PairedComputer, _ request: DesktopRequest, began: @escaping @Sendable () -> Void,
              ended: @escaping @Sendable (DesktopEnd) -> Void) async throws(DesktopError) -> any OpenSunshineDesktop
    /// Returns once nothing of any desktop runs any more.
    func untilIdle() async
}

struct SunshineDesktops: SunshineDesktopOpening {
    let streams: DesktopStreams

    func open(_ computer: PairedComputer, _ request: DesktopRequest, began: @escaping @Sendable () -> Void,
              ended: @escaping @Sendable (DesktopEnd) -> Void) async throws(DesktopError) -> any OpenSunshineDesktop {
        Desktop(stream: try await streams.open(computer, request, began: began, ended: ended))
    }

    func untilIdle() async { await DesktopStreams.untilIdle() }

    private final class Desktop: OpenSunshineDesktop {
        private let stream: DesktopStream

        init(stream: DesktopStream) { self.stream = stream }

        var pictureSize: CGSize { stream.pictureSize }
        var pictures: any DesktopPictures { stream.pictures }
        var sound: (any SoundStream)? { stream.sound }
        func send(_ input: DesktopInput) { stream.send(input) }
        func stop() { stream.stop() }
    }
}

extension StreamPictures: DesktopPictures {}
extension StreamSound: SoundStream {}
