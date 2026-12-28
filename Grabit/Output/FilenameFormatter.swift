import Foundation

struct FilenameFormatter {
    var timeZone: TimeZone = .current

    /// Base name such as `Grabit 2026-12-28 at 10.51.32` (FR-23).
    func baseName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "'Grabit' yyyy-MM-dd 'at' HH.mm.ss"
        return formatter.string(from: date)
    }

    /// Returns a filename that doesn't collide, adding ` (n)` when needed.
    func filename(for date: Date, fileExtension: String, exists: (String) -> Bool) -> String {
        let base = baseName(for: date)
        var candidate = "\(base).\(fileExtension)"
        var n = 1
        while exists(candidate) {
            candidate = "\(base) (\(n)).\(fileExtension)"
            n += 1
        }
        return candidate
    }
}
