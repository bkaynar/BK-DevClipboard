import AppKit
import SwiftUI
#if canImport(DevClipboardCore)
import DevClipboardCore
#endif

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let viewModel: ClipboardViewModel
    let panelManager: FloatingPanelManager

    override init() {
        let viewModel = ClipboardViewModel()
        self.viewModel = viewModel
        self.panelManager = FloatingPanelManager(viewModel: viewModel)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        viewModel.startMonitoring()
        HotkeyManager.registerToggleHandler { [weak self] in
            self?.panelManager.toggle()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        viewModel.stopMonitoring()
        HotkeyManager.shared.unregister()
    }
}

@main
struct DevClipboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("DevClipboard", systemImage: "clipboard") {
            MenuBarContentView(
                viewModel: appDelegate.viewModel,
                onTogglePanel: {
                    appDelegate.panelManager.toggle()
                }
            )
        }

        Settings {
            SettingsView(viewModel: appDelegate.viewModel)
        }
    }
}

private struct MenuBarContentView: View {
    let viewModel: ClipboardViewModel
    let onTogglePanel: () -> Void

    @Environment(\.openSettings) private var openSettings

    private var recentItems: [ClipboardItem] {
        Array(viewModel.items.prefix(5))
    }

    var body: some View {
        Button("Open DevClipboard") {
            onTogglePanel()
        }
        .keyboardShortcut("v", modifiers: [.command, .shift])

        Divider()

        Section("Recent") {
            if recentItems.isEmpty {
                Text("No clipboard history yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(recentItems) { item in
                    Button {
                        viewModel.copyAndDismiss(item.content, label: "Copied")
                    } label: {
                        Text(menuTitle(for: item))
                    }
                }
            }
        }

        Divider()

        Button("Settings...") {
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        }
        .keyboardShortcut(",", modifiers: .command)

        Divider()

        Button("Quit DevClipboard") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }

    private func menuTitle(for item: ClipboardItem) -> String {
        let preview = item.previewText
        let truncated = preview.count > 44 ? String(preview.prefix(44)) + "…" : preview
        return "[\(item.contentType.displayName)] \(truncated)"
    }
}
