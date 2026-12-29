import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var hotkeys: HotkeyManager
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    var body: some View {
        TabView {
            Form {
                Picker("Theme", selection: $store.value.theme) {
                    ForEach(AppTheme.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Launch Grabit at login", isOn: Binding(
                    get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                    set: setLaunchAtLogin
                ))
                if loginStatus == .requiresApproval {
                    Button("Approve Grabit in Login Items…") {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                }
                if let loginError {
                    Text(loginError).foregroundStyle(.red)
                }
                Toggle("Play a sound after capture", isOn: $store.value.sound)
                Toggle("Show a brief confirmation", isOn: $store.value.confirmation)
            }
            .tabItem { Label("General", systemImage: "gearshape") }

            Form {
                Picker("Default delay", selection: $store.value.delay) {
                    Text("None").tag(0)
                    ForEach(CaptureSettings.delays, id: \.self) { Text("\($0) seconds").tag($0) }
                }
                Text("Applies to menu captures and hotkeys. Delayed Capture overrides this for one shot.")
                    .foregroundStyle(.secondary)
            }
            .tabItem { Label("Capture", systemImage: "camera") }

            Form {
                Toggle("Add a border", isOn: $store.value.border)
                Group {
                    Stepper("Width: \(store.value.width) px", value: $store.value.width, in: 1...10)
                    ColorPicker("Color", selection: borderColor, supportsOpacity: false)
                }
                .disabled(!store.value.border)
            }
            .tabItem { Label("Border", systemImage: "square.dashed") }

            output
                .tabItem { Label("Output", systemImage: "folder") }

            Form {
                Stepper("Frame rate: \(store.value.gif.fps) fps", value: $store.value.gif.fps, in: 1...30)
                Stepper("Stop after \(store.value.gif.duration) seconds", value: $store.value.gif.duration, in: 1...300)
                Toggle("Limit longest side", isOn: $store.value.gif.limitSize)
                Stepper("Maximum: \(store.value.gif.maxDimension) px", value: $store.value.gif.maxDimension,
                        in: 160...3840, step: 80)
                    .disabled(!store.value.gif.limitSize)
                Text("The size limit includes the border. Larger frames and higher frame rates use more disk space.")
                    .foregroundStyle(.secondary)
            }
            .tabItem { Label("GIF", systemImage: "film") }

            shortcuts
                .tabItem { Label("Hotkeys", systemImage: "keyboard") }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 370)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            loginStatus = SMAppService.mainApp.status
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            hotkeys.cancelRecording()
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

    private var borderColor: Binding<Color> {
        Binding(get: { Color(cgColor: store.value.color.cgColor) }, set: { value in
            guard let color = NSColor(value).usingColorSpace(.sRGB) else { NSSound.beep(); return }
            store.value.color = .init(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
        })
    }

    private var output: some View {
        Form {
            Picker("Send to", selection: $store.value.output) {
                ForEach(OutputAction.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Section {
                HStack {
                    Text(store.value.directory.path).lineLimit(1).truncationMode(.middle)
                        .help(store.value.directory.path)
                    Spacer()
                    Button("Choose…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        panel.canCreateDirectories = true
                        panel.directoryURL = store.value.directory
                        if panel.runModal() == .OK, let url = panel.url { store.value.directory = url }
                    }
                }
                TextField("Filename pattern", text: $store.value.pattern)
                if FilenameFormatter.isValid(store.value.pattern) {
                    Text(FilenameFormatter(pattern: store.value.pattern).baseName(for: Date()) + ".png")
                        .foregroundStyle(.secondary).lineLimit(1)
                } else {
                    Text(GrabitError.invalidFilename.localizedDescription).foregroundStyle(.red)
                }
                Text("Use {date} and {time}. The file extension is added automatically.")
                    .font(.caption)
            }
            .disabled(store.value.output == .clipboard)
        }
    }

    private var shortcuts: some View {
        Form {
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
                    if let error = hotkeys.errors[action] {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
            }
            Text("Click a shortcut, then press Control, Option or Command with a letter or number. Esc cancels.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onDisappear { hotkeys.cancelRecording() }
    }
}
