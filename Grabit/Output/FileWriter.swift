import Foundation

struct FileWriter {
    let directory: URL
    var formatter = FilenameFormatter()

    func writePNG(_ data: Data, date: Date = Date()) throws -> URL {
        try write(data, fileExtension: "png", date: date)
    }

    func write(_ data: Data, fileExtension: String, date: Date = Date()) throws -> URL {
        guard FilenameFormatter.isValid(formatter.pattern) else { throw GrabitError.invalidFilename }
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw GrabitError.fileWriteFailed(directory, error)
        }

        let name = formatter.filename(for: date, fileExtension: fileExtension) { candidate in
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
