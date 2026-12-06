import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation

@MainActor
public final class PasteService {
    private let pasteboard: any PasteboardAccessing

    public init(pasteboard: any PasteboardAccessing = NSPasteboard.general) {
        self.pasteboard = pasteboard
    }

    public func copyToClipboard(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    public func copyAndPaste(_ text: String, autoPaste: Bool) {
        copyToClipboard(text)

        guard autoPaste, Self.isAccessibilityGranted else {
            return
        }

        Task { @MainActor in
            // Short delay so the floating panel dismisses and focus returns to the previous app.
            try? await Task.sleep(nanoseconds: 80_000_000)
            Self.simulateCommandV()
        }
    }

    public static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    public static func requestAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    // MARK: - Private Helpers

    private static func simulateCommandV() {
        let vKeyCode = CGKeyCode(kVK_ANSI_V)
        guard let source = CGEventSource(stateID: .combinedSessionState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
