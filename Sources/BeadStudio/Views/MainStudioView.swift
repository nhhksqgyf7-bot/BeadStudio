import SwiftUI

/// 豆豆工坊双核心板块主界面：
/// - 大板块一：「模拟拼豆」（虚拟钉板自由铺豆 + 电熨斗热熔熨烫与挂件成型模拟）
/// - 大板块二：「现实拼豆工具」（图片智能转拼豆 + 带色号防串行跟拼图 + 备料清单与打印图纸导出）
public struct MainStudioView: View {
    @ObservedObject var vm: StudioViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var showCompactPaletteDrawer: Bool = false

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    private var isCompactLayout: Bool {
        #if os(iOS)
        return horizontalSizeClass == .compact
        #else
        return false
        #endif
    }

    private var activeAmbientStyle: LiquidAmbientStyle {
        if vm.primaryModule == .simulator && vm.simulatorStage == .ironing {
            return vm.detachedDisplayMode ? .showcase : .ironing
        }
        return .studio
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            LiquidAmbientBackground(style: activeAmbientStyle)

            VStack(spacing: 6) {
                // 1. 顶层双大功能悬浮液态玻璃导航岛
                primaryModuleHeader
                    .padding(.horizontal, 10)
                    .padding(.top, 4)

                // 2. 当前板块的二级液态玻璃胶囊工序栏
                secondarySubToolbar
                    .padding(.horizontal, 10)

                // 3. 主工作台内容区
                switch vm.primaryModule {
                case .simulator:
                    switch vm.simulatorStage {
                    case .pegboard:
                        simulatorPegboardWorkspace
                    case .ironing:
                        IroningSimulatorView(vm: vm)
                    }

                case .realWorldTools:
                    switch vm.realToolSection {
                    case .photoConverter:
                        PhotoConverterWorkspaceView(vm: vm)
                    case .codedPattern:
                        CodedPatternAssistantView(vm: vm)
                    case .materialsExport:
                        BlueprintAndMaterialsView(vm: vm)
                    }
                }
            }

            // 轻提示液态玻璃 Toast 胶囊
            if let toast = vm.toastMessage {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .liquidGlassCapsule(interactive: false)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $vm.showLibrarySheet) {
            BeadLibraryView(vm: vm)
        }
        .sheet(isPresented: $vm.showNewBoardSheet) {
            NewBoardSheet(vm: vm)
        }
        .sheet(isPresented: $vm.showTemplatesSheet) {
            TemplateGallerySheet(vm: vm)
        }
        .sheet(item: $vm.activeExportPayload) { payload in
            ExportPreviewSheet(payload: payload) { msg in
                vm.showToast(msg)
            }
        }
        .sheet(isPresented: $showCompactPaletteDrawer) {
            NavigationStack {
                PalettePanelView(vm: vm)
                    .navigationTitle("拼豆品牌色卡")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { showCompactPaletteDrawer = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    // MARK: - 顶层两大功能板块切换栏（「模拟拼豆」 vs 「现实拼豆工具」）
    private var primaryModuleHeader: some View {
        HStack(spacing: 12) {
            // 左侧：可点击打开「我的拼豆库」的当前作品徽章
            if !isCompactLayout {
                Button {
                    vm.showLibrarySheet = true
                } label: {
                    HStack(spacing: 9) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 9)
                                .fill(
                                    LinearGradient(
                                        colors: [.pink, .orange],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 32, height: 32)
                            Image(systemName: "books.vertical.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(vm.project.title)
                                    .font(.subheadline.weight(.bold))
                                    .lineLimit(1)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                            Text("拼豆库(\(vm.libraryStore.entries.count)) · \(vm.project.cols)×\(vm.project.rows) · \(vm.project.totalBeadCount)颗")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .help("打开我的拼豆库（像 Steam 库一样管理全部作品）")
            }

            if !isCompactLayout {
                Spacer()
            }

            // 醒目的双大板块液态玻璃胶囊切换卡
            LiquidGlassGroup(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(PrimaryModule.allCases) { mod in
                        let isActive = (vm.primaryModule == mod)
                        let tintColor: Color = (mod == .simulator)
                            ? Color.indigo.opacity(0.75)
                            : Color.teal.opacity(0.78)

                        Button {
                            withAnimation(.snappy(duration: 0.24)) {
                                vm.primaryModule = mod
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: mod.iconName)
                                    .font(.system(size: 14, weight: .bold))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(mod.rawValue)
                                        .font(.subheadline.weight(.heavy))
                                        .lineLimit(1)
                                    if !isCompactLayout {
                                        Text(mod == .simulator ? "虚拟铺豆 & 电熨斗熨烫" : "图片转拼豆 · 色号图跟拼")
                                            .font(.system(size: 10, weight: .medium))
                                            .opacity(isActive ? 0.9 : 0.65)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .padding(.horizontal, isCompactLayout ? 13 : 18)
                            .padding(.vertical, 7)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(isActive ? .white : .primary)
                            .liquidGlassCapsule(tint: isActive ? tintColor : nil, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !isCompactLayout {
                Spacer()
            }

            // 右侧全局模板/新建与撤销重做快捷区（手机端将撤销重做放到二级栏保持顶栏严整不跳动）
            HStack(spacing: 6) {
                if vm.primaryModule == .simulator && !isCompactLayout {
                    Button {
                        vm.undo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!vm.canUndo)
                    .help("撤销 (⌘Z)")

                    Button {
                        vm.redo()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!vm.canRedo)
                    .help("重做 (⇧⌘Z)")
                }

                // 手机端：独立「我的拼豆库」液态玻璃圆按钮
                if isCompactLayout {
                    Button {
                        vm.showLibrarySheet = true
                    } label: {
                        Image(systemName: "books.vertical.fill")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 36, height: 36)
                            .foregroundStyle(.primary)
                            .liquidGlassCircle(interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                Menu {
                    Button {
                        vm.showLibrarySheet = true
                    } label: {
                        Label("打开我的拼豆库 (\(vm.libraryStore.entries.count))…", systemImage: "books.vertical.fill")
                    }

                    Divider()

                    Button {
                        vm.showNewBoardSheet = true
                    } label: {
                        Label("新建空白拼豆画板…", systemImage: "plus.square.on.square")
                    }

                    Button {
                        vm.showTemplatesSheet = true
                    } label: {
                        Label("载入内置图案模板…", systemImage: "sparkles.rectangle.stack")
                    }

                    Button {
                        vm.primaryModule = .realWorldTools
                        vm.realToolSection = .photoConverter
                    } label: {
                        Label("导入图片垫在钉板下搨着拼…", systemImage: "square.2.layers.3d.bottom.filled")
                    }

                    if vm.project.totalBeadCount > 0 {
                        Button {
                            vm.primaryModule = .simulator
                            vm.simulatorStage = .pegboard
                            vm.convertCurrentBoardToTracingUnderlay()
                        } label: {
                            Label("将当前图案垫到底下清空重拼（搨着拼）", systemImage: "hand.point.up.left.fill")
                        }
                    }

                    Divider()

                    if vm.hasTracingUnderlay {
                        Button(role: .destructive) {
                            vm.clearTracingUnderlay()
                        } label: {
                            Label("移除钉板下方的垫底图", systemImage: "trash")
                        }
                        Divider()
                    }

                    Button(role: .destructive) {
                        vm.clearAllBeads()
                    } label: {
                        Label("清空当前所有拼豆", systemImage: "xmark.bin")
                    }
                } label: {
                    if isCompactLayout {
                        Image(systemName: "plus.rectangle.on.folder")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 36, height: 36)
                            .foregroundStyle(.primary)
                            .liquidGlassCircle(interactive: true)
                    } else {
                        Label("新建 / 模板", systemImage: "plus.rectangle.on.folder")
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .liquidGlassCapsule(interactive: true)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .liquidGlassCard(cornerRadius: 22)
    }

    // MARK: - 二级导航栏（随当前所选大功能板块动态展示对应子功能）
    private var secondarySubToolbar: some View {
        HStack(spacing: 12) {
            if vm.primaryModule == .simulator {
                // 大功能一「模拟拼豆」的液态玻璃工序胶囊：① 钉板铺豆 -> ② 熨烫成型
                LiquidGlassGroup(spacing: 6) {
                    HStack(spacing: 6) {
                        ForEach(SimulatorStage.allCases) { stage in
                            let selected = (vm.simulatorStage == stage)
                            Button {
                                withAnimation(.snappy) {
                                    vm.simulatorStage = stage
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: stage.iconName)
                                        .symbolRenderingMode(.monochrome)
                                    Text(stage.rawValue)
                                        .lineLimit(1)
                                }
                                .font(.caption.weight(selected ? .bold : .medium))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .foregroundStyle(selected ? .white : .primary)
                                .liquidGlassCapsule(
                                    tint: selected ? Color.indigo.opacity(0.75) : nil,
                                    interactive: true
                                )
                                .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer()

                if isCompactLayout {
                    LiquidGlassGroup(spacing: 8) {
                        HStack(spacing: 8) {
                            Button {
                                vm.undo()
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.system(size: 13, weight: .bold))
                                    .frame(width: 32, height: 32)
                                    .liquidGlassCircle(interactive: true)
                            }
                            .buttonStyle(.plain)
                            .disabled(!vm.canUndo)
                            .opacity(vm.canUndo ? 1.0 : 0.38)

                            Button {
                                vm.redo()
                            } label: {
                                Image(systemName: "arrow.uturn.forward")
                                    .font(.system(size: 13, weight: .bold))
                                    .frame(width: 32, height: 32)
                                    .liquidGlassCircle(interactive: true)
                            }
                            .buttonStyle(.plain)
                            .disabled(!vm.canRedo)
                            .opacity(vm.canRedo ? 1.0 : 0.38)
                        }
                    }
                } else {
                    Button {
                        withAnimation(.snappy) {
                            vm.primaryModule = .realWorldTools
                            vm.realToolSection = .codedPattern
                        }
                    } label: {
                        Label("查看此作品的带色号现实施工图 →", systemImage: "number.square")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            } else {
                // 大功能二「现实拼豆工具」的三大实用工具液态玻璃胶囊条
                ScrollView(.horizontal, showsIndicators: false) {
                    LiquidGlassGroup(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(RealToolSection.allCases) { sec in
                                let selected = (vm.realToolSection == sec)
                                Button {
                                    withAnimation(.snappy) {
                                        vm.realToolSection = sec
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: sec.iconName)
                                            .symbolRenderingMode(.monochrome)
                                        Text(sec.rawValue)
                                            .lineLimit(1)
                                    }
                                    .font(.caption.weight(selected ? .bold : .medium))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .liquidGlassCapsule(
                                        tint: selected ? Color.teal.opacity(0.78) : nil,
                                        interactive: true
                                    )
                                    .fixedSize(horizontal: true, vertical: false)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Spacer()

                if !isCompactLayout {
                    Button {
                        withAnimation(.snappy) {
                            vm.primaryModule = .simulator
                            vm.simulatorStage = .pegboard
                        }
                    } label: {
                        Label("在模拟画板中手工改豆子", systemImage: "paintbrush.pointed")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .liquidGlassCard(cornerRadius: 18)
    }

    // MARK: - 模拟拼豆：钉板自由铺豆工作台（悬浮液态玻璃岛布局）
    private var simulatorPegboardWorkspace: some View {
        Group {
            if isCompactLayout {
                VStack(spacing: 6) {
                    PegboardCanvasView(vm: vm)
                    if !vm.underlayTrayItems.isEmpty {
                        underlayQuickBeadTray
                            .padding(.horizontal, 10)
                    }
                    compactBottomToolbar
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                }
            } else {
                HStack(spacing: 10) {
                    desktopLeftToolRail
                        .frame(width: 78)
                        .liquidGlassCard(cornerRadius: 22)
                        .padding(.leading, 10)
                        .padding(.bottom, 10)

                    VStack(spacing: 8) {
                        PegboardCanvasView(vm: vm)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        if !vm.underlayTrayItems.isEmpty {
                            underlayQuickBeadTray
                                .padding(.bottom, 10)
                        }
                    }

                    PalettePanelView(vm: vm)
                        .frame(width: 295)
                        .liquidGlassCard(cornerRadius: 22)
                        .padding(.trailing, 10)
                        .padding(.bottom, 10)
                }
            }
        }
    }

    /// 搨着拼专属：自动列出当前底图用到的所有拼豆盒与剩余待拼颗数，点击色号即可拿起豆子并高亮上方所有同色格（再点取消高亮）
    private var underlayQuickBeadTray: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if vm.highlightedBeadId != nil {
                    Button {
                        withAnimation(.snappy) {
                            vm.highlightedBeadId = nil
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "eye.slash.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("全显")
                                .font(.caption2.weight(.heavy))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("底图豆盒")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                }

                ForEach(vm.underlayTrayItems) { item in
                    let isSelected = (vm.selectedBead.id == item.bead.id)
                    let isHighlighted = (vm.highlightedBeadId == item.bead.id)
                    let isAllPlaced = (item.remaining == 0)

                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            if isHighlighted {
                                vm.highlightedBeadId = nil
                            } else {
                                vm.selectBead(item.bead)
                                vm.highlightedBeadId = item.bead.id
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            BeadSwatchCircle(bead: item.bead, size: 22, isSelected: isSelected)
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: 3) {
                                    Text(item.bead.code)
                                        .font(.caption.weight(.heavy).monospacedDigit())
                                    if isHighlighted {
                                        Image(systemName: "scope")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Color.orange)
                                    } else if isAllPlaced {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.green)
                                    }
                                }
                                Text(isAllPlaced ? "已拼满" : "剩\(item.remaining)颗")
                                    .font(.system(size: 9).monospacedDigit())
                                    .foregroundStyle(isAllPlaced ? .green : .secondary)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(
                                    isHighlighted
                                    ? Color.orange.opacity(0.18)
                                    : (isSelected ? Color.indigo.opacity(0.16) : Color.primary.opacity(0.045))
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(
                                    isHighlighted ? Color.orange : (isSelected ? Color.indigo : Color.clear),
                                    lineWidth: isHighlighted ? 2.0 : 1.5
                                )
                        )
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
        .liquidGlassCard(cornerRadius: 18)
    }

    private var desktopLeftToolRail: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 10) {
                Text("铺豆工具")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)

                ForEach(StudioTool.allCases) { tool in
                    let isSelected = (vm.activeTool == tool)
                    Button {
                        vm.activeTool = tool
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tool.iconName)
                                .font(.system(size: 16, weight: .semibold))
                            Text(tool.rawValue)
                                .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                        }
                        .frame(width: 58, height: 50)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(isSelected ? Color.indigo : Color.primary.opacity(0.04))
                        )
                        .foregroundStyle(isSelected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                    .help(tool.tipText)
                }

                Divider().padding(.vertical, 4)

                Text("辅助")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)

                Menu {
                    Picker("对称绘制", selection: $vm.symmetryMode) {
                        ForEach(SymmetryMode.allCases) { mode in
                            Label(mode.rawValue, systemImage: mode.iconName).tag(mode)
                        }
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: vm.symmetryMode.iconName)
                            .font(.system(size: 15, weight: .semibold))
                        Text(vm.symmetryMode == .none ? "对称关" : "镜像开")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .frame(width: 58, height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(vm.symmetryMode != .none ? Color.pink.opacity(0.16) : Color.primary.opacity(0.04))
                    )
                    .foregroundStyle(vm.symmetryMode != .none ? .pink : .primary)
                }
                .buttonStyle(.plain)

                Button {
                    vm.showColorCodes.toggle()
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "number.square")
                            .font(.system(size: 15, weight: .semibold))
                        Text("显色号")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .frame(width: 58, height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(vm.showColorCodes ? Color.blue.opacity(0.16) : Color.primary.opacity(0.04))
                    )
                    .foregroundStyle(vm.showColorCodes ? .blue : .primary)
                }
                .buttonStyle(.plain)

                Button {
                    vm.showMajorGridLines.toggle()
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "squareshape.split.3x3")
                            .font(.system(size: 15, weight: .semibold))
                        Text("坐标网")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .frame(width: 58, height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(vm.showMajorGridLines ? Color.blue.opacity(0.16) : Color.primary.opacity(0.04))
                    )
                    .foregroundStyle(vm.showMajorGridLines ? .blue : .primary)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 8)
        }
    }

    private var compactBottomToolbar: some View {
        LiquidGlassGroup(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    showCompactPaletteDrawer = true
                } label: {
                    HStack(spacing: 6) {
                        BeadSwatchCircle(bead: vm.selectedBead, size: 28, isSelected: true)
                        Text(vm.selectedBead.code)
                            .font(.caption.weight(.bold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .liquidGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(StudioTool.allCases) { tool in
                            let sel = (vm.activeTool == tool)
                            Button {
                                vm.activeTool = tool
                            } label: {
                                Image(systemName: tool.iconName)
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(width: 38, height: 38)
                                    .foregroundStyle(sel ? .white : .primary)
                                    .liquidGlassCircle(
                                        tint: sel ? Color.indigo.opacity(0.75) : nil,
                                        interactive: true
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .liquidGlassCard(cornerRadius: 24)
        }
    }
}
