package com.livephoto.motion;

/** Two reference-derived paths: the accepted fast push and a separately fitted gentle drift. */
final class PushHoldReturnTimeline {
    static final int FAST = 7;
    static final int GENTLE = 8;
    // Time (seconds), relative content scale, x/144, y/284 measured from the unobstructed left side.
    // The first 0.25 s contains an edit dissolve; use the stable 0.375 s framing there.
    private static final float[][] GENTLE_KEYS = {
            {0f, .962f, 7f, 6f}, {.375f, .971f, 7f, 6f},
            {.75f, 1f, 0f, 0f}, {1.25f, 1.020f, -1f, -8f},
            {1.70f, 1.015f, -1f, -12f}, {1.85f, .970f, 5f, -9f},
            {2.05f, .943f, 6f, -8f}, {2.4f, .943f, 6f, -8f}
    };

    static final class Pose {
        final float zoom, x, y;
        Pose(float zoom, float x, float y) { this.zoom = zoom; this.x = x; this.y = y; }
    }

    static Pose at(int variant, float progress, float strength) {
        float t = clamp(progress);
        if (variant == GENTLE) {
            // The reference is a 2.4 s screen recording. Stretch its entire action to the selected export duration.
            float seconds = t * 2.4f;
            int left = 0;
            while (left < GENTLE_KEYS.length - 2 && seconds > GENTLE_KEYS[left + 1][0]) left++;
            float scale = gentleChannel(left, seconds, 1);
            float dx = gentleChannel(left, seconds, 2);
            float dy = gentleChannel(left, seconds, 3);
            float intensity = Math.max(0f, strength) / .08f;
            float zoom = 1f + (1.08f * scale / .943f - 1f) * intensity;
            return new Pose(zoom, (dx - 2.5f) / 144f * intensity,
                    (dy + 3f) / 284f * intensity);
        }
        float pushEnd = .4f / 3f;
        float retreatStart = 2.1f / 3f;
        float retreatEnd = 2.4f / 3f;
        float level;
        if (t < pushEnd) level = smooth(t / pushEnd);
        else if (t < retreatStart) level = 1f;
        else if (t < retreatEnd) level = 1f - smooth((t - retreatStart) / (retreatEnd - retreatStart));
        else level = 0f;

        float amount = Math.max(0f, strength);
        float amplitude = Math.min(.0045f, amount * .02f) * level;
        float x = amplitude * ((float) Math.sin(2 * Math.PI * 2.7 * t)
                + .15f * (float) Math.sin(2 * Math.PI * 4.8 * t));
        float y = amplitude * .55f * ((float) Math.sin(2 * Math.PI * 2.3 * t + .7)
                - (float) Math.sin(.7));
        return new Pose(1f + amount * level, x, y);
    }

    private static float smooth(float value) {
        float x = clamp(value);
        return x * x * (3f - 2f * x);
    }
    private static float gentleChannel(int left, float seconds, int channel) {
        float[] a = GENTLE_KEYS[left], b = GENTLE_KEYS[left + 1];
        float span = b[0] - a[0];
        float t = clamp((seconds - a[0]) / span);
        float slopeA = gentleSlope(left, channel);
        float slopeB = gentleSlope(left + 1, channel);
        float t2 = t * t, t3 = t2 * t;
        return (2*t3 - 3*t2 + 1)*a[channel] + (t3 - 2*t2 + t)*span*slopeA
                + (-2*t3 + 3*t2)*b[channel] + (t3 - t2)*span*slopeB;
    }
    private static float gentleSlope(int key, int channel) {
        if (key == 0) return (GENTLE_KEYS[1][channel] - GENTLE_KEYS[0][channel])
                / (GENTLE_KEYS[1][0] - GENTLE_KEYS[0][0]);
        if (key == GENTLE_KEYS.length - 1) return 0f;
        float[] before = GENTLE_KEYS[key - 1], here = GENTLE_KEYS[key], after = GENTLE_KEYS[key + 1];
        float previous = (here[channel] - before[channel]) / (here[0] - before[0]);
        float next = (after[channel] - here[channel]) / (after[0] - here[0]);
        if (previous * next <= 0f) return 0f;
        return 2f * previous * next / (previous + next);
    }
    private static float clamp(float value) { return Math.max(0f, Math.min(1f, value)); }
}
