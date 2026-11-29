import XCTest
import UIKit
@testable import LivePhotoApp

final class MotionCurveTests: XCTestCase {
    func testStablePushEndpoints() throws {
        let smoothAtStart = StablePushRenderer.smooth(0)
        let smoothAtEnd = StablePushRenderer.smooth(1)
        XCTAssertEqual(1 + 0.075 * smoothAtStart, 1, accuracy: 0.000_001)
        XCTAssertEqual(1 + 0.075 * smoothAtEnd, 1.075, accuracy: 0.000_001)
    }

    func testMotionCurveClampsAndHasSmoothMidpoint() {
        XCTAssertEqual(StablePushRenderer.smooth(-1), 0)
        XCTAssertEqual(StablePushRenderer.smooth(0.5), 0.5, accuracy: 0.000_001)
        XCTAssertEqual(StablePushRenderer.smooth(2), 1)
    }

    func testRandomScopeResolvesToRequestedEffectType() {
        var configuration = MotionConfiguration()
        for scope in RandomScope.allCases {
            configuration.randomScope = scope
            let resolved = configuration.resolvedForExport()
            switch scope {
            case .combined: XCTAssertEqual(resolved.mode, .combined)
            case .motion: XCTAssertEqual(resolved.mode, .motion)
            case .shape: XCTAssertEqual(resolved.mode, .shape)
            }
        }
    }

    func testCanvasRatioPresetsAndOriginalRatio() {
        XCTAssertEqual(
            CanvasRatio.original.outputSize(for: CGSize(width: 3000, height: 4000)),
            CGSize(width: 1440, height: 1920)
        )
        XCTAssertEqual(
            CanvasRatio.original.outputSize(for: CGSize(width: 4000, height: 3000)),
            CGSize(width: 1920, height: 1440)
        )
        XCTAssertEqual(
            CanvasRatio.portrait9x16.outputSize(for: CGSize(width: 3000, height: 4000)),
            CGSize(width: 1080, height: 1920)
        )
        XCTAssertEqual(
            CanvasRatio.portrait4x5.outputSize(for: CGSize(width: 3000, height: 4000)),
            CGSize(width: 1536, height: 1920)
        )
        XCTAssertEqual(
            CanvasRatio.square.outputSize(for: CGSize(width: 3000, height: 4000)),
            CGSize(width: 1440, height: 1440)
        )
    }

