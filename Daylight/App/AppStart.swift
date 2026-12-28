import DaylightIdentity
import DaylightPairing
import Foundation
import GameStream
import Observation
import os

/// Starts the app, on the Macs this device finds and has paired with, or on
/// a scenario's stand-ins.
///
/// The app can't start without this device's pairing record, which can't be
/// read before the first unlock after a restart, or if it's damaged.
/// `model` stays nil then, `problem` says why, the record stays as it is,
/// and `start()` tries again. Only `startAgain()` removes a record, and only
/// a damaged one, once the person has said so.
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
    /// Why the app couldn't start, until it has.
    private(set) var problem: StartProblem?
    /// What Start Again asks, or says went wrong, until answered.
    private(set) var startAgainStep: StartAgainAlert.Step?
    let navigation: AppNavigation

    private let makeModel: @MainActor () throws -> AppModel
    private let removeDamagedRecord: @MainActor () throws -> Void
    private static let log = Logger(subsystem: "org.nerdstorm.daylight.ios", category: "start")

    convenience init(_ source: Source) {
        switch source {
        case .device:
            self.init(makeModel: AppModel.onThisDevice,
                      removeDamagedRecord: { try DeviceIdentityStore.removeDamagedRecord(from: DeviceKeychainStorage()) })
        case .scenario(let scenario):
            self.init(navigation: scenario.makeNavigation(), makeModel: {
                let model = scenario.makeModel()
                #if DEBUG
                if UserDefaults.standard.bool(forKey: "sampleLastScreens") {
                    model.lastScreens.addExamples()
                }
                #endif
                return model
            })
        }
    }

    /// Starts on the model `makeModel` makes. `removeDamagedRecord` removes
    /// this device's record, as `DeviceIdentityStore.removeDamagedRecord`
    /// does, so that the next model starts with a new one.
    init(navigation: AppNavigation = AppNavigation(), makeModel: @escaping @MainActor () throws -> AppModel,
         removeDamagedRecord: @escaping @MainActor () throws -> Void = {}) {
        self.navigation = navigation
        self.makeModel = makeModel
        self.removeDamagedRecord = removeDamagedRecord
    }

    /// Starts the app, unless it has started.
    func start() {
        guard model == nil else { return }
        do {
            model = try makeModel()
            problem = nil
            startAgainStep = nil
        } catch {
            problem = StartProblem(error)
            // Starting again is only for a damaged record.
            if problem != .damaged { startAgainStep = nil }
            // The error says what failed, and never what the record holds.
            Self.log.error("Can't start without the pairing record: \(String(describing: error), privacy: .public)")
        }
    }

    /// Start Again… on the screen that says the record is damaged.
    func askToStartAgain() {
        guard problem == .damaged else { return }
        startAgainStep = .asks
    }

    /// Cancel, or OK once starting again didn't work.
    func dismissStartAgain() {
        startAgainStep = nil
    }

    /// Start Again, or Try Again once that didn't work: removes the damaged
    /// record, then starts with a new identity and no paired Macs.
    func startAgain() {
        guard problem == .damaged else { return }
        startAgainStep = nil
        do {
            try removeDamagedRecord()
        } catch is NoDamagedRecord {
            // The record can be read after all, so nothing was removed, and
            // the app starts with it.
        } catch {
            Self.log.error("Can't remove the damaged pairing record: \(String(describing: error), privacy: .public)")
            startAgainStep = .failed
            return
        }
        start()
    }
}

extension StartProblem {
    /// Why making the model failed.
    init(_ error: any Error) {
        switch error as? DeviceIdentityError {
        case .notUnlocked: self = .notUnlocked
        case .invalidRecord: self = .damaged
        case .cannotMakeIdentity, .cannotKeepIdentity: self = .cannotMakeKey
        case .keychain, nil: self = .refused
        }
    }
}

