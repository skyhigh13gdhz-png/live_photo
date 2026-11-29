package com.livephoto.motion;

/** Measured, deterministic camera paths from eight iPhone handheld still-life exports. */
final class HandheldStillTimeline {
    // Each row is [relative content scale, x at 192 px, y at 144 px, rotation in degrees].
    // Reference is the first export frame; samples are spaced 0.25 seconds apart.
    private static final float[][][] KEYS = {        { // 1.mov
            {1.0000f, 0.0f, 0.0f, 0.0f},
            {1.0000f, 0.0f, 0.0f, 0.0f},
            {1.0101f, 0.0f, 0.0f, 0.0f},
            {1.0000f, -1.0f, 0.0f, 0.0f},
            {1.0000f, -2.0f, 0.0f, 0.0f},
            {1.0101f, -3.0f, -1.0f, 0.6f},
            {1.0101f, -3.0f, -1.0f, 0.6f},
            {1.0204f, -3.0f, -1.0f, 0.6f},
            {1.0204f, -4.0f, -2.0f, 0.6f},
            {1.0204f, -5.0f, -3.0f, 0.6f},
            {1.0204f, -3.0f, -2.0f, 0.6f},
            {1.0204f, -4.0f, -3.0f, 0.6f},
        },
        { // 2.mov
            {1.0000f, 0.0f, 0.0f, 0.0f},
            {1.0000f, 0.0f, -1.0f, 0.0f},
            {1.0000f, 0.0f, -1.0f, -0.3f},
            {1.0000f, -2.0f, -1.0f, 0.0f},
            {1.0000f, -3.0f, -1.0f, 0.0f},
            {1.0000f, -3.0f, -1.0f, -0.3f},
            {1.0000f, -3.0f, -1.0f, -0.3f},
            {0.9901f, -3.0f, -1.0f, -0.3f},
            {0.9901f, -2.0f, -1.0f, 0.0f},
            {1.0000f, -1.0f, 0.0f, -0.3f},
            {0.9901f, -2.0f, 0.0f, -0.6f},
            {0.9901f, -2.0f, 0.0f, -0.3f},
        },
        { // 3.mov
            {1.0000f, 0.0f, 0.0f, 0.0f},
            {1.0000f, -1.0f, 0.0f, 0.0f},
            {1.0000f, -2.0f, 0.0f, 0.0f},
            {1.0000f, -2.0f, 0.0f, 0.0f},
            {1.0000f, -2.0f, 0.0f, -0.3f},
            {1.0000f, -2.0f, 0.0f, -0.6f},
            {1.0000f, -3.0f, 1.0f, -0.6f},
            {0.9901f, -3.0f, 2.0f, -0.6f},
            {0.9901f, -3.0f, 4.0f, -0.6f},
        },
        { // 4.mov
            {1.0000f, 0.0f, 0.0f, 0.0f},
            {0.9901f, 2.0f, 0.0f, 0.0f},
            {0.9804f, 3.0f, -1.0f, 0.0f},
            {0.9524f, 0.0f, 0.0f, 0.0f},
            {0.9434f, 0.0f, 0.0f, 0.0f},
            {0.9434f, 3.0f, 1.0f, 0.0f},
            {0.9259f, 2.0f, 2.0f, 0.0f},
            {0.9174f, 3.0f, 1.0f, 0.0f},
            {0.9091f, 5.0f, 1.0f, 0.0f},
            {0.8929f, 6.0f, 0.0f, 0.0f},
            {0.8850f, 5.0f, 1.0f, -0.3f},
            {0.8696f, 4.0f, 0.0f, -0.3f},
        },
        { // 5.mov
            {1.0000f, 0.0f, 0.0f, 0.0f},
            {1.0000f, -3.0f, 1.0f, 0.0f},
            {1.0000f, -3.0f, 0.0f, 0.0f},
            {1.0000f, -2.0f, -1.0f, 0.0f},
            {1.0101f, -3.0f, -1.0f, -0.3f},
            {1.0101f, -3.0f, -1.0f, -0.3f},
            {1.0101f, -1.0f, -1.0f, 0.0f},
            {1.0000f, 2.0f, 0.0f, -0.6f},
            {1.0101f, 1.0f, 1.0f, -0.6f},
            {1.0000f, -1.0f, 2.0f, -0.6f},
            {1.0101f, -1.0f, 2.0f, -0.3f},
            {1.0101f, -1.0f, 3.0f, -0.6f},
        },
        { // 6.mov
            {1.0000f, 0.0f, 0.0f, 0.0f},
            {1.0101f, 0.0f, 1.0f, 0.6f},
            {1.0204f, 3.0f, 1.0f, 0.6f},
            {1.0204f, 2.0f, 2.0f, 0.6f},
            {1.0204f, 3.0f, 2.0f, 0.6f},
            {1.0309f, 5.0f, 2.0f, 0.6f},
            {1.0309f, 5.0f, 3.0f, 0.6f},
            {1.0309f, 5.0f, 2.0f, 0.6f},
            {1.0417f, 8.0f, 2.0f, 0.6f},
            {1.0638f, 11.0f, -1.0f, 0.6f},
            {1.0753f, 11.0f, -1.0f, 0.6f},
            {1.0526f, 12.0f, -2.0f, 0.6f},
        },
        { // 7.mov
            {1.0000f, 0.0f, 0.0f, 0.0f},
            {1.0101f, -2.577f, -1.149f, -0.156f},
            {1.0153f, -5.986f, -0.724f, -0.469f},
            {1.0388f, -10.838f, -0.109f, -0.500f},
            {1.0608f, -14.157f, 0.231f, -0.656f},
            {1.0822f, -14.366f, 1.912f, -0.969f},
            {1.0881f, -13.891f, 2.891f, -1.000f},
            {1.0862f, -11.165f, 2.978f, -1.000f},
            {1.0866f, -7.741f, 3.120f, -0.969f},
            {1.0934f, -7.736f, 3.730f, -0.656f},
            {1.1108f, -8.039f, 4.443f, -0.469f},
            {1.1173f, -7.489f, 5.269f, 0.000f},
        },
        { // 8.mov
            {1.0000f, 0.0f, 0.0f, 0.0f},
            {0.9901f, -2.0f, 0.0f, 0.0f},
            {0.9901f, -4.0f, 0.0f, -0.3f},
            {0.9804f, -5.0f, 0.0f, 0.0f},
            {0.9804f, -5.0f, 1.0f, 0.0f},
            {0.9804f, -4.0f, 0.0f, 0.3f},
            {0.9709f, -2.0f, 0.0f, 0.6f},
            {0.9524f, -2.0f, -2.0f, 0.6f},
            {0.9524f, -4.0f, -3.0f, 0.6f},
            {0.9615f, -5.0f, -3.0f, 0.6f},
            {0.9615f, -4.0f, -2.0f, 0.6f},
            {0.9615f, -4.0f, -1.0f, 0.6f},
        },
    };
    private static final float[] MIN_ZOOM = {1.055f, 1.050f, 1.060f, 1.040f, 1.055f, 1.080f, 1.100f, 1.045f};

