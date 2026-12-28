import AppKit
import Carbon.HIToolbox

enum HotkeyAction: UInt32, CaseIterable, Codable {
    case region = 1, window, fullScreen, gif

    var mode: CaptureMode {
        switch self {
        case .region: .region
        case .window: .window
        case .fullScreen: .fullScreen
        case .gif: .gif
        }
    }

    var title: String { mode.rawValue }

    var defaultShortcut: Shortcut {
        let key: (Int, String) = switch self {
        case .region: (kVK_ANSI_4, "4")
        case .window: (kVK_ANSI_5, "5")
        case .fullScreen: (kVK_ANSI_3, "3")
        case .gif: (kVK_ANSI_6, "6")
        }
        return Shortcut(code: UInt32(key.0), modifiers: UInt32(controlKey | optionKey | cmdKey), key: key.1)
    }
}

struct Shortcut: Codable, Equatable {
    let code: UInt32
    let modifiers: UInt32
    let key: String

    var display: String {
        var text = ""
        if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }
        return text + key.uppercased()
    }

    func matches(_ other: Shortcut) -> Bool {
        code == other.code && modifiers == other.modifiers
    }

    static func recorded(_ event: NSEvent) -> Shortcut? {
        let flags = event.modifierFlags
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        guard modifiers != 0, let key = event.characters(byApplyingModifiers: []),
              key.count == 1, key.first?.isLetter == true || key.first?.isNumber == true else { return nil }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        return Shortcut(code: UInt32(event.keyCode), modifiers: modifiers, key: key)
    }
}

@MainActor
final class HotkeyManager: ObservableObject {
    private let settings: SettingsStore
    private var handler: EventHandlerRef?
    private var registrations: [HotkeyAction: EventHotKeyRef] = [:]
    private var monitor: Any?
    @Published private(set) var recording: HotkeyAction?
    @Published private(set) var errors: [HotkeyAction: String] = [:]
    var onCapture: ((CaptureMode) -> Void)?
    private var escape: EventHotKeyRef?

    func releaseEscape() {
        if let escape { UnregisterEventHotKey(escape) }
        escape = nil
    }

    func registerEscape() throws {
        let id = EventHotKeyID(signature: 0x47524254, id: HotkeyAction.gif.rawValue)
        let status = RegisterEventHotKey(UInt32(kVK_Escape), 0, id, GetApplicationEventTarget(),
                                         UInt32(kEventHotKeyExclusive), &escape)
        if status != noErr { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func start() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard result == noErr, id.signature == 0x47524254, let action = HotkeyAction(rawValue: id.id) else {
                return OSStatus(eventNotHandledErr)
            }
            MainActor.assumeIsolated {
                Unmanaged<HotkeyManager>.fromOpaque(context).takeUnretainedValue().pressed(action)
            }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else {
            NSAlert(error: NSError(domain: NSOSStatusErrorDomain, code: Int(status))).runModal()
            return
        }
        for action in HotkeyAction.allCases {
            assign(settings.value.shortcut(for: action), to: action)
        }
        if !errors.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Some Grabit shortcuts are unavailable"
            alert.informativeText = errors.values.joined(separator: "\n") + "\nChange them in Settings → Hotkeys."
            alert.runModal()
        }
    }

    func stop() {
        cancelRecording()
        releaseEscape()
        for registration in registrations.values { UnregisterEventHotKey(registration) }
        registrations.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private func pressed(_ action: HotkeyAction) {
        if let recording {
            assign(settings.value.shortcut(for: action), to: recording)
        } else {
            onCapture?(action.mode)
        }
    }

    func record(_ action: HotkeyAction) {
        cancelRecording()
        recording = action
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == kVK_Escape {
                self.cancelRecording()
            } else if let shortcut = Shortcut.recorded(event) {
                self.assign(shortcut, to: action)
            } else {
                self.errors[action] = "Use a letter or number with Control, Option or Command."
            }
            return nil
        }
    }

    func cancelRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
    }

    func isActive(_ action: HotkeyAction) -> Bool { registrations[action] != nil }

    func assign(_ shortcut: Shortcut, to action: HotkeyAction) {
        cancelRecording()
        if shortcut.modifiers == UInt32(cmdKey | shiftKey),
           [kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5].contains(Int(shortcut.code)) {
            errors[action] = "\(shortcut.display) is reserved for macOS screenshots."
            return
        }
        if let other = HotkeyAction.allCases.first(where: {
            $0 != action && settings.value.shortcut(for: $0).matches(shortcut)
        }) {
            errors[action] = "\(shortcut.display) is already assigned to \(other.title)."
            return
        }
        if isActive(action), settings.value.shortcut(for: action).matches(shortcut) {
            errors[action] = nil
            return
        }
        // Register first so a conflict never costs the user their previous shortcut.
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x47524254, id: action.rawValue)
        let status = RegisterEventHotKey(shortcut.code, shortcut.modifiers, id, GetApplicationEventTarget(),
                                         UInt32(kEventHotKeyExclusive), &ref)
        guard status == noErr, let ref else {
            errors[action] = "\(shortcut.display) is unavailable (macOS error \(status)). Try another shortcut."
            return
        }
        if let old = registrations[action] { UnregisterEventHotKey(old) }
        registrations[action] = ref
        errors[action] = nil
        if settings.value.shortcut(for: action) != shortcut { settings.value.shortcuts[action] = shortcut }
    }
}
