import Foundation

/// Deterministic 2-D paths fitted to the two demonstrations and eight iPhone still-life exports.
enum StillCaptureTimeline {
    struct Pose {
        let zoom: Double
        let x: Double       // Fraction of output width, positive right.
        let y: Double       // Fraction of output height, positive down.
        let degrees: Double // Clockwise on the top-down screen.
    }

    // Each measured row: content scale relative to the first frame, x/192, y/144, rotation degrees.
    // Samples are 0.25 seconds apart; the full path is normalized to the chosen export duration.
    private static let measured: [[[Double]]] = [
        [ // 1.mov
            [1.0000, 0.0, 0.0, 0.0],
            [1.0000, 0.0, 0.0, 0.0],
            [1.0101, 0.0, 0.0, 0.0],
            [1.0000, -1.0, 0.0, 0.0],
            [1.0000, -2.0, 0.0, 0.0],
            [1.0101, -3.0, -1.0, 0.6],
            [1.0101, -3.0, -1.0, 0.6],
            [1.0204, -3.0, -1.0, 0.6],
            [1.0204, -4.0, -2.0, 0.6],
            [1.0204, -5.0, -3.0, 0.6],
            [1.0204, -3.0, -2.0, 0.6],
            [1.0204, -4.0, -3.0, 0.6],
        ],
        [ // 2.mov
            [1.0000, 0.0, 0.0, 0.0],
            [1.0000, 0.0, -1.0, 0.0],
            [1.0000, 0.0, -1.0, -0.3],
            [1.0000, -2.0, -1.0, 0.0],
            [1.0000, -3.0, -1.0, 0.0],
            [1.0000, -3.0, -1.0, -0.3],
            [1.0000, -3.0, -1.0, -0.3],
            [0.9901, -3.0, -1.0, -0.3],
            [0.9901, -2.0, -1.0, 0.0],
            [1.0000, -1.0, 0.0, -0.3],
            [0.9901, -2.0, 0.0, -0.6],
            [0.9901, -2.0, 0.0, -0.3],
        ],
        [ // 3.mov
            [1.0000, 0.0, 0.0, 0.0],
            [1.0000, -1.0, 0.0, 0.0],
            [1.0000, -2.0, 0.0, 0.0],
            [1.0000, -2.0, 0.0, 0.0],
            [1.0000, -2.0, 0.0, -0.3],
            [1.0000, -2.0, 0.0, -0.6],
            [1.0000, -3.0, 1.0, -0.6],
            [0.9901, -3.0, 2.0, -0.6],
            [0.9901, -3.0, 4.0, -0.6],
        ],
        [ // 4.mov
            [1.0000, 0.0, 0.0, 0.0],
            [0.9901, 2.0, 0.0, 0.0],
            [0.9804, 3.0, -1.0, 0.0],
            [0.9524, 0.0, 0.0, 0.0],
            [0.9434, 0.0, 0.0, 0.0],
            [0.9434, 3.0, 1.0, 0.0],
            [0.9259, 2.0, 2.0, 0.0],
            [0.9174, 3.0, 1.0, 0.0],
            [0.9091, 5.0, 1.0, 0.0],
            [0.8929, 6.0, 0.0, 0.0],
            [0.8850, 5.0, 1.0, -0.3],
            [0.8696, 4.0, 0.0, -0.3],
        ],
        [ // 5.mov
            [1.0000, 0.0, 0.0, 0.0],
            [1.0000, -3.0, 1.0, 0.0],
            [1.0000, -3.0, 0.0, 0.0],
            [1.0000, -2.0, -1.0, 0.0],
            [1.0101, -3.0, -1.0, -0.3],
            [1.0101, -3.0, -1.0, -0.3],
            [1.0101, -1.0, -1.0, 0.0],
            [1.0000, 2.0, 0.0, -0.6],
            [1.0101, 1.0, 1.0, -0.6],
            [1.0000, -1.0, 2.0, -0.6],
            [1.0101, -1.0, 2.0, -0.3],
            [1.0101, -1.0, 3.0, -0.6],
        ],
        [ // 6.mov
            [1.0000, 0.0, 0.0, 0.0],
            [1.0101, 0.0, 1.0, 0.6],
            [1.0204, 3.0, 1.0, 0.6],
            [1.0204, 2.0, 2.0, 0.6],
            [1.0204, 3.0, 2.0, 0.6],
            [1.0309, 5.0, 2.0, 0.6],
            [1.0309, 5.0, 3.0, 0.6],
            [1.0309, 5.0, 2.0, 0.6],
            [1.0417, 8.0, 2.0, 0.6],
            [1.0638, 11.0, -1.0, 0.6],
            [1.0753, 11.0, -1.0, 0.6],
            [1.0526, 12.0, -2.0, 0.6],
        ],
        [ // 7.mov
            [1.0000, 0.0, 0.0, 0.0],
            [1.0101, -2.577, -1.149, -0.156],
            [1.0153, -5.986, -0.724, -0.469],
            [1.0388, -10.838, -0.109, -0.500],
            [1.0608, -14.157, 0.231, -0.656],
            [1.0822, -14.366, 1.912, -0.969],
            [1.0881, -13.891, 2.891, -1.000],
            [1.0862, -11.165, 2.978, -1.000],
            [1.0866, -7.741, 3.120, -0.969],
            [1.0934, -7.736, 3.730, -0.656],
            [1.1108, -8.039, 4.443, -0.469],
            [1.1173, -7.489, 5.269, 0.000],
        ],
        [ // 8.mov
            [1.0000, 0.0, 0.0, 0.0],
            [0.9901, -2.0, 0.0, 0.0],
            [0.9901, -4.0, 0.0, -0.3],
            [0.9804, -5.0, 0.0, 0.0],
            [0.9804, -5.0, 1.0, 0.0],
            [0.9804, -4.0, 0.0, 0.3],
            [0.9709, -2.0, 0.0, 0.6],
            [0.9524, -2.0, -2.0, 0.6],
            [0.9524, -4.0, -3.0, 0.6],
            [0.9615, -5.0, -3.0, 0.6],
            [0.9615, -4.0, -2.0, 0.6],
            [0.9615, -4.0, -1.0, 0.6],
        ],
    ]
    private static let minimumZoom: [Double] = [1.055, 1.050, 1.060, 1.040, 1.055, 1.080, 1.100, 1.045]

