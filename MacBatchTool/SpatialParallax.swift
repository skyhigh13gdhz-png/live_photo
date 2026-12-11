import CoreImage
import CoreML
import CoreVideo
import CryptoKit
import Foundation
import ImageIO
import Vision

struct SpatialParallaxAssets: Sendable {
    let depthMapURL: URL
    let foregroundMaskURL: URL?
}

actor SpatialParallaxService {
    static let shared = SpatialParallaxService()

    private let cacheDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LivePhotoBatch/Spatial", isDirectory: true)
    private let cacheLimit: Int64 = 512 * 1024 * 1024
    private var model: MLModel?

    func assets(for sourceURL: URL) throws -> SpatialParallaxAssets {
        let values = try sourceURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let identity = "spatial-depth-v1|\(sourceURL.path)|\(values.fileSize ?? 0)|\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        let key = SHA256Digest.hex(Data(identity.utf8))
        let entry = cacheDirectory.appendingPathComponent(key, isDirectory: true)
        let depthURL = entry.appendingPathComponent("depth.png")
        let maskURL = entry.appendingPathComponent("subject-mask.png")
        let noMaskURL = entry.appendingPathComponent("no-subject-mask")

        if FileManager.default.fileExists(atPath: depthURL.path),
           FileManager.default.fileExists(atPath: maskURL.path) || FileManager.default.fileExists(atPath: noMaskURL.path) {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: entry.path)
            return SpatialParallaxAssets(depthMapURL: depthURL,
                                         foregroundMaskURL: FileManager.default.fileExists(atPath: maskURL.path) ? maskURL : nil)
        }

        guard let imageSource = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else {
            throw BatchToolError.cannotRead(sourceURL)
        }

        let model = try loadModel()
        let inputImage = try Self.makeModelInput(from: image)
        let feature = try MLFeatureValue(cgImage: inputImage.image, pixelsWide: 518, pixelsHigh: 392,
                                        pixelFormatType: kCVPixelFormatType_32BGRA, options: [:])
        let provider = try MLDictionaryFeatureProvider(dictionary: ["image": feature])
        let prediction = try model.prediction(from: provider)
        guard let depthBuffer = prediction.featureValue(for: "depth")?.imageBufferValue else {
            throw BatchToolError.spatialDepthUnavailable
        }
        let depthImage = try Self.makeDepthImage(from: depthBuffer, contentRect: inputImage.contentRect)
        let maskImage = Self.makeForegroundMask(for: image)

        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let staging = cacheDirectory.appendingPathComponent(".\(key)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        let stagedDepth = staging.appendingPathComponent("depth.png")
        try Self.writePNG(depthImage, to: stagedDepth)
        var stagedMaskURL: URL?
        if let maskImage {
            let url = staging.appendingPathComponent("subject-mask.png")
            try Self.writePNG(maskImage, to: url)
            stagedMaskURL = url
        } else {
            try Data().write(to: staging.appendingPathComponent("no-subject-mask"), options: .atomic)
        }

        if FileManager.default.fileExists(atPath: entry.path) { try FileManager.default.removeItem(at: entry) }
        try FileManager.default.moveItem(at: staging, to: entry)
        trimCache()
        return SpatialParallaxAssets(depthMapURL: depthURL,
                                     foregroundMaskURL: stagedMaskURL == nil ? nil : maskURL)
    }

    private func loadModel() throws -> MLModel {
        if let model { return model }
        guard let url = Bundle.main.url(forResource: "DepthAnythingV2SmallF16", withExtension: "mlmodelc") else {
            throw BatchToolError.spatialModelUnavailable
        }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        let loaded = try MLModel(contentsOf: url, configuration: configuration)
        model = loaded
        return loaded
    }

    private func trimCache() {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: cacheDirectory, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        ) else { return }
        let sorted = entries.compactMap { url -> (URL, Int64, Date)? in
            guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]),
                  values.isDirectory == true else { return nil }
            var size: Int64 = 0
            if let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) {
                while let fileURL = enumerator.nextObject() as? URL {
                    size += Int64((try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
                }
            } else {
                size = Int64(values.fileSize ?? 0)
            }
            return (url, size, values.contentModificationDate ?? .distantPast)
        }.sorted { $0.2 < $1.2 }
        var total = sorted.reduce(Int64(0)) { $0 + $1.1 }
        for entry in sorted where total > cacheLimit {
            try? FileManager.default.removeItem(at: entry.0)
            total -= entry.1
        }
    }

    private static func makeModelInput(from image: CGImage) throws -> (image: CGImage, contentRect: CGRect) {
        let width = 518, height = 392
        let scale = min(Double(width) / Double(image.width), Double(height) / Double(image.height))
        let contentWidth = max(1, Int((Double(image.width) * scale).rounded()))
        let contentHeight = max(1, Int((Double(image.height) * scale).rounded()))
        let x = (width - contentWidth) / 2
        let y = (height - contentHeight) / 2
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gray = CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [0.5, 0.5, 0.5, 1]) else {
            throw BatchToolError.spatialDepthUnavailable
        }
        context.setFillColor(gray)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let rect = CGRect(x: x, y: y, width: contentWidth, height: contentHeight)
        context.interpolationQuality = .high
        context.draw(image, in: rect)
        guard let result = context.makeImage() else { throw BatchToolError.spatialDepthUnavailable }
        return (result, rect)
    }

    private static func makeDepthImage(from pixelBuffer: CVPixelBuffer, contentRect: CGRect) throws -> CGImage {
        guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_OneComponent16Half else {
            throw BatchToolError.spatialDepthUnavailable
        }
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw BatchToolError.spatialDepthUnavailable
        }
        let sourceWidth = CVPixelBufferGetWidth(pixelBuffer)
        let sourceHeight = CVPixelBufferGetHeight(pixelBuffer)
        let rowStride = CVPixelBufferGetBytesPerRow(pixelBuffer) / MemoryLayout<UInt16>.stride
        let halfValues = baseAddress.assumingMemoryBound(to: UInt16.self)
        let x0 = max(0, Int(contentRect.minX.rounded(.down)))
        let y0 = max(0, Int(contentRect.minY.rounded(.down)))
        let width = min(sourceWidth - x0, Int(contentRect.width.rounded()))
        let height = min(sourceHeight - y0, Int(contentRect.height.rounded()))
        guard width > 1, height > 1 else { throw BatchToolError.spatialDepthUnavailable }

        var values = [Float](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                values[y * width + x] = halfToFloat(halfValues[(y + y0) * rowStride + x + x0])
            }
        }
        let finiteValues = values.filter(\.isFinite).sorted()
        guard finiteValues.count > 16 else { throw BatchToolError.spatialDepthUnavailable }
        let low = finiteValues[Int(Double(finiteValues.count - 1) * 0.03)]
        let high = finiteValues[Int(Double(finiteValues.count - 1) * 0.97)]
        guard high - low > 0.00001 else { throw BatchToolError.spatialDepthUnavailable }
        var grayscale = Data(count: width * height)
        grayscale.withUnsafeMutableBytes { bytes in
            guard let output = bytes.bindMemory(to: UInt8.self).baseAddress else { return }
            for index in values.indices {
                let value = values[index].isFinite ? values[index] : low
                let normalized = min(1, max(0, (value - low) / (high - low)))
                output[index] = UInt8((normalized * 255).rounded())
            }
        }
        guard let provider = CGDataProvider(data: grayscale as CFData),
              let colorSpace = CGColorSpaceCreateDeviceGray() as CGColorSpace?,
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                                  bytesPerRow: width, space: colorSpace,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
            throw BatchToolError.spatialDepthUnavailable
        }
        return image
    }

    private static func makeForegroundMask(for image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
        guard (try? handler.perform([request])) != nil,
              let observation = request.results?.first,
              !observation.allInstances.isEmpty,
              let mask = try? observation.generateScaledMaskForImage(forInstances: observation.allInstances, from: handler) else {
            return nil
        }
        let maskImage = CIImage(cvPixelBuffer: mask)
        return CIContext().createCGImage(maskImage, from: maskImage.extent)
    }

    private static func halfToFloat(_ half: UInt16) -> Float {
        let sign = UInt32(half & 0x8000) << 16
        let exponent = Int((half >> 10) & 0x1f)
        var mantissa = UInt32(half & 0x03ff)
        let bits: UInt32
        if exponent == 0 {
            if mantissa == 0 {
                bits = sign
            } else {
                var adjustedExponent = -14
                while mantissa & 0x0400 == 0 {
                    mantissa <<= 1
                    adjustedExponent -= 1
                }
                mantissa &= 0x03ff
                bits = sign | (UInt32(adjustedExponent + 127) << 23) | (mantissa << 13)
            }
        } else if exponent == 0x1f {
            bits = sign | 0x7f80_0000 | (mantissa << 13)
        } else {
            bits = sign | (UInt32(exponent - 15 + 127) << 23) | (mantissa << 13)
        }
        return Float(bitPattern: bits)
    }

    private static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            throw BatchToolError.spatialDepthUnavailable
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw BatchToolError.spatialDepthUnavailable }
    }
}

private enum SHA256Digest {
    static func hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
