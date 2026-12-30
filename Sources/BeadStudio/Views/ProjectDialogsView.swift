import SwiftUI

/// 新建拼豆画板尺寸与品牌配置弹窗
public struct NewBoardSheet: View {
    @ObservedObject var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = "我的拼豆作品"
    @State private var selectedPresetId: String = "29x29"
    @State private var customCols: Int = 29
    @State private var customRows: Int = 29
    @State private var brand: PaletteBrand = .mard

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("作品基本信息") {
                    TextField("作品名称", text: $title)
                    Picker("色卡体系", selection: $brand) {
                        ForEach(PaletteBrand.allCases) { b in
                            Text("\(b.displayName)").tag(b)
                        }
                    }
                }

                Section("常用拼豆钉板规格") {
                    ForEach(BoardPreset.presets) { preset in
                        Button {
                            selectedPresetId = preset.id
                            customCols = preset.cols
                            customRows = preset.rows
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(preset.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selectedPresetId == preset.id && customCols == preset.cols && customRows == preset.rows {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section("自定义精确行列数 (5 ~ 90 格)") {
                    Stepper("横向宽度：\(customCols) 格", value: $customCols, in: 5...90)
                    Stepper("纵向高度：\(customRows) 格", value: $customRows, in: 5...90)
                    let phys = BlueprintExporter.physicalSizeDescription(cols: customCols, rows: customRows)
                    Text("预计 5mm 拼豆实物尺寸约 \(phys.standard5mm)，2.6mm 迷你豆约 \(phys.mini26mm)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("新建拼豆画板")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建画板") {
                        vm.createNewBoard(title: title, cols: customCols, rows: customRows, brand: brand)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .onAppear {
                brand = vm.project.brand
            }
        }
        #if os(macOS)
        .frame(width: 480, height: 540)
        #endif
    }
}

/// 内置精选拼豆模板选择画廊弹窗
public struct TemplateGallerySheet: View {
    @ObservedObject var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss

    private let columns = [
        GridItem(.adaptive(minimum: 210, maximum: 280), spacing: 14)
    ]

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(BuiltinTemplate.all) { tpl in
                        let sampleProj = tpl.build()
                        VStack(alignment: .leading, spacing: 10) {
                            Canvas { context, size in
                                let margin: CGFloat = 12
                                let availW = size.width - margin * 2
                                let availH = size.height - margin * 2
                                let cell = min(availW / CGFloat(sampleProj.cols), availH / CGFloat(sampleProj.rows))
                                let bw = cell * CGFloat(sampleProj.cols)
                                let bh = cell * CGFloat(sampleProj.rows)
                                let rect = CGRect(
                                    x: (size.width - bw) * 0.5,
                                    y: (size.height - bh) * 0.5,
                                    width: bw,
                                    height: bh
                                )
                                var opts = BeadCanvasRenderer.RenderOptions()
                                opts.showPegboardBase = true
                                opts.showMajorGridLines = false
                                opts.showRulers = false
                                BeadCanvasRenderer.drawBoard(
                                    in: &context,
                                    project: sampleProj,
                                    boardRect: rect,
                                    cellSize: cell,
                                    options: opts
                                )
                            }
                            .frame(height: 150)
                            .frame(maxWidth: .infinity)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))

                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(tpl.name)
                                        .font(.headline)
                                    Spacer()
                                    Text(tpl.category)
                                        .font(.caption2)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                                        .foregroundStyle(Color.accentColor)
                                }
                                Text(tpl.description)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }

                            Button {
                                vm.loadTemplate(tpl)
                                dismiss()
                            } label: {
                                Text("载入画板开始创作")
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color.primary.opacity(0.03))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                    }
                }
                .padding(18)
            }
            .navigationTitle("精选拼豆图案模板")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 480)
        #endif
    }
}
