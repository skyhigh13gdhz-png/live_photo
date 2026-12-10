import AppKit
import AVFoundation
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct MacLiveBatch {
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "tif", "tiff", "bmp", "gif"]
    static let fps: Int32 = 30
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    static func main() async {
        do {
            let (input, output) = try resolvePaths()
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            let files = try discoverImages(in: input, output: output)
            guard !files.isEmpty else {
                print("所选目录中没有可处理的静态图片。")
                exit(0)
            }
            print("输入：\(input.path)")
            print("输出：\(output.path)")
            print("找到 \(files.count) 张图片；每张随机使用一种静物效果，开始转换…\n")
            var succeeded = 0
            var failed = 0
            for (index, source) in files.enumerated() {
                let sourcePath = source.resolvingSymlinksInPath().path
                let relative = String(sourcePath.dropFirst(input.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                do {
                    try Task.checkCancellation()
                    let destination = output.appendingPathComponent(relative)
                    try FileManager.default.createDirectory(
                        at: destination.deletingLastPathComponent(), withIntermediateDirectories: true
                    )
                    try await convert(source: source, destination: destination)
                    succeeded += 1
                    print("[\(index + 1)/\(files.count)] ✓ \(relative)")
                } catch {
                    failed += 1
                    fputs("[\(index + 1)/\(files.count)] ✗ \(relative) — \(error.localizedDescription)\n", stderr)
                }
            }
            print("\n完成：成功 \(succeeded) 张，失败 \(failed) 张。")
            print("输出目录：\(output.path)")
            exit(failed == 0 ? 0 : 2)
        } catch {
            fputs("错误：\(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    static func resolvePaths() throws -> (URL, URL) {
        let args = Array(CommandLine.arguments.dropFirst())
        let inputPath: String
        if let first = args.first {
            inputPath = first
        } else {
            print("请选择需要递归处理的静态图片目录…")
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.allowsMultipleSelection = false
            panel.prompt = "选择目录并开始"
            guard panel.runModal() == .OK, let url = panel.url else {
                throw BatchError.cancelled
            }
            inputPath = url.path
        }
        let input = URL(fileURLWithPath: inputPath).standardizedFileURL.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: input.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw BatchError.notDirectory(input.path)
        }
        let output = args.count > 1
            ? URL(fileURLWithPath: args[1], isDirectory: true).standardizedFileURL
            : input.deletingLastPathComponent().appendingPathComponent(input.lastPathComponent + "_live", isDirectory: true)
        guard output != input, !input.path.hasPrefix(output.path + "/") else {
            throw BatchError.badOutput
        }
        return (input, output)
    }

    static func discoverImages(in root: URL, output: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isPackageKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        var files: [URL] = []
        for case let url as URL in enumerator {
            if url.standardizedFileURL == output || url.path.hasPrefix(output.path + "/") {
                enumerator.skipDescendants()
                continue
            }
            guard imageExtensions.contains(url.pathExtension.lowercased()),
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            files.append(url)
        }
        return files.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    static func convert(source: URL, destination: URL) async throws {
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(imageSource, 0, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            throw BatchError.cannotRead(source.path)
        }
        let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        guard let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw BatchError.cannotRead(source.path)
        }
        let oriented = CIImage(cgImage: cg, options: [.applyOrientationProperty: true])
        let normalized = oriented.transformed(by: CGAffineTransform(
            translationX: -oriented.extent.origin.x, y: -oriented.extent.origin.y
        ))
        let sourceImage = normalized.composited(over: CIImage(color: .white).cropped(to: normalized.extent))
        let effect = MotionEffect.stillCases.randomElement() ?? .fastPush
        var configuration = MotionConfiguration()
        configuration.canvasRatio = .original
        configuration.mode = .motion
        configuration.motionEffect = effect
        configuration.motionIntensity = effect.stillDefaultIntensity
        configuration.duration = Double(Int.random(in: MotionConfiguration.naturalDurationFrames)) / Double(fps)
        let rawSize = configuration.canvasRatio.outputSize(for: sourceImage.extent.size)
        let size = CGSize(
            width: ceil(rawSize.width / 16) * 16,
            height: ceil(rawSize.height / 16) * 16
        )
        let renderer = MacStillRenderer(source: sourceImage, configuration: configuration, outputSize: size)
        let identifier = UUID().uuidString
        let base = destination.deletingPathExtension()
        let photoURL = base.appendingPathExtension("jpg")
        let movieURL = base.appendingPathExtension("mov")
        if FileManager.default.fileExists(atPath: photoURL.path) || FileManager.default.fileExists(atPath: movieURL.path) {
            throw BatchError.outputExists(photoURL.path)
        }
        do {
            try await writeMovie(renderer: renderer, configuration: configuration, identifier: identifier, outputURL: movieURL)
            try writePhoto(frame: renderer.frame(progress: 0.5), identifier: identifier, outputURL: photoURL)
            try await validatePair(photoURL: photoURL, movieURL: movieURL, identifier: identifier)
            print("    效果：\(effect.title)，\(String(format: "%.2f", configuration.duration)) 秒")
        } catch {
            try? FileManager.default.removeItem(at: photoURL)
            try? FileManager.default.removeItem(at: movieURL)
            throw error
        }
    }

    static func writeMovie(renderer: MacStillRenderer, configuration: MotionConfiguration, identifier: String, outputURL: URL) async throws {
        let width = Int(renderer.outputSize.width), height = Int(renderer.outputSize.height)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        writer.metadata = [contentIdentifier(identifier)]
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 12_000_000, AVVideoMaxKeyFrameIntervalKey: 30]
        ]
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        videoInput.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferMetalCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ])
        guard writer.canAdd(videoInput) else { throw BatchError.writerSetup }
        writer.add(videoInput)
        let (metadataInput, metadataAdaptor) = try stillMetadataInput()
        guard writer.canAdd(metadataInput) else { throw BatchError.writerSetup }
        writer.add(metadataInput)
        guard writer.startWriting() else {
            let error = writer.error as NSError?
            throw BatchError.writer(error.map { "\($0.localizedDescription) [\($0.domain):\($0.code)] \($0.userInfo); output=\(width)x\(height)" } ?? "无法开始编码")
        }
        writer.startSession(atSourceTime: .zero)
        let marker = AVMutableMetadataItem()
        marker.keySpace = .quickTimeMetadata
        marker.key = "com.apple.quicktime.still-image-time" as NSString
        marker.value = NSNumber(value: Int8(-1))
        marker.dataType = kCMMetadataBaseDataType_SInt8 as String
        let frameCount = max(2, Int((configuration.duration * Double(fps)).rounded()))
        let midpoint = CMTime(value: Int64(frameCount / 2), timescale: fps)
        guard metadataAdaptor.append(AVTimedMetadataGroup(items: [marker], timeRange: CMTimeRange(start: midpoint, duration: CMTime(value: 1, timescale: fps)))) else {
            throw BatchError.metadata
        }
        metadataInput.markAsFinished()
        guard let pool = adaptor.pixelBufferPool else { throw BatchError.pixelBuffer }
        let context = CIContext(options: [.cacheIntermediates: false])
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        for i in 0..<frameCount {
            while !videoInput.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            var buffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer else { throw BatchError.pixelBuffer }
            context.render(renderer.frame(progress: Double(i) / Double(frameCount - 1)), to: buffer, bounds: bounds, colorSpace: colorSpace)
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(i), timescale: fps)) else {
                let error = writer.error as NSError?
                throw BatchError.writer(error.map { "\($0.localizedDescription) [\($0.domain):\($0.code)] \($0.userInfo)" } ?? "视频帧写入失败")
            }
        }
        videoInput.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            let error = writer.error as NSError?
            throw BatchError.writer(error.map { "\($0.localizedDescription) [\($0.domain):\($0.code)] \($0.userInfo)" } ?? "视频编码失败")
        }
    }

    static func writePhoto(frame: CIImage, identifier: String, outputURL: URL) throws {
        let context = CIContext(options: [.cacheIntermediates: false])
        guard let cgImage = context.createCGImage(frame, from: frame.extent),
              let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw BatchError.photoWrite
        }
        let properties: [CFString: Any] = [kCGImagePropertyMakerAppleDictionary: ["17": identifier], kCGImagePropertyOrientation: 1]
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw BatchError.photoWrite }
    }

    static func contentIdentifier(_ identifier: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.keySpace = .quickTimeMetadata
        item.key = "com.apple.quicktime.content.identifier" as NSString
        item.value = identifier as NSString
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        return item
    }

    static func validatePair(photoURL: URL, movieURL: URL, identifier: String) async throws {
        guard let source = CGImageSourceCreateWithURL(photoURL as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let maker = properties[kCGImagePropertyMakerAppleDictionary] as? [String: Any],
              maker["17"] as? String == identifier else {
            throw BatchError.metadata
        }
        let asset = AVURLAsset(url: movieURL)
        let metadata = try await asset.load(.metadata)
        let item = metadata.first { ($0.key as? String) == "com.apple.quicktime.content.identifier" }
        guard try await item?.load(.stringValue) == identifier,
              !(try await asset.loadTracks(withMediaType: .video)).isEmpty,
              !(try await asset.loadTracks(withMediaType: .metadata)).isEmpty else {
            throw BatchError.metadata
        }
    }

    static func stillMetadataInput() throws -> (AVAssetWriterInput, AVAssetWriterInputMetadataAdaptor) {
        let specification: [String: Any] = [
            kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: "mdta/com.apple.quicktime.still-image-time",
            kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: kCMMetadataBaseDataType_SInt8
        ]
        var description: CMFormatDescription?
        let status = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(
            allocator: kCFAllocatorDefault, metadataType: kCMMetadataFormatType_Boxed,
            metadataSpecifications: [specification] as CFArray, formatDescriptionOut: &description
        )
        guard status == noErr, let description else { throw BatchError.metadata }
        let input = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: description)
        return (input, AVAssetWriterInputMetadataAdaptor(assetWriterInput: input))
    }
}

