package com.livephoto.motion;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ImageDecoder;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.SeekBar;
import android.widget.Switch;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.Random;

public final class MainActivity extends Activity {
    private static final int PICK_IMAGES = 1;
    private static final int MAX_IMAGES = 100;
    private final ArrayList<Uri> images = new ArrayList<>();
    private final ArrayList<MotionSettings> resolved = new ArrayList<>();
    private final MotionSettings settings = new MotionSettings();
    private final Random random = new Random();
    private final Handler handler = new Handler(Looper.getMainLooper());
    private PreviewView preview;
    private TextView status, counter;
    private Button export;
    private LinearLayout motionRow, shapeRow, randomRow, stillRow, advancedRows, thumbnails;
    private TextView randomResult, stillResult, presetHint;
    private final ArrayList<Button> stillButtons = new ArrayList<>();
    private SeekBar motionStrengthBar;
    private long previewStart = System.currentTimeMillis();
    private int selected;
    private boolean busy;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().setStatusBarColor(Color.rgb(248, 249, 251));
        getWindow().setNavigationBarColor(Color.rgb(248, 249, 251));
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        LinearLayout root = column();
        root.setBackgroundColor(Color.rgb(248, 249, 251));
        root.setOnApplyWindowInsetsListener((view, insets) -> {
            int top = insets.getSystemWindowInsetTop(), bottom = insets.getSystemWindowInsetBottom();
            view.setPadding(0, top, 0, bottom);
            return insets;
        });
        LinearLayout header = column();
        header.setPadding(dp(16), dp(8), dp(16), dp(4));
        root.addView(header);
        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        LinearLayout content = column();
        content.setPadding(dp(16), dp(12), dp(16), dp(18));
        scroll.addView(content);
        root.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));

        TextView title = text("照片动起来", 20, Color.rgb(27, 31, 38));
        title.setGravity(android.view.Gravity.CENTER);
        header.addView(title, new LinearLayout.LayoutParams(-1, dp(42)));

        preview = new PreviewView();
        preview.setBackground(round(Color.rgb(232, 236, 240), 20));
        preview.setClipToOutline(true);
        LinearLayout.LayoutParams previewParams = new LinearLayout.LayoutParams(-1, previewHeight());
        previewParams.topMargin = dp(10);
        header.addView(preview, previewParams);
        counter = text("选择静态照片后预览效果", 13, Color.rgb(104, 111, 121));
        counter.setGravity(android.view.Gravity.CENTER);
        header.addView(counter, spaced(-1, dp(28), 4));

        HorizontalScrollView strip = new HorizontalScrollView(this);
        strip.setHorizontalScrollBarEnabled(false);
        thumbnails = new LinearLayout(this); thumbnails.setOrientation(LinearLayout.HORIZONTAL);
        strip.addView(thumbnails);
        header.addView(strip, spaced(-1, -2, 4));
        Button pick = primaryButton("选择 / 更换照片");
        content.addView(pick, spaced(-1, dp(48), 4));
        pick.setOnClickListener(v -> {
            Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            intent.setType("image/*"); intent.addCategory(Intent.CATEGORY_OPENABLE);
            intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
            startActivityForResult(intent, PICK_IMAGES);
        });
        Button replay = secondaryButton("重新预览");
        replay.setOnClickListener(v -> replayPreview());
        content.addView(replay, spaced(-1, dp(44), 8));

        LinearLayout card = column();
        card.setPadding(dp(14), dp(14), dp(14), dp(14));
        card.setBackground(round(Color.WHITE, 18));
        content.addView(card, spaced(-1, -2, 16));
        card.addView(text("效果设置", 17, Color.rgb(30, 34, 42)));
        choiceGrid(card, "画面比例", MotionSettings.RATIOS, value -> { settings.ratio = value; resizePreview(); preview.invalidate(); });
        choiceGrid(card, "效果类型", MotionSettings.MODES, value -> { settings.mode = value; if (value == 0 || value == 4) randomizeAll(); updateMode(); preview.invalidate(); });
        randomRow = column(); card.addView(randomRow);
        choiceGrid(randomRow, "随机内容", MotionSettings.RANDOM_SCOPES, value -> {
            settings.randomScope = value; randomizeAll(); updateMode();
        });
        LinearLayout reroll = new LinearLayout(this); reroll.setOrientation(LinearLayout.HORIZONTAL);
        randomRow.addView(reroll, spaced(-1, dp(44), 8));
        Button current = secondaryButton("重抽本张");
        Button all = secondaryButton("重抽全部");
        reroll.addView(current, new LinearLayout.LayoutParams(0, -1, 1));
        LinearLayout.LayoutParams allParams = new LinearLayout.LayoutParams(0, -1, 1); allParams.leftMargin = dp(8);
        reroll.addView(all, allParams);
        current.setOnClickListener(v -> randomizeCurrent());
        all.setOnClickListener(v -> randomizeAll());
        randomResult = text("", 13, Color.rgb(100, 107, 117));
        randomRow.addView(randomResult, spaced(-1, -2, 8));
        stillRow = column(); card.addView(stillRow);
        stillRow.addView(text("静物拍摄效果合集 · 点击多选，长按仅选该项", 13, Color.rgb(100, 107, 117)), spaced(-1, -2, 12));
        for (int i = 0; i < MotionSettings.STILL_NAMES.length; i++) {
            if (i % 2 == 0) {
                LinearLayout row = new LinearLayout(this);
                stillRow.addView(row, spaced(-1, dp(42), i == 0 ? 6 : 7));
            }
            final int index = i;
            Button option = new Button(this);
            option.setText(MotionSettings.STILL_NAMES[i]); option.setTextSize(12); option.setAllCaps(false);
            option.setPadding(0, 0, 0, 0); option.setMinHeight(0); option.setMinimumHeight(0);
            LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(0, -1, 1);
            if (i % 2 != 0) params.leftMargin = dp(7);
            ((LinearLayout) stillRow.getChildAt(stillRow.getChildCount() - 1)).addView(option, params);
            stillButtons.add(option);
            option.setOnClickListener(v -> {
                int selectedCount = 0;
                for (boolean selectedPreset : settings.stillSelected) if (selectedPreset) selectedCount++;
                if (settings.stillSelected[index] && selectedCount == 1) return;
                settings.stillSelected[index] = !settings.stillSelected[index];
                refreshStillButtons(); randomizeAll();
            });
            option.setOnLongClickListener(v -> {
                java.util.Arrays.fill(settings.stillSelected, false);
                settings.stillSelected[index] = true;
                refreshStillButtons(); randomizeAll();
                return true;
            });
        }
        refreshStillButtons();
        LinearLayout stillActions = new LinearLayout(this);
        stillRow.addView(stillActions, spaced(-1, dp(42), 9));
        Button selectAll = secondaryButton("全选 10 种");
        Button stillCurrent = secondaryButton("重抽本张");
        Button stillAll = secondaryButton("重抽全部");
        stillActions.addView(selectAll, new LinearLayout.LayoutParams(0, -1, 1));
        for (Button button : new Button[]{stillCurrent, stillAll}) {
            LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(0, -1, 1);
            params.leftMargin = dp(6); stillActions.addView(button, params);
        }
        selectAll.setOnClickListener(v -> {
            java.util.Arrays.fill(settings.stillSelected, true);
            refreshStillButtons(); randomizeAll();
        });
        stillCurrent.setOnClickListener(v -> randomizeCurrent());
        stillAll.setOnClickListener(v -> randomizeAll());
        stillResult = text("", 13, Color.rgb(100, 107, 117));
        stillRow.addView(stillResult, spaced(-1, -2, 8));
        motionRow = column(); card.addView(motionRow);
        choiceGrid(motionRow, "选择运镜", MotionSettings.MOTIONS, value -> {
            settings.motion = value;
            if (presetHint != null) {
                presetHint.setVisibility(value >= 7 ? View.VISIBLE : View.GONE);
                presetHint.setText(value == 7
                        ? "快推微晃：0.4 秒推近约 18%，近景微晃，2.1–2.4 秒拉回"
                        : value == 8 ? "轻推漂移：按参考画面逐帧拟合，约 1.8 秒开始拉回；开头叠影未模拟"
                        : "手持静物：缓慢漂移与轻微回摆；建议使用上方静物拍摄合集批量选择");
            }
            if (value == 7) {
                if (motionStrengthBar != null) motionStrengthBar.setProgress(18 - 2);
            } else if (value == 8) {
                if (motionStrengthBar != null) motionStrengthBar.setProgress(8 - 2);
            } else if (value >= 9) {
                if (motionStrengthBar != null) motionStrengthBar.setProgress(8 - 2);
            }
            replayPreview();
        });
        presetHint = text("快推微晃：约 0.4 秒推近，停留后于 2.1–2.4 秒拉回；建议时长 3 秒、强度 18%", 12, Color.rgb(100, 107, 117));
        presetHint.setVisibility(View.GONE);
        motionRow.addView(presetHint, spaced(-1, -2, 8));
        shapeRow = column(); card.addView(shapeRow);
        choiceGrid(shapeRow, "选择形变", MotionSettings.SHAPES, value -> { settings.shape = value; preview.invalidate(); });
        Switch advanced = new Switch(this); advanced.setText("高级参数"); advanced.setTextSize(14);
        card.addView(advanced, spaced(-1, dp(48), 6));
        advancedRows = column(); advancedRows.setVisibility(View.GONE); card.addView(advancedRows);
        advanced.setOnCheckedChangeListener((button, checked) -> advancedRows.setVisibility(checked ? View.VISIBLE : View.GONE));
        choiceGrid(advancedRows, "生成时长", new String[]{"固定 3.0 秒", "随机 2.90–3.07 秒"}, value -> {
            settings.durationMode = value;
            randomizeAll();
        });
        motionStrengthBar = slider(advancedRows, "运镜强度", 2, 20, 8, value -> settings.motionStrength = value / 100f);
        slider(advancedRows, "形变强度", 25, 200, 100, value -> settings.shapeStrength = value / 100f);
        status = text("", 13, Color.rgb(95, 102, 112));
        content.addView(status, spaced(-1, -2, 14));
        export = primaryButton("生成并保存到相册");
        export.setEnabled(false);
        LinearLayout bar = column(); bar.setPadding(dp(16), dp(8), dp(16), dp(8));
        bar.setBackgroundColor(Color.WHITE);
        bar.addView(export, new LinearLayout.LayoutParams(-1, dp(48)));
        root.addView(bar);
        export.setOnClickListener(v -> exportAll());
        setContentView(root);
        updateMode();
    }

    private int dp(float value) { return Math.round(value * getResources().getDisplayMetrics().density); }
    private int previewHeight() {
        int screen = getResources().getDisplayMetrics().heightPixels;
        return Math.min(dp(220), Math.max(dp(150), Math.round(screen * .27f)));
    }
    private LinearLayout column() { LinearLayout view = new LinearLayout(this); view.setOrientation(LinearLayout.VERTICAL); return view; }
    private LinearLayout.LayoutParams spaced(int width, int height, int top) {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(width, height);
        params.topMargin = dp(top); return params;
    }
    private GradientDrawable round(int color, int radius) {
        GradientDrawable shape = new GradientDrawable(); shape.setColor(color); shape.setCornerRadius(dp(radius)); return shape;
    }
    private TextView text(String value, int size, int color) {
        TextView view = new TextView(this); view.setText(value); view.setTextSize(size); view.setTextColor(color); return view;
    }
    private Button primaryButton(String value) {
        Button view = new Button(this); view.setText(value); view.setTextSize(15); view.setAllCaps(false);
        view.setTextColor(Color.WHITE); view.setBackground(round(Color.rgb(41, 108, 209), 12)); return view;
    }
    private Button secondaryButton(String value) {
        Button view = new Button(this); view.setText(value); view.setTextSize(14); view.setAllCaps(false);
        view.setTextColor(Color.rgb(41, 108, 209)); view.setBackground(round(Color.rgb(230, 238, 250), 12)); return view;
    }
    private interface OnSelection { void set(int value); }
    private void choiceGrid(LinearLayout parent, String label, String[] choices, OnSelection action) {
        parent.addView(text(label, 13, Color.rgb(100, 107, 117)), spaced(-1, -2, 12));
        LinearLayout list = column();
        parent.addView(list, spaced(-1, -2, 6));
        ArrayList<Button> buttons = new ArrayList<>();
        for (int i = 0; i < choices.length; i++) {
            if (i % 4 == 0) {
                LinearLayout row = new LinearLayout(this);
                row.setOrientation(LinearLayout.HORIZONTAL);
                list.addView(row, spaced(-1, dp(38), i == 0 ? 0 : 6));
            }
            int index = i;
            Button option = new Button(this);
            option.setText(choices[i]); option.setTextSize(12); option.setAllCaps(false);
            option.setPadding(0, 0, 0, 0); option.setMinHeight(0); option.setMinimumHeight(0);
            LinearLayout row = (LinearLayout) list.getChildAt(list.getChildCount() - 1);
            LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(0, -1, 1);
            if (i % 4 != 0) params.leftMargin = dp(6);
            row.addView(option, params);
            buttons.add(option);
            option.setOnClickListener(v -> {
                for (int j = 0; j < buttons.size(); j++) styleChoice(buttons.get(j), j == index);
                action.set(index);
            });
        }
        int missing = (4 - choices.length % 4) % 4;
        if (missing > 0) {
            LinearLayout row = (LinearLayout) list.getChildAt(list.getChildCount() - 1);
            for (int i = 0; i < missing; i++) {
                View spacer = new View(this);
                LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(0, -1, 1);
                params.leftMargin = dp(6);
                row.addView(spacer, params);
            }
        }
        for (int i = 0; i < buttons.size(); i++) styleChoice(buttons.get(i), i == 0);
    }
    private void styleChoice(Button button, boolean selected) {
        button.setTextColor(selected ? Color.WHITE : Color.rgb(46, 54, 65));
        button.setBackground(round(selected ? Color.rgb(41, 108, 209) : Color.rgb(239, 242, 246), 9));
    }
    private void refreshStillButtons() {
        for (int i = 0; i < stillButtons.size(); i++) styleChoice(stillButtons.get(i), settings.stillSelected[i]);
    }
    private SeekBar slider(LinearLayout parent, String label, int min, int max, int initial, OnSelection action) {
        LinearLayout heading = new LinearLayout(this); heading.setOrientation(LinearLayout.HORIZONTAL);
        parent.addView(heading, spaced(-1, -2, 10));
        TextView caption = text(label, 13, Color.rgb(100, 107, 117));
        heading.addView(caption, new LinearLayout.LayoutParams(0, -2, 1));
        TextView valueText = text(formatSlider(label, initial), 13, Color.rgb(41, 108, 209));
        heading.addView(valueText);
        SeekBar bar = new SeekBar(this); bar.setMax(max - min); bar.setProgress(initial - min); parent.addView(bar);
        bar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar bar, int progress, boolean user) {
                int value = progress + min; action.set(value);
                valueText.setText(formatSlider(label, value)); preview.invalidate();
            }
            public void onStartTrackingTouch(SeekBar bar) {}
            public void onStopTrackingTouch(SeekBar bar) { replayPreview(); }
        });
        return bar;
    }
    private String formatSlider(String label, int value) {
        if (label.equals("时长")) return String.format(java.util.Locale.CHINA, "%.1f 秒", value / 10f);
        if (label.equals("运镜强度")) return value + "%";
        return String.format(java.util.Locale.CHINA, "%.2fx", value / 100f);
    }
    private void updateMode() {
        if (motionRow == null || shapeRow == null || randomRow == null) return;
        randomRow.setVisibility(settings.mode == 0 ? View.VISIBLE : View.GONE);
        stillRow.setVisibility(settings.mode == 4 ? View.VISIBLE : View.GONE);
        motionRow.setVisibility(settings.mode == 0 || settings.mode == 3 || settings.mode == 4 ? View.GONE : View.VISIBLE);
        shapeRow.setVisibility(settings.mode == 0 || settings.mode == 2 || settings.mode == 4 ? View.GONE : View.VISIBLE);
        updateRandomResult();
    }
    @Override protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (request != PICK_IMAGES || result != RESULT_OK || data == null) return;
        images.clear();
        if (data.getClipData() != null) {
            for (int i = 0; i < Math.min(MAX_IMAGES, data.getClipData().getItemCount()); i++)
                images.add(data.getClipData().getItemAt(i).getUri());
        } else if (data.getData() != null) images.add(data.getData());
        selected = 0; resolved.clear();
        for (int i = 0; i < images.size(); i++) resolved.add(settings.resolved(random));
        populateThumbnails();
        export.setEnabled(!images.isEmpty());
        loadPreview();
        if (data.getClipData() != null && data.getClipData().getItemCount() > MAX_IMAGES)
            android.widget.Toast.makeText(this, "一次最多处理 100 张，已选取前 100 张", android.widget.Toast.LENGTH_LONG).show();
    }
    private void loadPreview() {
        if (images.isEmpty()) return;
        try {
            Bitmap bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(getContentResolver(), images.get(selected)),
                    (decoder, info, source) -> {
                        float factor = Math.min(1f, 1024f / Math.max(info.getSize().getWidth(), info.getSize().getHeight()));
                        decoder.setTargetSize(Math.max(1, Math.round(info.getSize().getWidth() * factor)),
                                Math.max(1, Math.round(info.getSize().getHeight() * factor)));
                        decoder.setAllocator(ImageDecoder.ALLOCATOR_SOFTWARE);
                    });
            preview.setSource(bitmap);
            resizePreview();
            previewStart = System.currentTimeMillis();
            updateRandomResult();
            updateThumbnailSelection();
            updateCounter();
            status.setText("");
        } catch (Exception error) {
            preview.setSource(null);
            counter.setText("照片预览失败");
            status.setText(error.getClass().getSimpleName() + "：" + error.getMessage());
        }
    }
    private MotionSettings activeSettings() {
        if (resolved.size() <= selected) return settings;
        MotionSettings randomChoice = resolved.get(selected);
        MotionSettings result = new MotionSettings();
        result.ratio = settings.ratio;
        result.mode = settings.mode == 0 || settings.mode == 4 ? randomChoice.mode : settings.mode;
        result.motion = settings.mode == 0 || settings.mode == 4 ? randomChoice.motion : settings.motion;
        result.shape = settings.mode == 0 ? randomChoice.shape : settings.shape;
        result.duration = settings.durationMode == 1 ? randomChoice.duration : 3f;
        result.motionStrength = settings.mode == 4
                ? MotionSettings.stillStrength(randomChoice.motion, settings.motionStrength) : settings.motionStrength;
        result.shapeStrength = settings.shapeStrength;
        return result;
    }
    private void resizePreview() {
        if (preview == null || preview.source == null) return;
        int[] size = settings.size(preview.source.getWidth(), preview.source.getHeight());
        int height = previewHeight();
        int maxWidth = getResources().getDisplayMetrics().widthPixels - dp(32);
        int width = Math.min(maxWidth, Math.max(dp(80), Math.round(height * size[0] / (float) size[1])));
        LinearLayout.LayoutParams params = (LinearLayout.LayoutParams) preview.getLayoutParams();
        params.width = width; params.height = height; params.gravity = android.view.Gravity.CENTER_HORIZONTAL;
        preview.setLayoutParams(params);
    }
    private final class PreviewView extends View {
        private Bitmap source;
        PreviewView() { super(MainActivity.this); setLayerType(View.LAYER_TYPE_SOFTWARE, null); }
        void setSource(Bitmap bitmap) { source = bitmap; invalidate(); }
        @Override protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            if (source == null) {
                canvas.drawColor(Color.rgb(232, 236, 240));
                android.graphics.Paint paint = new android.graphics.Paint(3);
                paint.setColor(Color.rgb(100, 107, 117)); paint.setTextSize(dp(16));
                String message = "选择静态照片";
                canvas.drawText(message, (getWidth() - paint.measureText(message)) / 2, getHeight() / 2f, paint);
                return;
            }
            MotionSettings current = activeSettings();
            float progress = Math.min(1f, (System.currentTimeMillis() - previewStart) / (current.duration * 1000f));
            MotionRenderer.draw(canvas, source, current, progress);
            if (progress < 1f) postInvalidateDelayed(33);
        }
    }
    private void replayPreview() {
        previewStart = System.currentTimeMillis();
        preview.invalidate();
    }
    private void randomizeCurrent() {
        if (selected < resolved.size()) {
            resolved.set(selected, settings.resolved(random));
            updateRandomResult(); updateCounter(); replayPreview();
        }
    }
    private void randomizeAll() {
        resolved.clear();
        for (int i = 0; i < images.size(); i++) resolved.add(settings.resolved(random));
        updateRandomResult(); updateCounter(); replayPreview();
    }
    private void updateCounter() {
        if (counter == null || images.isEmpty() || selected >= resolved.size()) return;
        float duration = settings.durationMode == 1 ? resolved.get(selected).duration : 3f;
        counter.setText(String.format(java.util.Locale.CHINA, "预览第 %d/%d 张 · %.2f 秒", selected + 1, images.size(), duration));
    }
    private void updateRandomResult() {
        if (randomResult == null || stillResult == null || selected >= resolved.size()) return;
        MotionSettings value = resolved.get(selected);
        String description = value.mode == 1 ? MotionSettings.MOTIONS[value.motion] + " + " + MotionSettings.SHAPES[value.shape]
                : value.mode == 2 ? MotionSettings.MOTIONS[value.motion] : MotionSettings.SHAPES[value.shape];
        randomResult.setText("当前第 " + (selected + 1) + " 张：" + description + " · 预览即导出效果");
        stillResult.setText("当前第 " + (selected + 1) + " 张：" + MotionSettings.MOTIONS[value.motion] + " · 预览即导出效果");
    }
    private void populateThumbnails() {
        thumbnails.removeAllViews();
        if (images.size() < 2) return;
        for (int i = 0; i < images.size(); i++) {
            final int index = i;
            ImageView image = new ImageView(this);
            image.setScaleType(ImageView.ScaleType.CENTER_CROP);
            image.setBackground(round(Color.rgb(226, 231, 238), 8));
            image.setClipToOutline(true);
            try {
                Bitmap thumb = ImageDecoder.decodeBitmap(ImageDecoder.createSource(getContentResolver(), images.get(i)),
                        (decoder, info, source) -> {
                            float scale = Math.min(1f, 128f / Math.max(info.getSize().getWidth(), info.getSize().getHeight()));
                            decoder.setTargetSize(Math.max(1, Math.round(info.getSize().getWidth() * scale)),
                                    Math.max(1, Math.round(info.getSize().getHeight() * scale)));
                            decoder.setAllocator(ImageDecoder.ALLOCATOR_SOFTWARE);
                        });
                image.setImageBitmap(thumb);
            } catch (Exception ignored) { }
            LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(dp(48), dp(58));
            params.rightMargin = dp(8);
            thumbnails.addView(image, params);
            image.setOnClickListener(v -> { selected = index; loadPreview(); });
        }
        updateThumbnailSelection();
    }
    private void updateThumbnailSelection() {
        for (int i = 0; i < thumbnails.getChildCount(); i++) {
            View child = thumbnails.getChildAt(i);
            GradientDrawable border = round(Color.rgb(232, 236, 240), 8);
            if (i == selected) border.setStroke(dp(3), Color.rgb(41, 108, 209));
            child.setBackground(border);
        }
    }
    private void exportAll() {
        if (busy || images.isEmpty()) return;
        busy = true; export.setEnabled(false);
        MotionSettings snapshot = new MotionSettings();
        snapshot.ratio = settings.ratio; snapshot.mode = settings.mode; snapshot.randomScope = settings.randomScope; snapshot.motion = settings.motion;
        snapshot.shape = settings.shape; snapshot.durationMode = settings.durationMode; snapshot.duration = 3f;
        snapshot.motionStrength = settings.motionStrength; snapshot.shapeStrength = settings.shapeStrength;
        ArrayList<MotionSettings> exportChoices = new ArrayList<>();
        for (MotionSettings choice : resolved) {
            MotionSettings copy = new MotionSettings();
            copy.ratio = snapshot.ratio;
            copy.mode = snapshot.mode == 0 || snapshot.mode == 4 ? choice.mode : snapshot.mode;
            copy.motion = snapshot.mode == 0 || snapshot.mode == 4 ? choice.motion : snapshot.motion;
            copy.shape = snapshot.mode == 0 ? choice.shape : snapshot.shape;
            copy.duration = snapshot.durationMode == 1 ? choice.duration : 3f;
            copy.motionStrength = snapshot.mode == 4
                    ? MotionSettings.stillStrength(copy.motion, snapshot.motionStrength) : snapshot.motionStrength;
            copy.shapeStrength = snapshot.shapeStrength;
            exportChoices.add(copy);
        }
        new Thread(() -> {
            int success = 0; String failure = "";
            for (int i = 0; i < images.size(); i++) {
                int index = i; handler.post(() -> status.setText("正在生成 " + (index + 1) + "/" + images.size()));
                try {
                    MotionPhotoExporter.export(this, images.get(i), exportChoices.get(i),
                            "IMG_LP_" + System.currentTimeMillis() + "_" + i); success++;
                } catch (Exception error) { failure = error.getMessage(); }
            }
            int saved = success; String error = failure;
            handler.post(() -> { busy = false; export.setEnabled(true);
                status.setText("已写入 " + saved + "/" + images.size() + " 组 vivo 动态照片，请检查相册能否播放" + (error.isEmpty() ? "" : "；错误：" + error)); });
        }).start();
    }
}
