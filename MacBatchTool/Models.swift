import Foundation
import CryptoKit

struct ScannedImage: Identifiable, Sendable {
    let id: UUID
    let url: URL
    let relativePath: String
    let byteCount: Int64
    let modifiedAt: Date
}

enum TreeNodeKind: Equatable { case folder, photo }
enum ExportState: String { case waiting, previewing, ready, exporting, exported, failed, blocked }

@MainActor
final class BatchNode: Identifiable {
    let id: UUID
    let name: String
    let kind: TreeNodeKind
    let url: URL?
    weak var parent: BatchNode?
    var children: [BatchNode] = []
    var photoCount = 0
    var effect: MotionEffect?
    var duration: Double = 3
    var effectPinned = false
    var state: ExportState = .waiting
    var previewReviewed = false
    var errorMessage: String?
    var outputNameConflict = false
    let byteCount: Int64
    let modifiedAt: Date

    init(id: UUID = UUID(), name: String, kind: TreeNodeKind, url: URL? = nil,
         byteCount: Int64 = 0, modifiedAt: Date = .distantPast) {
        self.id = id; self.name = name; self.kind = kind; self.url = url
        self.byteCount = byteCount; self.modifiedAt = modifiedAt
    }

    var photos: [BatchNode] {
        if kind == .photo { return [self] }
        return children.flatMap(\.photos)
    }
}

struct SavedPhotoState: Codable {
    let relativePath: String
    let byteCount: Int64
    let modifiedAt: Date
    var effectRawValue: String
    var duration: Double
    var exported: Bool
    var previewReviewed: Bool
    var effectPinned: Bool? = nil
}

struct BatchManifest: Codable {
    var version = 1
    var inputPath: String
    var updatedAt = Date()
    var photos: [SavedPhotoState]
    var enabledEffectRawValues: [String]? = nil
    var randomizeDuration: Bool? = nil
}

enum SelectionScope { case current, checked, currentFolder, all, failed }

struct BatchScanner: Sendable {
    static let supportedExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "tif", "tiff", "bmp", "gif"]

    func scan(_ root: URL) async throws -> [ScannedImage] {
        let worker = Task.detached(priority: .utility) { try Self.scanSynchronously(root) }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private static func scanSynchronously(_ root: URL) throws -> [ScannedImage] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        var result: [ScannedImage] = []
        while let url = enumerator.nextObject() as? URL {
            try Task.checkCancellation()
            guard supportedExtensions.contains(url.pathExtension.lowercased()),
                  let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            let canonical = url.resolvingSymlinksInPath().standardizedFileURL
            let relative = String(canonical.path.dropFirst(root.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            result.append(ScannedImage(id: UUID(), url: canonical, relativePath: relative,
                                       byteCount: Int64(values.fileSize ?? 0), modifiedAt: values.contentModificationDate ?? .distantPast))
        }
        return result.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
    }
}

actor SessionManifestStore {
    private let directory: URL
    init() {
        directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LivePhotoBatch/Sessions", isDirectory: true)
    }
    private func manifestURL(for root: URL) -> URL {
        let digest = SHA256.hash(data: Data(root.path.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".json")
    }
    func load(root: URL) -> BatchManifest? {
        guard let data = try? Data(contentsOf: manifestURL(for: root)) else { return nil }
        return try? JSONDecoder().decode(BatchManifest.self, from: data)
    }
    func save(_ manifest: BatchManifest, root: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: manifestURL(for: root), options: .atomic)
    }
}
