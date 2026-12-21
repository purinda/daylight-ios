import Foundation

/// How long the app waits for things, and how it waits, so tests and
/// previews can end a wait at once or never.
struct Timing: Sendable {
    /// How long Macs looks before it says no Macs were found.
    var search: Duration = .seconds(10)
    /// How long Pair looks for a Mac that isn't on this network yet.
    var pairingSearch: Duration = .seconds(10)
    /// How long the Mac's owner has to enter the PIN: "Expires in 1:30".
    var pin: Duration = .seconds(90)
    var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    var now: @Sendable () -> Date = { Date() }
}