    private static let gentle: [[Double]] = [
        [0, 0.962, 7, 6], [0.375, 0.971, 7, 6], [0.75, 1, 0, 0],
        [1.25, 1.020, -1, -8], [1.70, 1.015, -1, -12],
        [1.85, 0.970, 5, -9], [2.05, 0.943, 6, -8], [2.4, 0.943, 6, -8]
    ]

    static func pose(for effect: MotionEffect, progress: Double, strength: Double) -> Pose {
        let t = min(max(progress, 0), 1)
        if effect == .spatialParallax { return Pose(zoom: 1, x: 0, y: 0, degrees: 0) }
        if effect == .fastPush { return fast(t, strength) }
        if effect == .gentleDrift { return gentleDrift(t, strength) }
        guard let index = MotionEffect.stillCases.firstIndex(of: effect), index >= 2 else {
            return Pose(zoom: 1, x: 0, y: 0, degrees: 0)
        }
        return measuredPose(index - 2, t, strength)
    }

    private static func fast(_ t: Double, _ strength: Double) -> Pose {
        let pushEnd = 0.4 / 3.0, retreatStart = 2.1 / 3.0, retreatEnd = 2.4 / 3.0
        let level: Double
        if t < pushEnd { level = smooth(t / pushEnd) }
        else if t < retreatStart { level = 1 }
        else if t < retreatEnd { level = 1 - smooth((t - retreatStart) / (retreatEnd - retreatStart)) }
        else { level = 0 }
        let amount = max(0, strength)
        let amplitude = min(0.0045, amount * 0.02) * level
        let x = amplitude * (sin(2 * .pi * 2.7 * t) + 0.15 * sin(2 * .pi * 4.8 * t))
        let y = amplitude * 0.55 * (sin(2 * .pi * 2.3 * t + 0.7) - sin(0.7))
        return Pose(zoom: 1 + amount * level, x: x, y: y, degrees: 0)
    }

