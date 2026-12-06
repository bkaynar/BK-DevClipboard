import Foundation

public struct AnalysisResult: Sendable, Hashable {
    public let contentType: ContentType
    public let metadata: ContentMetadata

    public init(contentType: ContentType, metadata: ContentMetadata = ContentMetadata()) {
        self.contentType = contentType
        self.metadata = metadata
    }
}

public struct ContentAnalyzer: Sendable {
    public static let commandPrefixes: [String] = [
        "git ",
        "docker ",
        "ssh ",
        "curl ",
        "npm ",
        "php ",
        "flutter "
    ]

    private static let extendedCommandPrefixes: [String] = [
        "sudo ",
        "kubectl ",
        "brew ",
        "lsof ",
        "yarn ",
        "pnpm ",
        "swift ",
        "cargo ",
        "python3 ",
        "python ",
        "go ",
        "npx ",
        "gh ",
        "aws ",
        "terraform "
    ]

    public init() {}

    public func analyze(_ text: String) -> AnalysisResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return AnalysisResult(contentType: .plainText, metadata: ContentMetadata())
        }

        // 1. JWT
        if let jwtDetails = decodeJWT(trimmed) {
            return AnalysisResult(
                contentType: .jwt,
                metadata: ContentMetadata(jwtDetails: jwtDetails)
            )
        }

        // 2. JSON (object or array)
        if let prettyJSON = prettyPrintJSON(trimmed) {
            let minifiedJSON = minifyJSON(trimmed)
            return AnalysisResult(
                contentType: .json,
                metadata: ContentMetadata(
                    prettyJSON: prettyJSON,
                    minifiedJSON: minifiedJSON
                )
            )
        }

        // 3. URL
        if let host = detectURLHost(trimmed) {
            return AnalysisResult(
                contentType: .url,
                metadata: ContentMetadata(urlHost: host)
            )
        }

        // 4. Command
        if let prefix = detectCommandPrefix(trimmed) {
            return AnalysisResult(
                contentType: .command,
                metadata: ContentMetadata(detectedCommandPrefix: prefix)
            )
        }

        // 5. Base64
        if let decoded = decodeBase64(trimmed) {
            return AnalysisResult(
                contentType: .base64,
                metadata: ContentMetadata(decodedBase64: decoded)
            )
        }

        // 6. Code
        if isLikelyCode(trimmed) {
            return AnalysisResult(contentType: .code, metadata: ContentMetadata())
        }

        // 7. Plain Text
        return AnalysisResult(contentType: .plainText, metadata: ContentMetadata())
    }

    public func prettyPrintJSON(_ text: String) -> String? {
        guard let object = parseJSONObjectOrArray(text) else { return nil }
        return serializeJSON(
            object,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
    }

    public func minifyJSON(_ text: String) -> String? {
        guard let object = parseJSONObjectOrArray(text) else { return nil }
        return serializeJSON(
            object,
            options: [.sortedKeys, .withoutEscapingSlashes]
        )
    }

    public func decodeJWT(_ token: String) -> JWTDetails? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else {
            return nil
        }

        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }

        let headerPart = String(parts[0])
        let payloadPart = String(parts[1])
        let signaturePart = String(parts[2])

        guard !headerPart.isEmpty, !payloadPart.isEmpty, !signaturePart.isEmpty else {
            return nil
        }

        guard isValidBase64URLSegment(signaturePart),
              let headerData = decodeBase64URL(headerPart),
              let payloadData = decodeBase64URL(payloadPart)
        else {
            return nil
        }

        guard let headerObject = (try? JSONSerialization.jsonObject(with: headerData, options: [])) as? [String: Any],
              let payloadObject = (try? JSONSerialization.jsonObject(with: payloadData, options: [])) as? [String: Any],
              let headerJSON = serializeJSON(
                  headerObject,
                  options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
              ),
              let payloadJSON = serializeJSON(
                  payloadObject,
                  options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
              )
        else {
            return nil
        }

        let issuedAt = extractUnixTimestampDate(from: payloadObject["iat"])
        let expiresAt = extractUnixTimestampDate(from: payloadObject["exp"])

        return JWTDetails(
            headerJSON: headerJSON,
            payloadJSON: payloadJSON,
            signature: signaturePart,
            issuedAt: issuedAt,
            expiresAt: expiresAt
        )
    }

    public func decodeBase64(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 16, trimmed.count % 4 == 0 else {
            return nil
        }

        guard isValidBase64String(trimmed) else {
            return nil
        }

        // Reject common hex digest lengths (MD5/SHA1/SHA256) with no Base64 punctuation.
        if (trimmed.count == 32 || trimmed.count == 40 || trimmed.count == 64),
           isPureHex(trimmed) {
            return nil
        }

        guard let data = Data(base64Encoded: trimmed), !data.isEmpty else {
            return nil
        }

        // Ensure canonical padding bits so arbitrary text doesn't falsely decode.
        guard data.base64EncodedString() == trimmed else {
            return nil
        }

        guard let decoded = String(data: data, encoding: .utf8) else {
            return nil
        }

        guard isReadableUTF8(decoded) else {
            return nil
        }

        return decoded
    }

    public func encodeBase64(_ text: String) -> String {
        Data(text.utf8).base64EncodedString()
    }

    // MARK: - Private Helpers

    private func parseJSONObjectOrArray(_ text: String) -> Any? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first, first == "{" || first == "[" else {
            return nil
        }
        guard let data = trimmed.data(using: .utf8) else {
            return nil
        }
        guard let object = try? JSONSerialization.jsonObject(with: data, options: []),
              JSONSerialization.isValidJSONObject(object)
        else {
            return nil
        }
        return object
    }

    private func serializeJSON(_ object: Any, options: JSONSerialization.WritingOptions) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: options)
        else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private func isValidBase64URLSegment(_ segment: String) -> Bool {
        guard !segment.isEmpty else { return false }
        var seenPadding = false
        var paddingCount = 0

        for scalar in segment.unicodeScalars {
            let v = scalar.value
            let isAlphaNum = (v >= 0x41 && v <= 0x5A) // A-Z
                || (v >= 0x61 && v <= 0x7A) // a-z
                || (v >= 0x30 && v <= 0x39) // 0-9
            let isURLSpecial = (v == 0x2D || v == 0x5F) // - or _
            let isPad = (v == 0x3D) // =

            if isPad {
                seenPadding = true
                paddingCount += 1
                if paddingCount > 2 { return false }
            } else if isAlphaNum || isURLSpecial {
                if seenPadding { return false }
            } else {
                return false
            }
        }
        return true
    }

    private func decodeBase64URL(_ segment: String) -> Data? {
        guard isValidBase64URLSegment(segment) else { return nil }

        var base64 = segment
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")

        let remainder = base64.count % 4
        if remainder == 1 {
            return nil
        } else if remainder > 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }

        return Data(base64Encoded: base64)
    }

    private func extractUnixTimestampDate(from value: Any?) -> Date? {
        guard let value else { return nil }

        if let number = value as? NSNumber {
            // Exclude booleans bridged to NSNumber.
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return nil
            }
            return Date(timeIntervalSince1970: number.doubleValue)
        }
        if let doubleValue = value as? Double {
            return Date(timeIntervalSince1970: doubleValue)
        }
        if let intValue = value as? Int {
            return Date(timeIntervalSince1970: TimeInterval(intValue))
        }
        if let int64Value = value as? Int64 {
            return Date(timeIntervalSince1970: TimeInterval(int64Value))
        }
        return nil
    }

    private func isValidBase64String(_ text: String) -> Bool {
        var seenPadding = false
        var paddingCount = 0

        for scalar in text.unicodeScalars {
            let v = scalar.value
            let isAlphaNum = (v >= 0x41 && v <= 0x5A) // A-Z
                || (v >= 0x61 && v <= 0x7A) // a-z
                || (v >= 0x30 && v <= 0x39) // 0-9
            let isSpecial = (v == 0x2B || v == 0x2F) // + or /
            let isPad = (v == 0x3D) // =

            if isPad {
                seenPadding = true
                paddingCount += 1
                if paddingCount > 2 { return false }
            } else if isAlphaNum || isSpecial {
                if seenPadding { return false }
            } else {
                return false
            }
        }
        return true
    }

    private func isPureHex(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            return (v >= 0x30 && v <= 0x39)
                || (v >= 0x41 && v <= 0x46)
                || (v >= 0x61 && v <= 0x66)
        }
    }

    private func isReadableUTF8(_ text: String) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        guard !text.contains("\u{FFFD}") else {
            return false
        }

        var totalScalars = 0
        var standardReadableScalars = 0

        for scalar in text.unicodeScalars {
            totalScalars += 1
            let v = scalar.value

            // Allow standard whitespace controls: tab, LF, CR.
            if v == 0x09 || v == 0x0A || v == 0x0D {
                standardReadableScalars += 1
                continue
            }

            // Reject C0/DEL/C1 control characters.
            if v < 0x20 || (v >= 0x7F && v <= 0x9F) {
                return false
            }

            let category = scalar.properties.generalCategory
            switch category {
            case .control, .unassigned, .privateUse, .surrogate:
                return false
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
                 .decimalNumber, .letterNumber, .otherNumber,
                 .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
                 .initialPunctuation, .finalPunctuation, .otherPunctuation,
                 .mathSymbol, .currencySymbol, .otherSymbol, .spaceSeparator:
                standardReadableScalars += 1
            default:
                break
            }
        }

        guard totalScalars > 0 else { return false }
        let ratio = Double(standardReadableScalars) / Double(totalScalars)
        return ratio >= 0.85
    }

    private func detectURLHost(_ trimmed: String) -> String? {
        guard !trimmed.contains(where: \.isWhitespace) else {
            return nil
        }

        let lower = trimmed.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else {
            return nil
        }

        guard let components = URLComponents(string: trimmed),
              let host = components.host,
              !host.isEmpty
        else {
            return nil
        }

        let lowerHost = host.lowercased()
        let isValidHost = lowerHost == "localhost"
            || host.contains(".")
            || host.contains(":")
        return isValidHost ? host : nil
    }

    private func detectCommandPrefix(_ trimmed: String) -> String? {
        let allPrefixes = Self.commandPrefixes + Self.extendedCommandPrefixes
        for prefix in allPrefixes {
            if trimmed.hasPrefix(prefix) {
                return prefix.trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private func isLikelyCode(_ trimmed: String) -> Bool {
        // Strong single-signal indicators.
        let strongPatterns: [String] = [
            "#!/",
            "<?php",
            "#include ",
            "import Foundation",
            "import SwiftUI",
            "import AppKit",
            "export default ",
            "module.exports",
            "SELECT ",
            "CREATE TABLE ",
            "<!DOCTYPE "
        ]
        for pattern in strongPatterns where trimmed.contains(pattern) {
            return true
        }

        // Declaration regexes for common programming languages.
        let declarationRegexes: [String] = [
            #"(?m)^\s*(public|private|internal|fileprivate|open|static|async|export)?\s*(func|struct|class|enum|protocol|actor|interface|typealias)\s+[A-Za-z_][A-Za-z0-9_]*"#,
            #"(?m)^\s*(async\s+)?def\s+[A-Za-z_][A-Za-z0-9_]*\s*\("#,
            #"(?m)^\s*(export\s+)?(async\s+)?function\s+[A-Za-z_]?[A-Za-z0-9_]*\s*\("#,
            #"(?m)^\s*import\s+([A-Za-z_{][A-Za-z0-9_.,\s{}*]*)"#,
            #"(?m)^\s*(const|let|var)\s+[A-Za-z_][A-Za-z0-9_]*\s*(:[^=]+)?="#,
            #"</[A-Za-z][A-Za-z0-9-]*>"#
        ]
        for pattern in declarationRegexes {
            if trimmed.range(of: pattern, options: .regularExpression) != nil {
                return true
            }
        }

        // Multi-signal syntax scoring.
        var score = 0
        if trimmed.contains("{") && trimmed.contains("}") { score += 1 }
        if trimmed.contains("->") || trimmed.contains("=>") { score += 1 }
        if trimmed.contains("===") || trimmed.contains("!==") { score += 1 }
        if trimmed.contains("// ") || trimmed.contains("/*") { score += 1 }
        if trimmed.contains("&&") || trimmed.contains("||") { score += 1 }
        if trimmed.range(of: #"(?m);\s*$"#, options: .regularExpression) != nil { score += 1 }
        if trimmed.range(of: #"\breturn\s+[^\n;]+"#, options: .regularExpression) != nil { score += 1 }

        return score >= 2
    }
}
