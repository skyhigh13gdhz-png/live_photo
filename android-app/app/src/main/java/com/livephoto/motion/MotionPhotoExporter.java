package com.livephoto.motion;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.ImageDecoder;
import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaFormat;
import android.media.MediaMuxer;
import android.net.Uri;
import android.os.SystemClock;
import android.view.Surface;

import java.io.File;
import java.nio.ByteBuffer;

final class MotionPhotoExporter {
    static Uri export(Context context, Uri source, MotionSettings settings, String name) throws Exception {
        Bitmap bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.getContentResolver(), source),
                (decoder, info, src) -> {
                    float factor = Math.min(1f, 4096f / Math.max(info.getSize().getWidth(), info.getSize().getHeight()));
                    decoder.setTargetSize(Math.max(1, Math.round(info.getSize().getWidth() * factor)),
                            Math.max(1, Math.round(info.getSize().getHeight() * factor)));
                    decoder.setAllocator(ImageDecoder.ALLOCATOR_SOFTWARE);
                });
        if (bitmap == null) throw new IllegalArgumentException("照片无法解码");
        int[] dimensions = settings.size(bitmap.getWidth(), bitmap.getHeight());
        int width = dimensions[0], height = dimensions[1];
        File temporary = File.createTempFile("motion-", ".mp4", context.getCacheDir());
        MediaCodec codec = null;
        MediaMuxer muxer = null;
        Surface surface = null;
        try {
            MediaFormat format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height);
            format.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface);
            format.setInteger(MediaFormat.KEY_BIT_RATE, 8_000_000);
            format.setInteger(MediaFormat.KEY_FRAME_RATE, 30);
            format.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1);
            codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC);
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
            surface = codec.createInputSurface();
            muxer = new MediaMuxer(temporary.getAbsolutePath(), MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
            codec.start();
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            int track = -1;
            boolean started = false;
            int frames = Math.max(3, Math.round(settings.duration * 30) + 2);
            long startNanos = SystemClock.elapsedRealtimeNanos();
            for (int i = 0; i < frames; i++) {
                long dueNanos = startNanos + i * 1_000_000_000L / 30;
                while (SystemClock.elapsedRealtimeNanos() < dueNanos) {
                    long remainingMillis = (dueNanos - SystemClock.elapsedRealtimeNanos()) / 1_000_000L;
                    if (remainingMillis > 1) Thread.sleep(remainingMillis - 1);
                    else Thread.yield();
                }
                Canvas canvas = surface.lockHardwareCanvas();
                try { MotionRenderer.draw(canvas, bitmap, settings, i / (float) (frames - 1)); }
                finally { surface.unlockCanvasAndPost(canvas); }
                // Drain while encoding to keep the codec output queue from filling.
                boolean outputReady;
                do {
                    int result = codec.dequeueOutputBuffer(info, 10_000);
                    outputReady = result >= 0;
                    if (result == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        track = muxer.addTrack(codec.getOutputFormat()); muxer.start(); started = true;
                    } else if (result >= 0) {
                        if (info.size > 0 && started) {
                            ByteBuffer data = codec.getOutputBuffer(result);
                            if (data == null) throw new IllegalStateException("编码数据丢失");
                            data.position(info.offset); data.limit(info.offset + info.size);
                            muxer.writeSampleData(track, data, info);
                        }
                        codec.releaseOutputBuffer(result, false);
                    }
                } while (outputReady);
            }
            codec.signalEndOfInputStream();
            boolean ended = false;
            while (!ended) {
                int result = codec.dequeueOutputBuffer(info, 100_000);
                if (result == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    track = muxer.addTrack(codec.getOutputFormat()); muxer.start(); started = true;
                } else if (result >= 0) {
                    if (info.size > 0 && started) {
                        ByteBuffer data = codec.getOutputBuffer(result);
                        if (data == null) throw new IllegalStateException("编码数据丢失");
                        data.position(info.offset); data.limit(info.offset + info.size);
                        muxer.writeSampleData(track, data, info);
                    }
                    ended = (info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0;
                    codec.releaseOutputBuffer(result, false);
                }
            }
            muxer.stop();
            muxer.release(); muxer = null;
            codec.stop(); codec.release(); codec = null;
            surface.release(); surface = null;
            Bitmap cover = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888);
            try {
                MotionRenderer.draw(new Canvas(cover), bitmap, settings, .5f);
                return VivoPairWriter.save(context, cover, temporary, name);
            } finally { cover.recycle(); }
        } finally {
            bitmap.recycle();
            if (surface != null) surface.release();
            if (codec != null) { try { codec.stop(); } catch (Exception ignored) {} codec.release(); }
            if (muxer != null) muxer.release();
            temporary.delete();
        }
    }
}
