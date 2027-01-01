import Foundation

/// The most recent screenshots, kept on disk so they survive quitting and updating.
@MainActor
final class ScreenshotHistory {
    struct Item: Hashable {
        let url: URL
        let date: Date
    }

    nonisolated static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Grabit", isDirectory: true)
            .appendingPathComponent("Screenshots", isDirectory: true)
    }

    private let directory: URL
    private let limit: () -> Int
    private var stored: [Item]
    var onChange: (() -> Void)?

    /// Oldest first.
    var items: [Item] { stored.suffix(limit()) }

    init(directory: URL = ScreenshotHistory.defaultDirectory, limit: @escaping () -> Int) {
        self.directory = directory
        self.limit = limit
        // The folder doesn't exist until the first capture. Other problems surface when adding.
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        stored = files.compactMap { url in
            guard url.pathExtension == "png", let time = Int(url.deletingPathExtension().lastPathComponent) else { return nil }
            return Item(url: url, date: Date(timeIntervalSince1970: Double(time) / 1000))
        }.sorted { $0.date < $1.date }
    }

    func add(_ png: Data) throws {
        // Names are capture times in milliseconds. Keep them increasing even if the clock moves back.
        let previous = stored.last.map { Int(($0.date.timeIntervalSince1970 * 1000).rounded()) } ?? 0
        let time = max(Int(Date().timeIntervalSince1970 * 1000), previous + 1)
        let url = directory.appendingPathComponent("\(time).png")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            try png.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch { throw GrabitError.fileWriteFailed(url, error) }
        stored.append(Item(url: url, date: Date(timeIntervalSince1970: Double(time) / 1000)))
        defer { onChange?() }
        try remove(stored.dropLast(max(1, limit())))
    }

    func removeAll() throws {
        defer { onChange?() }
        try remove(stored[...])
    }

    private func remove(_ items: ArraySlice<Item>) throws {
        for item in items {
            do { try FileManager.default.removeItem(at: item.url) }
            catch CocoaError.fileNoSuchFile { /* Already gone, which is the goal. */ }
            stored.removeAll { $0 == item }
        }
    }
}
