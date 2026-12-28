import Testing
import UIKit
@testable import Daylight

/// What the app's bundle carries: its identity, the Local Network
/// declarations the design requires (A14), the Received folder in Files
/// (A11), the icon, the artwork and the Mac app's named colours (D5).
struct BundleTests {
    @Test func declaresPrivacyPracticesAndRequiredAPIUses() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        let manifest = try #require(plist as? [String: Any])
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        let collected = try #require(manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        let account = try #require(collected.first {
            $0["NSPrivacyCollectedDataType"] as? String == "NSPrivacyCollectedDataTypeUserID"
        })
        #expect(account["NSPrivacyCollectedDataTypeLinked"] as? Bool == true)
        #expect(account["NSPrivacyCollectedDataTypeTracking"] as? Bool == false)
        #expect(account["NSPrivacyCollectedDataTypePurposes"] as? [String]
                == ["NSPrivacyCollectedDataTypePurposeAppFunctionality"])
        #expect(collected.count == 3)
        for kind in ["CoarseLocation", "ProductInteraction"] {
            let stats = try #require(collected.first {
                $0["NSPrivacyCollectedDataType"] as? String == "NSPrivacyCollectedDataType" + kind
            })
            #expect(stats["NSPrivacyCollectedDataTypeLinked"] as? Bool == false)
            #expect(stats["NSPrivacyCollectedDataTypeTracking"] as? Bool == false)
            #expect(stats["NSPrivacyCollectedDataTypePurposes"] as? [String]
                    == ["NSPrivacyCollectedDataTypePurposeAnalytics"])
        }
        let accesses = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        for (category, reasons) in [("UserDefaults", ["CA92.1"]), ("SystemBootTime", ["35F9.1"]),
                                    ("FileTimestamp", ["C617.1", "3B52.1"])] {
            let access = try #require(accesses.first {
                $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategory" + category
            })
            #expect(access["NSPrivacyAccessedAPITypeReasons"] as? [String] == reasons)
        }
    }

    @Test func identifiesAsDaylightForIPhoneAndIPad() {
        let bundle = Bundle.main
        #expect(bundle.bundleIdentifier == "org.nerdstorm.daylight.ios")
        #expect(bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String == "Daylight")
        #expect(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == "1.1.1")
        #expect(bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String == "6")
        #expect(bundle.object(forInfoDictionaryKey: "UIDeviceFamily") as? [Int] == [1, 2])
        #expect(bundle.object(forInfoDictionaryKey: "MinimumOSVersion") as? String == "18.0")
    }

    @Test func explainsLocalNetworkUseAndNamesTheServiceItLooksFor() {
        let bundle = Bundle.main
        #expect(bundle.object(forInfoDictionaryKey: "NSLocalNetworkUsageDescription") as? String
            == "Daylight finds your Macs on this Wi‑Fi so you can pair and connect without an account.")
        #expect(bundle.object(forInfoDictionaryKey: "NSBonjourServices") as? [String] == ["_nvstream._tcp"])
    }

    @Test func showsTheReceivedFolderInFiles() {
        // Files shows the app's Documents folder as On My iPhone › Daylight,
        // where Received is the only thing (A11).
        let bundle = Bundle.main
        #expect(bundle.object(forInfoDictionaryKey: "UIFileSharingEnabled") as? Bool == true)
        #expect(bundle.object(forInfoDictionaryKey: "LSSupportsOpeningDocumentsInPlace") as? Bool == true)
        #expect(ReceivedFolder.url.deletingLastPathComponent().standardizedFileURL
            == URL.documentsDirectory.standardizedFileURL)
        #expect(ReceivedFolder.url.lastPathComponent == "Received")
    }

    @Test func usesTheAppIconAndTintsControlsWithTheLinkColour() {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        #expect(primary?["CFBundleIconName"] as? String == "AppIcon")
        // White text on the system accent misses 4.5:1, so controls use link.
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSAccentColorName") as? String == "link")
    }

    @Test func carriesTheAlpineDawnArtworkAndTheDaylightIcon() throws {
        let artwork = try #require(UIImage(named: "AlpineDawn", in: .main, with: nil))
        #expect(artwork.size.width > artwork.size.height)
        let icon = try #require(UIImage(named: "DaylightIcon", in: .main, with: nil))
        #expect(icon.size.width == icon.size.height)
    }

    @Test(arguments: namedColours)
    func namedColourMatchesTheMacApp(_ colour: NamedColour) throws {
        #expect(try rgb(colour.name, .light) == colour.light)
        #expect(try rgb(colour.name, .dark) == colour.dark)
    }
}

struct NamedColour: Sendable, CustomTestStringConvertible {
    let name: String
    let light: UInt32
    let dark: UInt32
    var testDescription: String { name }
}

/// The light and dark values in the Mac app's `docs/mockups/daylight.css`.
private let namedColours: [NamedColour] = [
    NamedColour(name: "text", light: 0x202124, dark: 0xF5F5F6),
    NamedColour(name: "detail", light: 0x55565C, dark: 0xCDCED2),
    NamedColour(name: "paper", light: 0xFFFFFF, dark: 0x212124),
    NamedColour(name: "panel", light: 0xF7F7F8, dark: 0x303033),
    NamedColour(name: "field", light: 0xFFFFFF, dark: 0x444448),
    NamedColour(name: "select", light: 0xDFDFE2, dark: 0x49494E),
    NamedColour(name: "soft", light: 0xEEEEEF, dark: 0x3B3B3E),
    NamedColour(name: "line", light: 0xDEDEE1, dark: 0x505054),
    NamedColour(name: "link", light: 0x0063CB, dark: 0x62ADFF),
    NamedColour(name: "warning", light: 0xB03628, dark: 0xFF8877),
    NamedColour(name: "positive", light: 0x087644, dark: 0x55D293),
    // Not in the Mac app: the filled buttons, which the canvas draws in the
    // light link colour. It stays in dark mode, where white text on the
    // dark link colour would miss 4.5:1.
    NamedColour(name: "button", light: 0x0063CB, dark: 0x0063CB),
]

/// The named colour's sRGB value under `style`, as 0xRRGGBB.
private func rgb(_ name: String, _ style: UIUserInterfaceStyle) throws -> UInt32 {
    let traits = UITraitCollection(userInterfaceStyle: style)
    let colour = try #require(UIColor(named: name, in: .main, compatibleWith: traits)).resolvedColor(with: traits)
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    #expect(colour.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
    #expect(alpha == 1)
    func byte(_ value: CGFloat) -> UInt32 { UInt32((value * 255).rounded()) }
    return byte(red) << 16 | byte(green) << 8 | byte(blue)
}
