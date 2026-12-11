import AppKit
import AVFoundation
import Combine
import Foundation

@MainActor
final class BatchStore: ObservableObject {
    @Published private(set) var rootNode: BatchNode?
    @Published private(set) var inputURL: URL?
    @Published private(set) var selectedNodeID: UUID?
    @Published private(set) var selectedPhotoID: UUID?
    @Published private(set) var checkedPhotoIDs = Set<UUID>()
    @Published private(set) var treeRevision = 0
    @Published private(set) var fullTreeRevision = 0
    @Published private(set) var lastChangedNodeID: UUID?
    @Published private(set) var previewURL: URL?
    @Published private(set) var previewIsLoading = false
    @Published private(set) var statusText = "选择图片目录开始。"
    @Published private(set) var isScanning = false
    @Published private(set) var isExporting = false
    @Published private(set) var progress = 0.0
    @Published private(set) var succeededCount = 0
    @Published private(set) var failedCount = 0
    @Published private(set) var currentFile = ""
    @Published private(set) var remainingEstimate: TimeInterval?
    @Published private(set) var availableDiskBytes: Int64 = 0
    @Published var enabledEffects = Set(MotionEffect.stillCases)
    @Published var randomizeDuration = false
    @Published var showExportConfirmation = false
    @Published var searchText = ""
    @Published private(set) var pendingExportIDs: [UUID] = []
    @Published private(set) var effectCounts: [MotionEffect: Int] = [:]

    let thumbnails = ThumbnailService()
    private let scanner = BatchScanner()
    private let previewService = PreviewService()
    private let exporter = LivePhotoExporter()
    private let manifestStore = SessionManifestStore()
    private var nodesByID: [UUID: BatchNode] = [:]
    private var allPhotoNodes: [BatchNode] = []
    private var outputURL: URL?
    private var previewTask: Task<Void, Never>?
    private var exportTask: Task<Void, Never>?
    private var exportStartedAt: Date?
    private var completedAtStart = 0
    private var manifestSaveTask: Task<Void, Never>?
    private var pendingNeedsReplace = false
    private var pendingHasUnreviewed = false
    private var pendingSpaceWarning = false
    private var pendingConflictCount = 0
    private var scanTask: Task<Void, Never>?

