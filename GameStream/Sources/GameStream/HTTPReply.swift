import Foundation

/// Reads a host's answer to one HTTP request as it arrives. A host sends
/// plain XML with a length, or closes the connection after it. Anything
/// else, such as a redirect, is refused.
struct HTTPReply {
    private static let headLimit = 16 * 1024
    private static let bodyLimit = 1024 * 1024

    private var received = Data()
    private var readHead = false
    private var length: Int?

    /// Takes what arrived, and returns the body once it's whole. `isEnd`
    /// says that nothing more will come.
    mutating func receive(_ data: Data?, isEnd: Bool) throws(GameStreamError) -> Data? {
        if let data { received.append(data) }
        if !readHead {
            // The host went away without a word.
            if isEnd, received.isEmpty { throw .unreachable }
            guard let end = received.range(of: Data("\r\n\r\n".utf8)) else {
                guard !isEnd, received.count <= Self.headLimit else { throw .invalidReply }
                return nil
            }
            guard received.distance(from: received.startIndex, to: end.lowerBound) <= Self.headLimit,
                  let head = String(data: received[..<end.lowerBound], encoding: .utf8) else { throw .invalidReply }
            try read(head)
            received.removeSubrange(..<end.upperBound)
            readHead = true
        }
        guard received.count <= length ?? Self.bodyLimit else { throw .invalidReply }
        if let length {
            if received.count == length { return received }
            if isEnd { throw .invalidReply }
            return nil
        }
        return isEnd ? received : nil
    }

    private mutating func read(_ head: String) throws(GameStreamError) {
        let lines = head.components(separatedBy: "\r\n")
        let status = lines[0].split(separator: " ")
        guard status.count >= 2, status[0] == "HTTP/1.1" || status[0] == "HTTP/1.0" else { throw .invalidReply }
        if status[1] == "401" { throw .notPaired }
        guard status[1] == "200" else { throw .invalidReply }
        for line in lines.dropFirst() {
            guard let separator = line.firstIndex(of: ":") else { throw .invalidReply }
            let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
            switch line[..<separator].lowercased() {
            case "content-length":
                guard length == nil, let count = Int(value), (1...Self.bodyLimit).contains(count) else {
                    throw .invalidReply
                }
                length = count
            case "transfer-encoding": throw .invalidReply
            case "content-encoding" where value.lowercased() != "identity": throw .invalidReply
            default: break
            }
        }
    }
}