extension AppModel {
    /// The app on this device: the Macs on its network, the pairings in its
    /// Keychain, their desktops over a direct connection, and the account at
    /// the service this build names. Throws `DeviceIdentityError` if the
    /// pairings can't be read.
    static func onThisDevice() throws -> AppModel {
        let macs = try DeviceIdentityStore(storage: DeviceKeychainStorage())
        let sunshine = try SunshineStore(storage: DeviceKeychainStorage(service: SunshineStore.appService))
        let store = DevicePairings(macs: macs, sunshine: sunshine)
        let gameStream = GameStreamClient(deviceName: DeviceKind.current.nameInSunshine)
        let checks = HostChecks(macs: PairedHostCheck(identity: macs.identity),
                                sunshine: gameStream,
                                pairings: sunshine)
        let discovery = LiveDiscoveryService(checks: checks, store: store)
        let preferences = StoredPreferences(.standard)
        let sound = DesktopSound()
        #if DAYLIGHT_REFERENCE_STREAM
        let screens = LastScreens()
        #else
        let screens = LastScreens(store: store, defaults: .standard,
                                  folder: URL.cachesDirectory.appending(component: "DaylightLastScreens"))
        #endif
        let model = AppModel(identity: macs.identity, store: store, discovery: discovery,
                             preferences: preferences,
                             networkPaths: SystemNetworkPaths(),
                             account: accountService(builtInto: Bundle.main.infoDictionary),
                             dialer: DirectDialer(identity: macs.identity, device: .current), sound: sound,
                             sunshine: SunshineConnectionService(
                                 store: sunshine, desktops: SunshineDesktops(streams: DesktopStreams(client: gameStream)),
                                 sound: sound, playsSound: { preferences.playsSound }),
                             lastScreens: screens)
        #if DAYLIGHT_REFERENCE_STREAM && DAYLIGHT_SESSION_DIAGNOSTICS
        model.trace.benchmark = DeviceBenchmark(keepAwake: true) { [weak model] in model?.benchmarkExpired() }
        #endif
        return model
    }

    /// The app on the computers `discovery` finds and the pairings `store`
    /// keeps, those with Macs made as `identity`.
    /// It opens the desktops of Macs with `dialer`, and those of computers
    /// running Sunshine with `sunshine`, whether or not it has an
    /// account: a Mac on this network needs none.
    ///
    /// Unless it's given an account, signing in fails too, so no account
    /// shows.
    convenience init(identity: DeviceIdentity, store: any PairingStore, discovery: LiveDiscoveryService,
                     preferences: any Preferences,
                     networkPaths: any NetworkPathMonitoring, account: any AccountService = noAccount(),
                     dialer: any DesktopDialing, sound: DesktopSound, sunshine: any ConnectionService,
                     lastScreens: LastScreens = LastScreens()) {
        self.init(device: .current, discovery: discovery,
                  pairing: LivePairingService(identity: identity, device: .current, store: store, discovery: discovery),
                  account: account,
                  connections: ComputerConnections(
                      macs: LiveConnectionService(store: store, dialer: dialer, account: account as? LiveAccountService,
                                                  sound: sound, playsSound: { preferences.playsSound }),
                      sunshine: sunshine, store: store),
                  preferences: preferences, clipboard: SystemClipboard(), networkPaths: networkPaths,
                  lastScreens: lastScreens)
    }

    /// The account at the service that `info`, the app's Info.plist, names,
    /// with its session in the Keychain under `service`. A build that names
    /// none, or names one in a way the app doesn't accept, has no account,
    /// and contacts nothing.
    static func accountService(builtInto info: [String: Any]?,
                               keptUnder service: String = LiveAccountService.appService) -> any AccountService {
        LiveAccountService(builtInto: info, keptUnder: service) ?? noAccount()
    }

    /// The account of a build that names no service: signing in fails, so no
    /// account ever shows.
    static func noAccount() -> any AccountService {
        let account = FakeAccountService()
        account.signInResult = .failure(.failed)
        return account
    }
}
