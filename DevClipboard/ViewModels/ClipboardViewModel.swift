import Foundation
import Observation

@MainActor
@Observable
public final class ClipboardViewModel {
    private enum Keys {
        static let maxHistoryItems = "DevClipboard.maxHistoryItems"
        static let autoPasteOnSelect = "DevClipboard.autoPasteOnSelect"
    }

    public static let minHistoryLimit = 10
    public static let maxHistoryLimit = 1000
    public static let defaultHistoryLimit = 100

    public var items: [ClipboardItem] = []
    public var snippets: [Snippet] = []
    public var searchText: String = ""
    public var selectedTab: FilterTab = .all
    public var selectedItemID: UUID?
    public var selectedSnippetID: UUID?

    public var maxHistoryItems: Int {
        didSet {
            let clamped = Self.clampHistoryLimit(maxHistoryItems)
            if maxHistoryItems != clamped {
                maxHistoryItems = clamped
                return
            }
            guard !isInitializing else { return }
            userDefaults.set(clamped, forKey: Keys.maxHistoryItems)
            trimItemsToLimit()
            storage.saveHistory(items, maxItems: clamped)
        }
    }

    public var autoPasteOnSelect: Bool {
        didSet {
            guard !isInitializing else { return }
            userDefaults.set(autoPasteOnSelect, forKey: Keys.autoPasteOnSelect)
        }
    }

    public var isPanelVisible: Bool = false
    public var focusSearchTrigger: UUID = UUID()
    public var toastMessage: String?
    public var onDismissPanel: (() -> Void)?

    @ObservationIgnored private let storage: StorageService
    @ObservationIgnored private let monitor: ClipboardMonitor
    @ObservationIgnored private let pasteService: PasteService
    @ObservationIgnored private let analyzer: ContentAnalyzer
    @ObservationIgnored private let userDefaults: UserDefaults
    @ObservationIgnored private var isInitializing: Bool = true
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    public var storageDirectory: URL {
        storage.storageDirectory
    }

    public init(
        storage: StorageService = StorageService(),
        monitor: ClipboardMonitor? = nil,
        pasteService: PasteService? = nil,
        analyzer: ContentAnalyzer = ContentAnalyzer(),
        userDefaults: UserDefaults = .standard
    ) {
        self.storage = storage
        self.monitor = monitor ?? ClipboardMonitor(analyzer: analyzer)
        self.pasteService = pasteService ?? PasteService()
        self.analyzer = analyzer
        self.userDefaults = userDefaults

        if userDefaults.object(forKey: Keys.maxHistoryItems) != nil {
            self.maxHistoryItems = Self.clampHistoryLimit(userDefaults.integer(forKey: Keys.maxHistoryItems))
        } else {
            self.maxHistoryItems = Self.defaultHistoryLimit
        }

        if userDefaults.object(forKey: Keys.autoPasteOnSelect) != nil {
            self.autoPasteOnSelect = userDefaults.bool(forKey: Keys.autoPasteOnSelect)
        } else {
            self.autoPasteOnSelect = false
        }

        self.items = storage.loadHistory().sorted { $0.timestamp > $1.timestamp }
        self.snippets = storage.loadSnippets()

        self.selectedItemID = self.filteredItems.first?.id
        self.selectedSnippetID = self.filteredSnippets.first?.id

        self.isInitializing = false

        self.monitor.onNewItem = { [weak self] item in
            self?.addOrPromoteItem(item)
        }
    }

    // MARK: - Computed Properties

