import SwiftUI

@main
struct GrabitApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Placeholder until the Settings window is built in M3.
        Settings {
            EmptyView()
        }
    }
}