    static final class Pose {
        final float zoom, x, y, degrees;
        Pose(float zoom, float x, float y, float degrees) {
            this.zoom = zoom; this.x = x; this.y = y; this.degrees = degrees;
        }
    }

    static Pose at(int motion, float progress, float strength) {
        int index = motion - 9;
        if (index < 0 || index >= KEYS.length) throw new IllegalArgumentException("Unknown still preset " + motion);
        float[][] keys = KEYS[index];
        float position = clamp(progress) * (keys.length - 1);
        int left = Math.min(keys.length - 2, (int) position);
        float fraction = position - left;
        boolean smoothReturn = index == 6;
        float relativeScale = channel(keys, left, fraction, 0, smoothReturn);
        float dx = channel(keys, left, fraction, 1, smoothReturn);
        float dy = channel(keys, left, fraction, 2, smoothReturn);
        float rotation = channel(keys, left, fraction, 3, smoothReturn);
        float minScale = Float.MAX_VALUE, minX = Float.MAX_VALUE, maxX = -Float.MAX_VALUE;
        float minY = Float.MAX_VALUE, maxY = -Float.MAX_VALUE;
        for (float[] key : keys) {
            minScale = Math.min(minScale, key[0]);
            minX = Math.min(minX, key[1]); maxX = Math.max(maxX, key[1]);
            minY = Math.min(minY, key[2]); maxY = Math.max(maxY, key[2]);
        }
        float intensity = Math.max(0f, strength) / .08f;
        float zoom = 1f + (MIN_ZOOM[index] * relativeScale / minScale - 1f) * intensity;
        float x = (dx - (minX + maxX) / 2f) / 192f * intensity;
        float y = (dy - (minY + maxY) / 2f) / 144f * intensity;
        return new Pose(zoom, x, y, rotation * intensity);
    }

    private static float channel(float[][] keys, int left, float t, int channel, boolean allowOvershoot) {
        // Cubic Hermite interpolation follows measured keyframes without periodic fake shake.
        float a = keys[left][channel], b = keys[left + 1][channel];
        float before = keys[Math.max(0, left - 1)][channel];
        float after = keys[Math.min(keys.length - 1, left + 2)][channel];
        float tangentA = (b - before) * .5f;
        float tangentB = (after - a) * .5f;
        float t2 = t * t, t3 = t2 * t;
        float value = (2*t3 - 3*t2 + 1)*a + (t3 - 2*t2 + t)*tangentA
                + (-2*t3 + 3*t2)*b + (t3 - t2)*tangentB;
        return allowOvershoot ? value : Math.max(Math.min(a,b), Math.min(Math.max(a,b), value));
    }

    private static float clamp(float value) { return Math.max(0f, Math.min(1f, value)); }
}
