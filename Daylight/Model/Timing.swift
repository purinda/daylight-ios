import Foundation

/// How long the app waits for things, and how it waits, so tests and
/// previews can end a wait at once or never.
struct Timing: Sendable {
    /// How long Macs looks before it says no Macs were found.
    var search: Duration = .seconds(10)
    /// How long past a PIN's expiry the app waits for the pairing service
    /// to say it expired before ending the request itself. The service
    /// decides, so an exchange the Mac's owner approved at the last moment
    /// can finish.
    var pinBackstop: Duration = .seconds(10)
    var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    var now: @Sendable () -> Date = { Date() }
}
