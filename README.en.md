# DevClipboard

> [Türkçe Dokümantasyon](README.md) · [Latest Release (v1.0.0)](https://github.com/bkaynar/BK-DevClipboard/releases/latest)

A native macOS 14+ developer-focused clipboard manager and terminal snippet vault built with SwiftUI, AppKit (`NSPanel`), and Observation.

## Highlights

- **Menu Bar Agent (`LSUIElement`)**: Runs silently in the macOS menu bar with no Dock icon.
- **Spotlight-Style Floating Panel (`760 × 480`)**: Non-activating `NSPanel` with `.ultraThinMaterial` vibrancy that floats above active spaces and full-screen apps without stealing permanent focus.
- **Developer Content Detection & Inspection**:
  - **JSON**: Live validation, pretty-print formatting, and minification.
  - **JWT**: Automatic 3-part Base64URL header/payload decoding with `iat`/`exp` timestamp inspection and **Valid / Expired** badge.
  - **Base64**: Automatic detection, UTF-8 decoding, and one-click Base64 encoding.
  - **Commands, URLs, Code, Plain Text**: Monospaced previews (`SF Mono`) and quick actions.
- **Terminal Snippets Vault**: Save, tag, pin, search, edit, and copy/paste frequent commands (`docker system prune -af`, `lsof -i :3000`, etc.).
- **Keyboard-First Workflow**: Instant search focus, arrow navigation, `Return` copy/paste, `⌘1`–`⌘9` quick copy, and `Esc` dismiss.
- **Local Persistence**: Stores history and snippets as JSON under `~/Library/Application Support/DevClipboard/`.

---

## Architecture

```text
DevClipboard/
├── App/
│   ├── DevClipboardApp.swift        # @main SwiftUI MenuBarExtra + Settings scene + AppDelegate
│   ├── FloatingPanelManager.swift   # Custom non-activating NSPanel + active-screen positioning
│   └── HotkeyManager.swift          # KeyboardShortcuts integration + Carbon fallback (⌘⇧V)
├── Models/
│   ├── ContentType.swift            # ContentType & FilterTab enums
│   ├── ClipboardItem.swift          # ClipboardItem, ContentMetadata, JWTDetails
│   └── Snippet.swift                # Snippet model & default CLI snippets
├── Services/
│   ├── ContentAnalyzer.swift        # JWT, JSON, Base64, Command, URL & Code analyzer/transforms
│   ├── ClipboardMonitor.swift       # 0.5s NSPasteboard changeCount monitor
│   ├── StorageService.swift         # Atomic JSON persistence in Application Support
│   └── PasteService.swift           # Pasteboard write + optional Accessibility Cmd+V auto-paste
├── ViewModels/
│   └── ClipboardViewModel.swift     # @MainActor @Observable state, filtering, dedup, CRUD
├── Views/
│   ├── MainPanelView.swift          # 760x480 split-view floating window + keyboard navigation
│   ├── ItemRowView.swift            # High-contrast history list row with type badges & ⌘1-9 hints
│   ├── DetailPreviewView.swift      # Live monospace inspector & contextual developer actions
│   ├── SnippetsView.swift           # Split-view snippet vault & inline editor
│   └── SettingsView.swift           # Hotkey recorder, history limit, auto-paste & permissions
├── Resources/
│   ├── Info.plist                   # LSUIElement=true, macOS 14.0+ metadata
│   └── DevClipboard.entitlements    # App Sandbox disabled for global Cmd+V auto-paste
├── Tests/
│   └── DevClipboardTests/           # Unit tests for analyzer, storage, monitor & ViewModel
└── Package.swift
```

---

## Building & Running

### 1. Swift Package Manager (macOS 14.0+, Swift 5.9+)

With network access (links `sindresorhus/KeyboardShortcuts` automatically):

```bash
swift build
swift test
swift run DevClipboard
```

Or build, bundle, sign, and install directly into `/Applications/DevClipboard.app`:

```bash
./install.sh
```

For offline or air-gapped environments (uses the built-in Carbon `RegisterEventHotKey` fallback for `⌘⇧V`):

```bash
DEVCLIPBOARD_OFFLINE=1 swift build
DEVCLIPBOARD_OFFLINE=1 swift test
```

### 2. Xcode macOS App Project Setup

To bundle DevClipboard as a signed `.app` with `Info.plist`, entitlements, and customizable hotkeys:

1. Create a new **macOS → App** project in Xcode (`SwiftUI` interface, **macOS 14.0** minimum deployment target).
2. Add the folders `App/`, `Models/`, `Services/`, `ViewModels/`, and `Views/` to your app target.
3. **Add `KeyboardShortcuts` Swift Package**:
   - In Xcode, open **File → Add Package Dependencies...**
   - Enter URL: `https://github.com/sindresorhus/KeyboardShortcuts`
   - Select **Up to Next Major Version** from `2.0.0` and link `KeyboardShortcuts` to the `DevClipboard` app target.
   - `HotkeyManager.swift` and `SettingsView.swift` automatically detect `KeyboardShortcuts` via `#if canImport(KeyboardShortcuts)` and enable the customizable `KeyboardShortcuts.Recorder` in Settings (default shortcut: `⌘⇧V`).
4. **Configure `Info.plist`**:
   - Point your target's **Info.plist File** build setting to `Resources/Info.plist` (or add the key manually):
     - `Application is agent (UIElement)` (`LSUIElement`) = `YES` (`<true/>`)
     - `Minimum system version` (`LSMinimumSystemVersion`) = `14.0`
5. **Configure Entitlements & Disable App Sandbox**:
   - Point **Code Signing Entitlements** to `Resources/DevClipboard.entitlements` (or remove the **App Sandbox** capability in **Signing & Capabilities**).
   - Ensure `com.apple.security.app-sandbox` is `false`.
   - **Why?** Optional **Auto-Paste on Select** posts a synthetic `⌘V` `CGEvent` to the previously active application after dismissing the floating panel. macOS blocks synthetic keyboard events inside an App Sandbox and requires Accessibility permission.

### 3. Granting Accessibility Permission (Optional Auto-Paste)

Auto-Paste is **disabled by default** (selecting an item copies it to the clipboard and closes the panel). To enable direct pasting into the active editor or terminal:

1. Open **DevClipboard → Settings...** (`⌘,`).
2. Enable **Auto-Paste on Select**.
3. Click **Grant Accessibility Access** (or open **System Settings → Privacy & Security → Accessibility** and enable **DevClipboard**).

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘⇧V` | Toggle DevClipboard floating panel globally (customizable in Settings) |
| `↑` / `↓` | Navigate clipboard history or snippets while keeping search focused |
| `Return` | Copy (and optionally auto-paste) the selected item and close |
| `⌘1` – `⌘9` | Quick-copy item 1 through 9 from the active list and close |
| `Esc` | Clear active search query or dismiss the floating panel |
| `⌘,` | Open Settings (from the menu bar menu) |
| `⌘Q` | Quit DevClipboard (from the menu bar menu) |