    func testEveryMotionAndShapeCombinationKeepsOutputOpaque() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1600, height: 900))
            .image { context in
                UIColor.systemOrange.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 1600, height: 900))
            }

        let outputSize = CGSize(width: 108, height: 192)
        let context = CIContext(options: [.cacheIntermediates: false])
        for motion in MotionEffect.basicCases {
            for shape in ShapeEffect.allCases {
                var configuration = MotionConfiguration()
                configuration.mode = .combined
                configuration.motionEffect = motion
                configuration.shapeEffect = shape
                configuration.motionIntensity = MotionConfiguration.motionIntensityRange.upperBound
                configuration.shapeIntensity = MotionConfiguration.shapeIntensityRange.upperBound
                let renderer = try StablePushRenderer(
                    image: image,
                    configuration: configuration,
                    outputSize: outputSize
                )
                for progress in [0.0, 0.5, 1.0] {
                    let frame = renderer.frame(progress: progress)
                    XCTAssertEqual(frame.extent, CGRect(origin: .zero, size: outputSize))
                    var pixels = [UInt8](repeating: 0, count: Int(outputSize.width * outputSize.height * 4))
                    context.render(
                        frame,
                        toBitmap: &pixels,
                        rowBytes: Int(outputSize.width) * 4,
                        bounds: frame.extent,
                        format: .RGBA8,
                        colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
                    )
                    let width = Int(outputSize.width)
                    let height = Int(outputSize.height)
                    let cornerOffsets = [0, (width - 1) * 4, (height - 1) * width * 4, ((height * width) - 1) * 4]
                    XCTAssertTrue(
                        cornerOffsets.allSatisfy { offset in
                            pixels[offset] >= 200
                                && pixels[offset + 1] >= 70
                                && pixels[offset + 2] <= 60
                                && pixels[offset + 3] >= 250
                        },
                        "\(motion.title) + \(shape.title) 在 \(progress) 时露出非素材背景"
                    )
                }
            }
        }
    }

    func testStillCollectionResolvesOnlySelectedEffects() {
        var configuration = MotionConfiguration()
        configuration.mode = .stillCollection
        configuration.selectedStillEffects = [.fastPush]
        for _ in 0..<30 {
            let resolved = configuration.resolvedForExport()
            XCTAssertEqual(resolved.mode, .motion)
            XCTAssertEqual(resolved.motionEffect, .fastPush)
            XCTAssertEqual(resolved.motionIntensity, 0.18, accuracy: 0.000_001)
        }
        configuration.selectedStillEffects = [.handheld1, .returnPan7]
        let selected = Set((0..<100).map { _ in configuration.resolvedForExport().motionEffect })
        XCTAssertEqual(selected, [.handheld1, .returnPan7])
    }

    func testStillPathsFollowMeasuredDirections() {
        let pullOut4 = StillCaptureTimeline.pose(for: .overhead4, progress: 0, strength: 0.08).zoom
        let pullOut4End = StillCaptureTimeline.pose(for: .overhead4, progress: 1, strength: 0.08).zoom
        XCTAssertGreaterThan(pullOut4, pullOut4End)
        let pullOut8 = StillCaptureTimeline.pose(for: .subtle8, progress: 0, strength: 0.08).zoom
        let pullOut8End = StillCaptureTimeline.pose(for: .subtle8, progress: 1, strength: 0.08).zoom
        XCTAssertGreaterThan(pullOut8, pullOut8End)
        let return7 = StillCaptureTimeline.pose(for: .returnPan7, progress: 0.45, strength: 0.08).x
        let return7End = StillCaptureTimeline.pose(for: .returnPan7, progress: 1, strength: 0.08).x
        XCTAssertNotEqual(return7, return7End)
        let gentleAtTwoSeconds = StillCaptureTimeline.pose(for: .gentleDrift, progress: 2.0 / 3.0, strength: 0.08)
        let gentleAtLater = StillCaptureTimeline.pose(for: .gentleDrift, progress: 2.3 / 3.0, strength: 0.08)
        XCTAssertNotEqual(gentleAtTwoSeconds.zoom, gentleAtLater.zoom, accuracy: 0.001)
    }

    func testReturnPan7KeepsMovingThroughFormerPlateau() {
        let at125 = StillCaptureTimeline.pose(for: .returnPan7, progress: 1.25 / 2.75, strength: 0.08)
        let at150 = StillCaptureTimeline.pose(for: .returnPan7, progress: 1.50 / 2.75, strength: 0.08)
        let at175 = StillCaptureTimeline.pose(for: .returnPan7, progress: 1.75 / 2.75, strength: 0.08)
        XCTAssertNotEqual(at125.x, at150.x, accuracy: 0.001)
        XCTAssertGreaterThan(at175.x, at150.x)
    }

    @MainActor
    func testStillPreviewUsesSameResolvedEffectAsExport() {
        let model = ComposerModel()
        model.images = [UIImage(), UIImage(), UIImage()]
        model.configuration.mode = .stillCollection
        model.configuration.selectedStillEffects = [.fastPush, .gentleDrift, .overhead4]
        model.randomizeAll()
        for index in model.images.indices {
            model.selectedIndex = index
            XCTAssertEqual(model.previewConfiguration.motionEffect,
                           model.configurationForExport(at: index).motionEffect)
            XCTAssertEqual(model.previewConfiguration.motionIntensity,
                           model.configurationForExport(at: index).motionIntensity,
                           accuracy: 0.000_001)
        }
    }

    @MainActor
    func testRandomDurationIsPerPhotoAndMatchesExport() {
        let model = ComposerModel()
        model.images = [UIImage(), UIImage(), UIImage()]
        model.configuration.randomizeDuration = true
        model.randomizeAll()
        for index in model.images.indices {
            model.selectedIndex = index
            let duration = model.previewConfiguration.duration
            XCTAssertEqual(duration, model.configurationForExport(at: index).duration)
            XCTAssertTrue(MotionConfiguration.naturalDurationFrames.contains(Int((duration * 30).rounded())))
        }
        model.configuration.randomizeDuration = false
        XCTAssertEqual(model.configurationForExport(at: 0).duration, 3)
    }

    func testStillPresetsKeepImageAtCorners() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300))
            .image { context in
                UIColor.systemOrange.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
            }
        let outputSize = CGSize(width: 160, height: 120)
        let context = CIContext(options: [.cacheIntermediates: false])
        for effect in MotionEffect.stillCases {
            var configuration = MotionConfiguration()
            configuration.mode = .motion
            configuration.motionEffect = effect
            configuration.motionIntensity = effect.stillDefaultIntensity
            let renderer = try StablePushRenderer(image: image, configuration: configuration, outputSize: outputSize)
            for progress in [0.0, 0.25, 0.5, 0.75, 1.0] {
                let frame = renderer.frame(progress: progress)
                var pixels = [UInt8](repeating: 0, count: 160 * 120 * 4)
                context.render(frame, toBitmap: &pixels, rowBytes: 160 * 4, bounds: frame.extent,
                               format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
                for offset in [0, 159 * 4, 119 * 160 * 4, (120 * 160 - 1) * 4] {
                    XCTAssertGreaterThanOrEqual(pixels[offset], 200, "\(effect.title) 在 \(progress) 露出背景")
                    XCTAssertGreaterThanOrEqual(pixels[offset + 3], 250)
                }
            }
        }
    }

    func testGeneratedPairPassesValidation() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1200))
            .image { context in
                UIColor.systemIndigo.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 900, height: 1200))
                UIColor.white.setFill()
                context.fill(CGRect(x: 200, y: 200, width: 500, height: 800))
            }
        let resources = try await LivePhotoGenerator().generate(from: image) { _ in }
        defer {
            try? FileManager.default.removeItem(
                at: resources.photoURL.deletingLastPathComponent()
            )
        }

        XCTAssertEqual(resources.outputSize, CGSize(width: 1440, height: 1920))
        try await LivePhotoValidator.validate(resources)
    }
}
