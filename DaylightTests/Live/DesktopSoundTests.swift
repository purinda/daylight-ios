import AVFAudio
import Foundation
import Testing
@testable import Daylight

/// When a desktop's sound plays.
@Suite(.timeLimit(.minutes(1)))
struct DesktopSoundTests {
    private let output = StandInOutput()
    private let center = NotificationCenter()
    private let stream = StandInSound()

    private func post(_ name: Notification.Name, _ info: [String: UInt] = [:], to sound: DesktopSound) async {
        center.post(name: name, object: nil, userInfo: info)
        await sound.untilIdle()
    }

    private func interrupt(_ began: Bool, resumes: Bool = false, _ sound: DesktopSound) async {
        await post(AVAudioSession.interruptionNotification,
                   [AVAudioSessionInterruptionTypeKey: began ? AVAudioSession.InterruptionType.began.rawValue
                        : AVAudioSession.InterruptionType.ended.rawValue,
                    AVAudioSessionInterruptionOptionKey: resumes ? AVAudioSession.InterruptionOptions.shouldResume.rawValue : 0],
                   to: sound)
    }

    @Test func pausesForACallAndGoesOnAfterIt() async {
        let sound = DesktopSound(output: output, center: center)
        sound.play(stream)
        await interrupt(true, sound)
        #expect(stream.log == ["start", "stop"])
        await interrupt(false, resumes: true, sound)
        #expect(stream.log == ["start", "stop", "start"])
    }

    @Test func staysQuietForMusicThatTookItsPlace() async {
        let sound = DesktopSound(output: output, center: center)
        sound.play(stream)
        await interrupt(true, sound)
        await interrupt(false, sound)
        await post(AVAudioSession.mediaServicesWereResetNotification, to: sound)
        #expect(stream.log == ["start", "stop"])
        let next = StandInSound()
        sound.play(next)
        await sound.untilIdle()
        #expect(next.log == ["start"])
    }

    @Test func staysQuietWithoutTheHeadphonesUntilOthersCome() async {
        let sound = DesktopSound(output: output, center: center)
        sound.play(stream)
        let reason = AVAudioSessionRouteChangeReasonKey
        await post(AVAudioSession.routeChangeNotification, [reason: AVAudioSession.RouteChangeReason.categoryChange.rawValue], to: sound)
        #expect(stream.log == ["start"])
        await post(AVAudioSession.routeChangeNotification, [reason: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue], to: sound)
        await interrupt(false, resumes: true, sound)
        #expect(stream.log == ["start", "stop"])
        await post(AVAudioSession.routeChangeNotification, [reason: AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue], to: sound)
        #expect(stream.log == ["start", "stop", "start"])
    }

    @Test func startsAfreshAfterAMediaReset() async {
        let sound = DesktopSound(output: output, center: center)
        await post(AVAudioSession.mediaServicesWereResetNotification, to: sound)
        #expect(output.log.isEmpty)
        sound.play(stream)
        await post(AVAudioSession.mediaServicesWereResetNotification, to: sound)
        #expect(output.log == ["activate", "activate"] && stream.log == ["start", "start"])
    }

    @Test func onlyTheOneThatPlaysGivesTheOutputBack() async {
        let sound = DesktopSound(output: output, center: center)
        let next = StandInSound()
        sound.play(stream)
        sound.play(next)
        sound.stop(stream)
        await sound.untilIdle()
        #expect(output.log == ["activate", "activate"] && next.log == ["start"])
        sound.stop(next)
        await sound.untilIdle()
        #expect(output.log.last == "deactivate" && next.log == ["start", "stop"])
    }

    @Test func givesTheOutputBackImmediatelyWhenPlaybackCannotStart() async {
        let sound = DesktopSound(output: output, center: center)
        let failing = UnplayableStream()
        sound.play(failing)
        await sound.untilIdle()
        #expect(output.log == ["activate", "deactivate"])
        sound.stop(failing)
        await sound.untilIdle()
        #expect(output.log == ["activate", "deactivate"])
    }

    @Test func playsNothingWithoutTheOutput() async {
        output.fails = true
        let sound = DesktopSound(output: output, center: center)
        sound.play(stream)
        await sound.untilIdle()
        #expect(stream.log.isEmpty)
        sound.stop(stream)
        await sound.untilIdle()
        #expect(output.log.isEmpty)
    }
}

private final class UnplayableStream: SoundStream {
    func start() -> Bool { false }
    func stop() {}
}