    var selectedNode: BatchNode? { selectedNodeID.flatMap { nodesByID[$0] } }
    var selectedPhoto: BatchNode? { selectedPhotoID.flatMap { nodesByID[$0] } }
    var outputPath: String? { outputURL?.path }
    var canRevealOutputDirectory: Bool {
        guard let outputURL else { return false }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: outputURL.path, isDirectory: &isDirectory)
            && isDirectory.boolValue
    }
    func node(withID id: UUID) -> BatchNode? { nodesByID[id] }
    var imageCount: Int { allPhotoNodes.count }
    var checkedCount: Int { checkedPhotoIDs.count }
    var unreviewedCount: Int { pendingExportIDs.compactMap { nodesByID[$0] }.filter { !$0.previewReviewed }.count }
    var estimatedSpace: Int64 { Int64(imageCount) * 6_000_000 }
    var pendingEstimatedSpace: Int64 { Int64(pendingExportIDs.count) * 6_000_000 }
    var isReplacingExisting: Bool { pendingNeedsReplace }
    var exportConfirmationTitle: String { pendingNeedsReplace ? "确认替换并导出？" : "确认导出？" }
    var exportConfirmationActionLabel: String { pendingNeedsReplace ? "替换并导出" : "仍然导出" }
    var exportConfirmationMessage: String {
        var warnings: [String] = []
        if pendingConflictCount > 0 { warnings.append("有 \(pendingConflictCount) 张因同一目录内文件主名重复而跳过，请先重命名源图。") }
        if pendingHasUnreviewed { warnings.append("本次范围有 \(unreviewedCount) 张预览尚未完整播放。") }
        if pendingNeedsReplace { warnings.append("本次范围已有同名 JPG/MOV，确认后会替换这些配对文件。") }
        if pendingSpaceWarning {
            warnings.append("本次预计需要约 \(storageDescription(pendingEstimatedSpace))，当前卷可用 \(storageDescription(availableDiskBytes))。")
        }
        return warnings.joined(separator: "\n")
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "扫描此目录"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        scanTask?.cancel()
        scanTask = Task { await scan(url.resolvingSymlinksInPath().standardizedFileURL) }
    }

    func cancelScan() { scanTask?.cancel() }

    func scan(_ url: URL) async {
        guard !isExporting else { return }
        isScanning = true
        statusText = "正在扫描目录…"
        inputURL = url
        outputURL = url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + "_live", isDirectory: true)
        availableDiskBytes = (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        previewTask?.cancel(); previewURL = nil; selectedPhotoID = nil; checkedPhotoIDs.removeAll()
        searchText = ""
        previewIsLoading = false; selectedNodeID = nil
        rootNode = nil; nodesByID.removeAll(); allPhotoNodes.removeAll(); effectCounts = [:]
        reloadTree()
        defer { isScanning = false; scanTask = nil }
        do {
            let scanned = try await scanner.scan(url)
            try Task.checkCancellation()
            guard !scanned.isEmpty else { statusText = "没有找到支持的图片。"; return }
            var outputStemCounts: [String: Int] = [:]
            for image in scanned {
                let stem = URL(fileURLWithPath: image.relativePath).deletingPathExtension().path
                    .precomposedStringWithCanonicalMapping.lowercased()
                outputStemCounts[stem, default: 0] += 1
            }
            let conflictingPhotoIDs = Set(scanned.compactMap { image -> UUID? in
                let stem = URL(fileURLWithPath: image.relativePath).deletingPathExtension().path
                    .precomposedStringWithCanonicalMapping.lowercased()
                return outputStemCounts[stem, default: 0] > 1 ? image.id : nil
            })
            let saved = await manifestStore.load(root: url)
            if let storedValues = saved?.enabledEffectRawValues {
                let storedEffects = Set(storedValues.compactMap(MotionEffect.init(rawValue:)))
                if !storedEffects.isEmpty { enabledEffects = storedEffects }
            }
            if let storedDurationMode = saved?.randomizeDuration { randomizeDuration = storedDurationMode }
            var oldByPath = Dictionary(uniqueKeysWithValues: (saved?.photos ?? []).map { ($0.relativePath, $0) })
            let root = BatchNode(name: url.lastPathComponent, kind: .folder, url: url)
            var index: [UUID: BatchNode] = [root.id: root]
            var folderMap: [String: BatchNode] = ["": root]
            for image in scanned {
                try Task.checkCancellation()
                let parts = image.relativePath.split(separator: "/").map(String.init)
                var parentPath = ""
                var parent = root
                for component in parts.dropLast() {
                    let path = parentPath.isEmpty ? component : parentPath + "/" + component
                    if let existing = folderMap[path] { parent = existing }
                    else {
                        let folder = BatchNode(name: component, kind: .folder)
                        folder.parent = parent; parent.children.append(folder)
                        folderMap[path] = folder; index[folder.id] = folder; parent = folder
                    }
                    parentPath = path
                }
                let photo = BatchNode(id: image.id, name: image.url.lastPathComponent, kind: .photo,
                                      url: image.url, byteCount: image.byteCount, modifiedAt: image.modifiedAt)
                photo.parent = parent
                if let old = oldByPath.removeValue(forKey: image.relativePath),
                   old.byteCount == image.byteCount, old.modifiedAt == image.modifiedAt,
                   let oldEffect = MotionEffect(rawValue: old.effectRawValue) {
                    photo.effectPinned = old.effectPinned ?? false
                    let effectAllowed = photo.effectPinned || enabledEffects.contains(oldEffect)
                    photo.effect = effectAllowed ? oldEffect : (enabledEffects.randomElement() ?? MotionEffect.stillCases[0])
                    photo.duration = old.duration
                    photo.previewReviewed = old.previewReviewed && effectAllowed
                    let photoOut = outputURL!.appendingPathComponent(image.relativePath).deletingPathExtension().appendingPathExtension("jpg")
                    let movieOut = photoOut.deletingPathExtension().appendingPathExtension("mov")
                    photo.state = effectAllowed && old.exported && FileManager.default.fileExists(atPath: photoOut.path)
                        && FileManager.default.fileExists(atPath: movieOut.path) ? .exported : .ready
                } else {
                    photo.effect = enabledEffects.randomElement() ?? MotionEffect.stillCases[0]
                    photo.duration = randomizeDuration ? Double(Int.random(in: MotionConfiguration.naturalDurationFrames)) / 30 : 3
                    photo.state = .ready
                }
                if conflictingPhotoIDs.contains(image.id) {
                    photo.outputNameConflict = true
                    photo.state = .blocked
                    photo.previewReviewed = false
                    photo.errorMessage = "同一目录内存在相同文件主名的图片，输出 JPG/MOV 会重名。请先重命名源文件。"
                }
                parent.children.append(photo); index[photo.id] = photo
            }
            sortTree(root)
            rootNode = root; nodesByID = index
            allPhotoNodes = scanned.compactMap { index[$0.id] }
            updateEffectCounts()
            reloadTree()
            selectedNodeID = root.id
            statusText = "扫描完成：\(scanned.count) 张图片；动态预览按需生成。"
            persistManifest()
        } catch is CancellationError {
            statusText = "扫描已取消。"
        } catch {
            statusText = "扫描失败：\(error.localizedDescription)"
        }
    }

    func selectNode(_ node: BatchNode) {
        guard !isExporting else { return }
        selectedNodeID = node.id
        if node.kind == .photo { selectPhoto(node) }
        else { selectedPhotoID = nil; previewTask?.cancel(); previewURL = nil; previewIsLoading = false }
    }

    func selectPhoto(_ node: BatchNode) {
        guard !isExporting, node.kind == .photo, let source = node.url, let effect = node.effect else { return }
        selectedNodeID = node.id; selectedPhotoID = node.id
        previewTask?.cancel()
        let wasExported = node.state == .exported
        let wasBlocked = node.outputNameConflict
        previewIsLoading = true; previewURL = nil
        if !wasBlocked { node.errorMessage = nil }
        node.state = wasExported ? .exported : (wasBlocked ? .blocked : .previewing)
        reloadNode(node)
        let id = node.id, duration = node.duration
        previewTask = Task {
            do {
                let url = try await previewService.preview(source: source, effect: effect, duration: duration)
                guard !Task.isCancelled, selectedPhotoID == id else { return }
                previewURL = url; previewIsLoading = false
                if !wasExported && !wasBlocked { node.state = .ready }
                reloadNode(node)
            } catch {
                guard !Task.isCancelled, selectedPhotoID == id else { return }
                previewIsLoading = false
                node.state = wasExported ? .exported : (wasBlocked ? .blocked : .failed)
                if !wasBlocked { node.errorMessage = error.localizedDescription }
                reloadNode(node); statusText = "预览失败：\(error.localizedDescription)"
            }
        }
    }

    func replayPreview() {
        guard let photo = selectedPhoto else { return }
        selectPhoto(photo)
    }

    func markPreviewReviewed() {
        guard let selectedPhoto, selectedPhoto.state != .exporting else { return }
        selectedPhoto.previewReviewed = true
        reloadNode(selectedPhoto)
        persistManifest()
    }

    func chooseEffectForCurrent(_ effect: MotionEffect) {
        guard !isExporting, let photo = selectedPhoto else { return }
        photo.effect = effect
        photo.effectPinned = true
        photo.previewReviewed = false
        photo.state = photo.outputNameConflict ? .blocked : .ready
        if !photo.outputNameConflict { photo.errorMessage = nil }
        updateEffectCounts()
        reloadTree()
        persistManifest()
        statusText = "本张效果已指定为「\(effect.title)」，正在更新预览。"
        selectPhoto(photo)
    }

    func toggleChecked(_ node: BatchNode) {
        guard !isExporting else { return }
        let ids = node.photos.map(\.id)
        guard !ids.isEmpty else { return }
        let allChecked = ids.allSatisfy(checkedPhotoIDs.contains)
        if allChecked { ids.forEach { checkedPhotoIDs.remove($0) } }
        else { ids.forEach { checkedPhotoIDs.insert($0) } }
        reloadTree()
    }

    func clearChecks() { checkedPhotoIDs.removeAll(); reloadTree() }

    func selectAll() {
        checkedPhotoIDs = Set(allPhotoNodes.map(\.id))
        reloadTree()
    }

    func visibleChildren(of node: BatchNode?) -> [BatchNode] {
        guard let node else { return rootNode.map { [$0] } ?? [] }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return node.children }
        if node.name.localizedCaseInsensitiveContains(query) { return node.children }
        var ancestor = node.parent
        while let folder = ancestor {
            if folder.name.localizedCaseInsensitiveContains(query) { return node.children }
            ancestor = folder.parent
        }
        return node.children.filter { matches($0, query: query) }
    }

    private func matches(_ node: BatchNode, query: String) -> Bool {
        if node.name.localizedCaseInsensitiveContains(query) { return true }
        return node.kind == .folder && node.children.contains { matches($0, query: query) }
    }

    func confirmPendingExport() {
        showExportConfirmation = false
        beginExport(ids: pendingExportIDs, replace: pendingNeedsReplace)
    }

    func checkState(_ node: BatchNode) -> NSControl.StateValue {
        let ids = node.photos.map(\.id)
        guard !ids.isEmpty else { return .off }
        let selected = ids.filter(checkedPhotoIDs.contains).count
        if selected == 0 { return .off }
        return selected == ids.count ? .on : .mixed
    }

    func toggleEffect(_ effect: MotionEffect) {
        if enabledEffects.contains(effect) {
            guard enabledEffects.count > 1 else { return }
            enabledEffects.remove(effect)
        } else { enabledEffects.insert(effect) }
        var reassigned = 0
        var selectedWasReassigned = false
        for photo in allPhotoNodes where !photo.effectPinned && !enabledEffects.contains(photo.effect ?? effect) {
            photo.effect = enabledEffects.randomElement() ?? MotionEffect.stillCases[0]
            photo.previewReviewed = false
            photo.state = photo.outputNameConflict ? .blocked : .ready
            if photo.id == selectedPhotoID { selectedWasReassigned = true }
            reassigned += 1
        }
        reloadTree()
        updateEffectCounts()
        if selectedWasReassigned, let selectedPhoto { selectPhoto(selectedPhoto) }
        persistManifest()
        if reassigned > 0 {
            statusText = "效果范围已更新，\(reassigned) 张超出新范围的图片已重新分配。"
        } else { statusText = "效果范围已更新。" }
    }

    func setRandomizeDuration(_ enabled: Bool) {
        guard randomizeDuration != enabled else { return }
        randomizeDuration = enabled
        for photo in allPhotoNodes {
            photo.duration = enabled ? Double(Int.random(in: MotionConfiguration.naturalDurationFrames)) / 30 : 3
            photo.previewReviewed = false
            photo.state = photo.outputNameConflict ? .blocked : .ready
        }
        reloadTree()
        persistManifest()
        statusText = enabled ? "时长已为每张图片单独抽取；检查预览后导出。" : "时长已统一设为 3.00 秒。"
        if let selectedPhoto { selectPhoto(selectedPhoto) }
    }

    func regenerate(_ scope: SelectionScope) {
        let photos = photos(for: scope)
        guard !photos.isEmpty, !enabledEffects.isEmpty else { return }
        let pool = Array(enabledEffects)
        for photo in photos {
            let alternatives = pool.filter { $0 != photo.effect }
            photo.effect = (alternatives.isEmpty ? pool : alternatives).randomElement() ?? pool[0]
            photo.effectPinned = false
            photo.duration = randomizeDuration ? Double(Int.random(in: MotionConfiguration.naturalDurationFrames)) / 30 : 3
            photo.state = photo.outputNameConflict ? .blocked : .ready
            if !photo.outputNameConflict { photo.errorMessage = nil }
            photo.previewReviewed = false
        }
        reloadTree()
        updateEffectCounts()
        persistManifest()
        statusText = "已为 \(photos.count) 张图片重抽效果；点选图片可检查动态预览。"
        if let selectedPhoto, photos.contains(where: { $0.id == selectedPhoto.id }) { selectPhoto(selectedPhoto) }
    }

    func export(_ scope: SelectionScope) {
        guard !isExporting else { return }
        let candidates = photos(for: scope).filter { $0.state != .exporting }
        let conflicts = candidates.filter(\.outputNameConflict)
        let photos = candidates.filter { !$0.outputNameConflict }
        pendingConflictCount = conflicts.count
        guard !photos.isEmpty else {
            statusText = conflicts.isEmpty ? "当前范围没有可导出的图片。" : "已阻止导出：\(conflicts.count) 张图片的输出文件名冲突，请重命名后重新扫描。"
            return
        }
        pendingExportIDs = photos.map(\.id)
        let hasOutput = photos.contains { photo in
            guard let path = relativePath(for: photo), let outputURL else { return false }
            let base = outputURL.appendingPathComponent(path).deletingPathExtension()
            return FileManager.default.fileExists(atPath: base.appendingPathExtension("jpg").path)
                || FileManager.default.fileExists(atPath: base.appendingPathExtension("mov").path)
        }
        pendingNeedsReplace = hasOutput
        pendingHasUnreviewed = photos.contains(where: { !$0.previewReviewed })
        pendingSpaceWarning = availableDiskBytes > 0 && pendingEstimatedSpace > availableDiskBytes
        if pendingNeedsReplace || pendingHasUnreviewed || pendingSpaceWarning {
            showExportConfirmation = true
        } else {
            beginExport(ids: pendingExportIDs, replace: false)
        }
    }

    func cancelExport() { exportTask?.cancel() }

    func revealOutputDirectory() {
        guard !isExporting, let outputURL, canRevealOutputDirectory else {
            statusText = "导出目录尚未生成。"
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([outputURL])
    }

    private func beginExport(ids: [UUID], replace: Bool) {
        guard let outputURL else { return }
        let photos = ids.compactMap { nodesByID[$0] }.filter { $0.kind == .photo && $0.url != nil && $0.effect != nil }
        guard !photos.isEmpty else { return }
        isExporting = true; progress = 0; succeededCount = 0; failedCount = 0
        completedAtStart = 0; exportStartedAt = Date(); currentFile = ""
        statusText = "正在准备导出…"
        let total = photos.count
        exportTask = Task {
            try? FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
            for (index, photo) in photos.enumerated() {
                if Task.isCancelled { break }
                guard let source = photo.url, let effect = photo.effect, let relative = relativePath(for: photo) else { continue }
                currentFile = relative; photo.state = .exporting; reloadNode(photo)
                do {
                    try await exporter.export(source: source, outputRoot: outputURL, relativePath: relative,
                                              effect: effect, duration: photo.duration, replaceExisting: replace)
                    photo.state = .exported; photo.errorMessage = nil; succeededCount += 1
                } catch is CancellationError {
                    photo.state = .ready; reloadNode(photo); break
                } catch {
                    photo.state = .failed; photo.errorMessage = error.localizedDescription
                    failedCount += 1
                }
                let finished = index + 1
                progress = Double(finished) / Double(total)
                let elapsed = Date().timeIntervalSince(exportStartedAt ?? Date())
                let instantAverage = elapsed / Double(max(1, finished))
                remainingEstimate = instantAverage * Double(total - finished)
                statusText = "正在生成 \(finished)/\(total)"
                reloadNode(photo)
                if finished.isMultiple(of: 10) || finished == total { persistManifest() }
            }
            isExporting = false
            let cancelled = Task.isCancelled
            statusText = cancelled
                ? "已取消；已完成的 \(succeededCount) 张已保留，可继续导出剩余项目。"
                : "导出完成：成功 \(succeededCount) 张，失败 \(failedCount) 张。"
            if pendingConflictCount > 0 { statusText += " 跳过 \(pendingConflictCount) 张同名冲突图片。" }
            currentFile = ""
            persistManifest()
        }
    }

    private func photos(for scope: SelectionScope) -> [BatchNode] {
        guard let rootNode else { return [] }
        switch scope {
        case .all: return rootNode.photos
        case .failed: return rootNode.photos.filter { $0.state == .failed }
        case .checked:
            if !checkedPhotoIDs.isEmpty { return checkedPhotoIDs.compactMap { nodesByID[$0] } }
            if let node = selectedNode { return node.kind == .photo ? [node] : node.photos }
            return []
        case .current:
            return selectedPhoto.map { [$0] } ?? []
        case .currentFolder:
            if let node = selectedNode {
                if node.kind == .folder { return node.photos }
                if let parent = node.parent { return parent.photos }
            }
            return selectedPhoto.map { [$0] } ?? []
        }
    }

    private func relativePath(for node: BatchNode) -> String? {
        guard let inputURL, let url = node.url else { return nil }
        let canonical = url.resolvingSymlinksInPath().standardizedFileURL.path
        return String(canonical.dropFirst(inputURL.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private func sortTree(_ node: BatchNode) {
        node.children.sort {
            if $0.kind != $1.kind { return $0.kind == .folder }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        node.children.forEach(sortTree)
        node.photoCount = node.kind == .photo ? 1 : node.children.reduce(0) { $0 + $1.photoCount }
    }

    private func updateEffectCounts() {
        effectCounts = Dictionary(grouping: allPhotoNodes, by: { $0.effect ?? .fastPush }).mapValues(\.count)
    }

    private func storageDescription(_ bytes: Int64) -> String {
        if bytes >= 1_000_000_000 { return String(format: "%.1f GB", Double(bytes) / 1_000_000_000) }
        return String(format: "%.0f MB", Double(bytes) / 1_000_000)
    }

    private func reloadTree() {
        treeRevision += 1
        fullTreeRevision = treeRevision
        lastChangedNodeID = nil
    }

    private func reloadNode(_ node: BatchNode) {
        treeRevision += 1
        lastChangedNodeID = node.id
    }

    private func persistManifest() {
        guard let inputURL, let rootNode else { return }
        let photos = rootNode.photos.compactMap { photo -> SavedPhotoState? in
            guard let relative = relativePath(for: photo), let effect = photo.effect else { return nil }
            return SavedPhotoState(relativePath: relative, byteCount: photo.byteCount, modifiedAt: photo.modifiedAt,
                                   effectRawValue: effect.rawValue, duration: photo.duration, exported: photo.state == .exported,
                                   previewReviewed: photo.previewReviewed, effectPinned: photo.effectPinned)
        }
        var manifest = BatchManifest(inputPath: inputURL.path, photos: photos,
                                     enabledEffectRawValues: enabledEffects.map(\.rawValue).sorted(),
                                     randomizeDuration: randomizeDuration)
        manifest.updatedAt = Date()
        let previous = manifestSaveTask
        manifestSaveTask = Task {
            await previous?.value
            do { try await manifestStore.save(manifest, root: inputURL) }
            catch { statusText = "会话记录保存失败：\(error.localizedDescription)" }
        }
    }
}
