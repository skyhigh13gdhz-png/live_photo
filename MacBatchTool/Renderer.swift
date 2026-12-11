import AppKit
import AVFoundation
import CoreImage
import ImageIO

struct StillMotionRenderer {
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let source: CIImage
    let configuration: MotionConfiguration
    let outputSize: CGSize
    private let spatialBase: CIImage?
    private let spatialDepthMap: CIImage?
    private let spatialForegroundMask: CIImage?

    init(sourceURL: URL, configuration: MotionConfiguration, maxDimension: Int? = nil,
         spatialAssets: SpatialParallaxAssets? = nil) throws {
        guard let imageSource = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(imageSource, 0, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            throw BatchToolError.cannotRead(sourceURL)
        }
        let oriented = CIImage(cgImage: cgImage, options: [.applyOrientationProperty: true])
        let normalized = oriented.transformed(by: CGAffineTransform(translationX: -oriented.extent.origin.x, y: -oriented.extent.origin.y))
        source = normalized.composited(over: CIImage(color: .white).cropped(to: normalized.extent))
        self.configuration = configuration
        let fullSize = configuration.canvasRatio.outputSize(for: normalized.extent.size)
        let scale = maxDimension.map { min(1, Double($0) / Double(max(fullSize.width, fullSize.height))) } ?? 1
        outputSize = CGSize(width: ceil(fullSize.width * scale / 16) * 16,
                            height: ceil(fullSize.height * scale / 16) * 16)

        if configuration.motionEffect == .spatialParallax {
            guard let spatialAssets else { throw BatchToolError.spatialDepthUnavailable }
            guard let depth = CIImage(contentsOf: spatialAssets.depthMapURL) else {
                throw BatchToolError.spatialDepthUnavailable
            }
            let foreground = spatialAssets.foregroundMaskURL.flatMap { CIImage(contentsOf: $0) }
            let sourceSize = source.extent.size
            let bounds = CGRect(origin: .zero, size: outputSize)
            let overscan = 1.025
            let scaleX = outputSize.width / sourceSize.width * overscan
            let scaleY = outputSize.height / sourceSize.height * overscan
            let translation = CGAffineTransform(
                translationX: (outputSize.width - sourceSize.width * scaleX) / 2,
                y: (outputSize.height - sourceSize.height * scaleY) / 2
            )
            func alignToOutput(_ image: CIImage) -> CIImage {
                let x = scaleX * sourceSize.width / image.extent.width
                let y = scaleY * sourceSize.height / image.extent.height
                return image.transformed(by: CGAffineTransform(scaleX: x, y: y))
                    .transformed(by: translation).cropped(to: bounds)
            }
            self.spatialBase = alignToOutput(source)
            self.spatialDepthMap = alignToOutput(depth)
            self.spatialForegroundMask = foreground.map(alignToOutput)
        } else {
            spatialBase = nil
            spatialDepthMap = nil
            spatialForegroundMask = nil
        }
    }

    func frame(progress: Double) -> CIImage {
        if configuration.motionEffect == .spatialParallax,
           let spatialBase, let spatialDepthMap {
            return spatialFrame(progress: progress, base: spatialBase, depth: spatialDepthMap,
                                foregroundMask: spatialForegroundMask)
        }
        let bounds = CGRect(origin: .zero, size: outputSize)
        let sourceSize = source.extent.size
        let fill = max(outputSize.width / sourceSize.width, outputSize.height / sourceSize.height)
        let pose = StillCaptureTimeline.pose(for: configuration.motionEffect, progress: progress,
                                             strength: configuration.motionIntensity)
        let scale = fill * pose.zoom
        let scaled = CGSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
        let translation = CGAffineTransform(
            translationX: (outputSize.width - scaled.width) / 2 + pose.x * outputSize.width,
            y: (outputSize.height - scaled.height) / 2 - pose.y * outputSize.height
        )
        var image = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).transformed(by: translation)
        if pose.degrees != 0 {
            let rotation = CGAffineTransform(translationX: bounds.midX, y: bounds.midY)
                .concatenating(CGAffineTransform(rotationAngle: -pose.degrees * .pi / 180))
                .concatenating(CGAffineTransform(translationX: -bounds.midX, y: -bounds.midY))
            image = image.transformed(by: rotation)
        }
        return image.cropped(to: bounds)
    }

    private func spatialFrame(progress: Double, base: CIImage, depth: CIImage,
                              foregroundMask: CIImage?) -> CIImage {
        let bounds = CGRect(origin: .zero, size: outputSize)
        let phase = sin(2 * .pi * min(max(progress, 0), 1))
        let direction = phase >= 0 ? 1.0 : -1.0
        let intensityScale = max(0.4, configuration.motionIntensity / 0.08)
        let amount = abs(phase) * intensityScale
        let displacement = depth.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0.5 * direction, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 0.12 * direction, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0.5, y: 0.5, z: 0.5, w: 1)
        ])
        let depthDisplacedBackground = base.applyingFilter("CIDisplacementDistortion", parameters: [
            "inputDisplacementImage": displacement,
            kCIInputScaleKey: outputSize.width * 0.025 * amount
        ]).cropped(to: bounds)
        let movedBackground = depthDisplacedBackground.transformed(by: CGAffineTransform(
            translationX: phase * outputSize.width * 0.0045 * intensityScale,
            y: phase * outputSize.height * 0.0015 * intensityScale
        )).cropped(to: bounds)

        guard let foregroundMask else { return movedBackground }
        let maskExpansion = max(4, min(12, outputSize.width * 0.008))
        let expandedMask = foregroundMask.applyingFilter("CIMorphologyMaximum", parameters: [
            kCIInputRadiusKey: maskExpansion
        ])
        let softMask = expandedMask.applyingFilter("CIGaussianBlur", parameters: [
            kCIInputRadiusKey: 0.6
        ]).cropped(to: bounds)
        return base.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: movedBackground,
            kCIInputMaskImageKey: softMask
        ]).cropped(to: bounds)
    }
}

