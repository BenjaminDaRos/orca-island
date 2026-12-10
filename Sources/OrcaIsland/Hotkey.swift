import Carbon

/// A system-wide shortcut through Carbon's RegisterEventHotKey: it needs no accessibility permission.
enum Hotkey {
    @MainActor static var action: (() -> Void)?

    @MainActor static func register(keyCode: Int, modifiers: Int, _ action: @escaping () -> Void) {
        Hotkey.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            Task { @MainActor in Hotkey.action?() }
            return noErr
        }, 1, &spec, nil, nil)
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: OSType(0x4F49_534C), id: 1), GetApplicationEventTarget(), 0, &ref)
    }
}
