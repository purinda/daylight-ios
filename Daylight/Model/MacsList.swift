import Foundation

/// What the app knows about Macs on this network.
struct Nearby: Equatable, Sendable {
    /// The Macs hosting on this network, as discovery last reported them.
    var macs: [NearbyMac] = []
    /// The computers that say they're paired Macs without proving it, as of
    /// the same report.
    var unverified: [UnverifiedMac] = []
    /// Whether iOS denied Local Network access, so the app can't look.
    var localNetworkDenied = false
    /// Whether the app has looked for the whole search time, so an empty
    /// list means none were found rather than that it is still looking.
    var searchedLongEnough = false
}

/// A Mac's card on Macs.
struct MacCard: Identifiable, Equatable, Sendable {
    enum Status: Equatable, Sendable {
        /// On this network, not paired with this device: Pair, under
        /// "studio.local · Not paired".
        case notPaired(hostName: String)
        /// Paired and reachable: "Online" and Connect.
        case online
        /// On the account, but not hosting: "Not online".
        case notOnline
        /// Paired, but not found on this network: "Not on this network".
        case notOnThisNetwork
        /// A computer on this network that says it's this paired Mac, but
        /// couldn't prove it: "Not verified" and Pair Again. Pair Again
        /// stands back while the Mac itself is online on the account, so
        /// that Connect there is the one button that stands out.
        case notVerified(isOnlineOnAccount: Bool)
    }

    let id: MacID
    let name: String
    let status: Status
    var kind = ComputerKind.mac
}

/// What Macs shows, worked out from what the app knows. The screen's rules
/// live here, so they are tested without views.
struct MacsList: Equatable, Sendable {
    /// The On This Network section.
    enum Network: Equatable, Sendable {
        /// Looking, and nothing found yet.
        case looking
        case macs([MacCard])
        /// Nothing found in the whole search time.
        case noneFound
        /// iOS denied Local Network access: "Local Network Is Off".
        case localNetworkOff
    }

    /// The On Your Account section.
    enum Account: Equatable, Sendable {
        /// Signed out, or no paired Macs on the account that aren't already
        /// on this network.
        case hidden
        /// Signed in, before the first list arrives. Shows nothing.
        case loading
        case macs([MacCard], footnote: AccountFootnote)
        /// "Your session has expired. Sign in with Apple to find Macs on
        /// your account."
        case expired
        /// "Can’t load Macs on your account. Check your internet
        /// connection, then try again."
        case unavailable(retrying: Bool)
    }

    /// The line under the account's Macs.
    enum AccountFootnote: Equatable, Sendable {
        /// "These Macs connect over the internet."
        case overTheInternet
        /// "Macs on your account connect over the internet while they’re
        /// hosting." When a Mac isn't online.
        case whileHosting
    }

    /// The line under the computers on this network that couldn't be
    /// verified, when a Mac they say they are is on the account too.
    enum UnverifiedNote: Equatable, Sendable {
        /// "This computer says it’s Studio Mac, but it couldn’t be verified.
        /// The Studio Mac on your account is listed below."
        case one(name: String)
        /// "These computers couldn’t be verified. The Macs on your account
        /// are listed below."
        case several
    }

    var network: Network
    var unverifiedNote: UnverifiedNote?
    var account: Account
    /// The Other Paired Macs section: paired Macs that are neither on this
    /// network nor on the account. Empty hides it.
    var otherPaired: [MacCard]
    /// Whether Macs suggests signing in to connect from anywhere, under
    /// Other Paired Macs and on Nothing Found.
    var suggestsSignIn: Bool

    /// Whether Macs shows only "Looking for Macs on this network…", full
    /// screen.
    var isLookingOnly: Bool { network == .looking && showsNothingElse }

    /// Whether Macs shows the full Nothing Found card, with Try Again and
    /// Enter Address. Otherwise an empty On This Network section says
    /// "No Macs found on this network." in one line.
    var isEmpty: Bool { network == .noneFound && showsNothingElse }

    /// Whether Macs shows the full Local Network Is Off card. Otherwise, as
    /// when Macs on the account are listed, it is one line in On This
    /// Network.
    var isLocalNetworkOffOnly: Bool { network == .localNetworkOff && showsNothingElse }

    /// Whether On This Network ends by saying how Macs appear there, with
    /// Enter Address, while the Macs it lists are all ones this device isn't
    /// paired with. Computers that couldn't be verified don't count.
    var suggestsEnterAddress: Bool {
        let macs = networkMacs
        return !macs.isEmpty && macs.allSatisfy { if case .notPaired = $0.status { true } else { false } }
    }

    /// The Macs On This Network lists, without the computers that couldn't
    /// be verified.
    private var networkMacs: [MacCard] {
        guard case .macs(let cards) = network else { return [] }
        return cards.filter { if case .notVerified = $0.status { false } else { true } }
    }

    private var showsNothingElse: Bool {
        otherPaired.isEmpty && (account == .hidden || account == .loading)
    }