struct MovieWriter {
    static let fps: Int32 = 30

    static func frameCount(for duration: Double) -> Int {
        max(2, Int((duration * Double(fps)).rounded()))
    }

    static func stillFrameProgress(for duration: Double) -> Double {
        let count = frameCount(for: duration)
        return Double(count / 2) / Double(count - 1)
    }

    static func write(renderer: StillMotionRenderer, duration: Double, url: URL,
                      identifier: String? = nil, livePhotoMarker: Bool = false) async throws {
        let width = Int(renderer.outputSize.width), height = Int(renderer.outputSize.height)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        if let identifier { writer.metadata = [contentIdentifier(identifier)] }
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
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferMetalCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ])
        guard writer.canAdd(input) else { throw BatchToolError.encoderSetup }
        writer.add(input)
        var metadataInput: AVAssetWriterInput?
        var metadataAdaptor: AVAssetWriterInputMetadataAdaptor?
        if livePhotoMarker {
            guard identifier != nil else { throw BatchToolError.pairMetadata }
            let pair = try stillMetadataInput()
            guard writer.canAdd(pair.0) else { throw BatchToolError.encoderSetup }
            writer.add(pair.0); metadataInput = pair.0; metadataAdaptor = pair.1
        }
        guard writer.startWriting() else { throw BatchToolError.encoding(writer.error?.localizedDescription ?? "无法开始编码") }
        writer.startSession(atSourceTime: .zero)
        let frameCount = Self.frameCount(for: duration)
        if let metadataInput, let metadataAdaptor {
            let marker = AVMutableMetadataItem()
            marker.keySpace = .quickTimeMetadata
            marker.key = "com.apple.quicktime.still-image-time" as NSString
            marker.value = NSNumber(value: Int8(-1))
            marker.dataType = kCMMetadataBaseDataType_SInt8 as String
            let time = CMTime(value: Int64(frameCount / 2), timescale: fps)
            guard metadataAdaptor.append(AVTimedMetadataGroup(items: [marker], timeRange: CMTimeRange(start: time, duration: CMTime(value: 1, timescale: fps)))) else {
                throw BatchToolError.pairMetadata
            }
            metadataInput.markAsFinished()
        }
        guard let pool = adaptor.pixelBufferPool else { throw BatchToolError.pixelBuffer }
        let context = CIContext(options: [.cacheIntermediates: false])
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        for index in 0..<frameCount {
            try Task.checkCancellation()
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(3)) }
            var optionalBuffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &optionalBuffer) == kCVReturnSuccess,
                  let buffer = optionalBuffer else { throw BatchToolError.pixelBuffer }
            context.render(renderer.frame(progress: Double(index) / Double(frameCount - 1)), to: buffer,
                           bounds: bounds, colorSpace: StillMotionRenderer.colorSpace)
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(index), timescale: fps)) else {
                throw BatchToolError.encoding(writer.error?.localizedDescription ?? "视频帧写入失败")
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw BatchToolError.encoding(writer.error?.localizedDescription ?? "视频编码失败") }
    }

    static func contentIdentifier(_ id: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.keySpace = .quickTimeMetadata
        item.key = "com.apple.quicktime.content.identifier" as NSString
        item.value = id as NSString
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        return item
    }

    private static func stillMetadataInput() throws -> (AVAssetWriterInput, AVAssetWriterInputMetadataAdaptor) {
        let spec: [String: Any] = [
            kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: "mdta/com.apple.quicktime.still-image-time",
            kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: kCMMetadataBaseDataType_SInt8
        ]
        var description: CMFormatDescription?
        let status = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(
            allocator: kCFAllocatorDefault, metadataType: kCMMetadataFormatType_Boxed,
            metadataSpecifications: [spec] as CFArray, formatDescriptionOut: &description)
        guard status == noErr, let description else { throw BatchToolError.pairMetadata }
        let input = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: description)
        return (input, AVAssetWriterInputMetadataAdaptor(assetWriterInput: input))
    }
}

enum BatchToolError: LocalizedError {
    case cannotRead(URL), encoderSetup, pixelBuffer, pairMetadata, encoding(String), outputExists(URL), noImages
    case spatialModelUnavailable, spatialDepthUnavailable
    var errorDescription: String? {
        switch self {
        case .cannotRead(let url): "无法读取图片：\(url.lastPathComponent)"
        case .encoderSetup: "无法配置 H.264 编码器。"
        case .pixelBuffer: "无法分配视频帧缓冲区。"
        case .pairMetadata: "Live Photo 配对元数据写入或校验失败。"
        case .encoding(let reason): "视频编码失败：\(reason)"
        case .outputExists(let url): "输出文件已存在：\(url.lastPathComponent)"
        case .noImages: "所选目录没有受支持的图片。"
        case .spatialModelUnavailable: "空间视差模型缺失，请重新安装包含模型的 Mac 工具。"
        case .spatialDepthUnavailable: "无法为这张图片生成有效深度图。"
        }
    }
}
