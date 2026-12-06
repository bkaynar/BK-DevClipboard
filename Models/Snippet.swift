import Foundation

public struct Snippet: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var command: String
    public var tags: [String]
    public var isPinned: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        command: String,
        tags: [String] = [],
        isPinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.command = command
        self.tags = tags
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public static var defaultSnippets: [Snippet] {
        let now = Date()
        return [
            Snippet(
                title: "Docker System Prune",
                command: "docker system prune -af",
                tags: ["docker", "cleanup"],
                isPinned: true,
                createdAt: now,
                updatedAt: now
            ),
            Snippet(
                title: "Find Process on Port 3000",
                command: "lsof -i :3000",
                tags: ["network", "port", "debug"],
                isPinned: true,
                createdAt: now,
                updatedAt: now
            ),
            Snippet(
                title: "Git Undo Last Commit (Soft)",
                command: "git reset --soft HEAD~1",
                tags: ["git", "undo"],
                isPinned: false,
                createdAt: now,
                updatedAt: now
            ),
            Snippet(
                title: "Git Pretty Log Graph",
                command: "git log --oneline --graph --decorate -n 20",
                tags: ["git", "log"],
                isPinned: false,
                createdAt: now,
                updatedAt: now
            ),
            Snippet(
                title: "Inspect HTTP Response Headers",
                command: "curl -sI https://example.com",
                tags: ["curl", "http", "debug"],
                isPinned: false,
                createdAt: now,
                updatedAt: now
            ),
            Snippet(
                title: "SSH Local Port Forward",
                command: "ssh -L 8080:localhost:80 user@host",
                tags: ["ssh", "tunnel", "network"],
                isPinned: false,
                createdAt: now,
                updatedAt: now
            ),
            Snippet(
                title: "List Global npm Packages",
                command: "npm list -g --depth=0",
                tags: ["npm", "node"],
                isPinned: false,
                createdAt: now,
                updatedAt: now
            )
        ]
    }
}
