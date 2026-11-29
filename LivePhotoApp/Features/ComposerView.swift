import PhotosUI
import SwiftUI

struct ComposerView: View {
    @StateObject private var model = ComposerModel()
    @State private var selectedItems: [PhotosPickerItem] = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    preview
                    if model.images.count > 1 {
                        imageStrip
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)
                Divider()
                ScrollView {
                    VStack(spacing: 16) {
                        photoPicker

                        if !model.images.isEmpty {
                            controls
                        }

                        if !model.status.isEmpty && !model.isWorking {
                            Text(model.status)
                                .font(.footnote)
                                .foregroundStyle(model.didSucceed ? .green : .secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 12)
                }
            }
            .navigationTitle("Live Photo")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                generateBar
            }
        }
    }

    private var photoPicker: some View {
        PhotosPicker(
            selection: $selectedItems,
            maxSelectionCount: 20,
            selectionBehavior: .ordered,
            matching: .images
        ) {
            Label("选择 / 更换照片", systemImage: "photo.on.rectangle.angled")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .onChange(of: selectedItems) { _, items in
            Task { await model.load(items) }
        }
    }

    @ViewBuilder
    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24)
                .fill(.secondary.opacity(0.12))

            if let image = model.image {
                RenderedEffectPreview(image: image, configuration: model.previewConfiguration)
                    .id("\(model.selectedIndex)-\(model.previewReplayID)-\(model.previewConfiguration.motionEffect.rawValue)")
            } else {
                ContentUnavailableView(
                    "选择静态照片",
                    systemImage: "livephoto",
                    description: Text("可批量选择，配置运镜后保存到系统照片")
                )
            }
        }
        .aspectRatio(model.previewAspectRatio, contentMode: .fit)
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(alignment: .topTrailing) {
            if !model.images.isEmpty {
                Text("\(model.selectedIndex + 1)/\(model.images.count)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
                    .padding(10)
            }
        }
    }

    private var imageStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(model.images.enumerated()), id: \.offset) { index, image in
                    Button {
                        model.selectedIndex = index
                    } label: {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 44, height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(index == model.selectedIndex ? Color.accentColor : .clear, lineWidth: 3)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("预览第 \(index + 1) 张照片")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("效果设置", systemImage: "camera.aperture")
                    .font(.headline)
                Spacer()
                Text("\(model.images.count) 张")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text("画面比例")
                .font(.subheadline.weight(.medium))
            Picker("画面比例", selection: $model.configuration.canvasRatio) {
                ForEach(CanvasRatio.allCases) { ratio in
                    Text(ratio.title).tag(ratio)
                }
            }
            .pickerStyle(.segmented)
            if model.configuration.canvasRatio == .original {
                Text("保留原图比例和构图，不强制裁成竖屏。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("效果类型")
                .font(.subheadline.weight(.medium))

            Picker("效果类型", selection: $model.configuration.mode) {
                ForEach(EffectMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.menu)
            .onChange(of: model.configuration.mode) { _, _ in model.randomizeAll() }

            if model.configuration.mode == .random {
                effectTitle("随机内容")
                Picker("随机内容", selection: $model.configuration.randomScope) {
                    ForEach(RandomScope.allCases) { scope in
                        Text(scope.title).tag(scope)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: model.configuration.randomScope) { _, _ in
                    model.randomizeAll()
                }

                Label("每张照片独立抽取；预览即实际导出效果", systemImage: "shuffle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Button("重抽本张", systemImage: "arrow.clockwise") {
                        model.randomizeCurrent()
                    }
                    Button("重抽全部", systemImage: "shuffle") {
                        model.randomizeAll()
                    }
                }
                .buttonStyle(.bordered)

                Text(randomResultText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if model.configuration.mode == .stillCollection {
                effectTitle("静物拍摄效果合集 · 可多选")
                Text("点击多选，长按可仅选一种；每张照片从已选效果中独立抽取。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    ForEach(MotionEffect.stillCases) { effect in
                        let selected = model.configuration.selectedStillEffects.contains(effect)
                        Button { model.toggleStillEffect(effect) } label: {
                            Text(effect.title)
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .background(selected ? Color.accentColor : Color.secondary.opacity(0.10),
                                            in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("仅选此效果") { model.selectOnlyStillEffect(effect) }
                        }
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                HStack(spacing: 8) {
                    Button("全选 10 种") { model.selectAllStillEffects() }
                    Button("重抽本张") { model.randomizeCurrent() }
                    Button("重抽全部") { model.randomizeAll() }
                }
                .buttonStyle(.bordered)
                .font(.caption)
                Text("当前第 \(model.selectedIndex + 1) 张：\(model.previewConfiguration.motionEffect.title) · 预览即导出效果")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("重新预览", systemImage: "arrow.counterclockwise") { model.replayPreview() }
                    .buttonStyle(.bordered)
            } else {
                if model.configuration.appliesMotion {
                    effectTitle("选择运镜")
                    optionGrid(MotionEffect.basicCases, selection: $model.configuration.motionEffect)
                }
                if model.configuration.appliesShape {
                    effectTitle("选择形变")
                    optionGrid(ShapeEffect.allCases, selection: $model.configuration.shapeEffect)
                }
            }

            Toggle("高级参数", isOn: $model.configuration.advancedEnabled)
                .font(.subheadline.weight(.semibold))

            if model.configuration.advancedEnabled {
                Toggle("时长随机（2.90～3.07 秒）", isOn: $model.configuration.randomizeDuration)
                if model.configuration.randomizeDuration {
                    Text(String(format: "当前预览：%.2f 秒 · 每张照片独立抽取", model.previewConfiguration.duration))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("重新抽取时长") { model.randomizeAll() }
                        .buttonStyle(.bordered)
                } else {
                    settingSlider(
                        title: "Live Photo 时长",
                        value: $model.configuration.duration,
                        range: MotionConfiguration.durationRange,
                        valueText: String(format: "%.1f 秒", model.configuration.duration),
                        minimumText: "1.5 秒",
                        maximumText: "5.0 秒"
                    )
                }
                if model.configuration.appliesMotion {
                    settingSlider(
                        title: "运镜强度",
                        value: $model.configuration.motionIntensity,
                        range: MotionConfiguration.motionIntensityRange,
                        valueText: "\(Int(model.configuration.motionIntensity * 100))%",
                        minimumText: "轻微",
                        maximumText: "明显"
                    )
                }
                if model.configuration.appliesShape {
                    settingSlider(
                        title: "形变强度",
                        value: $model.configuration.shapeIntensity,
                        range: MotionConfiguration.shapeIntensityRange,
                        valueText: String(format: "%.2fx", model.configuration.shapeIntensity),
                        minimumText: "轻微",
                        maximumText: "明显"
                    )
                }
                Text(model.configuration.mode == .stillCollection
                     ? "合集强度以 7.5% 为基准；每个效果保留各自的测量幅度。"
                     : "形变 1.00x 对应 Mac 脚本的默认强度；运镜强度为 iOS 统一幅度控制。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
    }

    private var effectColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
    }

    private func effectTitle(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.medium))
    }

    private func optionGrid<Option: CaseIterable & Identifiable & Hashable>(
        _ options: Option.AllCases,
        selection: Binding<Option>
    ) -> some View where Option.AllCases: RandomAccessCollection {
        LazyVGrid(columns: effectColumns, spacing: 8) {
            ForEach(options) { option in
                Button {
                    selection.wrappedValue = option
                } label: {
                    Text(optionTitle(option))
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(selection.wrappedValue == option ? Color.white : Color.primary)
                        .background(
                            selection.wrappedValue == option ? Color.accentColor : Color.secondary.opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func optionTitle<Option>(_ option: Option) -> String {
        if let motion = option as? MotionEffect { return motion.title }
        if let shape = option as? ShapeEffect { return shape.title }
        return String(describing: option)
    }

    private var randomResultText: String {
        let config = model.previewConfiguration
        switch config.mode {
        case .combined: return "当前第 \(model.selectedIndex + 1) 张：\(config.motionEffect.title) + \(config.shapeEffect.title)"
        case .motion: return "当前第 \(model.selectedIndex + 1) 张：\(config.motionEffect.title)"
        case .shape: return "当前第 \(model.selectedIndex + 1) 张：\(config.shapeEffect.title)"
        case .random: return "选择照片后生成随机结果"
        case .stillCollection: return "选择照片后生成静物拍摄效果"
        }
    }

    private func settingSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        valueText: String,
        minimumText: String,
        maximumText: String
    ) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Text(valueText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.tint)
            }
            Slider(value: value, in: range)
            HStack {
                Text(minimumText)
                Spacer()
                Text(maximumText)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var generateBar: some View {
        VStack(spacing: 0) {
            Divider()
            Button {
                Task { await model.generateAndSave() }
            } label: {
                HStack(spacing: 8) {
                    if model.isWorking {
                        ProgressView().tint(.white)
                    }
                    Text(model.isWorking ? model.status : "生成 \(model.images.count) 张 Live Photo")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.image == nil || model.isWorking)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(.bar)
    }
}

private struct RenderedEffectPreview: View {
    let image: UIImage
    let configuration: MotionConfiguration
    @State private var startDate = Date()
    private let context = CIContext(options: [.cacheIntermediates: false])

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { timeline in
            if let frame = renderedFrame(at: timeline.date) {
                Image(decorative: frame, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.secondary.opacity(0.12)
            }
        }
    }

    private func renderedFrame(at date: Date) -> CGImage? {
        let previewSize = configuration.canvasRatio.previewSize(for: image.size)
        let progress = min(1, max(0, date.timeIntervalSince(startDate) / configuration.duration))
        guard let renderer = try? StablePushRenderer(
            image: image,
            configuration: configuration,
            outputSize: previewSize
        ) else { return nil }
        let bounds = CGRect(origin: .zero, size: previewSize)
        return context.createCGImage(renderer.frame(progress: progress), from: bounds)
    }
}
