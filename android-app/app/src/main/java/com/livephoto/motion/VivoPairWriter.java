package com.livephoto.motion;

import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.graphics.Bitmap;
import android.net.Uri;
import android.provider.MediaStore;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;

/** Writes the paired JPG/MP4 structure used by pre-X300 vivo galleries. */
final class VivoPairWriter {
    private static final String DIRECTORY = "DCIM/Camera";
    private static final byte[] USER_TYPE = "vivoMediaExtInfo".getBytes(StandardCharsets.US_ASCII);
    private static final byte[] SIGNATURE = new byte[]{0x1b, 0x2a, 0x39, 0x48, 0x57, 0x66,
            0x75, (byte) 0x84, (byte) 0x93, (byte) 0xa2, (byte) 0xb3};

    static Uri save(Context context, Bitmap cover, File video, String stem) throws Exception {
        if (video.length() == 0) throw new IOException("视频轨为空");
        byte[] random = new byte[14]; new SecureRandom().nextBytes(random);
        StringBuilder id = new StringBuilder(28);
        for (byte value : random) id.append(String.format(java.util.Locale.ROOT, "%02x", value & 0xff));
        String pairId = id.toString();
        String imageJson = "vivo{\"com.vivo.gallery.livephoto.source\":4,"
                + "\"com.vivo.gallery.livePhoto.rotationOffset\":0,"
                + "\"com.vivo.gallery.livePhoto.rotationCheck\":3,"
                + "\"com.android.camera.livephoto\":\"" + pairId + "\",\"version\":2200}";
        String videoJson = "vivo{\"com.android.camera.livephoto\":\"" + pairId
                + "\",\"version\":2016,\"com.vivo.gallery.livePhoto.newCoverTime\":0}";
        byte[] imageTail = tail(imageJson, pairId);
        byte[] videoTail = tail(videoJson, pairId);
        ContentResolver resolver = context.getContentResolver();
        Uri imageUri = null, videoUri = null;
        try {
            imageUri = insert(resolver, MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    stem + ".jpg", "image/jpeg");
            videoUri = insert(resolver, MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                    stem + ".mp4", "video/mp4");
            try (OutputStream out = resolver.openOutputStream(imageUri)) {
                if (out == null) throw new IOException("无法写入图片");
                if (!cover.compress(Bitmap.CompressFormat.JPEG, 94, out)) throw new IOException("封面编码失败");
                out.write(imageTail);
            }
            try (InputStream in = new FileInputStream(video); OutputStream out = resolver.openOutputStream(videoUri)) {
                if (out == null) throw new IOException("无法写入视频");
                byte[] buffer = new byte[65536]; int count;
                while ((count = in.read(buffer)) != -1) out.write(buffer, 0, count);
                int boxSize = 8 + USER_TYPE.length + videoTail.length;
                out.write(ByteBuffer.allocate(8).order(ByteOrder.BIG_ENDIAN).putInt(boxSize)
                        .put((byte) 'u').put((byte) 'u').put((byte) 'i').put((byte) 'd').array());
                out.write(USER_TYPE); out.write(videoTail);
            }
            publish(resolver, videoUri);
            publish(resolver, imageUri);
            return imageUri;
        } catch (Exception error) {
            if (imageUri != null) resolver.delete(imageUri, null, null);
            if (videoUri != null) resolver.delete(videoUri, null, null);
            throw error;
        }
    }

    private static Uri insert(ContentResolver resolver, Uri collection, String name, String mime) throws IOException {
        ContentValues values = new ContentValues();
        values.put(MediaStore.MediaColumns.DISPLAY_NAME, name);
        values.put(MediaStore.MediaColumns.MIME_TYPE, mime);
        values.put(MediaStore.MediaColumns.RELATIVE_PATH, DIRECTORY);
        values.put(MediaStore.MediaColumns.IS_PENDING, 1);
        Uri uri = resolver.insert(collection, values);
        if (uri == null) throw new IOException("无法创建相册资源：" + name);
        return uri;
    }
    private static void publish(ContentResolver resolver, Uri uri) {
        ContentValues values = new ContentValues(); values.put(MediaStore.MediaColumns.IS_PENDING, 0);
        resolver.update(uri, values, null, null);
    }
    private static byte[] tail(String json, String id) throws IOException {
        byte[] data = json.getBytes(StandardCharsets.UTF_8);
        byte[] key = id.getBytes(StandardCharsets.US_ASCII);
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        out.write(data);
        writeInt(out, data.length - 4);
        out.write("cameralbum!".getBytes(StandardCharsets.US_ASCII));
        writeInt(out, 19 + key.length);
        out.write(key);
        out.write(new byte[]{-1, -1, -1, -1});
        out.write(SIGNATURE);
        return out.toByteArray();
    }
    private static void writeInt(OutputStream out, int number) throws IOException {
        out.write((number >>> 24) & 0xff); out.write((number >>> 16) & 0xff);
        out.write((number >>> 8) & 0xff); out.write(number & 0xff);
    }
}
