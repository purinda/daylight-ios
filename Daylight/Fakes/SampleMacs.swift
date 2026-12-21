/// The Macs the previews, scenarios and tests show, named as on the canvas.
/// They are made up: nothing here is a real Mac, account or network.
enum SampleMacs {
    static let studioID = MacID("sample-studio-mac")
    static let airID = MacID("sample-macbook-air")

    static let studio = NearbyMac(id: studioID, name: "Studio Mac", hostName: "studio.local")
    static let air = NearbyMac(id: airID, name: "MacBook Air", hostName: "macbook-air.local")

    static let pairedStudio = PairedMac(id: studioID, name: "Studio Mac")
    static let pairedAir = PairedMac(id: airID, name: "MacBook Air")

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
