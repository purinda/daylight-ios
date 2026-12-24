import Foundation

/// Why a host's reply couldn't be used.
public enum HostReplyError: Error, Equatable, Sendable {
    /// It isn't what a GameStream host sends.
    case invalid
    /// The host refused, with this status.
    case refused(Int)
}

/// A reply from a GameStream host: XML with single fields, and an `App` for
/// each application in its list. Anything else is refused, since a reply
/// can come from any computer on the network.
struct HostReply: Equatable, Sendable {
    let fields: [String: String]
    let apps: [[String: String]]

    init(_ data: Data) throws(HostReplyError) {
        // A document type could define entities that expand without end, and
        // another encoding could hide one from this check.
        guard !data.contains(0), let text = String(data: data, encoding: .utf8), !text.contains("<!DOCTYPE"),
              Self.isUTF8(declaration: text.prefix { $0 != ">" }) else { throw .invalid }
        let parser = XMLParser(data: data)
        let reader = Reader()
        parser.delegate = reader
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), parser.parserError == nil, reader.isComplete,
              let status = reader.status.flatMap({ Int($0) }), (100...599).contains(status) else { throw .invalid }
        guard status == 200 else { throw .refused(status) }
        fields = reader.fields
        apps = reader.apps
    }

    private static func isUTF8(declaration: Substring) -> Bool {
        guard declaration.contains("<?xml"), declaration.contains("encoding") else { return true }
        return declaration.range(of: #"encoding\s*=\s*['"]utf-?8['"]"#,
                                 options: [.regularExpression, .caseInsensitive]) != nil
    }
}

private final class Reader: NSObject, XMLParserDelegate {
    private(set) var status: String?
    private(set) var isComplete = false
    private(set) var fields: [String: String] = [:]
    private(set) var apps: [[String: String]] = []
    private var isInApp = false
    /// The text of the field being read.
    private var text: String?

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        guard (namespaceURI ?? "").isEmpty, !isComplete, text == nil else { return parser.abortParsing() }
        if status == nil {
            guard name == "root", let code = attributes["status_code"] else { return parser.abortParsing() }
            status = code
        } else if name == "App", !isInApp {
            apps.append([:])
            isInApp = true
        } else {
            text = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if text != nil {
            text?.append(string)
        } else if !string.allSatisfy(\.isWhitespace) {
            parser.abortParsing()
        }
    }

    func parser(_ parser: XMLParser, foundCDATA data: Data) {
        guard let string = String(data: data, encoding: .utf8) else { return parser.abortParsing() }
        self.parser(parser, foundCharacters: string)
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if let read = text {
            let value = read.trimmingCharacters(in: .whitespacesAndNewlines)
            let earlier = isInApp ? apps[apps.count - 1].updateValue(value, forKey: name)
                                  : fields.updateValue(value, forKey: name)
            // Said twice, so there's no telling which is meant.
            if earlier != nil { parser.abortParsing() }
            text = nil
        } else if isInApp {
            isInApp = false
        } else {
            isComplete = true
        }
    }
}
