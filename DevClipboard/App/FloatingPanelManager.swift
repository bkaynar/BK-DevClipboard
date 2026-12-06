import AppKit
import SwiftUI
#if canImport(DevClipboardCore)
import DevClipboardCore
#endif

public final class FloatingClipboardPanel: NSPanel {
    public var onCancel: (() -> Void)?

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isFloatingPanel = true
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        animationBehavior = .utilityWindow
        isReleasedWhenClosed = false

        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
    }

    public override var canBecomeKey: Bool {
        true
    }

    public override var canBecomeMain: Bool {
        false
    }

    public override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

@MainActor
public final class FloatingPanelManager: NSObject, NSWindowDelegate {
    public static let panelSize = NSSize(width: 760, height: 480)

    private let viewModel: ClipboardViewModel
    private var panel: FloatingClipboardPanel?
    private var outsideClickMonitor: Any?

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public init(viewModel: ClipboardViewModel) {
        self.viewModel = viewModel
        super.init()
        self.viewModel.onDismissPanel = { [weak self] in
            self?.hide()
        }
    }

    public func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    public func show() {
        let panel = ensurePanel()
        positionOnActiveScreen(panel)

        viewModel.onPanelOpened()
        panel.orderFrontRegardless()
        panel.makeKey()
        installOutsideClickMonitor()
    }

    public func hide() {
        removeOutsideClickMonitor()
        if let panel, panel.isVisible {
            panel.orderOut(nil)
        }
        if viewModel.isPanelVisible {
            viewModel.isPanelVisible = false
        }
    }

    // MARK: - NSWindowDelegate

    public func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    // MARK: - Private

    private func ensurePanel() -> FloatingClipboardPanel {
        if let existing = panel {
            return existing
        }

        let initialFrame = NSRect(origin: .zero, size: Self.panelSize)
        let newPanel = FloatingClipboardPanel(contentRect: initialFrame)
        newPanel.delegate = self
        newPanel.onCancel = { [weak self] in
            self?.hide()
        }

        let rootView = MainPanelView(viewModel: viewModel)
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.view.wantsLayer = true
        hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor
        hostingController.view.frame = initialFrame

        newPanel.contentViewController = hostingController
        newPanel.setContentSize(Self.panelSize)

        self.panel = newPanel
        return newPanel
    }

    private func positionOnActiveScreen(_ panel: NSPanel) {
        let mouseLocation = NSEvent.mouseLocation
        let activeScreen = NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen = activeScreen else {
            panel.center()
            return
        }

        let visibleFrame = screen.visibleFrame
        let size = Self.panelSize
        let originX = visibleFrame.midX - (size.width / 2)
        // Position slightly above exact vertical center for a crisp Spotlight-like feel.
        let preferredY = visibleFrame.midY - (size.height / 2) + (visibleFrame.height * 0.06)
        let clampedY = min(
            max(preferredY, visibleFrame.minY + 16),
            visibleFrame.maxY - size.height - 16
        )

        panel.setFrame(NSRect(x: round(originX), y: round(clampedY), width: size.width, height: size.height), display: true)
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                let clickLocation = NSEvent.mouseLocation
                if !panel.frame.contains(clickLocation) {
                    self.hide()
                }
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }
}
