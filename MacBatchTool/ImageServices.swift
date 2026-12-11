import AppKit
import ImageIO

actor ThumbnailService {
    private let cache = NSCache<NSURL, NSImage>()
    init() { cache.totalCostLimit = 128 * 1024 * 1024; cache.countLimit = 240 }

    func thumbnail(for url: URL, maxPixelSize: Int = 168) throws -> NSImage {
        let key = NSURL(fileURLWithPath: url.path + "#\(maxPixelSize)")
        if let cached = cache.object(forKey: key) { return cached }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw ImageServiceError.decode }
        let value = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        cache.setObject(value, forKey: key, cost: image.bytesPerRow * image.height)
        return value
    }
}

enum ImageServiceError: LocalizedError {
    case decode
    var errorDescription: String? { "无法解码图片。" }
}
