package com.livephoto.motion;

import java.util.Random;

final class MotionSettings {
    static final String[] RATIOS = {"原图", "9:16", "4:5", "1:1"};
    static final String[] MODES = {"随机", "组合", "运镜", "形变"};
    static final String[] MOTIONS = {"推近", "拉远", "左移", "右移", "上移", "下移", "斜向", "快推微晃", "轻推漂移"};
    static final String[] SHAPES = {"纵向伸缩", "横向伸缩", "仿射倾斜", "轻微侧倾", "镜头呼吸"};
    static final String[] RANDOM_SCOPES = {"组合随机", "仅运镜", "仅形变"};
    int ratio, mode, motion, shape, randomScope;
    float duration = 3f, motionStrength = .075f, shapeStrength = 1f;

    MotionSettings resolved(Random random) {
        MotionSettings copy = new MotionSettings();
        copy.ratio = ratio; copy.mode = mode; copy.motion = motion; copy.shape = shape; copy.randomScope = randomScope;
        copy.duration = duration; copy.motionStrength = motionStrength; copy.shapeStrength = shapeStrength;
        if (copy.mode == 0) {
            copy.mode = randomScope == 0 ? 1 : randomScope == 1 ? 2 : 3;
            copy.motion = random.nextInt(7);
            copy.shape = random.nextInt(SHAPES.length);
        }
        return copy;
    }

    int[] size(int sourceWidth, int sourceHeight) {
        if (ratio == 1) return new int[]{1080, 1920};
        if (ratio == 2) return new int[]{1080, 1350};
        if (ratio == 3) return new int[]{1080, 1080};
        float scale = 1920f / Math.max(sourceWidth, sourceHeight);
        return new int[]{even(sourceWidth * scale), even(sourceHeight * scale)};
    }

    private static int even(float n) { return Math.max(2, Math.round(n / 2f) * 2); }
}