struct MacStillRenderer {
    let source: CIImage
    let configuration: MotionConfiguration
    let outputSize: CGSize

    func frame(progress: Double) -> CIImage {
        let bounds = CGRect(origin: .zero, size: outputSize)
        let srcSize = source.extent.size
        let amount = configuration.motionIntensity
        let fill = max(outputSize.width / srcSize.width, outputSize.height / srcSize.height)
        let pose = StillCaptureTimeline.pose(for: configuration.motionEffect, progress: progress, strength: amount)
        let scale = fill * pose.zoom
        let scaled = CGSize(width: srcSize.width * scale, height: srcSize.height * scale)
        let transform = CGAffineTransform(translationX:
            (outputSize.width - scaled.width) / 2 + pose.x * outputSize.width,
            y: (outputSize.height - scaled.height) / 2 - pose.y * outputSize.height)
        var image = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).transformed(by: transform)
        if pose.degrees != 0 {
            let rotate = CGAffineTransform(translationX: bounds.midX, y: bounds.midY)
                .concatenating(CGAffineTransform(rotationAngle: -pose.degrees * .pi / 180))
                .concatenating(CGAffineTransform(translationX: -bounds.midX, y: -bounds.midY))
            image = image.transformed(by: rotate)
        }
        return image.cropped(to: bounds)
    }
}

enum BatchError: LocalizedError {
    case cancelled, notDirectory(String), badOutput, cannotRead(String), outputExists(String)
    case writerSetup, photoWrite, pixelBuffer, metadata, writer(String)
    var errorDescription: String? {
        switch self {
        case .cancelled: "已取消目录选择。"
        case .notDirectory(let path): "输入路径不是目录：\(path)"
        case .badOutput: "输出目录不能与输入目录相同或放在输入目录内部。"
        case .cannotRead(let path): "无法读取图片：\(path)"
        case .outputExists(let path): "输出文件已存在，为保护已有结果未覆盖：\(path)"
        case .writerSetup: "无法配置视频编码器。"
        case .photoWrite: "无法写入 Live Photo JPEG。"
        case .pixelBuffer: "无法创建视频帧缓冲区。"
        case .metadata: "无法写入 Live Photo 配对标记。"
        case .writer(let reason): "视频生成失败：\(reason)"
        }
    }
}
