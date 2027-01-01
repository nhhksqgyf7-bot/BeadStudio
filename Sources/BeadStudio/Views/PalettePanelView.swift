import SwiftUI

/// 拼豆品牌色卡与工具侧边面板（自适应 macOS 侧边栏与 iOS 底部抽屉）
public struct PalettePanelView: View {
    @ObservedObject var vm: StudioViewModel

    private let gridColumns = [
        GridItem(.adaptive(minimum: 54, maximum: 68), spacing: 8)
    ]

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 1. 当前选中拼豆大卡片
            currentBeadHeader

            // 2. 品牌切换器 (Mard / Perler)
            HStack(spacing: 8) {
                Text("色卡体系")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("色卡品牌", selection: Binding(
                    get: { vm.project.brand },
                    set: { vm.switchPaletteBrand(to: $0) }
                )) {
                    ForEach(PaletteBrand.allCases) { brand in
                        Text(brand.rawValue).tag(brand)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 160)
            }

            // 3. 最近常用色快捷条
            if !vm.recentBeadIds.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("最近使用")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(vm.recentBeadIds, id: \.self) { id in
                                if let bead = BeadPaletteLibrary.shared.color(byId: id),
                                   bead.brand == vm.project.brand {
                                    Button {
                                        vm.selectBead(bead)
                                    } label: {
                                        BeadSwatchCircle(
                                            bead: bead,
                                            size: 26,
                                            isSelected: vm.selectedBead.id == bead.id
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .help("\(bead.code) \(bead.name)")
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            // 4. 搜索色号与色系筛选胶囊
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                TextField("搜色号 (如 F5, H2) 或颜色名", text: $vm.paletteSearchText)
                    .textFieldStyle(.plain)
                    .font(.caption)
                if !vm.paletteSearchText.isEmpty {
                    Button {
                        vm.paletteSearchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .liquidGlassCapsule(interactive: true)

            ScrollView(.horizontal, showsIndicators: false) {
                LiquidGlassGroup(spacing: 6) {
                    HStack(spacing: 6) {
                        ForEach(ColorFamily.allCases) { family in
                            let selected = (vm.selectedFamily == family)
                            Button {
                                vm.selectedFamily = family
                            } label: {
                                Text(family.rawValue)
                                    .font(.caption.weight(selected ? .bold : .medium))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .liquidGlassCapsule(
                                        tint: selected ? Color.accentColor.opacity(0.75) : nil,
                                        interactive: true
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            // 5. 色号网格列表
            ScrollView {
                LazyVGrid(columns: gridColumns, spacing: 8) {
                    ForEach(vm.currentBrandColors) { bead in
                        let isSelected = (vm.selectedBead.id == bead.id)
                        Button {
                            vm.selectBead(bead)
                        } label: {
                            VStack(spacing: 4) {
                                BeadSwatchCircle(bead: bead, size: 30, isSelected: isSelected)
                                Text(bead.code)
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
                                Text(bead.name)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.035))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .padding(14)
    }

    private var currentBeadHeader: some View {
        HStack(spacing: 12) {
            BeadSwatchCircle(bead: vm.selectedBead, size: 40, isSelected: true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(vm.selectedBead.code)
                        .font(.headline.weight(.heavy).monospacedDigit())
                    Text(vm.selectedBead.name)
                        .font(.subheadline.weight(.semibold))
                }
                Text("\(vm.selectedBead.brand.rawValue) · \(vm.selectedBead.hexString)" + (vm.selectedBead.isTranslucent ? " · 透明果冻豆" : ""))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()

            let isHL = (vm.highlightedBeadId == vm.selectedBead.id)
            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    vm.highlightedBeadId = isHL ? nil : vm.selectedBead.id
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isHL ? "eye.fill" : "scope")
                        .font(.system(size: 11, weight: .bold))
                    Text(isHL ? "取消高亮" : "高亮同色")
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .foregroundStyle(isHL ? .white : .primary)
                .liquidGlassCapsule(tint: isHL ? Color.orange.opacity(0.82) : nil, interactive: true)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.plain)
            .help("高亮画板与底图上所有同色号位置")
        }
        .padding(11)
        .liquidGlassCard(cornerRadius: 16)
    }
}

/// 仿真实空心拼豆造型的小色卡圆珠图标
public struct BeadSwatchCircle: View {
    public let bead: BeadColor
    public let size: CGFloat
    public let isSelected: Bool

    public init(bead: BeadColor, size: CGFloat, isSelected: Bool = false) {
        self.bead = bead
        self.size = size
        self.isSelected = isSelected
    }

    public var body: some View {
        ZStack {
            Circle()
                .fill(bead.color)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.16), radius: 2, y: 1)

            // 塑料珠环形高光
            Circle()
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.65), bead.shadowColor.opacity(0.45)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.5, size * 0.09)
                )
                .frame(width: size, height: size)

            // 拼豆标志性中心圆孔
            Circle()
                .fill(Color(red: 0.90, green: 0.92, blue: 0.95))
                .frame(width: size * 0.36, height: size * 0.36)
                .overlay(
                    Circle()
                        .stroke(bead.shadowColor.opacity(0.75), lineWidth: max(0.8, size * 0.05))
                )
        }
    }
}
