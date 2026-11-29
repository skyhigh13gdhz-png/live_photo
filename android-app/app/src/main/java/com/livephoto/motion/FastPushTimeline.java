package com.livephoto.motion;

/** Normalized camera path measured from reference clip 1 (3 seconds). */
final class FastPushTimeline {
    static final class Pose {
        final float zoom, x, y;
        Pose(float zoom, float x, float y) { this.zoom = zoom; this.x = x; this.y = y; }
    }

    static Pose at(float progress, float strength) {
        float t = clamp(progress);
        float pushEnd = 0.4f / 3f;
        float retreatStart = 2.1f / 3f;
        float retreatEnd = 2.4f / 3f;
        float level;
        if (t < pushEnd) level = smooth(t / pushEnd);
        else if (t < retreatStart) level = 1f;
        else if (t < retreatEnd) level = 1f - smooth((t - retreatStart) / (retreatEnd - retreatStart));
        else level = 0f;

        // Subtle hand-held drift fades with the zoom so the source edges stay covered.
        float amplitude = Math.min(.0045f, Math.max(0f, strength * .02f)) * level;
        float x = amplitude * ((float) Math.sin(2 * Math.PI * 2.7 * t)
                + .15f * (float) Math.sin(2 * Math.PI * 4.8 * t));
        float y = amplitude * .55f * ((float) Math.sin(2 * Math.PI * 2.3 * t + .7)
                - (float) Math.sin(.7));
        return new Pose(1f + Math.max(0f, strength) * level, x, y);
    }

    private static float smooth(float value) {
        float x = clamp(value);
        return x * x * (3f - 2f * x);
    }
    private static float clamp(float value) { return Math.max(0f, Math.min(1f, value)); }
}
