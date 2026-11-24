# Android 动态照片版（vivo X100s Pro 验证中）

独立于 iOS 工程的 Android Studio 项目。选择最多 20 张静态图，沿用原版 7 种运镜、5 种形变、随机与组合、高级强度和比例配置。预览与编码共用 `MotionRenderer`。

导出流程：MediaCodec 生成短 MP4 → JPEG 封面写入 Motion Photo XMP 与 vivo `VCamera` 标记 → 在 JPEG 末尾追加 MP4 → 通过 MediaStore 保存为相册图片。这是 **Live 图候选实现**，不是单独保存 MP4。Google Motion Photo 格式和 vivo 标签有公开资料依据，但 vivo X100s Pro 的相册识别尚未真机验证。

## 构建

用 Android Studio 打开 `android-app/`，安装 Android SDK 36，执行 `assembleDebug`。本机已成功生成 `app/build/outputs/apk/debug/app-debug.apk`。

## 真机验收门槛

1. 获取 X100s Pro 原生相机拍摄的一张动态照片原始文件，检查 JPG/MP4 是否双文件、文件尾部和元数据。
2. 在 X100s Pro 安装 APK，生成一张，确认 vivo 相册显示动态照片标识，并能长按播放、分享后仍保留动态效果。
3. 如果相册不识别，依据样本实现该机型的双文件私有配对；不可把“MediaStore 写入成功”视为 Live 图验收通过。

当前实现只在 Android SDK 36 编译通过，未做真机生成与相册识别验证。

用户已确认：iOS 版生成的 Live Photo 通过微信发送到该 vivo 手机，下载后在手机上仍显示为动态图。这证明该手机能识别某种外部导入的动态照片，但微信可能重封装文件；不能据此判定当前 APK 的 JPEG+MP4+XMP 输出已被识别。后续可从微信下载的原始文件做字节级对照，无需原生相机样本。

### 预览修复记录

2026-11-24 修复已选照片后预览空白，并调整为接近 iOS 版的预览、效果卡片、底部操作区布局。已在 Android 36.1 模拟器用本地 JPG 验证预览显示；vivo 真机需重新安装最新 APK 复测。
