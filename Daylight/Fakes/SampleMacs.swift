/// The Macs the previews, scenarios and tests show, named as on the canvas.
/// They are made up: nothing here is a real Mac, account or network.
enum SampleMacs {
    static let studioID = MacID("sample-studio-mac")
    static let airID = MacID("sample-macbook-air")

    static let studio = NearbyMac(id: studioID, name: "Studio Mac", hostName: "studio.local")
    static let air = NearbyMac(id: airID, name: "MacBook Air", hostName: "macbook-air.local")

    /// A computer that isn't a Mac, running Sunshine.
    static let linuxID = MacID("sample-linux-pc")
    static let linux = NearbyMac(id: linuxID, name: "Linux PC", hostName: "linux-pc.local", kind: .sunshine)
    static let pairedLinux = PairedMac(id: linuxID, name: "Linux PC", kind: .sunshine)

    /// The address Enter Address shows, from a private range.
    static let address = "192.168.1.20"
    /// Studio Mac as it answers at `address`, with Show on Local Network
    /// off, so Bonjour doesn't find it.
    static let studioAtAddress = NearbyMac(id: studioID, name: "Studio Mac", hostName: address)

    static let pairedStudio = PairedMac(id: studioID, name: "Studio Mac")
    static let pairedAir = PairedMac(id: airID, name: "MacBook Air")

    /// The name Macs show for this device, as the canvas shows it.
    static let nameOnMacs = "Device 1A2B3C4D"

    /// The PIN the boards show.
    static let pin = PIN([4, 8, 2, 1])
    /// The PINs the demo shows, in turn.
    static let demoPINs = [pin, PIN([7, 3, 0, 5]), PIN([1, 9, 6, 4]), PIN([5, 0, 8, 2])]

    static func onAccount(_ mac: NearbyMac, online: Bool = true) -> AccountMac {
        AccountMac(id: mac.id, name: mac.name, isOnline: online)
    }
}

/// Suspends until the task is cancelled, for a fake that never answers.
func suspendUntilCancelled() async throws -> Never {
    while true {
        try await Task.sleep(for: .seconds(3600))
    }
}