    public var filteredItems: [ClipboardItem] {
        let tabFiltered: [ClipboardItem]
        switch selectedTab {
        case .all:
            tabFiltered = items
        case .json:
            tabFiltered = items.filter { $0.contentType == .json }
        case .jwt:
            tabFiltered = items.filter { $0.contentType == .jwt }
        case .base64:
            tabFiltered = items.filter { $0.contentType == .base64 }
        case .snippets:
            return []
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched: [ClipboardItem]
        if query.isEmpty {
            searched = tabFiltered
        } else {
            searched = tabFiltered.filter { item in
                item.content.localizedCaseInsensitiveContains(query)
                    || item.contentType.displayName.localizedCaseInsensitiveContains(query)
                    || (item.metadata.decodedBase64?.localizedCaseInsensitiveContains(query) ?? false)
                    || (item.metadata.jwtDetails?.payloadJSON.localizedCaseInsensitiveContains(query) ?? false)
                    || (item.metadata.jwtDetails?.headerJSON.localizedCaseInsensitiveContains(query) ?? false)
                    || (item.metadata.urlHost?.localizedCaseInsensitiveContains(query) ?? false)
                    || (item.metadata.detectedCommandPrefix?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }

        return searched.enumerated().sorted { lhs, rhs in
            if lhs.element.isPinned != rhs.element.isPinned {
                return lhs.element.isPinned
            }
            if lhs.element.timestamp != rhs.element.timestamp {
                return lhs.element.timestamp > rhs.element.timestamp
            }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    public var filteredSnippets: [Snippet] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched: [Snippet]
        if query.isEmpty {
            searched = snippets
        } else {
            searched = snippets.filter { snippet in
                snippet.title.localizedCaseInsensitiveContains(query)
                    || snippet.command.localizedCaseInsensitiveContains(query)
                    || snippet.tags.contains { $0.localizedCaseInsensitiveContains(query) }
            }
        }

        return searched.enumerated().sorted { lhs, rhs in
            if lhs.element.isPinned != rhs.element.isPinned {
                return lhs.element.isPinned
            }
            if lhs.element.updatedAt != rhs.element.updatedAt {
                return lhs.element.updatedAt > rhs.element.updatedAt
            }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    public var selectedItem: ClipboardItem? {
        let current = filteredItems
        if let id = selectedItemID, let match = current.first(where: { $0.id == id }) {
            return match
        }
        return current.first
    }

    public var selectedSnippet: Snippet? {
        let current = filteredSnippets
        if let id = selectedSnippetID, let match = current.first(where: { $0.id == id }) {
            return match
        }
        return current.first
    }

    // MARK: - Monitoring & Panel Lifecycle

    public func startMonitoring() {
        monitor.start()
    }

    public func stopMonitoring() {
        monitor.stop()
    }

    public func onPanelOpened() {
        isPanelVisible = true
        searchText = ""
        focusSearchTrigger = UUID()
        selectedItemID = filteredItems.first?.id
        selectedSnippetID = filteredSnippets.first?.id
    }

    public func dismissPanel() {
        isPanelVisible = false
        onDismissPanel?()
    }

    // MARK: - Clipboard History Management

    public func addOrPromoteItem(_ item: ClipboardItem) {
        guard !item.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        if let existingIndex = items.firstIndex(where: { $0.content == item.content }) {
            let existing = items.remove(at: existingIndex)
            let promoted = ClipboardItem(
                id: existing.id,
                content: existing.content,
                contentType: item.contentType,
                timestamp: Date(),
                isPinned: existing.isPinned,
                metadata: item.metadata
            )
            items.insert(promoted, at: 0)
        } else {
            items.insert(item, at: 0)
        }

        trimItemsToLimit()
        storage.saveHistory(items, maxItems: maxHistoryItems)

        if selectedItemID == nil {
            selectedItemID = filteredItems.first?.id
        }
    }

    public func copyAndDismiss(_ text: String, label: String? = nil) {
        guard !text.isEmpty else { return }
        monitor.ignoreNextChange(for: text)
        if let label {
            showToast(label)
        }
        dismissPanel()
        pasteService.copyAndPaste(text, autoPaste: autoPasteOnSelect)
    }

    public func copySelectedAndDismiss() {
        if selectedTab == .snippets {
            guard let snippet = selectedSnippet else { return }
            copyAndDismiss(snippet.command, label: "Copied snippet")
        } else {
            guard let item = selectedItem else { return }
            copyAndDismiss(item.content, label: "Copied")
        }
    }

    public func copyQuickItem(at oneBasedIndex: Int) {
        guard (1...9).contains(oneBasedIndex) else { return }
        let index = oneBasedIndex - 1

        if selectedTab == .snippets {
            let current = filteredSnippets
            guard current.indices.contains(index) else { return }
            copyAndDismiss(current[index].command, label: "Copied snippet")
        } else {
            let current = filteredItems
            guard current.indices.contains(index) else { return }
            copyAndDismiss(current[index].content, label: "Copied")
        }
    }

    public func togglePin(for item: ClipboardItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isPinned.toggle()
        storage.saveHistory(items, maxItems: maxHistoryItems)
    }

    public func deleteItem(_ item: ClipboardItem) {
        let wasSelected = selectedItem?.id == item.id
        items.removeAll { $0.id == item.id }
        storage.saveHistory(items, maxItems: maxHistoryItems)
        if wasSelected {
            selectedItemID = filteredItems.first?.id
        }
    }

    public func clearHistory() {
        items.removeAll()
        selectedItemID = nil
        storage.clearHistory()
        showToast("History cleared")
    }

    public func saveItemAsSnippet(_ item: ClipboardItem, title: String? = nil, tags: [String] = []) {
        let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let resolvedTitle: String
        if !trimmedTitle.isEmpty {
            resolvedTitle = trimmedTitle
        } else {
            let preview = item.previewText.trimmingCharacters(in: .whitespacesAndNewlines)
            resolvedTitle = preview.isEmpty ? "\(item.contentType.displayName) Snippet" : String(preview.prefix(48))
        }

        addSnippet(title: resolvedTitle, command: item.content, tags: tags, isPinned: true)
        showToast("Saved as Snippet")
    }

    // MARK: - Developer Transformations

    public func prettyJSON(for item: ClipboardItem) -> String? {
        item.metadata.prettyJSON ?? analyzer.prettyPrintJSON(item.content)
    }

    public func minifiedJSON(for item: ClipboardItem) -> String? {
        item.metadata.minifiedJSON ?? analyzer.minifyJSON(item.content)
    }

    public func encodedBase64(for text: String) -> String {
        analyzer.encodeBase64(text)
    }

    public func decodedBase64(for item: ClipboardItem) -> String? {
        item.metadata.decodedBase64 ?? analyzer.decodeBase64(item.content)
    }

    // MARK: - Keyboard Navigation

    public func selectNext() {
        if selectedTab == .snippets {
            let current = filteredSnippets
            guard !current.isEmpty else {
                selectedSnippetID = nil
                return
            }
            let currentIndex = current.firstIndex { $0.id == selectedSnippetID } ?? 0
            let nextIndex = min(currentIndex + 1, current.count - 1)
            selectedSnippetID = current[nextIndex].id
        } else {
            let current = filteredItems
            guard !current.isEmpty else {
                selectedItemID = nil
                return
            }
            let currentIndex = current.firstIndex { $0.id == selectedItemID } ?? 0
            let nextIndex = min(currentIndex + 1, current.count - 1)
            selectedItemID = current[nextIndex].id
        }
    }

    public func selectPrevious() {
        if selectedTab == .snippets {
            let current = filteredSnippets
            guard !current.isEmpty else {
                selectedSnippetID = nil
                return
            }
            let currentIndex = current.firstIndex { $0.id == selectedSnippetID } ?? 0
            let previousIndex = max(currentIndex - 1, 0)
            selectedSnippetID = current[previousIndex].id
        } else {
            let current = filteredItems
            guard !current.isEmpty else {
                selectedItemID = nil
                return
            }
            let currentIndex = current.firstIndex { $0.id == selectedItemID } ?? 0
            let previousIndex = max(currentIndex - 1, 0)
            selectedItemID = current[previousIndex].id
        }
    }

    // MARK: - Snippets CRUD

    public func addSnippet(title: String, command: String, tags: [String], isPinned: Bool = true) {
        let trimmedCommand = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCommand.isEmpty else { return }

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = trimmedTitle.isEmpty ? String(trimmedCommand.prefix(48)) : trimmedTitle
        let cleanedTags = Self.cleanTags(tags)

        let snippet = Snippet(
            title: resolvedTitle,
            command: trimmedCommand,
            tags: cleanedTags,
            isPinned: isPinned
        )

        snippets.insert(snippet, at: 0)
        selectedSnippetID = snippet.id
        storage.saveSnippets(snippets)
    }

    public func updateSnippet(_ snippet: Snippet) {
        guard let index = snippets.firstIndex(where: { $0.id == snippet.id }) else { return }
        var updated = snippet
        updated.title = snippet.title.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.command = snippet.command.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.tags = Self.cleanTags(snippet.tags)
        updated.updatedAt = Date()
        snippets[index] = updated
        storage.saveSnippets(snippets)
    }

    public func deleteSnippet(_ snippet: Snippet) {
        let wasSelected = selectedSnippet?.id == snippet.id
        snippets.removeAll { $0.id == snippet.id }
        storage.saveSnippets(snippets)
        if wasSelected {
            selectedSnippetID = filteredSnippets.first?.id
        }
    }

    public func toggleSnippetPin(_ snippet: Snippet) {
        guard let index = snippets.firstIndex(where: { $0.id == snippet.id }) else { return }
        snippets[index].isPinned.toggle()
        snippets[index].updatedAt = Date()
        storage.saveSnippets(snippets)
    }

    // MARK: - Helpers

    public func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    private func trimItemsToLimit() {
        var unpinnedCount = 0
        items = items.filter { item in
            if item.isPinned {
                return true
            }
            unpinnedCount += 1
            return unpinnedCount <= maxHistoryItems
        }
    }

    private static func clampHistoryLimit(_ value: Int) -> Int {
        min(max(value, minHistoryLimit), maxHistoryLimit)
    }

    private static func cleanTags(_ tags: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for rawTag in tags {
            let tag = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty else { continue }
            let key = tag.lowercased()
            if seen.insert(key).inserted {
                result.append(tag)
            }
        }
        return result
    }
}
