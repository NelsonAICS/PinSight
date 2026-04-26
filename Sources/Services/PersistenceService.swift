import AppKit
import Foundation

final class PersistenceService {
    private let fileManager = FileManager.default

    private var baseURL: URL {
        let supportRoot = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folder = supportRoot.appendingPathComponent(AppPaths.appSupportFolderName, isDirectory: true)
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private var capturesURL: URL {
        let url = baseURL.appendingPathComponent("Captures", isDirectory: true)
        try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private var storeURL: URL {
        baseURL.appendingPathComponent("state.json")
    }

    func load() -> StoredAppState {
        guard let data = try? Data(contentsOf: storeURL) else {
            return StoredAppState(
                captures: [],
                sessions: [],
                settings: AppSettings(
                    exportFolderPath: fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!.appendingPathComponent("PinSight Exports").path
                )
            )
        }

        do {
            return try JSONDecoder().decode(StoredAppState.self, from: data)
        } catch {
            return StoredAppState(
                captures: [],
                sessions: [],
                settings: AppSettings(
                    exportFolderPath: fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!.appendingPathComponent("PinSight Exports").path
                )
            )
        }
    }

    func save(captures: [CaptureAsset], sessions: [ChatSession], settings: AppSettings) {
        let state = StoredAppState(captures: captures, sessions: sessions, settings: settings)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: storeURL, options: .atomic)
    }

    func saveImage(_ image: NSImage, name: String) throws -> String {
        let safeName = name.replacingOccurrences(of: ":", with: "-")
        let url = capturesURL.appendingPathComponent("\(safeName).png")
        guard let data = image.pngData else {
            throw NSError(domain: AppPaths.appBundleID, code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to encode PNG image"])
        }
        try data.write(to: url, options: .atomic)
        return url.path
    }

    func saveTemporaryImage(_ image: NSImage, name: String) throws -> String {
        let safeName = name.replacingOccurrences(of: ":", with: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeName)-\(UUID().uuidString)")
            .appendingPathExtension("png")
        guard let data = image.pngData else {
            throw NSError(domain: AppPaths.appBundleID, code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to encode PNG image"])
        }
        try data.write(to: url, options: .atomic)
        return url.path
    }

    func persistImage(at sourcePath: String, name: String) throws -> String {
        let safeName = name.replacingOccurrences(of: ":", with: "-")
        let destination = capturesURL.appendingPathComponent("\(safeName).png")
        let sourceURL = URL(fileURLWithPath: sourcePath)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.copyItem(at: sourceURL, to: destination)
        return destination.path
    }

    func image(at path: String) -> NSImage? {
        NSImage(contentsOfFile: path)
    }

    func cgImage(at path: String) -> CGImage? {
        image(at: path)?.cgImageValue
    }

    func copyImage(at sourcePath: String, to destination: URL) throws {
        let sourceURL = URL(fileURLWithPath: sourcePath)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.copyItem(at: sourceURL, to: destination)
    }

    func deleteImage(at path: String) {
        try? fileManager.removeItem(at: URL(fileURLWithPath: path))
    }
}
