# iPhone Live Photo 时长调查（2026-11-29）

## 结论

iOS 版生成器默认保持**固定 3.0 秒**。Apple 对相机 Live Photo 的标称定义是快门前后各约 1.5 秒，合计约 3 秒；实际拍摄可因自动裁剪或后期编辑变短。因此，真实样本的时长波动不是“相机在 2.88–3.10 秒内均匀随机选择”的证据。随机化运镜轨迹比随机化百分之一秒级时长更有助于避免批量结果重复。

## 官方依据

- [Apple 支持：拍摄和编辑 Live Photo](https://support.apple.com/en-gb/104966)：快门前后各约 1.5 秒。
- [Apple 开发文档：Live Photo 自动裁剪](https://developer.apple.com/documentation/avfoundation/avcapturephotooutput/islivephotoautotrimmingenabled.md)：默认拍摄约 3 秒，以拍摄请求为中心；相机移动过大时，系统分析内容并自动缩短片段。
- [Apple WWDC16：Advances in iOS Photography](https://developer.apple.com/videos/play/wwdc2016/501/)：称视频片段为标称 3 秒，并解释自动裁剪与 Live Photo 的静帧时间元数据。

## 用户样本

用户提供的 `静物图live效果/1.mov` 至 `8.mov` 是 Live Photo **转视频导出文件**。FFprobe 测得时长依次为 3.012、2.945、2.288、3.000、3.072、2.900、2.933、2.900 秒。其中 7 个在 2.900–3.072 秒，中位数 2.945 秒；`3.mov` 为 2.288 秒。仅凭这些导出 MOV，无法判定 2.288 秒来自相机自动裁剪、照片编辑还是导出流程，也不能把容器时长当作原始 Live Photo 精确时长。

## 对当前程序的影响

`MotionConfiguration.duration` 默认 3.0 秒；`LivePhotoGenerator` 以 30 fps 把目标时长换算为整数帧。若加入 2.88–3.10 秒的百分之一秒随机范围，最终仍会量化成少数几个帧数，不能带来有意义的视觉自然度提升。保留高级参数里的手动时长调整；若后续需要模拟相机的短片段，应依据内容或用户选择裁切时间线，并重新验证静帧位置与 Live Photo 配对，而不是无条件随机抽时长。

## 2026-11-29 实施

根据用户对批量成片轻微时长差异的选择，iOS 与 Android 均保留固定 3.0 秒默认值，并在高级参数加入可选的逐张随机时长。随机范围采用 30 fps 的 87–92 帧，即约 2.90–3.07 秒；抽取结果在当前照片预览与导出间保持一致。此设置只增加批量结果的时长差异，不能代替运镜轨迹和真实相机的自动裁剪。容器实际时长仍需真机核验。
