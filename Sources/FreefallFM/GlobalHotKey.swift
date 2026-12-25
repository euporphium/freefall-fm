import Carbon.HIToolbox

/// One system-wide shortcut. Carbon's hot key API needs no Accessibility permission.
@MainActor
final class GlobalHotKey {
    var action: () -> Void = {}

    /// Tells this app's shortcuts apart: every handler hears every one of them.
    private let id: UInt32
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(id: UInt32) {
        self.id = id
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                var pressed = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
                let pressedID = pressed.id
                let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(context).takeUnretainedValue()
                // Carbon delivers application events on the main thread.
                return MainActor.assumeIsolated {
                    guard pressedID == hotKey.id else { return OSStatus(eventNotHandledErr) }
                    hotKey.action()
                    return noErr
                }
            },
            1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Replaces the current shortcut. Returns false if the system refuses the new one.
    @discardableResult
    func register(_ combo: KeyCombo) -> Bool {
        unregister()
        let hotKeyID = EventHotKeyID(signature: OSType(0x4646_464D), id: id)  // "FFFM"
        let status = RegisterEventHotKey(
            combo.keyCode, combo.modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKey)
        return status == noErr
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }
}
