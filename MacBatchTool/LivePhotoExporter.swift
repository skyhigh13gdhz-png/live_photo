import AppKit
import AVFoundation
import ImageIO

actor LivePhotoExporter {
    func export(source: URL, outputRoot: URL, relativePath: String, effect: MotionEffect,
                duration: Double, replaceExisting: Bool) async throws {
        let destinationBase = outputRoot.appendingPathComponent(relativePath).deletingPathExtension()
        let photoURL = destinationBase.appendingPathExtension("jpg")
        let movieURL = destinationBase.appendingPathExtension("mov")
        try FileManager.default.createDirectory(at: photoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let exists = FileManager.default.fileExists(atPath: photoURL.path) || FileManager.default.fileExists(atPath: movieURL.path)
        if exists && !replaceExisting { throw BatchToolError.outputExists(photoURL) }

        let stage = outputRoot.appendingPathComponent(".livephoto-staging/\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: stage) }
        let stagedPhoto = stage.appendingPathComponent(photoURL.lastPathComponent)
        let stagedMovie = stage.appendingPathComponent(movieURL.lastPathComponent)

        var configuration = MotionConfiguration()
        configuration.canvasRatio = .original
        configuration.mode = .motion
        configuration.motionEffect = effect
        configuration.motionIntensity = effect.stillDefaultIntensity
        configuration.duration = duration
        let spatialAssets = effect == .spatialParallax ? try await SpatialParallaxService.shared.assets(for: source) : nil
        let renderer = try StillMotionRenderer(sourceURL: source, configuration: configuration,
                                               spatialAssets: spatialAssets)
        let identifier = UUID().uuidString
        try await MovieWriter.write(renderer: renderer, duration: duration, url: stagedMovie,
                                    identifier: identifier, livePhotoMarker: true)
        let context = CIContext(options: [.cacheIntermediates: false])
        guard let cgImage = context.createCGImage(renderer.frame(progress: MovieWriter.stillFrameProgress(for: duration)), from: CGRect(origin: .zero, size: renderer.outputSize)),
              let destination = CGImageDestinationCreateWithURL(stagedPhoto as CFURL, "public.jpeg" as CFString, 1, nil) else {
            throw BatchToolError.cannotRead(source)
        }
        CGImageDestinationAddImage(destination, cgImage, [
            kCGImagePropertyMakerAppleDictionary: ["17": identifier],
            kCGImagePropertyOrientation: 1
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw BatchToolError.pairMetadata }
        try await validate(photo: stagedPhoto, movie: stagedMovie, identifier: identifier)
        try install(photo: stagedPhoto, movie: stagedMovie, toPhoto: photoURL, toMovie: movieURL,
                    replacing: exists)
    }

    private func install(photo: URL, movie: URL, toPhoto: URL, toMovie: URL, replacing: Bool) throws {
        let backup = toPhoto.deletingLastPathComponent().appendingPathComponent(".livephoto-backup-\(UUID().uuidString)", isDirectory: true)
        let fm = FileManager.default
        var movedOldPhoto = false, movedOldMovie = false, movedNewPhoto = false
        if replacing { try fm.createDirectory(at: backup, withIntermediateDirectories: true) }
        do {
            if replacing, fm.fileExists(atPath: toPhoto.path) {
                try fm.moveItem(at: toPhoto, to: backup.appendingPathComponent(toPhoto.lastPathComponent)); movedOldPhoto = true
            }
            if replacing, fm.fileExists(atPath: toMovie.path) {
                try fm.moveItem(at: toMovie, to: backup.appendingPathComponent(toMovie.lastPathComponent)); movedOldMovie = true
            }
            try fm.moveItem(at: photo, to: toPhoto); movedNewPhoto = true
            try fm.moveItem(at: movie, to: toMovie)
            try? fm.removeItem(at: backup)
        } catch {
            if movedNewPhoto { try? fm.removeItem(at: toPhoto) }
            if movedOldPhoto { try? fm.moveItem(at: backup.appendingPathComponent(toPhoto.lastPathComponent), to: toPhoto) }
            if movedOldMovie { try? fm.moveItem(at: backup.appendingPathComponent(toMovie.lastPathComponent), to: toMovie) }
            throw error
        }
    }

    private func validate(photo: URL, movie: URL, identifier: String) async throws {
        guard let source = CGImageSourceCreateWithURL(photo as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let maker = props[kCGImagePropertyMakerAppleDictionary] as? [String: Any],
              maker["17"] as? String == identifier else { throw BatchToolError.pairMetadata }
        let asset = AVURLAsset(url: movie)
        let metadata = try await asset.load(.metadata)
        let item = metadata.first { ($0.key as? String) == "com.apple.quicktime.content.identifier" }
        guard try await item?.load(.stringValue) == identifier,
              !(try await asset.loadTracks(withMediaType: .video)).isEmpty,
              !(try await asset.loadTracks(withMediaType: .metadata)).isEmpty else { throw BatchToolError.pairMetadata }
    }
}
