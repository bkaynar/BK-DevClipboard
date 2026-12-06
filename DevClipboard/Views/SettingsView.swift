import SwiftUI
import AppKit
#if canImport(DevClipboardCore)
import DevClipboardCore
#endif
#if canImport(KeyboardShortcuts)
import KeyboardShortcuts
#endif

@MainActor
struct SettingsView: View {
    @Bindable var viewModel: ClipboardViewModel

    @State private var isAccessibilityGranted: Bool = PasteService.isAccessibilityGranted
    @State private var showClearHistoryConfirmation: Bool = false

    private let historyLimitOptions: [Int] = [25, 50, 100, 250, 500]

    init(viewModel: ClipboardViewModel) {
        self.viewModel = viewModel
    }

    var body: some View {
        Form {
            generalSection
            permissionsSection
            storageSection
        }
        .formStyle(.grouped)
        .frame(minWidth: 440, maxWidth: 440, minHeight: 340)
        .onAppear {
            refreshAccessibilityStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshAccessibilityStatus()
        }
        .alert("Clear Clipboard History?", isPresented: $showClearHistoryConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Clear History", role: .destructive) {
                viewModel.clearHistory()
            }
        } message: {
            Text("This removes all clipboard history items stored on disk. Saved snippets will not be affected.")
        }
    }

    // MARK: - General

    private var generalSection: some View {
        Section("General") {
            #if canImport(KeyboardShortcuts)
            KeyboardShortcuts.Recorder("Toggle DevClipboard:", name: .toggleDevClipboard)
            #else
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("Toggle DevClipboard") {
                    ShortcutCapView(label: "⌘⇧V")
                }
                Text("Link the KeyboardShortcuts Swift package to customize the global hotkey.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            #endif

            Picker("Max History Items", selection: $viewModel.maxHistoryItems) {
                ForEach(resolvedHistoryOptions, id: \.self) { count in
                    Text("\(count) items").tag(count)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Toggle("Auto-Paste on Select", isOn: $viewModel.autoPasteOnSelect)
                Text("Automatically simulates ⌘V into the previously focused app after selecting an item.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Permissions

    private var permissionsSection: some View {
        Section("Permissions") {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Accessibility Access")
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Required to simulate ⌘V auto-paste into other apps.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                accessibilityStatusBadge
            }

            HStack {
                Button("Grant Accessibility Access") {
                    PasteService.requestAccessibilityPermission()
                    refreshAccessibilityStatus()
                }
                .disabled(isAccessibilityGranted)

                Spacer()

                Button {
                    refreshAccessibilityStatus()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var accessibilityStatusBadge: some View {
        HStack(spacing: 4.5) {
            Circle()
                .fill(isAccessibilityGranted ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
            Text(isAccessibilityGranted ? "Granted" : "Not Granted")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isAccessibilityGranted ? Color.green : Color.orange)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            Capsule(style: .continuous)
                .fill((isAccessibilityGranted ? Color.green : Color.orange).opacity(0.12))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder((isAccessibilityGranted ? Color.green : Color.orange).opacity(0.24), lineWidth: 0.75)
        )
    }

    // MARK: - Storage

    private var storageSection: some View {
        Section("Storage") {
            LabeledContent("Location") {
                HStack(spacing: 6) {
                    Text("~/Library/Application Support/DevClipboard")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Button {
                        revealStorageFolder()
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 11.5))
                    }
                    .buttonStyle(.borderless)
                    .help("Reveal in Finder")
                }
            }

            LabeledContent("Stored Items") {
                Text("\(viewModel.items.count) items · \(viewModel.snippets.count) snippets")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Clear Clipboard History", role: .destructive) {
                    showClearHistoryConfirmation = true
                }
                .disabled(viewModel.items.isEmpty)
            }
        }
    }

    // MARK: - Helpers

    private var resolvedHistoryOptions: [Int] {
        if historyLimitOptions.contains(viewModel.maxHistoryItems) {
            return historyLimitOptions
        }
        return (historyLimitOptions + [viewModel.maxHistoryItems]).sorted()
    }

    private func refreshAccessibilityStatus() {
        isAccessibilityGranted = PasteService.isAccessibilityGranted
    }

    private func revealStorageFolder() {
        let dir = viewModel.storageDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([dir])
    }
}
