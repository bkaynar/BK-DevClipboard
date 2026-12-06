import AppKit
import Foundation
import XCTest
@testable import DevClipboardCore

private final class InMemoryPasteboard: PasteboardAccessing {
    private(set) var changeCount: Int = 0
    private var storage: [NSPasteboard.PasteboardType: String] = [:]

    @discardableResult
    func clearContents() -> Int {
        storage.removeAll()
        changeCount += 1
        return changeCount
    }

    @discardableResult
    func setString(_ string: String, forType dataType: NSPasteboard.PasteboardType) -> Bool {
        storage[dataType] = string
        return true
    }

    func string(forType dataType: NSPasteboard.PasteboardType) -> String? {
        storage[dataType]
    }
}

final class DevClipboardTests: XCTestCase {
    private let analyzer = ContentAnalyzer()
    private var tempDirectories: [URL] = []
    private var userDefaultsSuites: [String] = []

    override func tearDown() {
        for directory in tempDirectories {
            try? FileManager.default.removeItem(at: directory)
        }
        tempDirectories.removeAll()

        for suiteName in userDefaultsSuites {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        userDefaultsSuites.removeAll()

        super.tearDown()
    }

    // MARK: - Helpers

    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DevClipboardTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        tempDirectories.append(dir)
        return dir
    }

    private func makeIsolatedPasteboard() -> InMemoryPasteboard {
        InMemoryPasteboard()
    }

