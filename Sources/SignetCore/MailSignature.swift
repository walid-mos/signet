import CoreFoundation
import Foundation

public struct MailAccount: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let email: String
}

public struct MailSignature: Identifiable, Equatable, Sendable {
    public let id: String
    public var name: String
    enum Content: Equatable, Sendable {
        case html(String)
        case originalMIME(Data)
    }

    private(set) var content: Content
    public var html: String? {
        get { if case .html(let html) = content { html } else { nil } }
        set { if case .html = content, let newValue { content = .html(newValue) } }
    }
    public var accountIDs: Set<String>
    public var matchesDefaultFont: Bool

    public init(name: String, html: String, accountIDs: Set<String>) {
        self.init(id: UUID().uuidString, name: name, content: .html(html), accountIDs: accountIDs, matchesDefaultFont: false)
    }

    init(id: String, name: String, content: Content, accountIDs: Set<String>, matchesDefaultFont: Bool) {
        self.id = id
        self.name = name
        self.content = content
        self.accountIDs = accountIDs
        self.matchesDefaultFont = matchesDefaultFont
    }

    public var isComplete: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && html?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != true
    }
}

public struct MailSnapshot: Sendable {
    public let accounts: [MailAccount]
    public let signatures: [MailSignature]
}

public struct MailStoreError: LocalizedError {
    public let errorDescription: String?

    init(_ message: String) { errorDescription = message }
}

struct SignatureMessage {
    let content: MailSignature.Content
    let messageID: String?

    init(data: Data) throws {
        let separators = [Data([13, 10, 13, 10]), Data([10, 10])]
        guard let separator = separators.compactMap({ data.range(of: $0) })
            .min(by: { $0.lowerBound < $1.lowerBound }) else {
            throw MailStoreError("The signature file has no MIME header separator.")
        }
        let header = String(decoding: data[..<separator.lowerBound], as: UTF8.self)
        let headerLines = header.split(whereSeparator: \.isNewline)
        var headers: [String: String] = [:]
        var lastKey = ""
        for line in headerLines {
            if line.first?.isWhitespace == true {
                headers[lastKey, default: ""] += " " + line.trimmingCharacters(in: .whitespaces)
            } else if let colon = line.firstIndex(of: ":") {
                lastKey = line[..<colon].lowercased()
                headers[lastKey] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            }
        }
        messageID = headers["message-id"]
        let mediaType = headers["content-type"]?.split(separator: ";").first?
            .trimmingCharacters(in: .whitespaces).lowercased()
        guard mediaType == "text/html" else {
            content = .originalMIME(data)
            return
        }
        let body = data[separator.upperBound...]
        let bytes: Data
        switch headers["content-transfer-encoding"]?.lowercased() {
        case "quoted-printable": bytes = try Self.decodeQuotedPrintable(Array(body))
        case "base64":
            let compact = body.filter { ![9, 10, 13, 32].contains($0) }
            guard let decoded = Data(base64Encoded: Data(compact)) else {
                throw MailStoreError("The signature contains invalid Base64.")
            }
            bytes = decoded
        case nil, "7bit", "8bit", "binary": bytes = Data(body)
        default: throw MailStoreError("The signature uses an unsupported MIME transfer encoding.")
        }
        let label = headers["content-type"]?.firstMatch(of: /charset\s*=\s*"?([^;"\s]+)/.ignoresCase()).map { String($0.1) }
        let encoding = label.map { CFStringConvertIANACharSetNameToEncoding($0 as CFString) }
        guard encoding != kCFStringEncodingInvalidId else {
            throw MailStoreError("The signature uses an unsupported character encoding.")
        }
        let stringEncoding = encoding.map { String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding($0)) } ?? .utf8
        guard let decoded = String(data: bytes, encoding: stringEncoding) else {
            throw MailStoreError("The signature uses an unreadable character encoding.")
        }
        content = .html(decoded.replacingOccurrences(of: "\r\n", with: "\n"))
    }

    static func encode(html source: String, id: String, messageID: String?, mailVersion: String) -> Data {
        let html = source.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let ascii = html.utf8.allSatisfy { $0 == 9 || $0 == 10 || (32...126).contains($0) }
        let lines = html.components(separatedBy: "\n")
        let sevenBit = ascii && lines.allSatisfy { $0.utf8.count <= 998 }
        let transfer = sevenBit ? "7bit" : "quoted-printable"
        let charset = sevenBit ? "us-ascii" : "utf-8"
        let body = sevenBit ? html : lines.map(encodeQuotedPrintable).joined(separator: "\n")
        let header = """
        Content-Transfer-Encoding: \(transfer)
        Content-Type: text/html;
        \tcharset=\(charset)
        Message-Id: \(messageID ?? "<\(id)>")
        Mime-Version: 1.0 (\(mailVersion))
        """
        return Data((header + "\n\n" + body).utf8)
    }

    private static func encodeQuotedPrintable(_ line: String) -> String {
        var result = ""
        var width = 0
        for byte in line.utf8 {
            let token = (33...60).contains(byte) || (62...126).contains(byte)
                ? String(UnicodeScalar(byte)) : String(format: "=%02X", byte)
            if width + token.count > 75 {
                result += "=\n"
                width = 0
            }
            result += token
            width += token.count
        }
        return result
    }

    private static func decodeQuotedPrintable(_ source: [UInt8]) throws -> Data {
        var result = Data()
        var index = 0
        while index < source.count {
            if source[index] != 61 {
                result.append(source[index])
                index += 1
            } else if index + 1 < source.count, source[index + 1] == 10 {
                index += 2
            } else if index + 2 < source.count, source[index + 1] == 13, source[index + 2] == 10 {
                index += 3
            } else if index + 2 < source.count,
                      let byte = UInt8(String(decoding: source[(index + 1)...(index + 2)], as: UTF8.self), radix: 16) {
                result.append(byte)
                index += 3
            } else {
                throw MailStoreError("The signature contains invalid quoted-printable text.")
            }
        }
        return result
    }
}