    init(nearby: Nearby, pairs: [PairedMac], account status: AccountStatus, accountMacs: AccountMacs) {
        let paired = Set(pairs.map(\.id))
        let nearbyMacs = nearby.localNetworkDenied ? [] : nearby.macs
        // A Mac on this network is listed as paired only once it has proved
        // it, and only while this device keeps the pairing, so a Mac just
        // forgotten is one to pair with. Discovery reports a computer that
        // claims a paired Mac's ID without proving it apart from the Macs;
        // one reported among them anyway is one to pair with, and the
        // pairing is listed apart from it.
        let isPaired = { (mac: NearbyMac) in mac.isPaired && paired.contains(mac.id) }
        let nearbyIDs = Set(nearbyMacs.filter(isPaired).map(\.id))

        // The computers that couldn't be verified come after the Macs, so
        // that the line about them is right under them. Each goes by the
        // name this device knows its Mac by, as the account lists it or else
        // as it was paired, since what the computer says isn't known to be
        // true.
        // A pairing with Sunshine is for this network alone, whatever the
        // account lists with its ID.
        let sunshine = Set(pairs.filter { $0.kind == .sunshine }.map(\.id))
        let onAccount: [MacID: AccountMac] = if status == .signedIn, case .loaded(let macs) = accountMacs {
            Dictionary(macs.filter { !sunshine.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        } else {
            [:]
        }
        let claimed = nearby.localNetworkDenied ? [] : Set(nearby.unverified.map(\.id))
            .subtracting(nearbyMacs.map(\.id))
        let unverified = pairs
            .filter { claimed.contains($0.id) }
            .map { MacCard(id: $0.id, name: onAccount[$0.id]?.name ?? $0.name,
                           status: .notVerified(isOnlineOnAccount: onAccount[$0.id]?.isOnline ?? false),
                           kind: $0.kind) }
            .sorted { Self.precedes(($0.name, $0.id), ($1.name, $1.id)) }
        if let first = unverified.first, unverified.contains(where: { onAccount[$0.id] != nil }) {
            unverifiedNote = unverified.count == 1 ? .one(name: first.name) : .several
        }

        if nearby.localNetworkDenied {
            network = .localNetworkOff
        } else if !nearbyMacs.isEmpty || !unverified.isEmpty {
            network = .macs(nearbyMacs
                .sorted { Self.precedes(($0.name, $0.id), ($1.name, $1.id)) }
                .map { mac in
                    MacCard(id: mac.id, name: mac.name,
                            status: isPaired(mac) ? .online : .notPaired(hostName: mac.hostName), kind: mac.kind)
                } + unverified)
        } else {
            network = nearby.searchedLongEnough ? .noneFound : .looking
        }

        // The account lists the paired Macs on it (section 4.3). A Mac on
        // both lists is listed once, on this network, where it connects
        // locally (A15).
        var accountIDs: Set<MacID> = []
        switch (status, accountMacs) {
        case (.signedOut, _):
            account = .hidden
        case (.expired, _):
            account = .expired
        case (.signedIn, .loading):
            account = .loading
        case (.signedIn, .unavailable(let retrying)):
            account = .unavailable(retrying: retrying)
        case (.signedIn, .loaded(let macs)):
            let macs = macs.filter { !sunshine.contains($0.id) }
            accountIDs = Set(macs.map(\.id))
            // Hosting Macs come first, as the boards show them: they are
            // the ones that connect, and away from home their cards are
            // large.
            let cards = macs
                .filter { paired.contains($0.id) && !nearbyIDs.contains($0.id) }
                .sorted { first, second in
                    first.isOnline != second.isOnline
                        ? first.isOnline
                        : Self.precedes((first.name, first.id), (second.name, second.id))
                }
                .map { MacCard(id: $0.id, name: $0.name, status: $0.isOnline ? .online : .notOnline) }
            let anyOffline = cards.contains { $0.status == .notOnline }
            account = cards.isEmpty ? .hidden : .macs(cards, footnote: anyOffline ? .whileHosting : .overTheInternet)
        }

        // "Not on this network" is only said once the search has had its
        // whole time, and the account's list is known when signed in. A Mac
        // that a computer says it is has its row on this network already.
        let knowsWhereTheyAre: Bool
        switch (status, accountMacs) {
        case (.signedOut, _), (.signedIn, .loaded):
            knowsWhereTheyAre = !nearby.localNetworkDenied && nearby.searchedLongEnough
        default:
            knowsWhereTheyAre = false
        }
        otherPaired = !knowsWhereTheyAre ? [] : pairs
            .filter { !nearbyIDs.contains($0.id) && !claimed.contains($0.id) && !accountIDs.contains($0.id) }
            .sorted { Self.precedes(($0.name, $0.id), ($1.name, $1.id)) }
            .map { MacCard(id: $0.id, name: $0.name, status: .notOnThisNetwork, kind: $0.kind) }

        suggestsSignIn = status == .signedOut
    }

    /// Whether a card shows the Mac's artwork full width. Macs on this
    /// network always do. Online Macs on the account do when no Mac is on
    /// this network, as when away from home. Other cards are a row with a
    /// small picture. A computer that couldn't be verified is one of those,
    /// and never makes the account's Macs smaller: anyone can claim a Mac's
    /// ID.
    func isLarge(_ card: MacCard) -> Bool {
        let networkMacs = networkMacs
        guard networkMacs.isEmpty else { return networkMacs.contains(card) }
        guard case .macs(let cards, _) = account, cards.contains(where: { $0.id == card.id }) else { return false }
        return card.status == .online
    }

    /// Whether one Mac comes before another: by name, as Finder sorts
    /// names, then by identity, so the order never changes between updates.
    static func precedes(_ first: (name: String, id: MacID), _ second: (name: String, id: MacID)) -> Bool {
        switch first.name.localizedStandardCompare(second.name) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: first.id.rawValue < second.id.rawValue
        }
    }
}
