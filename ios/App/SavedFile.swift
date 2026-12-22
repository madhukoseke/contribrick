import Foundation
import OSLog

/// One value kept in one file on this device.
final class SavedFile<Value: Codable> {
    private let url: URL
    /// False while the file is there but can't be read, so nothing writes over it.
    private(set) var isLoaded = false
    private let logger = Logger(subsystem: "Contribrick", category: "files")

    init(_ name: String, in folder: URL = .applicationSupportDirectory) {
        url = folder.appending(path: name)
    }

    /// Nil if there is nothing to read, or if it can't be read yet.
    func load() -> Value? {
        do {
            guard FileManager.default.fileExists(atPath: url.path) else {
                isLoaded = true
                return nil
            }
            let value = try JSONDecoder().decode(Value.self, from: Data(contentsOf: url))
            isLoaded = true
            return value
        } catch is DecodingError {
            putAside()
        } catch {
            logger.error("Could not read \(self.url.lastPathComponent): \(error)")
        }
        return nil
    }

    func save(_ value: Value) {
        guard isLoaded else {
            logger.error("\(self.url.lastPathComponent) not saved, because the old one could not be read")
            return
        }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
        } catch {
            logger.error("Could not save \(self.url.lastPathComponent): \(error)")
        }
    }

    func delete() {
        do {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        } catch {
            logger.error("Could not delete \(self.url.lastPathComponent): \(error)")
        }
    }

    /// Keeps a damaged file instead of writing over it, so an update could still rescue it.
    private func putAside() {
        let name = url.deletingPathExtension().lastPathComponent
        let newName = "\(name)-unreadable-\(Int(Date.now.timeIntervalSince1970)).json"
        do {
            try FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appending(path: newName))
            isLoaded = true
            logger.error("\(self.url.lastPathComponent) was damaged and is now \(newName)")
        } catch {
            logger.error("Could not put the damaged \(self.url.lastPathComponent) aside: \(error)")
        }
    }
}
