import Carbon.HIToolbox

/// Global hotkey via Carbon (works while other apps are focused, no extra permission, sandbox not required).
final class HotKeyManager {
    static let shared = HotKeyManager()
    var onTrigger: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerInstalled = false

    func register(_ s: AppSettings) {
        register(keyCode: UInt32(s.hotKeyCode), modifiers: UInt32(s.hotKeyModifiers))
    }

    func register(keyCode: UInt32, modifiers: UInt32) {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref); hotKeyRef = nil }
        installHandlerIfNeeded()
        let id = EventHotKeyID(signature: OSType(0x4D535031), id: 1) // 'MSP1'
        RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKeyManager.shared.onTrigger?() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
