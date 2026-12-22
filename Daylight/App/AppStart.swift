import DaylightPairing
import Foundation
import Observation
import os

/// Starts the app, on the Macs this device finds and has paired with, or on
/// a scenario's stand-ins.
///
/// The app can't start without this device's pairing record, which can't be
/// read before the first unlock after a restart, or if it's damaged.
/// `model` stays nil then, the record stays as it is, and `start()` tries
/// again.
@MainActor
@Observable
final class AppStart {
    /// What the app runs on.
    enum Source: Equatable, Sendable {
        /// This network, and the pairing record in this device's Keychain.
        case device
        /// A scenario's stand-ins, which touch neither.
        case scenario(Scenario)

        /// What this launch runs on.
        static var launch: Source {
            Source(scenario: UserDefaults.standard.string(forKey: "scenario"),
                   environment: ProcessInfo.processInfo.environment)
        }

        /// A debug build runs on stand-ins when launched with `-scenario
        /// name`, on the demo's if there's no such scenario, and whenever it
        /// hosts the tests or a preview, so neither reaches this network or
        /// the Keychain. Any other launch runs on this device.
        init(scenario name: String?, environment: [String: String]) {
            #if DEBUG
            if let name {
                self = .scenario(Scenario(rawValue: name) ?? .demo)
                return
            }
            if environment["XCTestConfigurationFilePath"] != nil || environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
                self = .scenario(.demo)
                return
            }
            #endif
            self = .device
        }
    }

    /// The app's state, once it has started.
    private(set) var model: AppModel?
    let navigation: AppNavigation

    private let makeModel: @MainActor () throws -> AppModel

    convenience init(_ source: Source) {
        switch source {
        case .device: self.init(makeModel: AppModel.onThisDevice)
        case .scenario(let scenario):
            self.init(navigation: scenario.makeNavigation(), makeModel: scenario.makeModel)
        }
    }

    init(navigation: AppNavigation = AppNavigation(), makeModel: @escaping @MainActor () throws -> AppModel) {
        self.navigation = navigation
        self.makeModel = makeModel
    }

    /// Starts the app, unless it has started.
    func start() {
        guard model == nil else { return }
        do {
            model = try makeModel()
        } catch {
            // The error says what failed, and never what the record holds.
            Logger(subsystem: "org.nerdstorm.daylight.ios", category: "start")
                .error("Can't start without the pairing record: \(String(describing: error), privacy: .public)")
        }
    }
}

extension AppModel {
    /// The app on this device: the Macs on its network, and the pairings in
    /// its Keychain. Throws `DeviceIdentityError` if they can't be read.
    static func onThisDevice() throws -> AppModel {
        let store = try DeviceIdentityStore(storage: DeviceKeychainStorage())
        let discovery = LiveDiscoveryService(checks: PairedHostCheck(identity: store.identity), store: store)
        return AppModel(store: store, discovery: discovery, preferences: StoredPreferences(.standard))
    }

    /// The app on the Macs `discovery` finds and the pairings `store` keeps.
    ///
    /// The account, connections and sharing are stand-ins until the kit's
    /// services replace them. They never pass for the real thing: signing in
    /// fails, so no account shows, and so does connecting, which asks for an
    /// update of Daylight, so no desktop opens.
    convenience init(store: DeviceIdentityStore, discovery: LiveDiscoveryService, preferences: any Preferences) {
        let account = FakeAccountService()
        account.signInResult = .failure(.failed)
        self.init(device: .current, discovery: discovery,
                  pairing: LivePairingService(identity: store.identity, store: store, discovery: discovery),
                  account: account, connections: FakeConnectionService(outcome: .fail(.incompatible)),
                  preferences: preferences, clipboard: FakeClipboard())
    }
}
