import AppKit

@MainActor
enum CaptureFeedback {
    private static let sound: NSSound? = {
        let path = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"
        return NSSound(contentsOfFile: path, byReference: true) ?? NSSound(named: "Tink")
    }()

    /// Confirmation sound after a capture (FR-25).
    static func playSound() {
        sound?.stop()
        sound?.play()
    }
}
