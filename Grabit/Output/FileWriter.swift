import Foundation

struct FileWriter {
    // Fixed until Settings exist (M3).
    var directory: URL = FileManager.default
        .urls(for: .picturesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Grabit", isDirectory: true)
    var formatter = FilenameFormatter()

    /// Saves PNG data to the save folder, creating it if needed (FR-22, FR-23).
    func writePNG(_ data: Data, date: Date = Date()) throws -> URL {
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw GrabitError.fileWriteFailed(directory, error)
        }

        let name = formatter.filename(for: date, fileExtension: "png") { candidate in
            fileManager.fileExists(atPath: directory.appendingPathComponent(candidate).path)
        }
        let url = directory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .withoutOverwriting)
        } catch {
            throw GrabitError.fileWriteFailed(url, error)
        }
        return url
    }
}
