import SwiftUI
import AppKit
#if canImport(DevClipboardCore)
import DevClipboardCore
#endif

@MainActor
struct MainPanelView: View {
    @Bindable var viewModel: ClipboardViewModel

    @FocusState private var isSearchFocused: Bool
    @State private var activePrimaryText: String?
    @State private var isEditingSnippet: Bool = false
    @State private var keyMonitor = LocalKeyMonitor()

    private let panelWidth: CGFloat = 760
    private let panelHeight: CGFloat = 480
    private let leftPaneWidth: CGFloat = 342

    init(viewModel: ClipboardViewModel) {
        self.viewModel = viewModel
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar

            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(height: 1)

            contentBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(height: 1)

            footerBar
        }
        .frame(width: panelWidth, height: panelHeight)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
            if let toast = viewModel.toastMessage, !toast.isEmpty {
                toastPill(message: toast)
                    .padding(.bottom, 38)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .background(
            PanelWindowAccessor { window in
                keyMonitor.hostWindow = window
            }
        )
        .animation(.easeInOut(duration: 0.16), value: viewModel.toastMessage)
        .onAppear {
            focusSearchField()
            installKeyboardMonitor()
        }
        .onDisappear {
            keyMonitor.stop()
        }
        .onChange(of: viewModel.focusSearchTrigger) { _, _ in
            focusSearchField()
        }
        .onChange(of: viewModel.isPanelVisible) { _, visible in
            if visible {
                isEditingSnippet = false
                focusSearchField()
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.secondary)

                TextField(
                    viewModel.selectedTab == .snippets
                        ? "Search snippets by title, command, or tag..."
                        : "Search clipboard history, JSON, JWT claims, Base64...",
                    text: $viewModel.searchText
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13.5, weight: .regular))
                .focused($isSearchFocused)

                if !viewModel.searchText.isEmpty {
                    Button {
                        viewModel.searchText = ""
                        focusSearchField()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear Search")
                }

                ShortcutCapView(label: "Esc")
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)

            HStack(spacing: 6) {
                ForEach(FilterTab.allCases) { tab in
                    FilterPillButton(
                        tab: tab,
                        isSelected: viewModel.selectedTab == tab,
                        count: badgeCount(for: tab)
                    ) {
                        isEditingSnippet = false
                        viewModel.selectedTab = tab
                    }
                }

                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 9)
        }
    }

    // MARK: - Main Split Body

    @ViewBuilder
    private var contentBody: some View {
        if viewModel.selectedTab == .snippets {
            SnippetsView(
                viewModel: viewModel,
                isEditingSnippet: $isEditingSnippet
            )
        } else {
            HStack(spacing: 0) {
                clipboardListPane
                    .frame(width: leftPaneWidth)

                Rectangle()
                    .fill(Color.primary.opacity(0.09))
                    .frame(width: 1)

                DetailPreviewView(
                    viewModel: viewModel,
                    activePrimaryText: $activePrimaryText
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var clipboardListPane: some View {
        Group {
            if viewModel.filteredItems.isEmpty {
                emptyListState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(viewModel.filteredItems.enumerated()), id: \.element.id) { index, item in
                                ItemRowView(
                                    item: item,
                                    isSelected: viewModel.selectedItem?.id == item.id,
                                    shortcutIndex: index < 9 ? index + 1 : nil,
                                    onSelect: {
                                        viewModel.selectedItemID = item.id
                                    },
                                    onCopy: {
                                        viewModel.copyAndDismiss(item.content)
                                    },
                                    onTogglePin: {
                                        viewModel.togglePin(for: item)
                                    },
                                    onSaveAsSnippet: {
                                        viewModel.saveItemAsSnippet(item)
                                    },
                                    onDelete: {
                                        viewModel.deleteItem(item)
                                    }
                                )
                                .id(item.id)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: viewModel.selectedItemID) { _, newID in
                        guard let id = newID else { return }
                        withAnimation(.easeInOut(duration: 0.12)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    private var emptyListState: some View {
        VStack(spacing: 8) {
            Image(systemName: viewModel.searchText.isEmpty ? "clipboard" : "magnifyingglass")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.tertiary)

            Text(emptyStateTitle)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)

            Text(emptyStateSubtitle)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)

            if !viewModel.searchText.isEmpty || viewModel.selectedTab != .all {
                Button("Reset Filter") {
                    viewModel.searchText = ""
                    viewModel.selectedTab = .all
                    focusSearchField()
                }
                .buttonStyle(InspectorSecondaryButtonStyle())
                .padding(.top, 4)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: 12) {
            footerHint(key: "↑↓", label: "Navigate")
            footerHint(key: "↵", label: viewModel.autoPasteOnSelect ? "Paste" : "Copy")
            footerHint(key: "⌘1-9", label: "Quick Copy")
            footerHint(key: "Esc", label: isEditingSnippet ? "Cancel" : "Close")

            Spacer()

            Text(footerCountText)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }

    private func footerHint(key: String, label: String) -> some View {
        HStack(spacing: 4) {
            ShortcutCapView(label: key)
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private func toastPill(message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.green)
            Text(message)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
    }

    // MARK: - Helpers

    private var emptyStateTitle: String {
        if !viewModel.searchText.isEmpty {
            return "No Matches Found"
        }
        if viewModel.selectedTab != .all {
            return "No \(viewModel.selectedTab.rawValue) Items"
        }
        return "Clipboard History is Empty"
    }

    private var emptyStateSubtitle: String {
        if !viewModel.searchText.isEmpty {
            return "Try a different keyword or clear the active filter."
        }
        if viewModel.selectedTab != .all {
            return "Copy a \(viewModel.selectedTab.rawValue) value to see it here."
        }
        return "Copy text, JSON, JWTs, or commands anywhere on your Mac."
    }

    private var footerCountText: String {
        if viewModel.selectedTab == .snippets {
            let count = viewModel.filteredSnippets.count
            return "\(count) \(count == 1 ? "snippet" : "snippets")"
        } else {
            let count = viewModel.filteredItems.count
            return "\(count) \(count == 1 ? "item" : "items")"
        }
    }

    private func badgeCount(for tab: FilterTab) -> Int? {
        switch tab {
        case .all:
            return viewModel.items.isEmpty ? nil : viewModel.items.count
        case .json:
            let count = viewModel.items.filter { $0.contentType == .json }.count
            return count > 0 ? count : nil
        case .jwt:
            let count = viewModel.items.filter { $0.contentType == .jwt }.count
            return count > 0 ? count : nil
        case .base64:
            let count = viewModel.items.filter { $0.contentType == .base64 }.count
            return count > 0 ? count : nil
        case .snippets:
            return viewModel.snippets.isEmpty ? nil : viewModel.snippets.count
        }
    }

    private func focusSearchField() {
        DispatchQueue.main.async {
            isSearchFocused = true
        }
    }

    private func installKeyboardMonitor() {
        keyMonitor.start { [self] event in
            handleKeyDown(event)
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        guard viewModel.isPanelVisible else { return false }

        let userModifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .intersection([.command, .option, .control, .shift])

        // Escape: cancel snippet edit, clear search, or dismiss panel
        if event.keyCode == 53 && userModifiers.isEmpty {
            if isEditingSnippet {
                isEditingSnippet = false
                return true
            }
            if !viewModel.searchText.isEmpty {
                viewModel.searchText = ""
                return true
            }
            viewModel.dismissPanel()
            return true
        }

        // Do not intercept arrow / return / cmd+digit while typing in the snippet editor form
        if isEditingSnippet {
            return false
        }

        // Cmd + 1..9 quick copy
        if userModifiers == .command,
           let chars = event.charactersIgnoringModifiers,
           chars.count == 1,
           let number = Int(chars),
           (1...9).contains(number) {
            viewModel.copyQuickItem(at: number)
            return true
        }

        // Up / Down arrows navigate the active list even while search TextField has focus
        if userModifiers.isEmpty {
            switch event.keyCode {
            case 125: // Down Arrow
                viewModel.selectNext()
                return true
            case 126: // Up Arrow
                viewModel.selectPrevious()
                return true
            case 36, 76: // Return / Numpad Enter
                if viewModel.selectedTab == .snippets {
                    viewModel.copySelectedAndDismiss()
                } else if let text = activePrimaryText, viewModel.selectedItem != nil {
                    viewModel.copyAndDismiss(text)
                } else {
                    viewModel.copySelectedAndDismiss()
                }
                return true
            default:
                break
            }
        }

        return false
    }
}

// MARK: - Filter Pill Button

private struct FilterPillButton: View {
    let tab: FilterTab
    let isSelected: Bool
    let count: Int?
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 10.5, weight: .semibold))

                Text(tab.rawValue)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))

                if let count {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06))
                        )
                }
            }
            .foregroundStyle(isSelected ? .primary : .secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.primary.opacity(0.10)
                            : (isHovered ? Color.primary.opacity(0.05) : Color.clear)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.primary.opacity(0.14) : Color.clear,
                        lineWidth: 0.75
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Local Key Event Monitor & Window Accessor

@MainActor
private final class LocalKeyMonitor {
    weak var hostWindow: NSWindow?
    private var monitor: Any?

    func start(handler: @escaping @MainActor (NSEvent) -> Bool) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let consumed = MainActor.assumeIsolated {
                guard let self else { return false }
                if let hostWindow = self.hostWindow, event.window !== hostWindow {
                    return false
                }
                return handler(event)
            }
            return consumed ? nil : event
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

private struct PanelWindowAccessor: NSViewRepresentable {
    let onWindowResolved: @MainActor (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            onWindowResolved(view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            onWindowResolved(nsView.window)
        }
    }
}
