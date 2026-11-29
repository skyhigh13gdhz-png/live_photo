package com.livephoto.motion;

/** One keyframed camera path with two measured variants. Positions are fractions of the canvas. */
final class PushHoldReturnTimeline {
    static final int FAST = 7;
    static final int GENTLE = 8;

    static final class Pose {
        final float zoom, x, y;
        Pose(float zoom, float x, float y) { this.zoom = zoom; this.x = x; this.y = y; }
    }

    static Pose at(int variant, float progress, float strength) {
        float t = clamp(progress);
        boolean gentle = variant == GENTLE;
        float pushEnd = gentle ? .8f / 2.4f : .4f / 3f;
        float retreatStart = gentle ? 1.8f / 2.4f : 2.1f / 3f;
        float retreatEnd = gentle ? 2.1f / 2.4f : 2.4f / 3f;
        float level;
        if (t < pushEnd) level = smooth(t / pushEnd);
        else if (t < retreatStart) level = 1f;
        else if (t < retreatEnd) level = 1f - smooth((t - retreatStart) / (retreatEnd - retreatStart));
        else level = 0f;

        float amount = Math.max(0f, strength);
        float x, y;
        if (gentle) {
            // A slow drift across the close shot, not a repeated hand-held oscillation.
            float drift = Math.min(2f, amount / .06f) * level;
            x = .0025f * drift * (float) Math.sin(2 * Math.PI * .9 * t);
            y = drift * (.006f * smooth(t / retreatStart)
                    + .001f * (float) Math.sin(2 * Math.PI * 1.25 * t));
        } else {
            float amplitude = Math.min(.0045f, amount * .02f) * level;
            x = amplitude * ((float) Math.sin(2 * Math.PI * 2.7 * t)
                    + .15f * (float) Math.sin(2 * Math.PI * 4.8 * t));
            y = amplitude * .55f * ((float) Math.sin(2 * Math.PI * 2.3 * t + .7)
                    - (float) Math.sin(.7));
        }
        return new Pose(1f + amount * level, x, y);
    }

    private static float smooth(float value) {
        float x = clamp(value);
        return x * x * (3f - 2f * x);
    }
    private static float clamp(float value) { return Math.max(0f, Math.min(1f, value)); }
}
