import GameStream

extension NearbyMac {
    /// The address of Sunshine's web page on this computer, where its owner
    /// enters the PIN.
    var sunshinePage: String { GameStreamClient.webPage(host: hostName, port: port) }
}
