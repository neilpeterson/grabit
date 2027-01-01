import AppKit

enum AppTheme: String, CaseIterable, Codable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

enum OutputAction: String, CaseIterable, Codable {
    case clipboard = "Clipboard"
    case file = "File"
    case both = "Both"
}

struct GIFSettings: Codable, Equatable {
    var fps = 10
    var duration = 30
    var limitSize = true
    var maxDimension = 1280

    func frameSize(width: Int, height: Int, border: Int) -> CGSize {
        let available = maxDimension - 2 * border
        let scale = limitSize ? min(1, CGFloat(available) / CGFloat(max(width, height))) : 1
        return CGSize(width: max(1, (CGFloat(width) * scale).rounded()),
                      height: max(1, (CGFloat(height) * scale).rounded()))
    }
}

struct CaptureSettings: Codable, Equatable {
    static let delays = [3, 5, 10]
    var delay = 0
    var sound = true
    var confirmation = true
    var border = true
    var width = 1
    var color = RGB()
    var output = OutputAction.both
    var directory = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Grabit", isDirectory: true)
    var pattern = FilenameFormatter.defaultPattern
    var shortcuts: [HotkeyAction: Shortcut] = [:]
    // Optional storage keeps preferences from earlier versions decodable.
    private var preferredTheme: AppTheme?
    var theme: AppTheme {
        get { preferredTheme ?? .system }
        set { preferredTheme = newValue }
    }

    private var recording: GIFSettings?
    var gif: GIFSettings {
        get { recording ?? GIFSettings() }
        set { recording = newValue }
    }

    private var screenshotLimit: Int?
    var previousScreenshots: Int {
        get { screenshotLimit ?? 10 }
        set { screenshotLimit = newValue }
    }

    var borderWidth: Int { border ? width : 0 }

    struct RGB: Codable, Equatable {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0

        var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
    }

    func shortcut(for action: HotkeyAction) -> Shortcut {
        shortcuts[action] ?? action.defaultShortcut
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    private let defaults: UserDefaults
    private static let key = "captureSettings.v1"

    @Published var value: CaptureSettings {
        didSet {
            do {
                defaults.set(try PropertyListEncoder().encode(value), forKey: Self.key)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        do {
            if let data = defaults.data(forKey: Self.key) {
                value = try PropertyListDecoder().decode(CaptureSettings.self, from: data)
            } else {
                value = CaptureSettings()
            }
        } catch {
            value = CaptureSettings()
            NSAlert(error: error).runModal()
        }
    }
}
