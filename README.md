# Live Photo iOS

将静态照片转换为带轻微运镜和几何形变的 Apple Live Photo，并直接保存到 iPhone 系统照片。

`codex/ios-app` 保持 iOS App 的开发基线；`codex/mac-batch-tool` 增加独立的原生 macOS 批处理工具。Mac 版包含 iOS 十种静物运镜，并另外提供本机 Core ML 驱动的“空间视差”效果。

## 当前状态

- 已完成 iOS 技术调研与实施设计。
- 已创建 SwiftUI iOS 工程并通过真机 Live Photo 保存验收。
- 支持最多 20 张有序多选与批量生成。
- 支持推近、拉远、上下左右平移和斜向 7 种运镜。
- 新增“静物拍摄”合集：含快推微晃、轻推漂移及 8 段 iPhone 手持静物样本的轨迹；可单选或多选，对多张照片逐张随机分配，并可重抽本张或全部。预览与导出使用同一已抽取效果。
- 支持纵向伸缩、横向伸缩、仿射倾斜、轻微侧倾和镜头呼吸 5 种形变。
- 可选运镜、形变、组合或每张随机；高级参数默认收起。
- 高级参数默认固定 3 秒，也可按 30 fps 的 87–92 帧（约 2.90–3.07 秒）为每张照片抽取时长；预览与导出共用抽取结果。
- 默认跟随原图比例导出，也可手动选择 9:16、4:5 或 1:1。
- 预览与导出共用同一 Core Image 渲染器。
- 标题下的预览和照片缩略条固定显示，选图入口及效果设置独立滚动，底部生成按钮固定。
- iOS 26.5 Simulator 构建、单元测试、安装启动和首屏检查已通过。
- arm64 iPhoneOS 26.5 SDK 无签名构建已通过。
- 新增原生 macOS 目录批处理 UI：虚拟化目录树、按需动态预览、效果重抽、断点恢复和配对 JPG/MOV 导出。
- Mac 新增“空间视差”：Core ML 估计单张照片的深度，Vision 提取前景蒙版，轻微移动背景并固定前景，生成 2.5D Live Photo 动效。
- 下一阶段：真机验收批量生成、7 种运镜、5 种形变及 35 种组合的视觉强度。

## 文档

- [iOS App 技术调研与实施设计](docs/ios-app-technical-design.md)
- [开发验证记录](docs/development-log.md)
- [静物拍摄合集迁移记录](docs/still-capture-collection.md)
- [iPhone Live Photo 时长调查](docs/iphone-live-duration-study.md)
- [macOS 原型参考说明](references/macos-prototype/README.md)
- [Mac 静物 Live Photo 批处理脚本](MacBatchScript/README.md)
- [Mac 静物 Live Photo 批处理 App](MacBatchTool/README.md)

## Mac 批处理脚本

`MacBatchScript/` 是独立脚本版工具：选一个输入目录后，递归查找图片并逐张随机使用静物拍摄合集的 10 种运镜之一；输出目录默认为同级的 `<输入目录名>_live`，保留子目录和图片文件名，生成配对 JPG/MOV Live Photo 文件。适合从 Finder 双击 `.command` 或在终端调用。

`MacBatchTool/` 是对应的原生 macOS UI：支持树形浏览和搜索、手动勾选图片、预览与重抽单张/文件夹/勾选项/全部、随机范围设置，以及逐张导出配对 JPG/MOV。11 种效果包括原十种静物运镜和空间视差。Xcode 工程位于 `MacBatchTool.xcodeproj/`。

## 原型参考边界

`references/macos-prototype/` 仅保留两类迁移依据：

- 7 种运镜、5 种形变及参数基准。
- JPEG/MOV Live Photo 配对元数据和 PhotoKit 保存逻辑。

该目录不会加入 iOS App target，也不作为 iOS 可执行代码发布。完成原生迁移与回归基准固化后，可整体删除。
