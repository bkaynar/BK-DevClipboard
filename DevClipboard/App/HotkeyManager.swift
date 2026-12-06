import AppKit
import Foundation

#if canImport(KeyboardShortcuts)
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    public static let toggleDevClipboard = Self(
        "toggleDevClipboard",
        default: .init(.v, modifiers: [.command, .shift])
    )
}
#else
import Carbon.HIToolbox
#endif

@MainActor
public final class HotkeyManager {
    public static let shared = HotkeyManager()

    #if canImport(KeyboardShortcuts)
    public static let isKeyboardShortcutsLinked = true
    #else
    public static let isKeyboardShortcutsLinked = false
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var toggleHandler: (@MainActor () -> Void)?
    private static let hotKeySignature: OSType = 0x4456_434C // "DVCL"
    private static let hotKeyID: UInt32 = 1
    #endif

    private init() {}

    public static func registerToggleHandler(_ handler: @escaping @MainActor () -> Void) {
        shared.registerToggleHandler(handler)
    }

    public func registerToggleHandler(_ handler: @escaping @MainActor () -> Void) {
        #if canImport(KeyboardShortcuts)
        KeyboardShortcuts.onKeyUp(for: .toggleDevClipboard) {
            Task { @MainActor in
                handler()
            }
        }
        #else
        unregister()
        toggleHandler = handler
        installCarbonHotKey()
        #endif
    }

    public func unregister() {
        #if !canImport(KeyboardShortcuts)
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        toggleHandler = nil
        #endif
    }

    #if !canImport(KeyboardShortcuts)
    private func installCarbonHotKey() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, _ -> OSStatus in
                guard let eventRef else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr else { return err }

                if hotKeyID.id == 1 {
                    Task { @MainActor in
                        HotkeyManager.shared.handleHotKeyTriggered()
                    }
                    return noErr
                }
                return OSStatus(eventNotHandledErr)
            },
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )

        guard status == noErr else { return }

        let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.hotKeyID)
        let modifiers = UInt32(cmdKey | shiftKey)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_V),
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    private func handleHotKeyTriggered() {
        toggleHandler?()
    }
    #endif
}
