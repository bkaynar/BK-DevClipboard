import AppKit
import Foundation

public protocol PasteboardAccessing: AnyObject {
    var changeCount: Int { get }
    @discardableResult
    func clearContents() -> Int
    @discardableResult
    func setString(_ string: String, forType dataType: NSPasteboard.PasteboardType) -> Bool
    func string(forType dataType: NSPasteboard.PasteboardType) -> String?
}

extension NSPasteboard: PasteboardAccessing {}

@MainActor
public final class ClipboardMonitor {
    public var onNewItem: ((ClipboardItem) -> Void)?
    public private(set) var isMonitoring: Bool = false

    private let pasteboard: any PasteboardAccessing
    private let analyzer: ContentAnalyzer
    private let pollInterval: TimeInterval

    private var pollingTask: Task<Void, Never>?
    private var lastChangeCount: Int
    private var ignoredContent: String?

    public init(
        pasteboard: any PasteboardAccessing = NSPasteboard.general,
        analyzer: ContentAnalyzer = ContentAnalyzer(),
        pollInterval: TimeInterval = 0.5
    ) {
        self.pasteboard = pasteboard
        self.analyzer = analyzer
        self.pollInterval = pollInterval
        self.lastChangeCount = pasteboard.changeCount
    }

    public func start() {
        guard !isMonitoring else { return }
        lastChangeCount = pasteboard.changeCount
        isMonitoring = true

        let intervalNanoseconds = UInt64(max(0.05, pollInterval) * 1_000_000_000)
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: intervalNanoseconds)
                guard !Task.isCancelled else { break }
                guard let self else { break }
                self.pollOnce()
            }
        }
    }

    public func stop() {
        pollingTask?.cancel()
        pollingTask = nil
        isMonitoring = false
    }

    public func ignoreNextChange(for content: String) {
        let currentChangeCount = pasteboard.changeCount
        if currentChangeCount != lastChangeCount,
           pasteboard.string(forType: .string) == content {
            lastChangeCount = currentChangeCount
            ignoredContent = nil
        } else {
            ignoredContent = content
        }
    }

    public func pollOnce() {
        let currentChangeCount = pasteboard.changeCount
        guard currentChangeCount != lastChangeCount else {
            return
        }
        lastChangeCount = currentChangeCount

        guard let text = pasteboard.string(forType: .string) else {
            return
        }

        if let ignored = ignoredContent {
            ignoredContent = nil
            if text == ignored {
                return
            }
        }

        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        let result = analyzer.analyze(text)
        let item = ClipboardItem(
            content: text,
            contentType: result.contentType,
            metadata: result.metadata
        )
        onNewItem?(item)
    }
}
