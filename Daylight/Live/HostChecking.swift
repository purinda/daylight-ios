import DaylightPairing
import Foundation
import GameStream

/// What answered a check, and what it runs.
struct CheckedComputer: Equatable, Sendable {
    let host: CheckedHost
    let kind: ComputerKind
}

/// The checks discovery runs against this device's pairings, over the
/// network. Tests use a stand-in.
protocol HostChecking: Sendable {
    /// Looks for the computer of `host` where this device last reached it,
    /// and has it prove who it is.
    func find(_ host: PairedHost) async throws(HostCheckError) -> PairedHost

    /// Says what answers at a host name or IPv4 address, on a pairing port:
    /// one of `hosts`, once it proves it, or what any other says it is.
    func check(among hosts: [PairedHost], host: String, port: UInt16) async throws(HostCheckError) -> CheckedComputer
}

/// Checks Macs with Daylight. See DaylightPairing's `PairedHostCheck`.
protocol MacChecking: Sendable {
    func find(_ host: PairedHost) async throws(HostCheckError) -> PairedHost
    func check(among hosts: [PairedHost], host: String, port: UInt16) async throws(HostCheckError) -> CheckedHost
}

extension PairedHostCheck: MacChecking {}

/// Checks computers running Sunshine. See GameStream's `GameStreamClient`.
protocol SunshineChecking: Sendable {
    func info(host: String, port: UInt16) async throws(GameStreamError) -> HostInfo
    func check(_ computer: PairedComputer, host: String, port: UInt16) async throws(GameStreamError) -> PairedComputer
    func find(_ computer: PairedComputer) async throws(GameStreamError) -> PairedComputer
}

extension GameStreamClient: SunshineChecking {}

/// Checks each computer as what it is: a Mac with DaylightPairing, and one
/// running Sunshine with GameStream, each with the pairing it made.
struct HostChecks: HostChecking {
    let macs: any MacChecking
    let sunshine: any SunshineChecking
    let pairings: SunshineStore

    func find(_ host: PairedHost) async throws(HostCheckError) -> PairedHost {
        guard let computer = await pairings.computer(of: host) else { return try await macs.find(host) }
        do throws(GameStreamError) {
            return PairedHost(try await sunshine.find(computer))
        } catch {
            throw HostCheckError(error)
        }
    }

    func check(among hosts: [PairedHost], host: String, port: UInt16) async throws(HostCheckError) -> CheckedComputer {
        let computers = await pairings.computers(of: hosts)
        // Both kinds answer the same first question, so the kit's check says
        // whether a host is there at all, and proves the Macs.
        let checked = try await macs.check(among: hosts.filter { computers[$0.hostID] == nil }, host: host, port: port)
        // An ID this device paired with as a Mac's stays a Mac's, so nothing
        // that only claims it is paired with as anything else.
        guard case .unpaired(let claim) = checked,
              !hosts.contains(where: { $0.hostID == claim.id && computers[claim.id] == nil })
        else { return CheckedComputer(host: checked, kind: .mac) }
        let kind: ComputerKind
        do throws(GameStreamError) {
            let info = try await sunshine.info(host: host, port: port)
            guard info.id == claim.id else { throw .unreachable }
            kind = info.isDaylight ? .mac : .sunshine
        } catch .invalidReply {
            // It says too little of itself to be Sunshine.
            kind = .mac
        } catch {
            throw HostCheckError(error)
        }
        guard kind == .sunshine, let computer = computers[claim.id] else {
            return CheckedComputer(host: checked, kind: kind)
        }
        do throws(GameStreamError) {
            return CheckedComputer(host: .paired(PairedHost(try await sunshine.check(computer, host: host, port: port))),
                                   kind: .sunshine)
        } catch .cancelled {
            throw .cancelled
        } catch .localNetworkDenied {
            throw .localNetworkDenied
        } catch {
            // One that doesn't prove it, as after it removed this device,
            // has only claimed the ID.
            return CheckedComputer(host: checked, kind: .sunshine)
        }
    }
}

extension HostCheckError {
    /// What a failure means while looking for a computer: unless this
    /// device stopped it, the computer was not found.
    init(_ error: GameStreamError) {
        switch error {
        case .localNetworkDenied: self = .localNetworkDenied
        case .cancelled: self = .cancelled
        case .failed: self = .failed
        case .unreachable, .timedOut, .invalidReply, .refused, .unverified, .notPaired, .wrongPIN, .pinExpired, .busy,
             .declined, .daylightMac:
            self = .notFound
        }
    }
}
