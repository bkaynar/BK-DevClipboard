import Foundation

public enum ContentType: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case json
    case jwt
    case base64
    case command
    case url
    case code
    case plainText

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .json:
            return "JSON"
        case .jwt:
            return "JWT"
        case .base64:
            return "Base64"
        case .command:
            return "Command"
        case .url:
            return "URL"
        case .code:
            return "Code"
        case .plainText:
            return "Text"
        }
    }

    public var symbolName: String {
        switch self {
        case .json:
            return "curlybraces"
        case .jwt:
            return "key.fill"
        case .base64:
            return "lock.doc"
        case .command:
            return "terminal"
        case .url:
            return "link"
        case .code:
            return "chevron.left.forwardslash.chevron.right"
        case .plainText:
            return "doc.plaintext"
        }
    }
}

public enum FilterTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all = "All"
    case json = "JSON"
    case jwt = "JWT"
    case base64 = "Base64"
    case snippets = "Snippets"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .all:
            return "tray.full"
        case .json:
            return "curlybraces"
        case .jwt:
            return "key.fill"
        case .base64:
            return "lock.doc"
        case .snippets:
            return "terminal"
        }
    }
}
