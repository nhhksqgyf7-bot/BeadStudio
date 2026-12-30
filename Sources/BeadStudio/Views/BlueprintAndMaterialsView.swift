import SwiftUI

/// 现实拼豆实用工具三：买豆/找豆备料色号清单 & 高清打印图纸导出
public struct BlueprintAndMaterialsView: View {
    @ObservedObject var vm: StudioViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var exportingProjectDoc: BeadProjectDocument? = nil
    @State private var showProjectExporter: Bool = false
    @State private var showProjectImporter: Bool = false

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
        let items = vm.usageItems

        Group {
            if isCompact {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        materialsMainSection(items: items, useNestedScroll: false)
                        Divider()
                        exportSidebarContent(items: items)
                    }
                    .padding(16)
                }
            } else {
                HStack(spacing: 0) {
                    materialsMainSection(items: items, useNestedScroll: true)
                        .padding(20)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Divider()

                    ScrollView {
                        exportSidebarContent(items: items)
                            .padding(18)
                    }
                    .frame(width: 330)
                    .background(.background)
                }
            }
        }
        .fileExporter(
            isPresented: $showProjectExporter,
            document: exportingProjectDoc,
            contentType: .json,
            defaultFilename: "\(vm.project.title).json"
        ) { result in
            if case .success = result {
                vm.showToast("拼豆工程文件已保存")
            }
        }
        .fileImporter(
            isPresented: $showProjectImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url),
                   let loaded = try? JSONDecoder().decode(BeadProject.self, from: data) {
                    vm.applyConvertedProject(loaded, destination: .codedPattern)
                    vm.showToast("已载入图纸工程「\(loaded.title)」")
                } else {
                    vm.showToast("无法解析该工程文件")
                }
            }
        }
    }

    @ViewBuilder
    private func materialsMainSection(items: [BeadUsageItem], useNestedScroll: Bool) -> some View {
        let phys = BlueprintExporter.physicalSizeDescription(cols: vm.project.cols, rows: vm.project.rows)
        let preparedCount = items.filter { $0.isPrepared }.count

        VStack(alignment: .leading, spacing: 14) {
            // 顶部现实材料规格汇总
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 185), spacing: 10)],
                spacing: 10
            ) {
                summaryMetricCard(
                    title: "所需拼豆总数",
                    value: "\(vm.project.totalBeadCount) 颗",
                    subtitle: "需要 \(vm.requiredStandardBoardsText)",
                    icon: "circle.grid.3x3.fill",
                    tint: .blue
                )
                summaryMetricCard(
                    title: "色号备料进度",
                    value: "\(preparedCount) / \(items.count) 色",
                    subtitle: vm.project.brand.displayName,
                    icon: "paintpalette.fill",
                    tint: .purple
                )
                summaryMetricCard(
                    title: "实物成品尺寸",
                    value: phys.standard5mm,
                    subtitle: "5mm标准豆 | 2.6mm小豆约 \(phys.mini26mm)",
                    icon: "ruler.fill",
                    tint: .orange
                )
            }

            HStack {
                Text("各色号所需颗数备料表（找齐一盒打钩一项）")
                    .font(.headline)
                Spacer()
                if !vm.preparedBeadIds.isEmpty {
                    Button("清空备料勾选") {
                        vm.preparedBeadIds.removeAll()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            if items.isEmpty {
                ContentUnavailableView(
                    "暂无拼豆数据",
                    systemImage: "tray",
                    description: Text("请先使用「图片转拼豆」生成图纸，或在「模拟拼豆」画板绘制作品。")
                )
            } else if useNestedScroll {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(items) { item in
                            materialRow(item: item)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(items) { item in
                        materialRow(item: item)
                    }
                }
            }
        }
    }

    private func exportSidebarContent(items: [BeadUsageItem]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("导出施工图与图纸管理")
                .font(.title3.weight(.bold))

            VStack(alignment: .leading, spacing: 10) {
                Text("图纸标题 & 色卡互转")
                    .font(.subheadline.weight(.bold))
                TextField("输入作品标题（印在图纸顶部）", text: $vm.project.title)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Text("色号品牌")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("色号品牌", selection: Binding(
                        get: { vm.project.brand },
                        set: { vm.switchPaletteBrand(to: $0) }
                    )) {
                        ForEach(PaletteBrand.allCases) { b in
                            Text(b.rawValue).tag(b)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 160)
                }
            }
            .padding(14)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("1. 导出带色号施工图纸")
                    .font(.subheadline.weight(.bold))
                Text("无缝立体微凸豆面 + 清晰色号文字 + 行列标尺 + 底部完整色号颗数汇总表，方便照着拼豆。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    vm.saveBlueprintDirectlyToPhotoAlbum()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.badge.arrow.down.fill")
                        Text(vm.isSavingToPhotoAlbum ? "正在写入相册…" : "施工图一键存相册")
                            .lineLimit(1)
                    }
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty || vm.isSavingToPhotoAlbum)

                Button {
                    vm.triggerBlueprintExport()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                        Text("预览施工图 / 发微信 / 存文件…")
                            .lineLimit(1)
                    }
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty)
            }
            .padding(14)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("2. 导出立体熨烫质感成品图（无色号）")
                    .font(.subheadline.weight(.bold))
                Text("无缝热熔粘连 + 3D 实体侧边厚度 + 软枕立体光泽与金属挂环，像真品拼豆挂件一样突出立体！")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    vm.saveFinishedShowcaseDirectlyToPhotoAlbum()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles.rectangle.stack.fill")
                        Text(vm.isSavingToPhotoAlbum ? "正在写入相册…" : "立体成品图一键存相册")
                            .lineLimit(1)
                    }
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(colors: [.orange, .red], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 12)
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty || vm.isSavingToPhotoAlbum)

                Button {
                    vm.triggerFinishedShowcaseExport()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.artframe")
                        Text("预览立体成品图 / 更多分享…")
                            .lineLimit(1)
                    }
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty)
            }
            .padding(14)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("3. 图纸工程备份与导入 (.json)")
                    .font(.subheadline.weight(.bold))
                HStack(spacing: 8) {
                    Button {
                        exportingProjectDoc = BeadProjectDocument(project: vm.project)
                        showProjectExporter = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.down")
                            Text("保存工程")
                                .lineLimit(1)
                        }
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showProjectImporter = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder")
                            Text("导入工程")
                                .lineLimit(1)
                        }
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func summaryMetricCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        tint: Color
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.title3.weight(.heavy).monospacedDigit())
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 14))
    }

    private func materialRow(item: BeadUsageItem) -> some View {
        HStack(spacing: 10) {
            Button {
                vm.togglePrepared(for: item.bead.id)
            } label: {
                Image(systemName: item.isPrepared ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isPrepared ? .green : .secondary)
            }
            .buttonStyle(.plain)

            BeadSwatchCircle(bead: item.bead, size: 28)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.bead.code)
                        .font(.subheadline.weight(.heavy).monospacedDigit())
                    Text(item.bead.name)
                        .font(.subheadline.weight(.medium))
                        .strikethrough(item.isPrepared, color: .secondary)
                        .lineLimit(1)
                    if !isCompact {
                        Text(item.bead.hexString)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }

                GeometryReader { barGeo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.07))
                        Capsule()
                            .fill(item.bead.color)
                            .frame(width: max(6, barGeo.size.width * item.percentage))
                    }
                }
                .frame(height: 6)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 1) {
                Text("\(item.count) 颗")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .lineLimit(1)
                Text(String(format: "%.1f%%", item.percentage * 100))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: true, vertical: false)

            // 一键跳到「带色号拼豆图」高亮定位该色号
            Button {
                vm.highlightedBeadId = item.bead.id
                vm.primaryModule = .realWorldTools
                vm.realToolSection = .codedPattern
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "scope")
                    Text(isCompact ? "定位" : "图纸定位")
                        .lineLimit(1)
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.08), in: Capsule())
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(item.isPrepared ? Color.green.opacity(0.07) : Color.primary.opacity(0.035))
        )
    }
}
