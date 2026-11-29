package com.livephoto.motion;

import java.util.Random;

final class MotionSettings {
    static final String[] RATIOS = {"原图", "9:16", "4:5", "1:1"};
    static final String[] MODES = {"随机", "组合", "运镜", "形变", "静物拍摄"};
    static final String[] MOTIONS = {"推近", "拉远", "左移", "右移", "上移", "下移", "斜向", "快推微晃", "轻推漂移", "手持衣物 1", "手持衣物 2", "手持衣物 3", "俯拍药材 4", "手持容器 5", "横移药材 6", "回摆药材 7", "轻晃药材 8"};
    static final int STILL_FIRST = 7;
    static final String[] STILL_NAMES = {"快推微晃", "轻推漂移", "手持衣物 1", "手持衣物 2", "手持衣物 3", "俯拍药材 4", "手持容器 5", "横移药材 6", "回摆药材 7", "轻晃药材 8"};
    static final String[] SHAPES = {"纵向伸缩", "横向伸缩", "仿射倾斜", "轻微侧倾", "镜头呼吸"};
    static final String[] RANDOM_SCOPES = {"组合随机", "仅运镜", "仅形变"};
    int ratio, mode, motion, shape, randomScope, durationMode;
    float duration = 3f, motionStrength = .08f, shapeStrength = 1f;
    final boolean[] stillSelected = new boolean[STILL_NAMES.length];

    MotionSettings() { stillSelected[0] = true; }

    int pickStill(Random random) {
        int count = 0;
        for (boolean selected : stillSelected) if (selected) count++;
        if (count == 0) return STILL_FIRST;
        int choice = random.nextInt(count);
        for (int i = 0; i < stillSelected.length; i++) if (stillSelected[i] && choice-- == 0) return STILL_FIRST + i;
        return STILL_FIRST;
    }

    static float stillStrength(int motion, float collectionStrength) {
        float base = motion == 7 ? .18f : .08f;
        return base * collectionStrength / .08f;
    }

    MotionSettings resolved(Random random) {
        MotionSettings copy = new MotionSettings();
        copy.ratio = ratio; copy.mode = mode; copy.motion = motion; copy.shape = shape; copy.randomScope = randomScope;
        copy.durationMode = durationMode;
        copy.duration = durationMode == 1 ? (288 + random.nextInt(23)) / 100f : 3f;
        copy.motionStrength = motionStrength; copy.shapeStrength = shapeStrength;
        if (copy.mode == 0) {
            copy.mode = randomScope == 0 ? 1 : randomScope == 1 ? 2 : 3;
            copy.motion = random.nextInt(7);
            copy.shape = random.nextInt(SHAPES.length);
        } else if (copy.mode == 4) {
            copy.mode = 2;
            copy.motion = pickStill(random);
            copy.motionStrength = stillStrength(copy.motion, motionStrength);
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
