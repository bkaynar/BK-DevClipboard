import Foundation

public struct JWTDetails: Codable, Hashable, Sendable {
    public let headerJSON: String
    public let payloadJSON: String
    public let signature: String
    public let issuedAt: Date?
    public let expiresAt: Date?

    public init(
        headerJSON: String,
        payloadJSON: String,
        signature: String,
        issuedAt: Date? = nil,
        expiresAt: Date? = nil
    ) {
        self.headerJSON = headerJSON
        self.payloadJSON = payloadJSON
        self.signature = signature
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
    }

    public var isExpired: Bool {
        expiresAt.map { $0 < Date() } ?? false
    }

    public var hasExpiration: Bool {
        expiresAt != nil
    }
}

public struct ContentMetadata: Codable, Hashable, Sendable {
    public var prettyJSON: String?
    public var minifiedJSON: String?
    public var jwtDetails: JWTDetails?
    public var decodedBase64: String?
    public var detectedCommandPrefix: String?
    public var urlHost: String?

    public init(
        prettyJSON: String? = nil,
        minifiedJSON: String? = nil,
        jwtDetails: JWTDetails? = nil,
        decodedBase64: String? = nil,
        detectedCommandPrefix: String? = nil,
        urlHost: String? = nil
    ) {
        self.prettyJSON = prettyJSON
        self.minifiedJSON = minifiedJSON
        self.jwtDetails = jwtDetails
        self.decodedBase64 = decodedBase64
        self.detectedCommandPrefix = detectedCommandPrefix
        self.urlHost = urlHost
    }
}

public struct ClipboardItem: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let content: String
    public let contentType: ContentType
    public var timestamp: Date
    public var isPinned: Bool
    public var metadata: ContentMetadata

    public init(
        id: UUID = UUID(),
        content: String,
        contentType: ContentType,
        timestamp: Date = Date(),
        isPinned: Bool = false,
        metadata: ContentMetadata = ContentMetadata()
    ) {
        self.id = id
        self.content = content
        self.contentType = contentType
        self.timestamp = timestamp
        self.isPinned = isPinned
        self.metadata = metadata
    }

    public var previewText: String {
        let maxLength = 200
        var result = ""
        result.reserveCapacity(min(content.count, maxLength + 1))

        var pendingSpace = false
        var hasWrittenNonWhitespace = false
        var truncated = false
        var count = 0

        for character in content {
            let isWhitespace = character.unicodeScalars.allSatisfy {
                CharacterSet.whitespacesAndNewlines.contains($0)
            }
            if isWhitespace {
                if hasWrittenNonWhitespace {
                    pendingSpace = true
                }
                continue
            }

            if pendingSpace {
                if count >= maxLength {
                    truncated = true
                    break
                }
                result.append(" ")
                count += 1
                pendingSpace = false
            }

            if count >= maxLength {
                truncated = true
                break
            }

            result.append(character)
            count += 1
            hasWrittenNonWhitespace = true
        }

        if truncated {
            return result + "…"
        }
        return result
    }

    public var characterCount: Int {
        content.count
    }
}
