import SwiftUI

struct AppVersion {
    let number: String
    let build: String

    init(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) {
        number = info["CFBundleShortVersionString"] as? String ?? "unknown"
        build = info["CFBundleVersion"] as? String ?? "unknown"
    }

    var text: String { "Version \(number) (\(build))" }
}

struct AboutSettings: View {
    private static let project = URL(string: "https://github.com/neilpeterson/grabit")!

    var body: some View {
        Form {
            VStack(spacing: InterfaceStyle.spacing) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Grabit")
                    .font(.title2.bold())
                Text(AppVersion().text)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity)
            Section {
                LabeledContent("Updates") {
                    Link("See all releases", destination: Self.project.appending(path: "releases"))
                }
                LabeledContent("Source code") { Link("View on GitHub", destination: Self.project) }
            }
        }
    }
}
