import Foundation

struct FilenameFormatter {
    static let defaultPattern = "Grabit {date} at {time}"
    var timeZone: TimeZone = .current
    var pattern = defaultPattern

    static func isValid(_ pattern: String) -> Bool {
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !trimmed.hasPrefix(".") && pattern.utf8.count <= 180
            && pattern.rangeOfCharacter(from: CharacterSet(charactersIn: "/:").union(.controlCharacters)) == nil
    }

    /// Base name such as `Grabit 2026-12-28 at 10.51.32` (FR-23).
    func baseName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let day = formatter.string(from: date)
        formatter.dateFormat = "HH.mm.ss"
        return pattern.replacingOccurrences(of: "{date}", with: day)
            .replacingOccurrences(of: "{time}", with: formatter.string(from: date))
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
