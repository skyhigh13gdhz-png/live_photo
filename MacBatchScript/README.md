# Mac 静物 Live Photo 批处理脚本

## 使用

解压或保留整个 `MacBatchScript` 文件夹，双击 `运行Mac静物Live批处理.command`，在系统选择器中选一个包含图片的目录。文件夹内带有运镜和轨迹源码，因此可单独分发。也可从终端执行：

```sh
./MacBatchScript/运行Mac静物Live批处理.command "/path/to/FLOW生成产品静态图"
```

默认在输入目录同级创建 `输入目录名_live`。也可以指定输出目录：

```sh
./MacBatchScript/运行Mac静物Live批处理.command "/path/to/input" "/path/to/output"
```

脚本递归读取 JPG、JPEG、PNG、HEIC、TIF、TIFF、BMP、GIF；跳过隐藏内容和软件包。每张图片随机抽取静物合集 10 种运镜之一，生成 Live Photo 配对的 `.jpg` 和 `.mov`，保持相对目录结构和原始文件名（封面统一使用 JPG）。如果目标文件已存在则跳过该图并报错，不覆盖旧文件。输出目录不能与输入相同或位于输入目录内部。

需要 macOS 和 Xcode Command Line Tools（含 Swift）。首次运行时如果 macOS 阻止打开 `.command`，在终端运行：

```sh
chmod +x "/完整路径/MacBatchScript/运行Mac静物Live批处理.command"
```

## 结果解释

Apple Live Photo 是一张 JPEG 和一段 MOV 通过配对标识组成的资源对，所以输出中每张原图会对应同名 JPG/MOV 两个文件；不是普通 MP4。脚本生成约 2.90–3.07 秒、30 fps 的片段，静帧标记位于中间。
