package com.livephoto.motion;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Paint;

final class MotionRenderer {
    static void draw(Canvas canvas, Bitmap image, MotionSettings settings, float progress) {
        int width = canvas.getWidth(), height = canvas.getHeight();
        canvas.drawColor(Color.WHITE);
        float t = Math.max(0, Math.min(1, progress));
        float smooth = t * t * (3 - 2 * t);
        boolean motion = settings.mode == 1 || settings.mode == 2;
        boolean shape = settings.mode == 1 || settings.mode == 3;
        float amount = motion ? settings.motionStrength : 0;
        float zoom = 1, tx = 0, ty = 0;
        float extraX = 0, extraY = 0, rotation = 0;
        if (motion) switch (settings.motion) {
            case 0: zoom += amount * smooth; break;
            case 1: zoom += amount * (1 - smooth); break;
            case 2: zoom += amount; tx = 1 - 2 * smooth; break;
            case 3: zoom += amount; tx = -1 + 2 * smooth; break;
            case 4: zoom += amount; ty = -1 + 2 * smooth; break;
            case 5: zoom += amount; ty = 1 - 2 * smooth; break;
            case 6: zoom += amount; tx = -1 + 2 * smooth; ty = -1 + 2 * smooth; break;
            case 7: case 8:
                PushHoldReturnTimeline.Pose pose = PushHoldReturnTimeline.at(settings.motion, t, amount);
                zoom = pose.zoom;
                extraX = pose.x * width;
                extraY = pose.y * height;
                break;
            default:
                HandheldStillTimeline.Pose still = HandheldStillTimeline.at(settings.motion, t, amount);
                zoom = still.zoom;
                extraX = still.x * width;
                extraY = still.y * height;
                rotation = still.degrees;
                break;
        }
        float safety = settings.motion >= 9 && motion ? 1f : shape ? 1.04f : 1f;
        float scale = Math.max((float) width / image.getWidth(), (float) height / image.getHeight()) * zoom * safety;
        float sw = image.getWidth() * scale, sh = image.getHeight() * scale;
        Matrix matrix = new Matrix();
        matrix.postScale(scale, scale);
        matrix.postTranslate((width - sw) / 2 + tx * Math.max(0, sw - width) / 2 + extraX,
                (height - sh) / 2 + ty * Math.max(0, sh - height) / 2 + extraY);
        if (rotation != 0) matrix.postRotate(rotation, width / 2f, height / 2f);
        if (shape) {
            float phase = (float) Math.sin(Math.PI * t) * settings.shapeStrength;
            Matrix effect = new Matrix();
            switch (settings.shape) {
                case 0: effect.setScale(1, 1 + .005f * phase, width / 2f, height / 2f); break;
                case 1: effect.setScale(1 + .005f * phase, 1, width / 2f, height / 2f); break;
                case 2:
                    effect.setValues(new float[]{1, .008f * phase, -.004f * phase * height, 0, 1, 0, 0, 0, 1}); break;
                case 3: effect.setRotate(.25f * phase, width / 2f, height / 2f); break;
                default: effect.setScale(1 + .012f * phase, 1 + .012f * phase, width / 2f, height / 2f);
            }
            matrix.postConcat(effect);
        }
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        canvas.drawBitmap(image, matrix, paint);
    }
}
