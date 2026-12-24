import GameStreamCore
import Testing

/// That the library prepare-core.sh builds is whole: each part it's made
/// from does something here.
struct CoreTests {
    @Test func makesAPairingPIN() throws {
        // Uses OpenSSL's random numbers.
        let pin = try #require(LiGeneratePairingPin())
        defer { LiFreePairingPin(pin) }
        let digits = String(cString: pin)
        #expect(digits.count == 4 && digits.allSatisfy { ("0"..."9").contains($0) })
    }

    @Test func playsSilenceForALostPacket() throws {
        // Opus fills in for a packet that never came.
        var error: Int32 = 0
        let decoder = try #require(opus_multistream_decoder_create(48_000, 2, 1, 1, [0, 1], &error))
        defer { opus_multistream_decoder_destroy(decoder) }
        var samples = [Int16](repeating: 1, count: 240 * 2)
        #expect(opus_multistream_decode(decoder, nil, 0, &samples, 240, 0) == 240)
        #expect(samples.allSatisfy { $0 == 0 })
    }

    @Test func startsAndEndsNoConnection() {
        // Links the whole streaming path: ENet, nanors and Expat too.
        var stream = STREAM_CONFIGURATION()
        LiInitializeStreamConfiguration(&stream)
        #expect(stream.width == 0)
        LiStopConnection()
        #expect(String(cString: LiGetStageName(STAGE_RTSP_HANDSHAKE)) == "RTSP handshake")
    }
}
