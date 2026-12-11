import AVFoundation
import CryptoKit
import Foundation

actor PreviewService {
    private let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LivePhotoBatch/Previews", isDirectory: true)
    private let cacheLimit: Int64 = 512 * 1024 * 1024

    func preview(source: URL, effect: MotionEffect, duration: Double) async throws -> URL {
        let values = try source.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let key = "preview-v3|\(source.path)|\(values.fileSize ?? 0)|\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(effect.rawValue)|\(duration)"
        let digest = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let output = directory.appendingPathComponent(digest + ".mov")
        if FileManager.default.fileExists(atPath: output.path) {
            try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: output.path)
            return output
        }
        var configuration = MotionConfiguration()
        configuration.canvasRatio = .original
        configuration.mode = .motion
        configuration.motionEffect = effect
        configuration.motionIntensity = effect.stillDefaultIntensity
        configuration.duration = duration
        let spatialAssets = effect == .spatialParallax ? try await SpatialParallaxService.shared.assets(for: source) : nil
        let renderer = try StillMotionRenderer(sourceURL: source, configuration: configuration, maxDimension: 640,
                                               spatialAssets: spatialAssets)
        let staging = directory.appendingPathComponent(UUID().uuidString + ".mov")
        defer { try? FileManager.default.removeItem(at: staging) }
        try await MovieWriter.write(renderer: renderer, duration: duration, url: staging)
        try FileManager.default.moveItem(at: staging, to: output)
        trimCache()
        return output
    }

    private func trimCache() {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        ) else { return }
        let sorted = files.compactMap { url -> (URL, Int64, Date)? in
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else { return nil }
            return (url, Int64(values.fileSize ?? 0), values.contentModificationDate ?? .distantPast)
        }.sorted { $0.2 < $1.2 }
        var total = sorted.reduce(Int64(0)) { $0 + $1.1 }
        for item in sorted where total > cacheLimit {
            try? FileManager.default.removeItem(at: item.0)
            total -= item.1
        }
    }
}