    private static func gentleDrift(_ t: Double, _ strength: Double) -> Pose {
        let seconds = t * 2.4
        var left = 0
        while left < gentle.count - 2 && seconds > gentle[left + 1][0] { left += 1 }
        let scale = gentleChannel(left, seconds, 1)
        let dx = gentleChannel(left, seconds, 2)
        let dy = gentleChannel(left, seconds, 3)
        let intensity = max(0, strength) / 0.08
        return Pose(zoom: 1 + (1.08 * scale / 0.943 - 1) * intensity,
                    x: (dx - 2.5) / 144 * intensity,
                    y: (dy + 3) / 284 * intensity,
                    degrees: 0)
    }

    private static func gentleChannel(_ left: Int, _ seconds: Double, _ channel: Int) -> Double {
        let a = gentle[left], b = gentle[left + 1]
        let span = b[0] - a[0], t = min(max((seconds - a[0]) / span, 0), 1)
        let ta = gentleSlope(left, channel), tb = gentleSlope(left + 1, channel)
        let t2 = t * t, t3 = t2 * t
        return (2*t3 - 3*t2 + 1)*a[channel] + (t3 - 2*t2 + t)*span*ta
            + (-2*t3 + 3*t2)*b[channel] + (t3 - t2)*span*tb
    }

    private static func gentleSlope(_ key: Int, _ channel: Int) -> Double {
        if key == 0 { return (gentle[1][channel] - gentle[0][channel]) / (gentle[1][0] - gentle[0][0]) }
        if key == gentle.count - 1 { return 0 }
        let before = gentle[key - 1], here = gentle[key], after = gentle[key + 1]
        let previous = (here[channel] - before[channel]) / (here[0] - before[0])
        let next = (after[channel] - here[channel]) / (after[0] - here[0])
        guard previous * next > 0 else { return 0 }
        return 2 * previous * next / (previous + next)
    }

    private static func measuredPose(_ index: Int, _ progress: Double, _ strength: Double) -> Pose {
        let keys = measured[index]
        let position = progress * Double(keys.count - 1)
        let left = min(keys.count - 2, Int(position))
        let fraction = position - Double(left)
        let smoothReturn = index == 6
        let scale = channel(keys, left, fraction, 0, allowOvershoot: smoothReturn)
        let dx = channel(keys, left, fraction, 1, allowOvershoot: smoothReturn)
        let dy = channel(keys, left, fraction, 2, allowOvershoot: smoothReturn)
        let angle = channel(keys, left, fraction, 3, allowOvershoot: smoothReturn)
        let minScale = keys.map { $0[0] }.min() ?? 1
        let xs = keys.map { $0[1] }, ys = keys.map { $0[2] }
        let centerX = ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2
        let centerY = ((ys.min() ?? 0) + (ys.max() ?? 0)) / 2
        let intensity = max(0, strength) / 0.08
        return Pose(zoom: 1 + (minimumZoom[index] * scale / minScale - 1) * intensity,
                    x: (dx - centerX) / 192 * intensity,
                    y: (dy - centerY) / 144 * intensity,
                    degrees: angle * intensity)
    }

    private static func channel(_ keys: [[Double]], _ left: Int, _ t: Double, _ channel: Int,
                                allowOvershoot: Bool) -> Double {
        let a = keys[left][channel], b = keys[left + 1][channel]
        let before = keys[max(0, left - 1)][channel]
        let after = keys[min(keys.count - 1, left + 2)][channel]
        let tangentA = (b - before) * 0.5, tangentB = (after - a) * 0.5
        let t2 = t * t, t3 = t2 * t
        let value = (2*t3 - 3*t2 + 1)*a + (t3 - 2*t2 + t)*tangentA
            + (-2*t3 + 3*t2)*b + (t3 - t2)*tangentB
        return allowOvershoot ? value : min(max(value, min(a, b)), max(a, b))
    }

    private static func smooth(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
