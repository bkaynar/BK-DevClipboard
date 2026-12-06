import Foundation

public final class StorageService: Sendable {
    public let storageDirectory: URL

    private let ioQueue = DispatchQueue(label: "com.devclipboard.storage")

    private var historyFileURL: URL {
        storageDirectory.appendingPathComponent("history.json", isDirectory: false)
    }

    private var snippetsFileURL: URL {
        storageDirectory.appendingPathComponent("snippets.json", isDirectory: false)
    }

    public init(directory: URL? = nil) {
        if let directory {
            self.storageDirectory = directory
        } else {
            let appSupport = FileManager.default
                .urls(for: .applicationSupportDirectory, in: .userDomainMask)
                .first!
            self.storageDirectory = appSupport.appendingPathComponent("DevClipboard", isDirectory: true)
        }
    }

    public func loadHistory() -> [ClipboardItem] {
        ioQueue.sync {
            let url = historyFileURL
            guard FileManager.default.fileExists(atPath: url.path),
                  let data = try? Data(contentsOf: url)
            else {
                return []
            }
            return (try? makeDecoder().decode([ClipboardItem].self, from: data)) ?? []
        }
    }

    public func saveHistory(_ items: [ClipboardItem], maxItems: Int) {
        ioQueue.sync {
            let limit = max(0, maxItems)
            var nonPinnedCount = 0
            let itemsToPersist = items.filter { item in
                if item.isPinned {
                    return true
                }
                if nonPinnedCount < limit {
                    nonPinnedCount += 1
                    return true
                }
                return false
            }

            ensureStorageDirectoryExists()
            guard let data = try? makeEncoder().encode(itemsToPersist) else {
                return
            }
            try? data.write(to: historyFileURL, options: .atomic)
        }
    }

    public func loadSnippets() -> [Snippet] {
        ioQueue.sync {
            let url = snippetsFileURL
            guard FileManager.default.fileExists(atPath: url.path) else {
                return Snippet.defaultSnippets
            }
            guard let data = try? Data(contentsOf: url),
                  let decoded = try? makeDecoder().decode([Snippet].self, from: data)
            else {
                return Snippet.defaultSnippets
            }
            return decoded
        }
    }

    public func saveSnippets(_ snippets: [Snippet]) {
        ioQueue.sync {
            ensureStorageDirectoryExists()
            guard let data = try? makeEncoder().encode(snippets) else {
                return
            }
            try? data.write(to: snippetsFileURL, options: .atomic)
        }
    }

    public func clearHistory() {
        ioQueue.sync {
            let url = historyFileURL
            if FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    // MARK: - Private Helpers

    private func ensureStorageDirectoryExists() {
        try? FileManager.default.createDirectory(
            at: storageDirectory,
            withIntermediateDirectories: true
        )
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
