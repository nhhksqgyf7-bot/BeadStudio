import SwiftUI

/// 现实拼豆实用工具二：带色号的拼豆施工图 & 防看串行连豆口诀跟拼器
public struct CodedPatternAssistantView: View {
    @ObservedObject var vm: StudioViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var panStartOffset: CGSize? = nil
    @State private var pinchBaseZoom: CGFloat? = nil
    @State private var hoverCoord: GridCoord? = nil
    @State private var showCompactColorSheet: Bool = false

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
                VStack(spacing: 6) {
                    rowGuideBanner
                        .padding(.horizontal, 10)
                    codedBoardCanvas
                    compactBottomBar
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                }
            } else {
                HStack(spacing: 10) {
                    VStack(spacing: 8) {
                        rowGuideBanner
                            .padding(.leading, 10)
                        codedBoardCanvas
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    colorLocatorSidebar
                        .frame(width: 315)
                        .liquidGlassCard(cornerRadius: 22)
                        .padding(.trailing, 10)
                        .padding(.bottom, 10)
                }
            }
        }
        .sheet(isPresented: $showCompactColorSheet) {
            NavigationStack {
                colorLocatorSidebar
                    .navigationTitle("按色号定位与打卡")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { showCompactColorSheet = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    // MARK: - 顶部防看串行「整行导轨 + 自动连续同色豆数口诀栏」
    private var rowGuideBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.snappy) {
                        if vm.guideRow == nil {
                            let firstNonEmpty = (0..<vm.project.rows).first { r in
                                vm.project.cells[r].contains { $0 != nil }
                            } ?? 0
                            vm.guideRow = firstNonEmpty
                        } else {
                            vm.guideRow = nil
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: vm.guideRow == nil ? "rectangle.split.1x2" : "xmark.circle.fill")
                        Text(vm.guideRow == nil ? "防串行行导轨" : "关闭行导轨")
                            .lineLimit(1)
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        vm.guideRow == nil ? Color.accentColor : Color.orange,
                        in: Capsule()
                    )
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)

                if let gRow = vm.guideRow, !isCompact {
                    rowStepperControls(gRow: gRow)
                } else if !isCompact {
                    Text("开启行导轨或点任意行，自动算出该行连续几颗同色豆")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button {
                    vm.tapToMarkCompleted.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: vm.tapToMarkCompleted ? "checkmark.seal.fill" : "checkmark.seal")
                        Text("点格打钩")
                            .lineLimit(1)
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        vm.tapToMarkCompleted ? Color.green : Color.primary.opacity(0.08),
                        in: Capsule()
                    )
                    .foregroundStyle(vm.tapToMarkCompleted ? .white : .primary)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
            }

            if let gRow = vm.guideRow, isCompact {
                rowStepperControls(gRow: gRow)
            }

            // 当锁定某一行时，展示这一行从左到右的「色号 × 连续颗数」跟拼口诀条
            if let gRow = vm.guideRow, gRow >= 0 && gRow < vm.project.rows {
                let segments = vm.rowRunSegments(for: gRow)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("第\(gRow + 1)行从左到右：")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)

                        ForEach(segments) { seg in
                            if let bead = seg.bead {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(bead.color)
                                        .frame(width: 14, height: 14)
                                        .overlay(Circle().stroke(Color.black.opacity(0.2), lineWidth: 0.8))
                                    Text("\(bead.code) × \(seg.count)颗")
                                        .font(.caption.monospacedDigit().weight(.bold))
                                    Text("(列\(seg.startCol + 1)\(seg.count > 1 ? "~\(seg.endCol + 1)" : ""))")
                                        .font(.system(size: 9).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(bead.color.opacity(0.16), in: Capsule())
                                .overlay(Capsule().stroke(bead.color.opacity(0.65), lineWidth: 1))
                            } else {
                                Text("空 \(seg.count) 格")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.primary.opacity(0.05), in: Capsule())
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlassCard(cornerRadius: 18)
    }

    private func rowStepperControls(gRow: Int) -> some View {
        HStack(spacing: 8) {
            Button {
                vm.guideRow = max(0, gRow - 1)
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.up")
                    Text("上一行")
                }
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.08), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(gRow <= 0)

            Text("第 \(gRow + 1) / \(vm.project.rows) 行")
                .font(.caption.monospacedDigit().weight(.heavy))
                .foregroundStyle(.orange)
                .lineLimit(1)

            Button {
                vm.guideRow = min(vm.project.rows - 1, gRow + 1)
            } label: {
                HStack(spacing: 3) {
                    Text("下一行")
                    Image(systemName: "chevron.down")
                }
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.08), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(gRow >= vm.project.rows - 1)
        }
    }

    // MARK: - 中央高清晰度带色号拼豆施工图画布
    private var codedBoardCanvas: some View {
        GeometryReader { geo in
            let layout = computeLayout(in: geo.size)

            ZStack {
                Color.clear
                    .ignoresSafeArea()

                if vm.project.totalBeadCount == 0 {
                    ContentUnavailableView(
                        "当前还没有拼豆图纸",
                        systemImage: "number.square",
                        description: Text("请先在「图片转拼豆」导入照片生成图纸，或在「模拟拼豆」画板绘制图案。")
                    )
                } else {
                    ZStack {
                        Canvas { context, _ in
                            var opts = BeadCanvasRenderer.RenderOptions()
                            opts.showPegboardBase = true
                            opts.showMajorGridLines = true
                            opts.showColorCodes = true
                            opts.showRulers = true
                            opts.flatBlueprintStyle = true
                            opts.highlightedBeadId = vm.highlightedBeadId
                            opts.guideRow = vm.guideRow
                            opts.completedCoords = vm.completedRealCoords

                            BeadCanvasRenderer.drawBoard(
                                in: &context,
                                project: vm.project,
                                boardRect: layout.boardRect,
                                cellSize: layout.cellSize,
                                options: opts
                            )
                        }

                        #if os(iOS)
                        MultiTouchCanvasOverlay(
                            zoomScale: $vm.patternZoomScale,
                            panOffset: $vm.patternPanOffset,
                            minZoom: 0.5,
                            maxZoom: 5.5,
                            singleFingerPansCanvas: true,
                            onSingleTouchBegan: { _ in },
                            onSingleTouchMoved: { _ in },
                            onSingleTouchEnded: { _ in },
                            onSingleTap: { pt in
                                handlePatternTap(at: pt, layout: layout)
                            }
                        )
                        #endif
                    }
                    #if os(macOS)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let pt):
                            hoverCoord = gridCoord(at: pt, boardRect: layout.boardRect, cellSize: layout.cellSize)
                        case .ended:
                            hoverCoord = nil
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let dist = hypot(value.translation.width, value.translation.height)
                                if dist > 6 {
                                    let base = panStartOffset ?? vm.patternPanOffset
                                    if panStartOffset == nil { panStartOffset = vm.patternPanOffset }
                                    vm.patternPanOffset = CGSize(
                                        width: base.width + value.translation.width,
                                        height: base.height + value.translation.height
                                    )
                                }
                            }
                            .onEnded { value in
                                panStartOffset = nil
                                let dist = hypot(value.translation.width, value.translation.height)
                                if dist <= 6 {
                                    handlePatternTap(at: value.location, layout: layout)
                                }
                            }
                    )
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let base = pinchBaseZoom ?? vm.patternZoomScale
                                if pinchBaseZoom == nil { pinchBaseZoom = vm.patternZoomScale }
                                vm.patternZoomScale = max(0.5, min(5.5, base * value.magnification))
                            }
                            .onEnded { _ in
                                pinchBaseZoom = nil
                            }
                    )
                    #endif
                }

                // 顶部单色高亮提示浮层
                if let hlId = vm.highlightedBeadId,
                   let hlBead = BeadPaletteLibrary.shared.color(byId: hlId) {
                    VStack {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(hlBead.color)
                                .frame(width: 18, height: 18)
                                .overlay(Circle().stroke(Color.black.opacity(0.25), lineWidth: 1))
                            Text("正在定位色号：\(hlBead.code) \(hlBead.name)")
                                .font(.subheadline.weight(.bold))
                            Button("显示全部色号") {
                                vm.highlightedBeadId = nil
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                        .padding(.top, 10)

                        Spacer()
                    }
                }

                // 底部坐标探测与图纸缩放浮层
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        if let h = hoverCoord, !isCompact, vm.project.isValid(row: h.row, col: h.col) {
                            let bead = vm.project.cells[h.row][h.col].flatMap { BeadPaletteLibrary.shared.color(byId: $0) }
                            Text("第 \(h.row + 1) 行 · 第 \(h.col + 1) 列" + (bead.map { " · 色号 \($0.code) (\($0.name))" } ?? " · 空位"))
                                .font(.caption.monospacedDigit().weight(.medium))
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(.regularMaterial, in: Capsule())
                        }

                        Spacer()

                        HStack(spacing: 8) {
                            Button {
                                withAnimation(.snappy) {
                                    vm.patternZoomScale = max(0.5, vm.patternZoomScale - 0.25)
                                }
                            } label: {
                                Image(systemName: "minus.magnifyingglass")
                            }
                            .buttonStyle(.plain)

                            Text("\(Int(round(vm.patternZoomScale * 100)))%")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .frame(minWidth: 44)

                            Button {
                                withAnimation(.snappy) {
                                    vm.patternZoomScale = min(4.2, vm.patternZoomScale + 0.25)
                                }
                            } label: {
                                Image(systemName: "plus.magnifyingglass")
                            }
                            .buttonStyle(.plain)

                            Divider().frame(height: 14)

                            Button("居中适配") {
                                vm.resetPatternViewport()
                            }
                            .font(.caption.weight(.medium))
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
                    }
                    .padding(12)
                }
            }
        }
    }

    // MARK: - 右侧：现实跟拼总进度、按色号一键高亮找豆 & 保存施工图侧栏
    private var colorLocatorSidebar: some View {
        let items = vm.usageItems
        let doneCount = vm.realCompletedCount
        let totalCount = vm.project.totalBeadCount

        return VStack(alignment: .leading, spacing: 12) {
            // 1. 现实拼豆跟拼进度卡片
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("现实跟拼进度")
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    Text("\(doneCount) / \(totalCount) 颗 (\(Int(round(vm.realProgressRatio * 100)))%)")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(doneCount == totalCount && totalCount > 0 ? .green : .accentColor)
                }

                ProgressView(value: vm.realProgressRatio)
                    .tint(doneCount == totalCount && totalCount > 0 ? .green : .accentColor)

                HStack {
                    Text(vm.requiredStandardBoardsText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !vm.completedRealCoords.isEmpty {
                        Button("重置打钩") {
                            vm.completedRealCoords.removeAll()
                        }
                        .font(.caption2)
                        .buttonStyle(.plain)
                        .foregroundStyle(.red)
                    }
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))

            // 2. 按色号高亮定位与整色完成列表
            HStack {
                Text("点选色号全图高亮找豆 (\(items.count)色)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                if vm.highlightedBeadId != nil {
                    Button("取消高亮") {
                        vm.highlightedBeadId = nil
                    }
                    .font(.caption2.weight(.bold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }
            }

            ScrollView {
                LazyVStack(spacing: 7) {
                    ForEach(items) { item in
                        let isHighlighted = (vm.highlightedBeadId == item.bead.id)
                        let isColorDone = vm.isColorFullyCompletedInReal(item.bead.id)

                        HStack(spacing: 10) {
                            // 整色完成打钩按钮
                            Button {
                                vm.toggleColorCompletedInReal(item.bead.id)
                            } label: {
                                Image(systemName: isColorDone ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isColorDone ? .green : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help("标记该色号在现实中已全部拼完")

                            // 点击色号主体切换全图高亮定位
                            Button {
                                vm.highlightedBeadId = isHighlighted ? nil : item.bead.id
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(item.bead.color)
                                        .frame(width: 24, height: 24)
                                        .overlay(Circle().stroke(Color.black.opacity(0.18), lineWidth: 1))

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("\(item.bead.code) \(item.bead.name)")
                                            .font(.caption.weight(.bold))
                                            .strikethrough(isColorDone, color: .secondary)
                                        Text("共 \(item.count) 颗")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: isHighlighted ? "eye.fill" : "scope")
                                        .font(.caption)
                                        .foregroundStyle(isHighlighted ? .white : .secondary)
                                        .padding(6)
                                        .background(
                                            isHighlighted ? Color.accentColor : Color.primary.opacity(0.06),
                                            in: Circle()
                                        )
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(
                                    isHighlighted
                                    ? Color.accentColor.opacity(0.14)
                                    : (isColorDone ? Color.green.opacity(0.07) : Color.primary.opacity(0.035))
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(isHighlighted ? Color.accentColor : Color.clear, lineWidth: 1.5)
                        )
                    }
                }
            }

            Divider()

            // 3. 底部一键导出施工图到相册 + 预览更多分享
            VStack(spacing: 8) {
                Button {
                    vm.saveBlueprintDirectlyToPhotoAlbum()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.badge.arrow.down.fill")
                        Text(vm.isSavingToPhotoAlbum ? "正在写入相册…" : "导出施工图到相册")
                            .lineLimit(1)
                    }
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty || vm.isSavingToPhotoAlbum)

                Button {
                    if showCompactColorSheet {
                        showCompactColorSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            vm.triggerBlueprintExport()
                        }
                    } else {
                        vm.triggerBlueprintExport()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.up")
                        Text("预览大图 / 更多分享…")
                            .lineLimit(1)
                    }
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty)
            }
        }
        .padding(14)
    }

    private var compactBottomBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("已拼 \(vm.realCompletedCount)/\(vm.project.totalBeadCount)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .lineLimit(1)
                ProgressView(value: vm.realProgressRatio)
                    .frame(width: 85)
            }

            Spacer()

            Button {
                vm.saveBlueprintDirectlyToPhotoAlbum()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "photo.badge.arrow.down")
                    Text("存相册")
                        .lineLimit(1)
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(0.08), in: Capsule())
                .foregroundStyle(.primary)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.plain)
            .disabled(vm.project.totalBeadCount == 0 || vm.isSavingToPhotoAlbum)

            Button {
                showCompactColorSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "scope")
                    Text("色号/打卡 (\(vm.usageItems.count)色)")
                        .lineLimit(1)
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.accentColor, in: Capsule())
                .foregroundStyle(.white)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .liquidGlassCard(cornerRadius: 22)
    }

    private struct LayoutInfo {
        let cellSize: CGFloat
        let boardRect: CGRect
    }

    private func computeLayout(in container: CGSize) -> LayoutInfo {
        let cols = CGFloat(max(1, vm.project.cols))
        let rows = CGFloat(max(1, vm.project.rows))
        let margin: CGFloat = isCompact ? 24 : 54
        let availW = max(100, container.width - margin * 2)
        let availH = max(100, container.height - margin * 2)

        let baseCell = min(availW / cols, availH / rows)
        let cell = max(7.0, baseCell * vm.patternZoomScale)
        let w = cell * cols
        let h = cell * rows
        let rect = CGRect(
            x: (container.width - w) * 0.5 + vm.patternPanOffset.width,
            y: (container.height - h) * 0.5 + vm.patternPanOffset.height,
            width: w,
            height: h
        )
        return LayoutInfo(cellSize: cell, boardRect: rect)
    }

    private func gridCoord(at pt: CGPoint, boardRect: CGRect, cellSize: CGFloat) -> GridCoord? {
        guard boardRect.contains(pt), cellSize > 0 else { return nil }
        let c = Int(floor((pt.x - boardRect.minX) / cellSize))
        let r = Int(floor((pt.y - boardRect.minY) / cellSize))
        guard vm.project.isValid(row: r, col: c) else { return nil }
        return GridCoord(row: r, col: c)
    }

    private func handlePatternTap(at location: CGPoint, layout: LayoutInfo) {
        guard let coord = gridCoord(at: location, boardRect: layout.boardRect, cellSize: layout.cellSize) else { return }
        if vm.tapToMarkCompleted {
            vm.toggleCellCompletedInReal(coord)
        } else if vm.guideRow != nil {
            withAnimation(.snappy) {
                vm.guideRow = coord.row
            }
        } else if let bid = vm.project.cells[coord.row][coord.col] {
            vm.highlightedBeadId = (vm.highlightedBeadId == bid) ? nil : bid
        }
    }
}
