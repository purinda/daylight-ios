import DaylightPairing

extension LiveDiscoveryService {
    /// Where a host answered: the host name or address it was reached at,
    /// and its pairing port.
    struct Place: Hashable, Sendable {
        let host: String
        let port: UInt16

        init(host: String, port: UInt16) {
            self.host = host
            self.port = port
        }

        /// Where a pairing says its Mac was reached.
        init(_ address: HostAddress) {
            self.init(host: address.host, port: address.port)
        }
    }

    /// What answered at a place, as a check against this device's pairings,
    /// or pairing, found it.
    struct Sighting: Equatable, Sendable {
        let place: Place
        let result: CheckedHost
        /// What it runs. A host that isn't paired only says so.
        let kind: ComputerKind

        var id: MacID {
            switch result {
            case .paired(let host): MacID(host: host.hostID)
            case .unpaired(let claim): MacID(host: claim.id)
            }
        }

        var isPaired: Bool {
            if case .paired = result { true } else { false }
        }

        /// The Mac as discovery reports it, named by where it answered.
        var mac: NearbyMac {
            switch result {
            case .paired(let host):
                NearbyMac(id: id, name: host.name, hostName: place.host, isPaired: true, kind: kind, port: place.port)
            case .unpaired(let claim):
                NearbyMac(id: id, name: claim.name, hostName: place.host, kind: kind, port: place.port)
            }
        }

        /// The computer as discovery reports it if it claims a paired Mac's
        /// ID without proving it.
        var unverified: UnverifiedMac {
            UnverifiedMac(id: id, name: mac.name, hostName: place.host, kind: kind, port: place.port)
        }

        /// Each Mac once, however it was found: where it proved its pairing,
        /// if it did anywhere, so a host that only claims a paired Mac's ID
        /// never hides the Mac; and otherwise where it was first found. The
        /// Macs keep the order of the sightings chosen.
        static func oncePerMac(_ sightings: [Sighting]) -> [Sighting] {
            var chosen: [MacID: Int] = [:]
            for (index, sighting) in sightings.enumerated() {
                if let earlier = chosen[sighting.id], sightings[earlier].isPaired || !sighting.isPaired { continue }
                chosen[sighting.id] = index
            }
            return chosen.values.sorted().map { sightings[$0] }
        }
    }
}
