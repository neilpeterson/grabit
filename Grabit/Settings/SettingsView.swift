import SwiftUI
import ServiceManagement

struct GeneralSettings: View {
    @ObservedObject var store: SettingsStore
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    var body: some View {
        Form {
            Picker("Theme", selection: $store.value.theme) {
                ForEach(AppTheme.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Section {
                Toggle("Launch Grabit at login", isOn: Binding(
                    get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                    set: setLaunchAtLogin
                ))
                if loginStatus == .requiresApproval {
                    Button("Approve Grabit in Login Items…") {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                }
                if let loginError { SettingsError(loginError) }
            }
            Section("After a capture") {
                Toggle("Play a sound", isOn: $store.value.sound)
                Toggle("Show a brief confirmation", isOn: $store.value.confirmation)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            loginStatus = SMAppService.mainApp.status
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
            loginError = nil
        } catch {
            loginError = "Could not change launch at login: \(error.localizedDescription)"
        }
        loginStatus = service.status
    }
}

struct CaptureSettingsPane: View {
    @ObservedObject var store: SettingsStore
    let history: ScreenshotHistory
    @State private var confirmingClear = false
    @State private var clearError: String?

    var body: some View {
        Form {
            Section {
                Picker("Default delay", selection: $store.value.delay) {
                    Text("None").tag(0)
                    ForEach(CaptureSettings.delays, id: \.self) { Text("\($0) seconds").tag($0) }
                }
            } footer: {
                SettingsNote("Applies to menu captures and hotkeys. Delayed Capture overrides this for one shot.")
            }
            Section {
                Stepper("Keep the last \(store.value.previousScreenshots)", value: $store.value.previousScreenshots, in: 1...50)
                Button("Clear Previous Screenshots…") { confirmingClear = true }
                if let clearError { SettingsError(clearError) }
            } header: {
                Text("Previous screenshots")
            } footer: {
                SettingsNote("Kept on this Mac to browse in the editor, including captures sent only to the clipboard. Older ones are deleted after the next capture.")
            }
        }
        .confirmationDialog("Clear previous screenshots?", isPresented: $confirmingClear) {
            Button("Clear", role: .destructive) {
                do {
                    try history.removeAll()
                    clearError = nil
                } catch { clearError = "Couldn't clear previous screenshots: \(error.localizedDescription)" }
            }
        } message: {
            Text("This closes the screenshot editor and can't be undone. Files in your save folder aren't affected.")
        }
    }
}

struct BorderSettings: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Toggle("Add a border", isOn: $store.value.border)
            Group {
                Stepper("Width: \(store.value.width) px", value: $store.value.width, in: 1...10)
                ColorPicker("Color", selection: borderColor, supportsOpacity: false)
            }
            .disabled(!store.value.border)
        }
    }

    private var borderColor: Binding<Color> {
        Binding(get: { Color(cgColor: store.value.color.cgColor) }, set: { value in
            guard let color = NSColor(value).usingColorSpace(.sRGB) else { NSSound.beep(); return }
            store.value.color = .init(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
        })
    }
}

struct OutputSettings: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Picker("Send to", selection: $store.value.output) {
                ForEach(OutputAction.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Section {
                LabeledContent("Folder") {
                    Text(store.value.directory.path).lineLimit(1).truncationMode(.middle)
                        .help(store.value.directory.path)
                    Button("Choose…", action: chooseFolder)
                }
                TextField("Filename pattern", text: $store.value.pattern)
                if FilenameFormatter.isValid(store.value.pattern) {
                    LabeledContent("Example") {
                        Text(FilenameFormatter(pattern: store.value.pattern).baseName(for: Date()) + ".png")
                            .lineLimit(1).truncationMode(.middle)
                    }
                } else {
                    SettingsError(GrabitError.invalidFilename.localizedDescription)
                }
            } footer: {
                SettingsNote("Use {date} and {time}. The file extension is added automatically.")
            }
            .disabled(store.value.output == .clipboard)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = store.value.directory
        if panel.runModal() == .OK, let url = panel.url { store.value.directory = url }
    }
}

struct GIFSettingsPane: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section {
                Stepper("Frame rate: \(store.value.gif.fps) fps", value: $store.value.gif.fps, in: 1...30)
                Stepper("Stop after \(store.value.gif.duration) seconds", value: $store.value.gif.duration, in: 1...300)
            }
            Section {
                Toggle("Limit longest side", isOn: $store.value.gif.limitSize)
                Stepper("Maximum: \(store.value.gif.maxDimension) px", value: $store.value.gif.maxDimension,
                        in: 160...3840, step: 80)
                    .disabled(!store.value.gif.limitSize)
            } footer: {
                SettingsNote("The size limit includes the border. Larger frames and higher frame rates use more disk space.")
            }
        }
    }
}

struct HotkeySettings: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var hotkeys: HotkeyManager

    var body: some View {
        Form {
            Section {
                ForEach(HotkeyAction.allCases, id: \.self) { action in
                    VStack(alignment: .leading) {
                        HStack {
                            Text(action.title)
                            Spacer()
                            Button(hotkeys.recording == action ? "Press shortcut…" : store.value.shortcut(for: action).display) {
                                if hotkeys.recording == action { hotkeys.cancelRecording() }
                                else { hotkeys.record(action) }
                            }
                            Button("Reset") { hotkeys.assign(action.defaultShortcut, to: action) }
                        }
                        if let error = hotkeys.errors[action] { SettingsError(error) }
                    }
                }
            } footer: {
                SettingsNote("Click a shortcut, then press Control, Option or Command with a letter or number. Esc cancels.")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            hotkeys.cancelRecording()
        }
        .onDisappear { hotkeys.cancelRecording() }
    }
}
