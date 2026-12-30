import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// 现实拼豆实用工具一：内嵌式「图片智能转带色号拼豆图纸」工作台（完美适配 iPhone 窄屏与 Mac/iPad 宽屏）
public struct PhotoConverterWorkspaceView: View {
    @ObservedObject var vm: StudioViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var sourceImage: PlatformImage? = nil
    @State private var sourceTitle: String = "导入图片拼豆"
    @State private var config = ImageConversionConfig()
    @State private var previewProject: BeadProject? = nil
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var showFileImporter: Bool = false
    @State private var previewWithCodes: Bool = true
    @State private var alsoSetAsReference: Bool = false

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    private var isCompact: Bool {
        #if os(iOS)
        return horizontalSizeClass == .compact
        #else
        return false
        #endif
    }

    public var body: some View {
        Group {
            if isCompact {
                ScrollView {
                    VStack(spacing: 14) {
                        compactTopActionSection
                        compactPreviewCard
                        controlsContent
                    }
                    .padding(.vertical, 12)
                }
            } else {
                HStack(spacing: 0) {
                    desktopPreviewArea
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    ScrollView {
                        controlsContent
                    }
                    .frame(width: 345)
                    .background(.background)
                }
            }
        }
        .onAppear {
            config.brand = vm.project.brand
            if sourceImage == nil {
                sourceImage = ImageToBeadConverter.makeDemoSampleImage()
                sourceTitle = "晚霞小企鹅"
                recomputePreview()
            }
        }
        .onChange(of: config) { _, _ in
            recomputePreview()
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let loaded = loadPlatformImage(from: data) {
                    await MainActor.run {
                        self.sourceImage = loaded
                        self.sourceTitle = "相册照片拼豆"
                        self.recomputePreview()
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url),
                   let loaded = loadPlatformImage(from: data) {
                    self.sourceImage = loaded
                    self.sourceTitle = url.deletingPathExtension().lastPathComponent
                    self.recomputePreview()
                }
            }
        }
    }

