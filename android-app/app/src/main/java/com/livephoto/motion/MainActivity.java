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
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.CompoundButton;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.Spinner;
import android.widget.Switch;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.Random;

public final class MainActivity extends Activity {
    private static final int PICK_IMAGES = 1;
    private final ArrayList<Uri> images = new ArrayList<>();
    private final ArrayList<MotionSettings> resolved = new ArrayList<>();
    private final MotionSettings settings = new MotionSettings();
    private final Random random = new Random();
    private final Handler handler = new Handler(Looper.getMainLooper());
    private PreviewView preview;
    private TextView status, counter;
    private Button export, next;
    private LinearLayout motionRow, shapeRow, advancedRows;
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
        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        LinearLayout content = column();
        content.setPadding(dp(16), dp(12), dp(16), dp(18));
        scroll.addView(content);
        root.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));

        TextView title = text("照片动起来", 20, Color.rgb(27, 31, 38));
        title.setGravity(android.view.Gravity.CENTER);
        content.addView(title, new LinearLayout.LayoutParams(-1, dp(42)));

        preview = new PreviewView();
        preview.setBackground(round(Color.rgb(232, 236, 240), 20));
        preview.setClipToOutline(true);
        LinearLayout.LayoutParams previewParams = new LinearLayout.LayoutParams(-1, dp(240));
        previewParams.topMargin = dp(10);
        content.addView(preview, previewParams);
        counter = text("选择静态照片后预览效果", 13, Color.rgb(104, 111, 121));
        counter.setGravity(android.view.Gravity.CENTER);
        content.addView(counter, spaced(-1, dp(36), 4));

        Button pick = primaryButton("选择 / 更换照片");
        content.addView(pick, spaced(-1, dp(48), 4));
        pick.setOnClickListener(v -> {
            Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            intent.setType("image/*"); intent.addCategory(Intent.CATEGORY_OPENABLE);
            intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
            startActivityForResult(intent, PICK_IMAGES);
        });
        next = secondaryButton("预览下一张");
        next.setVisibility(View.GONE);
        content.addView(next, spaced(-1, dp(44), 8));
        next.setOnClickListener(v -> { if (!images.isEmpty()) { selected = (selected + 1) % images.size(); loadPreview(); } });

        LinearLayout card = column();
        card.setPadding(dp(14), dp(14), dp(14), dp(14));
        card.setBackground(round(Color.WHITE, 18));
        content.addView(card, spaced(-1, -2, 16));
        card.addView(text("效果设置", 17, Color.rgb(30, 34, 42)));
        spinner(card, "画面比例", MotionSettings.RATIOS, value -> { settings.ratio = value; resizePreview(); preview.invalidate(); });
        spinner(card, "效果类型", MotionSettings.MODES, value -> { settings.mode = value; updateMode(); preview.invalidate(); });
        motionRow = column(); card.addView(motionRow);
        spinner(motionRow, "选择运镜", MotionSettings.MOTIONS, value -> { settings.motion = value; preview.invalidate(); });
        shapeRow = column(); card.addView(shapeRow);
        spinner(shapeRow, "选择形变", MotionSettings.SHAPES, value -> { settings.shape = value; preview.invalidate(); });
        Switch advanced = new Switch(this); advanced.setText("高级参数"); advanced.setTextSize(14);
        card.addView(advanced, spaced(-1, dp(48), 6));
        advancedRows = column(); advancedRows.setVisibility(View.GONE); card.addView(advancedRows);
        advanced.setOnCheckedChangeListener((button, checked) -> advancedRows.setVisibility(checked ? View.VISIBLE : View.GONE));
        slider(advancedRows, "时长", 15, 50, 30, value -> settings.duration = value / 10f);
        slider(advancedRows, "运镜强度", 2, 20, 8, value -> settings.motionStrength = value / 100f);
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
    private void spinner(LinearLayout parent, String label, String[] choices, OnSelection action) {
        parent.addView(text(label, 13, Color.rgb(100, 107, 117)), spaced(-1, -2, 12));
        Spinner picker = new Spinner(this);
        picker.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, choices));
        parent.addView(picker, new LinearLayout.LayoutParams(-1, dp(42)));
        picker.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
            public void onNothingSelected(AdapterView<?> parent) {}
            public void onItemSelected(AdapterView<?> parent, View view, int position, long id) { action.set(position); }
        });
    }
    private void slider(LinearLayout parent, String label, int min, int max, int initial, OnSelection action) {
        parent.addView(text(label, 13, Color.rgb(100, 107, 117)), spaced(-1, -2, 10));
        SeekBar bar = new SeekBar(this); bar.setMax(max - min); bar.setProgress(initial - min); parent.addView(bar);
        bar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar bar, int progress, boolean user) { action.set(progress + min); preview.invalidate(); }
            public void onStartTrackingTouch(SeekBar bar) {}
            public void onStopTrackingTouch(SeekBar bar) {}
        });
    }
    private void updateMode() {
        if (motionRow == null || shapeRow == null) return;
        motionRow.setVisibility(settings.mode == 3 ? View.GONE : View.VISIBLE);
        shapeRow.setVisibility(settings.mode == 2 ? View.GONE : View.VISIBLE);
    }
    @Override protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (request != PICK_IMAGES || result != RESULT_OK || data == null) return;
        images.clear();
        if (data.getClipData() != null) {
            for (int i = 0; i < Math.min(20, data.getClipData().getItemCount()); i++)
                images.add(data.getClipData().getItemAt(i).getUri());
        } else if (data.getData() != null) images.add(data.getData());
        selected = 0; resolved.clear();
        for (int i = 0; i < images.size(); i++) resolved.add(settings.resolved(random));
        next.setVisibility(images.size() > 1 ? View.VISIBLE : View.GONE);
        export.setEnabled(!images.isEmpty());
        loadPreview();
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
            counter.setText("预览第 " + (selected + 1) + "/" + images.size() + " 张");
            status.setText("");
        } catch (Exception error) {
            preview.setSource(null);
            counter.setText("照片预览失败");
            status.setText(error.getClass().getSimpleName() + "：" + error.getMessage());
        }
    }
    private MotionSettings activeSettings() {
        if (settings.mode != 0 || resolved.size() <= selected) return settings;
        MotionSettings randomChoice = resolved.get(selected);
        MotionSettings result = new MotionSettings();
        result.ratio = settings.ratio; result.mode = randomChoice.mode;
        result.motion = randomChoice.motion; result.shape = randomChoice.shape;
        result.duration = settings.duration; result.motionStrength = settings.motionStrength;
        result.shapeStrength = settings.shapeStrength;
        return result;
    }
    private void resizePreview() {
        if (preview == null || preview.source == null) return;
        int[] size = settings.size(preview.source.getWidth(), preview.source.getHeight());
        int height = dp(240);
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
            float progress = (System.currentTimeMillis() % Math.max(1, (long)(current.duration * 1000))) / (current.duration * 1000f);
            MotionRenderer.draw(canvas, source, current, progress);
            postInvalidateDelayed(66);
        }
    }
    private void exportAll() {
        if (busy || images.isEmpty()) return;
        busy = true; export.setEnabled(false);
        MotionSettings snapshot = new MotionSettings();
        snapshot.ratio = settings.ratio; snapshot.mode = settings.mode; snapshot.motion = settings.motion;
        snapshot.shape = settings.shape; snapshot.duration = settings.duration;
        snapshot.motionStrength = settings.motionStrength; snapshot.shapeStrength = settings.shapeStrength;
        ArrayList<MotionSettings> exportChoices = new ArrayList<>();
        for (MotionSettings choice : resolved) {
            MotionSettings copy = new MotionSettings();
            copy.ratio = snapshot.ratio; copy.mode = choice.mode; copy.motion = choice.motion; copy.shape = choice.shape;
            copy.duration = snapshot.duration; copy.motionStrength = snapshot.motionStrength; copy.shapeStrength = snapshot.shapeStrength;
            exportChoices.add(copy);
        }
        new Thread(() -> {
            int success = 0; String failure = "";
            for (int i = 0; i < images.size(); i++) {
                int index = i; handler.post(() -> status.setText("正在生成 " + (index + 1) + "/" + images.size()));
                try {
                    MotionPhotoExporter.export(this, images.get(i), snapshot.mode == 0 ? exportChoices.get(i) : snapshot,
                            "motion_" + System.currentTimeMillis() + "_" + i + ".jpg"); success++;
                } catch (Exception error) { failure = error.getMessage(); }
            }
            int saved = success; String error = failure;
            handler.post(() -> { busy = false; export.setEnabled(true);
                status.setText("已保存 " + saved + "/" + images.size() + " 张动态照片，请在 vivo 相册确认播放" + (error.isEmpty() ? "" : "；错误：" + error)); });
        }).start();
    }
}
