package com.livephoto.motion;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.ImageDecoder;
import android.graphics.Canvas;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.Spinner;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.Random;

public final class MainActivity extends Activity {
    private static final int PICK_IMAGES = 1;
    private final ArrayList<Uri> images = new ArrayList<>();
    private final MotionSettings settings = new MotionSettings();
    private final Random random = new Random();
    private final Handler handler = new Handler(Looper.getMainLooper());
    private ImageView preview;
    private TextView status;
    private Button export;
    private int selected = 0;
    private boolean busy;
    private Bitmap previewSource;
    private final ArrayList<MotionSettings> resolved = new ArrayList<>();

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL); root.setPadding(24, 18, 24, 18);
        ScrollView scroll = new ScrollView(this);
        LinearLayout content = new LinearLayout(this); content.setOrientation(LinearLayout.VERTICAL);
        scroll.addView(content); root.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));
        TextView title = new TextView(this); title.setText("照片动起来"); title.setTextSize(24); content.addView(title);
        preview = new ImageView(this); preview.setScaleType(ImageView.ScaleType.FIT_CENTER);
        content.addView(preview, new LinearLayout.LayoutParams(-1, 560));
        Button pick = new Button(this); pick.setText("选择照片（最多 20 张）"); content.addView(pick);
        pick.setOnClickListener(v -> {
            Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            intent.setType("image/*"); intent.addCategory(Intent.CATEGORY_OPENABLE);
            intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
            startActivityForResult(intent, PICK_IMAGES);
        });
        Button next = new Button(this); next.setText("预览下一张"); content.addView(next);
        next.setOnClickListener(v -> { if (!images.isEmpty()) { selected = (selected + 1) % images.size(); showPreview(); } });
        spinner(content, "画面比例", MotionSettings.RATIOS, value -> { settings.ratio = value; showPreview(); });
        spinner(content, "效果类型", MotionSettings.MODES, value -> { settings.mode = value; showPreview(); });
        spinner(content, "运镜", MotionSettings.MOTIONS, value -> { settings.motion = value; showPreview(); });
        spinner(content, "形变", MotionSettings.SHAPES, value -> { settings.shape = value; showPreview(); });
        slider(content, "时长 1.5–5 秒", 15, 50, 30, value -> settings.duration = value / 10f);
        slider(content, "运镜强度", 2, 20, 8, value -> settings.motionStrength = value / 100f);
        slider(content, "形变强度", 25, 200, 100, value -> settings.shapeStrength = value / 100f);
        status = new TextView(this); status.setText("选择静态照片后生成 Live 图"); content.addView(status);
        export = new Button(this); export.setText("生成并保存到相册"); root.addView(export);
        export.setOnClickListener(v -> exportAll());
        setContentView(root);
        handler.postDelayed(this::animatePreview, 80);
    }

    private interface OnSelection { void set(int value); }
    private void spinner(LinearLayout parent, String label, String[] choices, OnSelection action) {
        TextView text = new TextView(this); text.setText(label); parent.addView(text);
        Spinner spinner = new Spinner(this);
        spinner.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, choices));
        parent.addView(spinner);
        spinner.setOnItemSelectedListener(new android.widget.AdapterView.OnItemSelectedListener() {
            public void onNothingSelected(android.widget.AdapterView<?> p) {}
            public void onItemSelected(android.widget.AdapterView<?> p, View v, int position, long id) { action.set(position); }
        });
    }
    private void slider(LinearLayout parent, String label, int min, int max, int initial, OnSelection action) {
        TextView text = new TextView(this); text.setText(label); parent.addView(text);
        SeekBar bar = new SeekBar(this); bar.setMax(max - min); bar.setProgress(initial - min); parent.addView(bar);
        bar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar b, int p, boolean user) { action.set(p + min); }
            public void onStartTrackingTouch(SeekBar b) {}
            public void onStopTrackingTouch(SeekBar b) {}
        });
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
        status.setText("已选择 " + images.size() + " 张照片"); showPreview();
    }
    private void showPreview() {
        if (images.isEmpty() || preview == null) return;
        try {
            Bitmap bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(getContentResolver(), images.get(selected)),
                    (decoder, info, source) -> decoder.setTargetSize(
                            Math.max(1, Math.round(info.getSize().getWidth() * Math.min(1f, 720f / Math.max(info.getSize().getWidth(), info.getSize().getHeight())))),
                            Math.max(1, Math.round(info.getSize().getHeight() * Math.min(1f, 720f / Math.max(info.getSize().getWidth(), info.getSize().getHeight()))))));
            previewSource = bitmap;
            status.setText("预览第 " + (selected + 1) + "/" + images.size() + " 张");
        } catch (Exception e) { status.setText("预览失败：" + e.getMessage()); }
    }
    private void animatePreview() {
        if (previewSource != null && !resolved.isEmpty()) {
            MotionSettings current = settings.mode == 0 ? resolved.get(selected) : settings;
            int[] size = current.size(previewSource.getWidth(), previewSource.getHeight());
            float scale = 480f / Math.max(size[0], size[1]);
            Bitmap frame = Bitmap.createBitmap(Math.max(2, Math.round(size[0] * scale)),
                    Math.max(2, Math.round(size[1] * scale)), Bitmap.Config.ARGB_8888);
            float progress = (System.currentTimeMillis() % Math.max(1, (long) (current.duration * 1000))) / (current.duration * 1000f);
            MotionRenderer.draw(new Canvas(frame), previewSource, current, progress);
            preview.setImageBitmap(frame);
        }
        handler.postDelayed(this::animatePreview, 80);
    }
    private void exportAll() {
        if (busy || images.isEmpty()) return;
        busy = true; export.setEnabled(false);
        new Thread(() -> {
            int success = 0; String failure = "";
            for (int i = 0; i < images.size(); i++) {
                int index = i; handler.post(() -> status.setText("正在生成 " + (index + 1) + "/" + images.size()));
                try {
                    MotionPhotoExporter.export(this, images.get(i), (settings.mode == 0 ? resolved.get(i) : settings),
                            "motion_" + System.currentTimeMillis() + "_" + i + ".jpg"); success++;
                } catch (Exception e) { failure = e.getMessage(); }
            }
            int saved = success; String error = failure;
            handler.post(() -> { busy = false; export.setEnabled(true);
                status.setText("已保存 " + saved + "/" + images.size() + " 张 Live 图" + (error.isEmpty() ? "" : "；最后错误：" + error)); });
        }).start();
    }
}
