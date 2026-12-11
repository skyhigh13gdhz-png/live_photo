import AVKit
import SwiftUI

struct MainView: View {
    @ObservedObject var store: BatchStore
    @State private var player: AVPlayer?
    @State private var previewImage: NSImage?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(spacing: 0) {
                treePane.frame(width: 310)
                Divider()
                previewPane.frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                effectPane.frame(width: 285)
            }
            Divider()
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: store.previewURL) { _, url in
            guard let url else { player?.pause(); player = nil; return }
            let newPlayer = AVPlayer(url: url)
            newPlayer.actionAtItemEnd = .pause
            player = newPlayer
            newPlayer.play()
        }
        .task(id: store.selectedPhotoID) {
            previewImage = nil
            guard let url = store.selectedPhoto?.url else { return }
            previewImage = try? await store.thumbnails.thumbnail(for: url, maxPixelSize: 1000)
        }
        .alert(store.exportConfirmationTitle, isPresented: $store.showExportConfirmation) {
            Button("取消", role: .cancel) { }
            if store.isReplacingExisting {
                Button(store.exportConfirmationActionLabel, role: .destructive) { store.confirmPendingExport() }
            } else {
                Button(store.exportConfirmationActionLabel) { store.confirmPendingExport() }
            }
        } message: {
            Text(store.exportConfirmationMessage)
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { notification in
            guard let item = notification.object as? AVPlayerItem, item === player?.currentItem else { return }
            store.markPreviewReviewed()
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "livephoto").font(.title2).foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text("静物 Live Photo 批量生成").font(.headline)
                Text(store.inputURL?.path ?? "选择输入目录；支持递归扫描子目录")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            if store.isScanning {
                ProgressView().controlSize(.small); Text("正在扫描").font(.caption)
                Button("取消") { store.cancelScan() }.buttonStyle(.bordered).controlSize(.small)
            }
            else if store.rootNode != nil { Label("\(store.imageCount) 张", systemImage: "photo.stack").font(.callout) }
            Button("选择目录…", action: store.chooseFolder).buttonStyle(.borderedProminent).disabled(store.isExporting || store.isScanning)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }

    private var treePane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("图片目录").font(.headline)
                Spacer()
                if store.checkedCount > 0 { Text("已勾选 \(store.checkedCount)").font(.caption).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 12).padding(.top, 12)
            TextField("搜索图片或子目录", text: $store.searchText)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 10)
            if store.rootNode == nil {
                if store.isScanning {
                    VStack(spacing: 10) { ProgressView(); Text("正在读取目录结构…").font(.caption).foregroundStyle(.secondary) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView("选择一个目录", systemImage: "folder.badge.plus", description: Text("扫描结果会以可折叠目录树显示。"))
                }
            } else {
                TreeOutlineView(store: store)
            }
            HStack(spacing: 8) {
                Button("全选") { store.selectAll() }.disabled(store.rootNode == nil || store.isExporting)
                Button("清除勾选") { store.clearChecks() }
            }
            .buttonStyle(.bordered)
            .font(.caption)
            .padding(10)
            .disabled(store.isExporting)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }

    private var previewPane: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.selectedPhoto?.name ?? "动态预览").font(.headline).lineLimit(1)
                    if let photo = store.selectedPhoto {
                        Text("\(photo.effect?.title ?? "效果待分配")\(photo.effectPinned ? " · 手动指定" : "") · \(String(format: "%.2f", photo.duration)) 秒 · \(photo.state.label)")
                            .font(.caption).foregroundStyle(.secondary)
                        if let error = photo.errorMessage {
                            Text(error).font(.caption).foregroundStyle(.red).lineLimit(2).help(error)
                        }
                    } else {
                        Text("从左侧目录树选择图片").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let photo = store.selectedPhoto {
                    Menu {
                        ForEach(MotionEffect.stillCases) { effect in
                            Button {
                                store.chooseEffectForCurrent(effect)
                            } label: {
                                if photo.effect == effect {
                                    Label(effect.title, systemImage: "checkmark")
                                } else {
                                    Text(effect.title)
                                }
                            }
                        }
                    } label: {
                        Label("本张选择效果", systemImage: "slider.horizontal.3")
                    }
                    .menuStyle(.borderedButton)
                    .disabled(store.isExporting)
                    Button { store.regenerate(.current) } label: { Label("重抽本张", systemImage: "shuffle") }
                        .buttonStyle(.bordered).disabled(store.isExporting || store.enabledEffects.isEmpty)
                }
            }
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.88))
                if let player {
                    NativePlayerSurface(player: player)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .padding(8)
                } else if let previewImage, !store.previewIsLoading {
                    Image(nsImage: previewImage).resizable().scaledToFit().padding(20)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                } else if store.previewIsLoading {
                    VStack(spacing: 10) { ProgressView(); Text("正在生成轻量动态预览…").font(.callout).foregroundStyle(.white.opacity(0.8)) }
                } else {
                    ContentUnavailableView("预览区域", systemImage: "play.rectangle", description: Text("选中图片后生成同轨迹的动态预览。"))
                        .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let player {
                CompactPlaybackControls(player: player)
            }
            HStack {
                if let photo = store.selectedPhoto, let url = photo.url {
                    Text(url.deletingLastPathComponent().path).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                } else { Text("预览按需生成；不会一次性编码整个目录。").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button { store.replayPreview() } label: { Label("重新播放", systemImage: "arrow.counterclockwise") }
                    .buttonStyle(.bordered).disabled(store.selectedPhoto == nil || store.previewIsLoading || store.isExporting)
            }
        }
        .padding(16)
    }

    private var effectPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("随机效果范围").font(.headline).padding(.horizontal, 14).padding(.top, 14)
            Text("每张图片独立抽取；重抽只影响目标范围。").font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(MotionEffect.stillCases) { effect in
                        Toggle(isOn: Binding(
                            get: { store.enabledEffects.contains(effect) },
                            set: { _ in store.toggleEffect(effect) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(effect.title).font(.callout)
                                Text("已分配 \(store.effectCounts[effect, default: 0]) 张").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(.horizontal, 14).padding(.vertical, 5)
                        .disabled(store.isExporting || (store.enabledEffects.count == 1 && store.enabledEffects.contains(effect)))
                    }
                    Divider().padding(.horizontal, 14).padding(.vertical, 8)
                    Toggle("每张时长随机（2.90～3.07 秒）", isOn: Binding(
                        get: { store.randomizeDuration }, set: { store.setRandomizeDuration($0) }
                    ))
                        .toggleStyle(.checkbox).font(.caption).padding(.horizontal, 14)
                        .disabled(store.isExporting)
                    Text(store.randomizeDuration ? "按 30 fps 帧数抽取，预览与导出一致。" : "默认固定 3.00 秒。")
                        .font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 14).padding(.top, 4)
                }
                .padding(.bottom, 12)
            }
            Divider()
            Menu {
                Button("重抽当前图片") { store.regenerate(.current) }
                    .disabled(store.selectedPhoto == nil)
                Button("重抽勾选图片（\(store.checkedCount)）") { store.regenerate(.checked) }
                    .disabled(store.checkedCount == 0)
                Button("重抽当前文件夹") { store.regenerate(.currentFolder) }
                Divider()
                Button("重抽全部图片") { store.regenerate(.all) }
            } label: {
                Label("重新生成预览效果…", systemImage: "shuffle")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .menuStyle(.borderedButton)
            .padding(12)
            .disabled(store.rootNode == nil || store.isExporting || store.enabledEffects.isEmpty)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if store.isExporting {
                ProgressView(value: store.progress)
                HStack {
                    Text(store.statusText).font(.caption)
                    if !store.currentFile.isEmpty { Text("· \(store.currentFile)").font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    Spacer()
                    if let estimate = store.remainingEstimate { Text("约剩 \(remainingText(estimate))").font(.caption).monospacedDigit() }
                    Button("取消") { store.cancelExport() }.buttonStyle(.bordered)
                }
            } else {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.statusText).font(.caption).lineLimit(1)
                        if let path = store.outputPath {
                            Text("输出：\(path) · 全部预计约 \(storageText(store.estimatedSpace)) · 可用 \(storageText(store.availableDiskBytes))")
                                .font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                    Spacer()
                    if store.canRevealOutputDirectory {
                        Button("在访达中显示") { store.revealOutputDirectory() }
                            .buttonStyle(.bordered)
                            .help("在访达中打开生成的 Live Photo 输出目录")
                    }
                    if store.failedCount > 0 {
                        Button("重试失败（\(store.failedCount)）") { store.export(.failed) }.buttonStyle(.bordered)
                    }
                    Button("导出勾选（\(store.checkedCount)）") { store.export(.checked) }
                        .buttonStyle(.bordered).disabled(store.checkedCount == 0 || store.rootNode == nil || store.isScanning)
                    Button("导出全部") { store.export(.all) }
                        .buttonStyle(.borderedProminent).disabled(store.rootNode == nil || store.imageCount == 0 || store.isScanning)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private func remainingText(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return "\(hours)小时\(minutes)分" }
        return minutes > 0 ? "\(minutes)分\(seconds)秒" : "\(seconds)秒"
    }

    private func storageText(_ bytes: Int64) -> String {
        if bytes >= 1_000_000_000 { return String(format: "%.1f GB", Double(bytes) / 1_000_000_000) }
        return String(format: "%.0f MB", Double(bytes) / 1_000_000)
    }
}

private extension ExportState {
    var label: String {
        switch self {
        case .waiting: "待预览"
        case .previewing: "生成预览中"
        case .ready: "待导出"
        case .exporting: "导出中"
        case .exported: "已导出"
        case .failed: "失败"
        case .blocked: "输出名冲突"
        }
    }
}

/// Use AppKit's AVPlayerView directly. SwiftUI's VideoPlayer crashes in the
/// user's macOS 26.6.2 runtime while building its AVKit SwiftUI view metadata.
private struct NativePlayerSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}

private struct CompactPlaybackControls: View {
    let player: AVPlayer

    var body: some View {
        TimelineView(.periodic(from: Date.now, by: 0.1)) { _ in
            let current = seconds(player.currentTime())
            let duration = seconds(player.currentItem?.duration ?? .zero)
            HStack(spacing: 9) {
                Button {
                    if player.rate == 0 { player.play() } else { player.pause() }
                } label: {
                    Image(systemName: player.rate == 0 ? "play.fill" : "pause.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(player.rate == 0 ? "播放预览" : "暂停预览")

                Slider(
                    value: Binding(
                        get: { current },
                        set: { player.seek(to: CMTime(seconds: $0, preferredTimescale: 600)) }
                    ),
                    in: 0...max(duration, 0.01)
                )
                .controlSize(.small)
                .disabled(duration <= 0)

                Text("\(clockText(current)) / \(clockText(duration))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 72, alignment: .trailing)
            }
            .frame(height: 22)
            .padding(.horizontal, 2)
        }
    }

    private func seconds(_ time: CMTime) -> Double {
        let value = CMTimeGetSeconds(time)
        return value.isFinite ? max(0, value) : 0
    }

    private func clockText(_ value: Double) -> String {
        let total = max(0, Int(value.rounded(.down)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
