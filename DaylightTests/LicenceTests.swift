import Foundation
import Testing
@testable import Daylight

/// Licences in Settings: every text the app must show is in it, whole, and
/// reads on a narrow screen without a word changed.
struct LicenceTests {
    @Test func listsTheSoftwareTheAppIncludes() {
        #expect(Licence.includedSoftware.map(\.name)
            == ["ENet", "Expat", "moonlight-common-c", "nanors", "OpenSSL", "Opus"])
        #expect(Licence.includedSoftware.map(\.kind)
            == ["MIT", "MIT", "GPL-3.0", "MIT", "Apache-2.0", "BSD"])
        #expect(Licence.daylight.kind == "GPL-3.0")
    }

    @Test(arguments: [
        (Licence.daylight, "GNU GENERAL PUBLIC LICENSE", "without those restrictive terms and conditions."),
        (.enet, "Copyright (c) 2002-2020 Lee Salzman", "OTHER DEALINGS IN THE SOFTWARE."),
        (.expat, "Expat maintainers", "SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE."),
        (.moonlight, "GNU GENERAL PUBLIC LICENSE", "App Store Distribution Exception"),
        (.nanors, "Copyright (c) 2021 Joseph Calderon", "OTHER DEALINGS IN THE SOFTWARE."),
        (.openssl, "Apache License", "END OF TERMS AND CONDITIONS"),
        (.opus, "Copyright 2001-2023 Xiph.Org", "https://datatracker.ietf.org/ipr/1914/"),
    ])
    func showsEachLicenceInFullWithItsWordsUnchanged(_ licence: Licence, _ opening: String, _ ending: String) {
        let text = licence.text
        let paragraphs = Licence.paragraphs(of: text)
        let shown = paragraphs.joined(separator: " ")
        let words = shown.split(whereSeparator: \.isWhitespace)
        #expect(words == text.split(whereSeparator: \.isWhitespace))
        let flat = words.joined(separator: " ")
        #expect(flat.contains(opening))
        #expect(flat.contains(ending))
        #expect(paragraphs.allSatisfy { !$0.isEmpty })
    }

    @Test func joinsLinesBrokenForAWidePageAndKeepsTheRest() {
        let wide = "This line is long enough to have been broken for a page,"
        #expect(Licence.paragraphs(of: "Title\n   \(wide)\n   and goes on.\n\n\n\u{0C}\(wide)\nhttp://example.com\n\(wide)\n- an item\n")
            == ["Title\n\(wide) and goes on.", "\(wide)\nhttp://example.com\n\(wide)\n- an item"])
        #expect(Licence.paragraphs(of: "\n\n").isEmpty)
    }

    /// The texts match the versions of the libraries that were built, so
    /// updating one without its licence fails here. Runs in the simulator,
    /// which can read this checkout.
    #if targetEnvironment(simulator)
    @Test func theTextsBelongToTheLibrariesThatWereBuilt() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let built = root.appending(path: "GameStream/build/licenses")
        let files = try FileManager.default.contentsOfDirectory(at: built, includingPropertiesForKeys: nil)
        #expect(files.count == 7)
        for file in files {
            let ours = root.appending(path: "Daylight/Resources/Licences/licence-\(file.lastPathComponent)")
            #expect(try Data(contentsOf: ours) == Data(contentsOf: file), "\(file.lastPathComponent)")
        }
    }
    #endif
}
