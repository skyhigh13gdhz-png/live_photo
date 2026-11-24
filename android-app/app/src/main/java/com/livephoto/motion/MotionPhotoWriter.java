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
import java.nio.charset.StandardCharsets;

final class MotionPhotoWriter {
    static Uri save(Context context, Bitmap cover, File video, String name) throws Exception {
        ByteArrayOutputStream photo = new ByteArrayOutputStream();
        if (!cover.compress(Bitmap.CompressFormat.JPEG, 94, photo)) throw new IOException("封面编码失败");
        byte[] jpeg = photo.toByteArray();
        long videoLength = video.length();
        if (videoLength <= 0) throw new IOException("视频轨为空");
        String xmp = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">"
                + "<rdf:Description rdf:about=\"\" xmlns:GCamera=\"http://ns.google.com/photos/1.0/camera/\""
                + " xmlns:Container=\"http://ns.google.com/photos/1.0/container/\""
                + " xmlns:Item=\"http://ns.google.com/photos/1.0/container/item/\""
                + " xmlns:VCamera=\"http://ns.vivo.com/photos/1.0/camera/\""
                + " GCamera:MotionPhoto=\"1\" GCamera:MotionPhotoVersion=\"1\""
                + " GCamera:MotionPhotoPresentationTimestampUs=\"0\""
                + " VCamera:VMotionPhotoVersion=\"1\" VCamera:VMotionPhotoSource=\"1\""
                + " VCamera:VMediaKitVersion=\"1.0.0.5\">"
                + "<Container:Directory><rdf:Seq>"
                + "<rdf:li rdf:parseType=\"Resource\"><Container:Item Item:Mime=\"image/jpeg\" Item:Semantic=\"Primary\" Item:Padding=\"0\"/></rdf:li>"
                + "<rdf:li rdf:parseType=\"Resource\"><Container:Item Item:Mime=\"video/mp4\" Item:Semantic=\"MotionPhoto\" Item:Length=\""
                + videoLength + "\" Item:Padding=\"0\"/></rdf:li>"
                + "</rdf:Seq></Container:Directory></rdf:Description></rdf:RDF></x:xmpmeta>";
        byte[] prefix = "http://ns.adobe.com/xap/1.0/\0".getBytes(StandardCharsets.US_ASCII);
        byte[] xml = xmp.getBytes(StandardCharsets.UTF_8);
        int length = prefix.length + xml.length + 2;
        if (length > 65535) throw new IOException("XMP 元数据过长");
        ContentResolver resolver = context.getContentResolver();
        ContentValues values = new ContentValues();
        values.put(MediaStore.Images.Media.DISPLAY_NAME, name);
        values.put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg");
        values.put(MediaStore.Images.Media.RELATIVE_PATH, "DCIM/照片动起来");
        values.put(MediaStore.Images.Media.IS_PENDING, 1);
        Uri destination = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values);
        if (destination == null) throw new IOException("无法创建相册条目");
        try {
            try (OutputStream out = resolver.openOutputStream(destination); InputStream in = new FileInputStream(video)) {
                if (out == null) throw new IOException("无法写入相册");
                out.write(jpeg, 0, 2);
                out.write(0xff); out.write(0xe1);
                out.write((length >>> 8) & 0xff); out.write(length & 0xff);
                out.write(prefix); out.write(xml);
                out.write(jpeg, 2, jpeg.length - 2);
                byte[] buffer = new byte[65536]; int count;
                while ((count = in.read(buffer)) != -1) out.write(buffer, 0, count);
            }
            values.clear(); values.put(MediaStore.Images.Media.IS_PENDING, 0);
            resolver.update(destination, values, null, null);
            return destination;
        } catch (Exception error) { resolver.delete(destination, null, null); throw error; }
    }
}
