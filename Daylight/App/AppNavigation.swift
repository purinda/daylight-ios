import Observation

/// Where the screens are, apart from the model's state: whether Settings
/// is open, the pages pushed in it and the confirmation over it, and what
/// the desktop shows over the Mac's picture. Scenarios set it to show a
/// board's state.
@MainActor
@Observable
final class AppNavigation {
    var showsSettings: Bool
    /// Sunshine instructions can open from Welcome or from Setup Guide.
    var showsSunshineSetup = false
    /// The pages pushed in Settings, the last on top.
    var settingsPath: [SettingsPage]
    /// The confirmation over Settings, while it asks.
    var settingsConfirmation: SettingsConfirmation?
    /// What the desktop shows over the Mac's picture.
    let desktop: DesktopChrome
    /// Settings opens once Pair, which asked for it, has closed.
    @ObservationIgnored private var opensSettingsAfterPair = false

    init(showsSettings: Bool = false, settingsPath: [SettingsPage] = [],
         settingsConfirmation: SettingsConfirmation? = nil, desktop: DesktopChrome = DesktopChrome()) {
        self.showsSettings = showsSettings
        self.settingsPath = settingsPath
        self.settingsConfirmation = settingsConfirmation
        self.desktop = desktop
    }

    /// The gear on Macs, or "Daylight Settings" in a footnote: Settings at
    /// its top.
    func openSettings() {
        settingsPath = []
        settingsConfirmation = nil
        showsSettings = true
    }

    /// "Daylight Settings" on Pair, which closes first: one screen can't
    /// open while another is still closing.
    func openSettingsAfterPair() {
        opensSettingsAfterPair = true
    }

    /// Pair has closed.
    func pairClosed() {
        guard opensSettingsAfterPair else { return }
        opensSettingsAfterPair = false
        openSettings()
    }

    /// Back to the page under the top one, as after choosing a resolution.
    func goBack() {
        guard !settingsPath.isEmpty else { return }
        settingsPath.removeLast()
    }

    /// Closes a Mac's pages, as after forgetting it, back to the page they
    /// were opened from.
    func closePages(of id: MacID) {
        guard let first = settingsPath.firstIndex(where: { $0.macID == id }) else { return }
        settingsPath.removeSubrange(first...)
    }
}

/// A page pushed in Settings.
enum SettingsPage: Hashable, Sendable {
    /// A paired Mac's settings (MacDetail).
    case mac(MacID)
    /// A paired Mac's resolution (PictureResolution).
    case resolution(MacID)
    /// The pointer mode a desktop opens in.
    case pointer
    /// Revisit setup without running the first-launch flow.
    case setupGuide
    /// Daylight's licence and those of the software it includes.
    case licences
    /// One licence, in full.
    case licence(Licence)

    /// The Mac the page is about, if any.
    var macID: MacID? {
        switch self {
        case .mac(let id), .resolution(let id): id
        case .pointer, .setupGuide, .licences, .licence: nil
        }
    }
}

/// What Settings asks before doing.
enum SettingsConfirmation: Equatable, Sendable {
    /// "Delete your Daylight account?" (DeleteAccount).
    case deleteAccount
    /// "Forget Studio Mac?" (ForgetMac).
    case forget(MacID)
}
