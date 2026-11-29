# Android 动态照片版（vivo X100s Pro）

独立于 iOS 工程的 Android Studio 项目。支持最多 20 张有序多选、原有 7 种运镜加“快推微晃”预设、5 种形变、组合/运镜/形变/随机模式、随机范围、逐张或全部重抽、缩略图切换、重新预览、画面比例及高级参数。预览与导出共用 `MotionRenderer`，随机预览使用与导出相同的已抽取效果。

## vivo 导出格式

X100s Pro 真机反馈：早期 JPEG 内附 MP4 的单文件实现只显示静态图片。当前默认改为旧款 vivo 的双文件配对格式：同名 `IMG_LP_*.jpg` 与 `IMG_LP_*.mp4` 存入 `DCIM/Camera`，两端写入共享的 `com.android.camera.livephoto` ID。格式线索来自 [vivo 技术文章](https://www.cnblogs.com/vivotech/p/20635696)及[公开的旧款 vivo 配对格式研究](https://github.com/LengxiQwQ/live-photo-box/blob/66b619249c32a6d6d4080063d64df9471589f003/LivePhotoBox.Core/Services/Protocols/VivoDualFileMetadataWriter.cs)。本工程依据文件结构独立实现，没有引入该项目代码。

## 构建与验证

用 Android Studio 打开 `android-app/`，安装 Android SDK 36，执行 `assembleDebug`。APK 位于 `app/build/outputs/apk/debug/app-debug.apk`。

Android 36.1 模拟器已验证：选择 JPG 后动画预览可见；导出生成同名 JPG/MP4，两个配对 ID 一致，JPEG 与 H.264 MP4 可解码，3 秒设置的 MP4 实测 2.9408 秒。**模拟器无法验证 vivo 相册是否将它们合并显示为动态照片**。请在 X100s Pro 上生成新照片，检查相册动态标识与长按播放。若仍显示静态图，下一步需对照手机里一组能播放的原始文件（原生相机或微信保存）检查私有字段及媒体索引。

用户已确认 iOS 版 Live Photo 经微信发送到该手机后仍能动态播放。这证明该手机能识别某种外部导入格式，但微信可能重封装文件，不能直接把 Apple JPEG/MOV 配对标记复制为 Android 相册输入。

### 固定预览

标题、预览、当前张数及缩略图固定在页面顶部；效果设置单独滚动，底部生成按钮固定。2026-11-25 已在 Android 36.1 模拟器选图后滚动验证预览位置不变。

## 快推微晃预设

在“效果类型 → 运镜 → 快推微晃”选择。首次选中会把运镜强度设为 18%；建议时长 3 秒。前 0.4 秒推近，约 2.1 秒前维持近景并有低频微位移，2.1–2.4 秒拉回，末段保持原构图。时长改动时各阶段按比例缩放。该效果基于整张静态照片的二维运镜，无法从单张照片生成真实景深或人物独立运动。

2026-11-29 根据真机观感反馈，已将“快推微晃”停留段的漂移收敛：18% 强度下最大画面位移约 0.41%，往复速度也降低；推近与拉回节奏不变。