    // MARK: - iPhone 手机端专属规整选图与预览卡片（严禁横向挤压竖排折字）
    private var compactTopActionSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle")
                        Text("相册选图")
                            .lineLimit(1)
                    }
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    showFileImporter = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "folder")
                        Text("本地文件")
                            .lineLimit(1)
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)

                Button {
                    sourceImage = ImageToBeadConverter.makeDemoSampleImage()
                    sourceTitle = "晚霞小企鹅"
                    recomputePreview()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                        Text("示例")
                            .lineLimit(1)
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }

            Picker("预览样式", selection: $previewWithCodes) {
                Text("带色号施工图预览").tag(true)
                Text("立体拼豆颗粒预览").tag(false)
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal, 16)
    }

    private var compactPreviewCard: some View {
        VStack(spacing: 8) {
            if let proj = previewProject {
                let colorKinds = Set(proj.cells.flatMap { $0 }.compactMap { $0 }).count
                let phys = BlueprintExporter.physicalSizeDescription(cols: proj.cols, rows: proj.rows)

                HStack {
                    Label("\(proj.cols)×\(proj.rows) 格 · \(proj.totalBeadCount) 颗", systemImage: "squareshape.split.3x3")
                    Spacer()
                    Text("\(colorKinds) 种\(proj.brand.rawValue)色 · 约 \(phys.standard5mm)")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

                Canvas { context, size in
                    let margin: CGFloat = 12
                    let availW = max(40, size.width - margin * 2)
                    let availH = max(40, size.height - margin * 2)
                    let cell = min(availW / CGFloat(proj.cols), availH / CGFloat(proj.rows))
                    let boardW = cell * CGFloat(proj.cols)
                    let boardH = cell * CGFloat(proj.rows)
                    let rect = CGRect(
                        x: (size.width - boardW) * 0.5,
                        y: (size.height - boardH) * 0.5,
                        width: boardW,
                        height: boardH
                    )
                    var opts = BeadCanvasRenderer.RenderOptions()
                    opts.showPegboardBase = true
                    opts.showMajorGridLines = true
                    opts.showRulers = false
                    opts.flatBlueprintStyle = previewWithCodes
                    opts.showColorCodes = previewWithCodes
                    BeadCanvasRenderer.drawBoard(
                        in: &context,
                        project: proj,
                        boardRect: rect,
                        cellSize: cell,
                        options: opts
                    )
                }
                .frame(height: 280)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.primary.opacity(0.045))
                )
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Mac / iPad 宽屏预览区
    private var desktopPreviewArea: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("从相册选照片", systemImage: "photo.on.rectangle")
                        .lineLimit(1)
                }
                .buttonStyle(.borderedProminent)
                .fixedSize(horizontal: true, vertical: false)

                Button {
                    showFileImporter = true
                } label: {
                    Label("选择本地图片…", systemImage: "folder.badge.plus")
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
                .fixedSize(horizontal: true, vertical: false)

                Button {
                    sourceImage = ImageToBeadConverter.makeDemoSampleImage()
                    sourceTitle = "晚霞小企鹅"
                    recomputePreview()
                } label: {
                    Label("示例图", systemImage: "sparkles")
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
                .fixedSize(horizontal: true, vertical: false)

                Spacer()

                Picker("预览", selection: $previewWithCodes) {
                    Text("带色号施工图").tag(true)
                    Text("立体颗粒图").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            GeometryReader { geo in
                HStack(spacing: 16) {
                    if let src = sourceImage {
                        VStack(spacing: 6) {
                            Text("原图参考")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ImageHelper.swiftUIImage(from: src)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: geo.size.width * 0.25, maxHeight: geo.size.height * 0.72)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
                        }
                    }

                    VStack(spacing: 6) {
                        if let proj = previewProject {
                            let colorKinds = Set(proj.cells.flatMap { $0 }.compactMap { $0 }).count
                            let phys = BlueprintExporter.physicalSizeDescription(cols: proj.cols, rows: proj.rows)
                            Text("转换预览：\(proj.cols)×\(proj.rows) 格 · 共 \(proj.totalBeadCount) 颗 · 仅需 \(colorKinds) 种\(proj.brand.rawValue)色号 · 5mm实物约 \(phys.standard5mm)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Canvas { context, size in
                                let margin: CGFloat = 18
                                let availW = max(40, size.width - margin * 2)
                                let availH = max(40, size.height - margin * 2)
                                let cell = min(availW / CGFloat(proj.cols), availH / CGFloat(proj.rows))
                                let boardW = cell * CGFloat(proj.cols)
                                let boardH = cell * CGFloat(proj.rows)
                                let rect = CGRect(
                                    x: (size.width - boardW) * 0.5,
                                    y: (size.height - boardH) * 0.5,
                                    width: boardW,
                                    height: boardH
                                )
                                var opts = BeadCanvasRenderer.RenderOptions()
                                opts.showPegboardBase = true
                                opts.showMajorGridLines = true
                                opts.showRulers = false
                                opts.flatBlueprintStyle = previewWithCodes
                                opts.showColorCodes = previewWithCodes
                                BeadCanvasRenderer.drawBoard(
                                    in: &context,
                                    project: proj,
                                    boardRect: rect,
                                    cellSize: cell,
                                    options: opts
                                )
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(Color.primary.opacity(0.04))
                            )
                        } else {
                            ContentUnavailableView("请导入一张需要转成拼豆的照片或贴纸", systemImage: "photo.badge.plus")
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }
        }
    }

    // MARK: - 统一定制卡片式控制面板（解决原生 GroupBox 在 iOS 27 下内边距贴边溢出问题）
    private var controlsContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionCard(title: "生成并开始使用", icon: "checkmark.circle.fill") {
                VStack(spacing: 10) {
                    Button {
                        applyResult(to: .simulatorTracingUnderlay)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.2.layers.3d.bottom.filled")
                            Text("垫在「模拟拼豆」钉板下搨着拼")
                                .lineLimit(1)
                        }
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            LinearGradient(
                                colors: [Color.indigo, Color.purple],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(previewProject == nil)

                    Button {
                        applyResult(to: .codedPattern)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "number.square.fill")
                            Text("生成带色号拼豆图（去现实跟拼）")
                                .lineLimit(1)
                        }
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(previewProject == nil)

                    Button {
                        applyResult(to: .simulatorBoard)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "paintbrush.pointed.fill")
                            Text("直接铺满模拟画板（微调/去熨烫）")
                                .lineLimit(1)
                        }
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .disabled(previewProject == nil)
                }
            }

            sizeAndBrandCard
            simplifyAndBgCard
            colorTuningCard
        }
        .padding(.horizontal, 16)
        .padding(.vertical, isCompact ? 0 : 14)
    }

    private var sizeAndBrandCard: some View {
        sectionCard(title: "1. 实物钉板尺寸与品牌色卡", icon: "squareshape.split.3x3") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("匹配品牌色卡")
                        .font(.subheadline)
                    Spacer()
                    Picker("匹配品牌色卡", selection: $config.brand) {
                        ForEach(PaletteBrand.allCases) { b in
                            Text(b.displayName).tag(b)
                        }
                    }
                    .labelsHidden()
                    .fixedSize(horizontal: true, vertical: false)
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("横向拼豆格数")
                            .font(.subheadline)
                        Spacer()
                        Text("\(config.targetCols) 格")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundStyle(Color.accentColor)
                    }
                    Slider(
                        value: Binding(
                            get: { Double(config.targetCols) },
                            set: { config.targetCols = Int(round($0)) }
                        ),
                        in: 12...64,
                        step: 1
                    )
                    HStack(spacing: 8) {
                        presetGridChip("15格小挂件", cols: 15)
                        presetGridChip("29格标准板", cols: 29)
                        presetGridChip("58格四拼板", cols: 58)
                    }
                }

                Toggle("保持原图宽高比", isOn: $config.keepAspectRatio)
                    .font(.subheadline)

                if !config.keepAspectRatio {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("纵向拼豆格数")
                                .font(.subheadline)
                            Spacer()
                            Text("\(config.targetRows) 格")
                                .font(.subheadline.monospacedDigit().weight(.bold))
                        }
                        Slider(
                            value: Binding(
                                get: { Double(config.targetRows) },
                                set: { config.targetRows = Int(round($0)) }
                            ),
                            in: 12...64,
                            step: 1
                        )
                    }
                }
            }
        }
    }

    private func presetGridChip(_ title: String, cols: Int) -> some View {
        let active = (config.targetCols == cols)
        return Button {
            config.targetCols = cols
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(
                    active ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 8)
                )
                .foregroundStyle(active ? Color.accentColor : .primary)
        }
        .buttonStyle(.plain)
    }

    private var simplifyAndBgCard: some View {
        sectionCard(title: "2. 现实省豆精简与自动抠底", icon: "sparkles") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("色号种数上限")
                        .font(.subheadline)
                    Spacer()
                    Picker("色号种数上限", selection: $config.maxColorCount) {
                        Text("8 色 (最省豆)").tag(8)
                        Text("12 色 (挂件推荐)").tag(12)
                        Text("16 色 (均衡推荐)").tag(16)
                        Text("24 色 (丰富细节)").tag(24)
                        Text("不限制").tag(0)
                    }
                    .labelsHidden()
                    .fixedSize(horizontal: true, vertical: false)
                }

                Divider()

                Toggle("自动抠除纯白/浅色背景", isOn: $config.removeWhiteBackground)
                    .font(.subheadline)

                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("照片细腻抖动过渡")
                            .font(.subheadline)
                        Spacer()
                        Text(config.ditheringStrength < 0.05 ? "关闭 (干净色块)" : "\(Int(config.ditheringStrength * 100))%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $config.ditheringStrength, in: 0.0...0.75)
                }
            }
        }
    }

    private var colorTuningCard: some View {
        sectionCard(title: "3. 亮度与色彩微调", icon: "slider.horizontal.3") {
            VStack(alignment: .leading, spacing: 10) {
                sliderRow(title: "亮度", value: $config.brightness, range: -0.3...0.3, format: "%+.2f")
                sliderRow(title: "对比度", value: $config.contrast, range: 0.65...1.65, format: "%.2fx")
                sliderRow(title: "饱和度", value: $config.saturation, range: 0.2...1.75, format: "%.2fx")

                Button {
                    config.brightness = 0.0
                    config.contrast = 1.08
                    config.saturation = 1.15
                    config.ditheringStrength = 0.0
                } label: {
                    Text("恢复默认色彩参数")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func sectionCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(Color.accentColor)
                    .font(.subheadline.weight(.bold))
                Text(title)
                    .font(.subheadline.weight(.bold))
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.primary.opacity(0.045))
        )
    }

    private func sliderRow(title: String, value: Binding<Double>, range: ClosedRange<Double>, format: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
        }
    }

    private func applyResult(to destination: StudioViewModel.ConvertedDestination) {
        guard let proj = previewProject else { return }
        vm.applyConvertedProject(proj, destination: destination, sourceImage: sourceImage)
    }

    private func recomputePreview() {
        guard let img = sourceImage,
              let cg = ImageHelper.cgImage(from: img) else { return }
        previewProject = ImageToBeadConverter.convert(
            cgImage: cg,
            title: sourceTitle,
            config: config
        )
    }

    private func loadPlatformImage(from data: Data) -> PlatformImage? {
        #if os(macOS)
        return NSImage(data: data)
        #else
        return UIImage(data: data)
        #endif
    }
}
