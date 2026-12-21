/// How touches drive the Mac's pointer on the desktop (section 4.4). The
/// desktop's toolbar switches it; Settings chooses the one it starts in.
enum PointerMode: String, Codable, CaseIterable, Sendable {
    /// One finger moves the pointer and a tap clicks, as on a trackpad.
    case trackpad
    /// A tap clicks where it lands.
    case touch

    /// As Settings and the desktop's toolbar name it.
    var name: String {
        switch self {
        case .trackpad: String(localized: "Trackpad")
        case .touch: String(localized: "Touch")
        }
    }
}