    private func makeIsolatedUserDefaults() -> UserDefaults {
        let suiteName = "com.devclipboard.tests.\(UUID().uuidString)"
        userDefaultsSuites.append(suiteName)
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    private func base64URLEncode(_ text: String) -> String {
        Data(text.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func makeJWT(header: String, payload: String, signature: String = "SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c") -> String {
        "\(base64URLEncode(header)).\(base64URLEncode(payload)).\(signature)"
    }

    // MARK: - ContentAnalyzer: JSON

    func testAnalyzeJSONObjectAndTransformations() {
        let raw = #"{"z": 1, "a": {"nested": "https://example.com/api"}, "list": [1, 2]}"#
        let result = analyzer.analyze(raw)

        XCTAssertEqual(result.contentType, .json)
        XCTAssertNotNil(result.metadata.prettyJSON)
        XCTAssertNotNil(result.metadata.minifiedJSON)

        let pretty = analyzer.prettyPrintJSON(raw)
        XCTAssertNotNil(pretty)
        XCTAssertTrue(pretty?.contains("\n") == true)
        XCTAssertTrue(pretty?.contains("https://example.com/api") == true, "Should not escape forward slashes")

        let minified = analyzer.minifyJSON(pretty!)
        XCTAssertEqual(minified, #"{"a":{"nested":"https://example.com/api"},"list":[1,2],"z":1}"#)
    }

    func testAnalyzeJSONArray() {
        let raw = #"[ {"id": 1}, {"id": 2} ]"#
        let result = analyzer.analyze(raw)

        XCTAssertEqual(result.contentType, .json)
        XCTAssertEqual(result.metadata.minifiedJSON, #"[{"id":1},{"id":2}]"#)
    }

    func testInvalidJSONReturnsNilForTransforms() {
        XCTAssertNil(analyzer.prettyPrintJSON("{invalid json"))
        XCTAssertNil(analyzer.minifyJSON("[1, 2,"))
        XCTAssertNil(analyzer.prettyPrintJSON(#""just a string""#))
    }

    // MARK: - ContentAnalyzer: JWT

    func testAnalyzeValidNonExpiredJWT() {
        let iat = Int(Date().timeIntervalSince1970) - 300
        let exp = Int(Date().timeIntervalSince1970) + 3600
        let token = makeJWT(
            header: #"{"alg":"HS256","typ":"JWT"}"#,
            payload: #"{"sub":"dev_123","role":"admin","iat":\#(iat),"exp":\#(exp)}"#
        )

        let result = analyzer.analyze(token)
        XCTAssertEqual(result.contentType, .jwt)

        guard let details = result.metadata.jwtDetails else {
            return XCTFail("Expected JWTDetails metadata")
        }

        XCTAssertTrue(details.headerJSON.contains(#""alg" : "HS256""#))
        XCTAssertTrue(details.payloadJSON.contains(#""sub" : "dev_123""#))
        XCTAssertEqual(details.signature, "SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c")
        XCTAssertTrue(details.hasExpiration)
        XCTAssertFalse(details.isExpired)
        XCTAssertEqual(details.issuedAt?.timeIntervalSince1970 ?? 0, TimeInterval(iat), accuracy: 0.5)
        XCTAssertEqual(details.expiresAt?.timeIntervalSince1970 ?? 0, TimeInterval(exp), accuracy: 0.5)
    }

    func testAnalyzeExpiredJWTWithDoubleTimestamps() {
        let iat = 1700000000.5
        let exp = 1700003600.25
        let token = makeJWT(
            header: #"{"alg":"RS256","typ":"JWT"}"#,
            payload: #"{"sub":"expired_user","iat":\#(iat),"exp":\#(exp)}"#
        )

        let details = analyzer.decodeJWT(token)
        XCTAssertNotNil(details)
        XCTAssertTrue(details?.hasExpiration == true)
        XCTAssertTrue(details?.isExpired == true)
        XCTAssertEqual(details?.issuedAt?.timeIntervalSince1970 ?? 0, iat, accuracy: 0.01)
        XCTAssertEqual(details?.expiresAt?.timeIntervalSince1970 ?? 0, exp, accuracy: 0.01)
    }

    func testAnalyzeJWTWithoutExpiration() {
        let token = makeJWT(
            header: #"{"alg":"HS256"}"#,
            payload: #"{"sub":"service-account","exp":false}"#
        )

        let details = analyzer.decodeJWT(token)
        XCTAssertNotNil(details)
        XCTAssertFalse(details?.hasExpiration ?? true)
        XCTAssertFalse(details?.isExpired ?? true)
        XCTAssertNil(details?.expiresAt)
    }

    func testAnalyzeJWTWithBase64URLSpecialChars() {
        // Values containing characters whose Base64 encoding uses '+' or '/' (mapped to '-' and '_' in Base64URL).
        let payload = #"{"sub":"user>>??//++","scope":"read:all","iat":1700000000}"#
        let encodedPayload = base64URLEncode(payload)
        XCTAssertTrue(encodedPayload.contains("-") || encodedPayload.contains("_"))

        let token = makeJWT(header: #"{"alg":"HS256","typ":"JWT"}"#, payload: payload)
        let result = analyzer.analyze(token)
        XCTAssertEqual(result.contentType, .jwt)
        XCTAssertTrue(result.metadata.jwtDetails?.payloadJSON.contains("user>>??//++") == true)
    }

    func testRejectsMalformedJWT() {
        XCTAssertNil(analyzer.decodeJWT("only.two"))
        XCTAssertNil(analyzer.decodeJWT("a.b.c.d"))
        XCTAssertNil(analyzer.decodeJWT("not_json.also_not_json.sig"))
        XCTAssertNil(analyzer.decodeJWT("\(base64URLEncode("{}")).\(base64URLEncode("{}"))."))
        XCTAssertNil(analyzer.decodeJWT("eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.bad sig!"))
    }

    // MARK: - ContentAnalyzer: Base64

    func testAnalyzeBase64DecodeAndEncode() {
        let original = "Hello DevClipboard!"
        let encoded = analyzer.encodeBase64(original)
        XCTAssertGreaterThanOrEqual(encoded.count, 16)

        let result = analyzer.analyze(encoded)
        XCTAssertEqual(result.contentType, .base64)
        XCTAssertEqual(result.metadata.decodedBase64, original)
        XCTAssertEqual(analyzer.decodeBase64(encoded), original)

        // Exact minimum length of 16 characters ("Hello World!" -> "SGVsbG8gV29ybGQh").
        let exactMin = analyzer.encodeBase64("Hello World!")
        XCTAssertEqual(exactMin.count, 16)
        XCTAssertEqual(analyzer.analyze(exactMin).contentType, .base64)
        XCTAssertEqual(analyzer.decodeBase64(exactMin), "Hello World!")
    }

    func testBase64RejectsShortInvalidHexAndBinary() {
        // Too short (< 16 chars)
        let shortEncoded = analyzer.encodeBase64("Hello") // "SGVsbG8=" (8 chars)
        XCTAssertNil(analyzer.decodeBase64(shortEncoded))

        // Invalid length / charset / misplaced padding
        XCTAssertNil(analyzer.decodeBase64("NotValidBase64String!@#"))
        XCTAssertNil(analyzer.decodeBase64("SGVsbG8gV29ybGQ")) // length 15
        XCTAssertNil(analyzer.decodeBase64("SGVs=G8gV29ybGQh"))

        // Plain English 16-char word should not be falsely classified as Base64
        XCTAssertNil(analyzer.decodeBase64("internationalize"))

        // Pure hex digests (32-char MD5 / 40-char SHA1 / 64-char SHA256)
        let md5Hex = "d41d8cd98f00b204e9800998ecf8427e"
        let sha1Hex = "da39a3ee5e6b4b0d3255bfef95601890afd80709"
        let sha256Hex = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        XCTAssertNil(analyzer.decodeBase64(md5Hex))
        XCTAssertNil(analyzer.decodeBase64(sha1Hex))
        XCTAssertNil(analyzer.decodeBase64(sha256Hex))

        // Binary data with control bytes
        let binaryBase64 = Data([0x00, 0x01, 0x02, 0xFF, 0xFE, 0x00, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C]).base64EncodedString()
        XCTAssertNil(analyzer.decodeBase64(binaryBase64))
    }

    // MARK: - ContentAnalyzer: Terminal Commands, URLs, Code, Plain Text

    func testAnalyzeRequiredCommandPrefixes() {
        let samples: [(String, String)] = [
            ("git status --short", "git"),
            ("docker system prune -af", "docker"),
            ("ssh -i ~/.ssh/id_ed25519 user@prod.example.com", "ssh"),
            ("curl -sI https://api.github.com", "curl"),
            ("npm run build -- --watch", "npm"),
            ("php artisan migrate:fresh --seed", "php"),
            ("flutter build macos --release", "flutter"),
            ("lsof -i :3000", "lsof"),
        ]

        for (command, expectedPrefix) in samples {
            let result = analyzer.analyze(command)
            XCTAssertEqual(result.contentType, .command, "Failed for command: \(command)")
            XCTAssertEqual(result.metadata.detectedCommandPrefix, expectedPrefix)
        }

        // Capitalized prose starting with a tool name should not be falsely flagged as a CLI command.
        XCTAssertEqual(analyzer.analyze("Git is a distributed version control system.").contentType, .plainText)
        XCTAssertEqual(analyzer.analyze("Docker containers package applications.").contentType, .plainText)
    }

    func testAnalyzeURLDetection() {
        let httpsResult = analyzer.analyze("https://github.com/sindresorhus/KeyboardShortcuts")
        XCTAssertEqual(httpsResult.contentType, .url)
        XCTAssertEqual(httpsResult.metadata.urlHost, "github.com")

        let localhostResult = analyzer.analyze("http://localhost:3000/api/v1/health")
        XCTAssertEqual(localhostResult.contentType, .url)
        XCTAssertEqual(localhostResult.metadata.urlHost, "localhost")

        // Sentence containing a URL or malformed host should not be classified as a pure URL.
        let sentence = analyzer.analyze("Check out https://apple.com for details")
        XCTAssertNotEqual(sentence.contentType, .url)
        XCTAssertNotEqual(analyzer.analyze("https://").contentType, .url)
        XCTAssertNotEqual(analyzer.analyze("http://notahost").contentType, .url)
    }

    func testAnalyzeCodeAndPlainTextFallback() {
        let swiftCode = """
        struct User: Codable {
            let id: UUID
            func greet() -> String { return "Hi" }
        }
        """
        XCTAssertEqual(analyzer.analyze(swiftCode).contentType, .code)

        let pythonCode = """
        def fetch_user(user_id):
            return {"id": user_id}
        """
        XCTAssertEqual(analyzer.analyze(pythonCode).contentType, .code)

        let sqlQuery = "SELECT id, email FROM users WHERE active = true;"
        XCTAssertEqual(analyzer.analyze(sqlQuery).contentType, .code)

        let plainText = "Remember to review the release notes before Friday's deployment."
        XCTAssertEqual(analyzer.analyze(plainText).contentType, .plainText)

        let whitespaceOnly = "   \n\t  "
        XCTAssertEqual(analyzer.analyze(whitespaceOnly).contentType, .plainText)
    }

    func testContentTypeAndFilterTabMetadata() {
        for type in ContentType.allCases {
            XCTAssertFalse(type.displayName.isEmpty)
            XCTAssertFalse(type.symbolName.isEmpty)
            XCTAssertEqual(type.id, type.rawValue)
        }
        for tab in FilterTab.allCases {
            XCTAssertFalse(tab.symbolName.isEmpty)
            XCTAssertEqual(tab.id, tab.rawValue)
        }
        XCTAssertEqual(FilterTab.allCases, [.all, .json, .jwt, .base64, .snippets])
    }

    func testClipboardItemPreviewTextAndCharacterCount() {
        let raw = "   line one \n\t  line   two  "
        let item = ClipboardItem(content: raw, contentType: .plainText)
        XCTAssertEqual(item.previewText, "line one line two")
        XCTAssertEqual(item.characterCount, raw.count)

        let longText = String(repeating: "a", count: 250)
        let longItem = ClipboardItem(content: longText, contentType: .plainText)
        XCTAssertTrue(longItem.previewText.hasSuffix("…"))
        XCTAssertEqual(longItem.previewText.count, 201)
    }

    // MARK: - StorageService

    func testStorageServiceHistoryRoundTripMaxItemsAndClear() throws {
        let dir = try makeTempDirectory()
        let storage = StorageService(directory: dir)

        XCTAssertEqual(storage.loadHistory(), [])

        let pinned = ClipboardItem(content: "pinned-secret", contentType: .plainText, isPinned: true)
        let first = ClipboardItem(content: "item-1", contentType: .plainText, isPinned: false)
        let second = ClipboardItem(content: "item-2", contentType: .plainText, isPinned: false)
        let third = ClipboardItem(content: "item-3", contentType: .plainText, isPinned: false)
        let pinnedTail = ClipboardItem(content: "pinned-tail", contentType: .plainText, isPinned: true)

        storage.saveHistory([pinned, first, second, third, pinnedTail], maxItems: 2)

        let loaded = storage.loadHistory()
        XCTAssertEqual(loaded.count, 4, "All pinned items plus maxItems(2) unpinned items should be persisted")
        XCTAssertEqual(loaded.map(\.content), ["pinned-secret", "item-1", "item-2", "pinned-tail"])

        storage.clearHistory()
        XCTAssertEqual(storage.loadHistory(), [])
    }

    func testStorageServiceSnippetsDefaultFallbackAndPersistence() throws {
        let dir = try makeTempDirectory()
        let storage = StorageService(directory: dir)

        let defaults = storage.loadSnippets()
        XCTAssertFalse(defaults.isEmpty)
        XCTAssertTrue(defaults.contains { $0.command == "docker system prune -af" })
        XCTAssertTrue(defaults.contains { $0.command == "lsof -i :3000" })

        let custom = [
            Snippet(title: "Tail Logs", command: "docker compose logs -f", tags: ["docker", "logs"], isPinned: true)
        ]
        storage.saveSnippets(custom)

        let reloaded = storage.loadSnippets()
        XCTAssertEqual(reloaded.count, 1)
        XCTAssertEqual(reloaded.first?.title, "Tail Logs")
        XCTAssertEqual(reloaded.first?.command, "docker compose logs -f")
        XCTAssertEqual(reloaded.first?.tags, ["docker", "logs"])
    }

    func testStorageServiceHandlesCorruptFilesGracefully() throws {
        let dir = try makeTempDirectory()
        let storage = StorageService(directory: dir)

        try Data("not valid json".utf8).write(to: dir.appendingPathComponent("history.json"))
        try Data("not valid json".utf8).write(to: dir.appendingPathComponent("snippets.json"))

        XCTAssertEqual(storage.loadHistory(), [])
        XCTAssertFalse(storage.loadSnippets().isEmpty, "Corrupt snippets file should fall back to default snippets")
    }

    // MARK: - ClipboardMonitor

    @MainActor
    func testClipboardMonitorPollsChangesIgnoresWhitespaceAndIgnoreNextChange() {
        let pasteboard = makeIsolatedPasteboard()
        let monitor = ClipboardMonitor(pasteboard: pasteboard, analyzer: analyzer, pollInterval: 0.5)

        var received: [ClipboardItem] = []
        monitor.onNewItem = { item in
            received.append(item)
        }

        // No change yet -> pollOnce does nothing.
        monitor.pollOnce()
        XCTAssertTrue(received.isEmpty)

        // Whitespace-only strings are ignored.
        pasteboard.clearContents()
        pasteboard.setString("   \n\t  ", forType: .string)
        monitor.pollOnce()
        XCTAssertTrue(received.isEmpty)

        // Empty string is ignored.
        pasteboard.clearContents()
        pasteboard.setString("", forType: .string)
        monitor.pollOnce()
        XCTAssertTrue(received.isEmpty)

        // Real JSON payload is detected and analyzed.
        pasteboard.clearContents()
        pasteboard.setString(#"{"ok":true}"#, forType: .string)
        monitor.pollOnce()
        XCTAssertEqual(received.count, 1)
        XCTAssertEqual(received.first?.contentType, .json)

        // Repeated poll without pasteboard change does not re-emit.
        monitor.pollOnce()
        XCTAssertEqual(received.count, 1)

        // ignoreNextChange called BEFORE writing skips self-triggered echo.
        let echoed = "git status"
        monitor.ignoreNextChange(for: echoed)
        pasteboard.clearContents()
        pasteboard.setString(echoed, forType: .string)
        monitor.pollOnce()
        XCTAssertEqual(received.count, 1)

        // ignoreNextChange called AFTER writing also skips echo.
        let echoedAfter = "docker ps"
        pasteboard.clearContents()
        pasteboard.setString(echoedAfter, forType: .string)
        monitor.ignoreNextChange(for: echoedAfter)
        monitor.pollOnce()
        XCTAssertEqual(received.count, 1)

        // Subsequent unrelated clipboard write is captured normally.
        pasteboard.clearContents()
        pasteboard.setString("npm test", forType: .string)
        monitor.pollOnce()
        XCTAssertEqual(received.count, 2)
        XCTAssertEqual(received.last?.content, "npm test")
        XCTAssertEqual(received.last?.contentType, .command)
    }

    @MainActor
    func testClipboardMonitorStartAndStopLifecycle() {
        let pasteboard = makeIsolatedPasteboard()
        let monitor = ClipboardMonitor(pasteboard: pasteboard, analyzer: analyzer, pollInterval: 0.5)

        XCTAssertFalse(monitor.isMonitoring)
        monitor.start()
        XCTAssertTrue(monitor.isMonitoring)
        monitor.start() // idempotent
        XCTAssertTrue(monitor.isMonitoring)
        monitor.stop()
        XCTAssertFalse(monitor.isMonitoring)
    }

    // MARK: - ClipboardViewModel

    @MainActor
    private func makeViewModel() throws -> (ClipboardViewModel, InMemoryPasteboard, StorageService) {
        let dir = try makeTempDirectory()
        let storage = StorageService(directory: dir)
        let pasteboard = makeIsolatedPasteboard()
        let monitor = ClipboardMonitor(pasteboard: pasteboard, analyzer: analyzer, pollInterval: 0.5)
        let pasteService = PasteService(pasteboard: pasteboard)
        let defaults = makeIsolatedUserDefaults()
        let vm = ClipboardViewModel(
            storage: storage,
            monitor: monitor,
            pasteService: pasteService,
            analyzer: analyzer,
            userDefaults: defaults
        )
        return (vm, pasteboard, storage)
    }

    @MainActor
    func testViewModelDeduplicationAndWhitespaceFiltering() throws {
        let (vm, _, _) = try makeViewModel()

        // Ignores empty / whitespace.
        vm.addOrPromoteItem(ClipboardItem(content: "   \n ", contentType: .plainText))
        XCTAssertTrue(vm.items.isEmpty)

        let olderDate = Date().addingTimeInterval(-120)
        let first = ClipboardItem(
            content: "git pull --rebase",
            contentType: .command,
            timestamp: olderDate,
            isPinned: true
        )
        let second = ClipboardItem(
            content: #"{"env":"staging"}"#,
            contentType: .json,
            timestamp: Date().addingTimeInterval(-60),
            isPinned: false
        )

        vm.addOrPromoteItem(first)
        vm.addOrPromoteItem(second)
        XCTAssertEqual(vm.items.count, 2)
        XCTAssertEqual(vm.items.first?.content, #"{"env":"staging"}"#)

        // Re-adding duplicate content promotes to top, keeps ID and pin state, no duplicate entry.
        let duplicate = ClipboardItem(content: "git pull --rebase", contentType: .command, isPinned: false)
        vm.addOrPromoteItem(duplicate)

        XCTAssertEqual(vm.items.count, 2)
        XCTAssertEqual(vm.items.first?.content, "git pull --rebase")
        XCTAssertEqual(vm.items.first?.id, first.id)
        XCTAssertTrue(vm.items.first?.isPinned == true)
        XCTAssertGreaterThan(vm.items.first?.timestamp ?? .distantPast, olderDate)
    }

    @MainActor
    func testViewModelTabFilteringAndSearchFiltering() throws {
        let (vm, _, _) = try makeViewModel()

        let jsonStr = #"{"service":"payments","ok":true}"#
        let jsonRes = analyzer.analyze(jsonStr)
        vm.addOrPromoteItem(ClipboardItem(content: jsonStr, contentType: jsonRes.contentType, timestamp: Date().addingTimeInterval(-30), metadata: jsonRes.metadata))

        let jwtStr = makeJWT(header: #"{"alg":"HS256"}"#, payload: #"{"sub":"alice_jwt_claim"}"#)
        let jwtRes = analyzer.analyze(jwtStr)
        vm.addOrPromoteItem(ClipboardItem(content: jwtStr, contentType: jwtRes.contentType, timestamp: Date().addingTimeInterval(-20), metadata: jwtRes.metadata))

        let b64Str = analyzer.encodeBase64("secret_decoded_token_value")
        let b64Res = analyzer.analyze(b64Str)
        vm.addOrPromoteItem(ClipboardItem(content: b64Str, contentType: b64Res.contentType, timestamp: Date().addingTimeInterval(-10), metadata: b64Res.metadata))

        vm.selectedTab = .all
        XCTAssertEqual(vm.filteredItems.count, 3)

        vm.selectedTab = .json
        XCTAssertEqual(vm.filteredItems.count, 1)
        XCTAssertEqual(vm.filteredItems.first?.contentType, .json)

        vm.selectedTab = .jwt
        XCTAssertEqual(vm.filteredItems.count, 1)
        XCTAssertEqual(vm.filteredItems.first?.contentType, .jwt)

        vm.selectedTab = .base64
        XCTAssertEqual(vm.filteredItems.count, 1)
        XCTAssertEqual(vm.filteredItems.first?.contentType, .base64)

        vm.selectedTab = .snippets
        XCTAssertTrue(vm.filteredItems.isEmpty)
        XCTAssertFalse(vm.filteredSnippets.isEmpty)

        // Search matches decoded Base64 text and decoded JWT payload.
        vm.selectedTab = .all
        vm.searchText = "secret_decoded_token"
        XCTAssertEqual(vm.filteredItems.count, 1)
        XCTAssertEqual(vm.filteredItems.first?.contentType, .base64)

        vm.searchText = "alice_jwt_claim"
        XCTAssertEqual(vm.filteredItems.count, 1)
        XCTAssertEqual(vm.filteredItems.first?.contentType, .jwt)

        vm.searchText = "PAYMENTS"
        XCTAssertEqual(vm.filteredItems.count, 1)
        XCTAssertEqual(vm.filteredItems.first?.contentType, .json)
    }

    @MainActor
    func testViewModelKeyboardNavigationAndQuickCopy() throws {
        let (vm, pasteboard, _) = try makeViewModel()

        var didDismissCount = 0
        vm.onDismissPanel = { didDismissCount += 1 }

        let now = Date()
        let item1 = ClipboardItem(content: "oldest-item", contentType: .plainText, timestamp: now.addingTimeInterval(-30))
        let item2 = ClipboardItem(content: "middle-item", contentType: .plainText, timestamp: now.addingTimeInterval(-20))
        let item3 = ClipboardItem(content: "newest-item", contentType: .plainText, timestamp: now.addingTimeInterval(-10))

        vm.addOrPromoteItem(item1)
        vm.addOrPromoteItem(item2)
        vm.addOrPromoteItem(item3)

        vm.onPanelOpened()
        XCTAssertTrue(vm.isPanelVisible)
        XCTAssertEqual(vm.selectedItem?.content, "newest-item")

        vm.selectNext()
        XCTAssertEqual(vm.selectedItem?.content, "middle-item")

        vm.selectNext()
        XCTAssertEqual(vm.selectedItem?.content, "oldest-item")

        // Clamps at bottom.
        vm.selectNext()
        XCTAssertEqual(vm.selectedItem?.content, "oldest-item")

        vm.selectPrevious()
        XCTAssertEqual(vm.selectedItem?.content, "middle-item")

        vm.selectPrevious()
        XCTAssertEqual(vm.selectedItem?.content, "newest-item")

        // Clamps at top.
        vm.selectPrevious()
        XCTAssertEqual(vm.selectedItem?.content, "newest-item")

        // Quick copy 2nd item (1-based index 2 = "middle-item").
        vm.copyQuickItem(at: 2)
        XCTAssertEqual(pasteboard.string(forType: .string), "middle-item")
        XCTAssertFalse(vm.isPanelVisible)
        XCTAssertEqual(didDismissCount, 1)

        // Out-of-bounds quick copy index does nothing.
        vm.copyQuickItem(at: 9)
        XCTAssertEqual(didDismissCount, 1)
    }

    @MainActor
    func testViewModelSnippetsCRUDSearchNavigationAndSaveItemAsSnippet() throws {
        let (vm, pasteboard, storage) = try makeViewModel()
        vm.selectedTab = .snippets

        let initialCount = vm.snippets.count
        vm.addSnippet(
            title: "Restart Postgres",
            command: "brew services restart postgresql@16",
            tags: ["postgres", "db", "DB"],
            isPinned: true
        )

        XCTAssertEqual(vm.snippets.count, initialCount + 1)
        guard var created = vm.snippets.first(where: { $0.title == "Restart Postgres" }) else {
            return XCTFail("Expected newly added snippet")
        }
        XCTAssertEqual(created.tags, ["postgres", "db"], "Duplicate tags should be deduplicated case-insensitively")

        // Search by tag and title.
        vm.searchText = "postgres"
        XCTAssertEqual(vm.filteredSnippets.count, 1)
        XCTAssertEqual(vm.filteredSnippets.first?.id, created.id)

        vm.searchText = "Restart"
        XCTAssertEqual(vm.filteredSnippets.count, 1)

        // Quick copy snippet.
        vm.copyQuickItem(at: 1)
        XCTAssertEqual(pasteboard.string(forType: .string), "brew services restart postgresql@16")

        // Update snippet.
        vm.searchText = ""
        created.title = "Restart Local Postgres"
        created.tags = ["postgres", "local"]
        vm.updateSnippet(created)
        XCTAssertEqual(vm.snippets.first(where: { $0.id == created.id })?.title, "Restart Local Postgres")

        // Toggle pin.
        vm.toggleSnippetPin(created)
        XCTAssertEqual(vm.snippets.first(where: { $0.id == created.id })?.isPinned, false)

        // Snippet navigation.
        vm.selectedSnippetID = vm.filteredSnippets.first?.id
        if vm.filteredSnippets.count >= 2 {
            vm.selectNext()
            XCTAssertEqual(vm.selectedSnippetID, vm.filteredSnippets[1].id)
            vm.selectPrevious()
            XCTAssertEqual(vm.selectedSnippetID, vm.filteredSnippets[0].id)
        }

        // Delete snippet.
        vm.deleteSnippet(created)
        XCTAssertNil(vm.snippets.first(where: { $0.id == created.id }))

        // Save clipboard item as snippet.
        let cmdItem = ClipboardItem(content: "kubectl get pods -A", contentType: .command)
        vm.saveItemAsSnippet(cmdItem, title: "List K8s Pods", tags: ["k8s", "pods"])
        XCTAssertTrue(vm.snippets.contains { $0.title == "List K8s Pods" && $0.command == "kubectl get pods -A" })

        // Verify persisted to storage.
        let reloaded = storage.loadSnippets()
        XCTAssertTrue(reloaded.contains { $0.title == "List K8s Pods" })
    }

    @MainActor
    func testViewModelMaxHistoryItemsClampingAndTransformations() throws {
        let (vm, _, _) = try makeViewModel()

        vm.maxHistoryItems = 3
        XCTAssertEqual(vm.maxHistoryItems, ClipboardViewModel.minHistoryLimit)

        vm.maxHistoryItems = 5000
        XCTAssertEqual(vm.maxHistoryItems, ClipboardViewModel.maxHistoryLimit)

        let jsonItem = ClipboardItem(content: #"{"b":2,"a":1}"#, contentType: .json)
        XCTAssertEqual(vm.minifiedJSON(for: jsonItem), #"{"a":1,"b":2}"#)
        XCTAssertNotNil(vm.prettyJSON(for: jsonItem))

        let encoded = vm.encodedBase64(for: "DevClipboard Base64 Test")
        let b64Item = ClipboardItem(content: encoded, contentType: .base64)
        XCTAssertEqual(vm.decodedBase64(for: b64Item), "DevClipboard Base64 Test")
    }

    @MainActor
    func testViewModelPinSortingDeleteClearAndCopySelected() throws {
        let (vm, pasteboard, storage) = try makeViewModel()

        let older = ClipboardItem(content: "older-cmd", contentType: .command, timestamp: Date().addingTimeInterval(-60))
        let newer = ClipboardItem(content: "newer-text", contentType: .plainText, timestamp: Date())
        vm.addOrPromoteItem(older)
        vm.addOrPromoteItem(newer)

        XCTAssertEqual(vm.filteredItems.map(\.content), ["newer-text", "older-cmd"])

        // Pinning the older item moves it to the top of filteredItems.
        vm.togglePin(for: older)
        XCTAssertEqual(vm.filteredItems.map(\.content), ["older-cmd", "newer-text"])

        // copySelectedAndDismiss copies the currently selected item and dismisses.
        vm.selectedItemID = older.id
        var dismissed = false
        vm.onDismissPanel = { dismissed = true }
        vm.copySelectedAndDismiss()
        XCTAssertEqual(pasteboard.string(forType: .string), "older-cmd")
        XCTAssertTrue(dismissed)

        // Deleting selected item updates selection and persists.
        vm.deleteItem(older)
        XCTAssertEqual(vm.items.count, 1)
        XCTAssertEqual(vm.selectedItem?.id, newer.id)
        XCTAssertEqual(storage.loadHistory().count, 1)

        // Default title fallback on saveItemAsSnippet and ignoring whitespace-only snippet commands.
        let beforeSnippetCount = vm.snippets.count
        vm.addSnippet(title: "Empty Command", command: "   \n ", tags: [])
        XCTAssertEqual(vm.snippets.count, beforeSnippetCount)

        vm.saveItemAsSnippet(newer)
        XCTAssertEqual(vm.snippets.count, beforeSnippetCount + 1)
        XCTAssertEqual(vm.snippets.first?.title, "newer-text")

        // Clearing history wipes items and disk storage without touching snippets.
        let snippetsBeforeClear = vm.snippets.count
        vm.clearHistory()
        XCTAssertTrue(vm.items.isEmpty)
        XCTAssertTrue(storage.loadHistory().isEmpty)
        XCTAssertEqual(vm.snippets.count, snippetsBeforeClear)
    }

    @MainActor
    func testViewModelMonitorEndToEndCaptureAndEchoSuppression() throws {
        let dir = try makeTempDirectory()
        let storage = StorageService(directory: dir)
        let pasteboard = makeIsolatedPasteboard()
        let monitor = ClipboardMonitor(pasteboard: pasteboard, analyzer: analyzer, pollInterval: 0.5)
        let pasteService = PasteService(pasteboard: pasteboard)
        let defaults = makeIsolatedUserDefaults()
        let vm = ClipboardViewModel(
            storage: storage,
            monitor: monitor,
            pasteService: pasteService,
            analyzer: analyzer,
            userDefaults: defaults
        )

        // External clipboard write is captured via monitor -> ViewModel.
        pasteboard.clearContents()
        pasteboard.setString("git diff --staged", forType: .string)
        monitor.pollOnce()
        XCTAssertEqual(vm.items.count, 1)
        XCTAssertEqual(vm.items.first?.contentType, .command)

        // Copying from within DevClipboard writes to pasteboard and suppresses echo on next poll.
        vm.copySelectedAndDismiss()
        XCTAssertEqual(pasteboard.string(forType: .string), "git diff --staged")
        monitor.pollOnce()
        XCTAssertEqual(vm.items.count, 1)
    }
}
