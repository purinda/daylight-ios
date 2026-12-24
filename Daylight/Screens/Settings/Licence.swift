import Foundation

/// A licence Settings shows: Daylight's own, or that of software the app
/// includes. Each text is in the bundle exactly as its authors publish it.
/// `GameStream/prepare-core.sh` pins the versions they belong to.
enum Licence: String, CaseIterable, Sendable {
    case daylight, enet, expat, moonlight = "moonlight-common-c", nanors, openssl, opus

    /// The software the app includes, in the order it is listed.
    static let includedSoftware = allCases.filter { $0 != .daylight }

    var name: String {
        switch self {
        case .daylight: "Daylight"
        case .enet: "ENet"
        case .expat: "Expat"
        case .moonlight: "moonlight-common-c"
        case .nanors: "nanors"
        case .openssl: "OpenSSL"
        case .opus: "Opus"
        }
    }

    /// The licence's short name.
    var kind: String {
        switch self {
        case .daylight, .moonlight: "GPL-3.0"
        case .enet, .expat, .nanors: "MIT"
        case .openssl: "Apache-2.0"
        case .opus: "BSD"
        }
    }

    /// Opus's patent licences come in a file of their own.
    private var files: [String] {
        self == .opus ? ["licence-opus", "licence-opus-patents"] : ["licence-\(rawValue)"]
    }

    /// The whole text, as published. Empty only if the app was built
    /// without it, which a test rules out.
    var text: String {
        files.compactMap { file in
            Bundle.main.url(forResource: file, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        }
        .joined(separator: "\n\n")
    }

    /// The text's paragraphs, for a screen of any width. The texts break
    /// their lines for a wide page, so a paragraph's lines are joined. A
    /// short line, or one before a link, a copyright notice or a list's
    /// item, was broken on purpose and stays. The words never change.
    static func paragraphs(of text: String) -> [String] {
        let lines = text.replacing("\u{0C}", with: "").components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.split(separator: "").map { paragraph in
            zip(paragraph, paragraph.dropFirst()).reduce(paragraph.first ?? "") { joined, pair in
                let (before, line) = pair
                let keepsBreak = before.count < 56 || ["http", "Copyright", "- "].contains { line.hasPrefix($0) }
                return joined + (keepsBreak ? "\n" : " ") + line
            }
        }
    }
}
