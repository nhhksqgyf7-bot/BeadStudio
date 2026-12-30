import SwiftUI

/// 交互式自由拼豆画板视图（支持点按/连续拖拽铺豆、几何拉线、双指缩放与抓手漫游）
public struct PegboardCanvasView: View {
    @ObservedObject var vm: StudioViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var panStartOffset: CGSize? = nil
    @State private var pinchBaseZoom: CGFloat? = nil
    @State private var hoverCoord: GridCoord? = nil

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        GeometryReader { geo in
            let layout = computeBoardLayout(in: geo.size)

            ZStack {
                // 工作台桌面柔和网格背景
                LinearGradient(
                    colors: [
                        Color(red: 0.94, green: 0.95, blue: 0.98),
                        Color(red: 0.89, green: 0.91, blue: 0.95)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                // 核心高性能拼豆 Canvas（含透明亚克力钉板下方的搨拼底色与原图对齐渲染）
                ZStack {
                    Canvas { context, _ in
                        var opts = BeadCanvasRenderer.RenderOptions()
                        opts.showPegboardBase = vm.showPegboardBase
                        opts.showMajorGridLines = vm.showMajorGridLines
                        opts.showColorCodes = vm.showColorCodes
                        opts.highlightedBeadId = vm.highlightedBeadId
                        opts.symmetryMode = vm.symmetryMode
                        opts.previewCoords = Set(vm.previewCoords)
                        opts.previewBead = vm.selectedBead

                        if vm.hasTracingUnderlay {
                            opts.underlayCells = vm.underlayCells
                            opts.underlayImage = vm.referenceImage.map { ImageHelper.swiftUIImage(from: $0) }
                            opts.underlayMode = vm.underlayMode
                            opts.underlayOpacity = vm.underlayOpacity
                            opts.showUnderlayCodes = vm.showUnderlayCodes
                        }

                        BeadCanvasRenderer.drawBoard(
                            in: &context,
                            project: vm.project,
                            boardRect: layout.boardRect,
                            cellSize: layout.cellSize,
                            options: opts
                        )

                        // 鼠标悬停准星预览框
                        if let hover = hoverCoord,
                           vm.project.isValid(row: hover.row, col: hover.col),
                           vm.activeTool != .pan {
                            let rect = CGRect(
                                x: layout.boardRect.minX + CGFloat(hover.col) * layout.cellSize,
                                y: layout.boardRect.minY + CGFloat(hover.row) * layout.cellSize,
                                width: layout.cellSize,
                                height: layout.cellSize
                            )
                            let cursorPath = Path(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: layout.cellSize * 0.25)
                            context.stroke(
                                cursorPath,
                                with: .color(vm.activeTool == .eraser ? .red : .accentColor),
                                lineWidth: 2.0
                            )
                        }
                    }

                    #if os(iOS)
                    // iOS / iPadOS 原生多点触控：单指丝滑铺豆 + 任意工具下双指同时捏合焦点放大与自由拖拽平移（带双指防误触保护）
                    MultiTouchCanvasOverlay(
                        zoomScale: $vm.zoomScale,
                        panOffset: $vm.panOffset,
                        minZoom: 0.45,
                        maxZoom: 5.5,
                        singleFingerPansCanvas: vm.activeTool == .pan,
                        onSingleTouchBegan: { pt in
                            if let coord = gridCoord(at: pt, boardRect: layout.boardRect, cellSize: layout.cellSize) {
                                vm.handleTouchBegan(at: coord)
                                hoverCoord = coord
                            }
                        },
                        onSingleTouchMoved: { pt in
                            if let coord = gridCoord(at: pt, boardRect: layout.boardRect, cellSize: layout.cellSize) {
                                vm.handleTouchMoved(to: coord)
                                hoverCoord = coord
                            }
                        },
                        onSingleTouchEnded: { pt in
                            let endCoord = pt.flatMap { gridCoord(at: $0, boardRect: layout.boardRect, cellSize: layout.cellSize) }
                            vm.handleTouchEnded(at: endCoord)
                            hoverCoord = nil
                        },
                        onSingleTouchCancelled: {
                            vm.cancelAccidentalStroke()
                            hoverCoord = nil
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
                            if vm.activeTool == .pan {
                                let base = panStartOffset ?? vm.panOffset
                                if panStartOffset == nil { panStartOffset = vm.panOffset }
                                vm.panOffset = CGSize(
                                    width: base.width + value.translation.width,
                                    height: base.height + value.translation.height
                                )
                            } else {
                                if let coord = gridCoord(
                                    at: value.location,
                                    boardRect: layout.boardRect,
                                    cellSize: layout.cellSize
                                ) {
                                    if value.translation == .zero {
                                        vm.handleTouchBegan(at: coord)
                                    } else {
                                        vm.handleTouchBeganIfNeeded(at: value.startLocation, boardRect: layout.boardRect, cellSize: layout.cellSize)
                                        vm.handleTouchMoved(to: coord)
                                    }
                                    hoverCoord = coord
                                }
                            }
                        }
                        .onEnded { value in
                            if vm.activeTool == .pan {
                                panStartOffset = nil
                            } else {
                                let endCoord = gridCoord(
                                    at: value.location,
                                    boardRect: layout.boardRect,
                                    cellSize: layout.cellSize
                                )
                                if value.translation == .zero, let c = endCoord {
                                    vm.handleTouchBegan(at: c)
                                }
                                vm.handleTouchEnded(at: endCoord)
                            }
                        }
                )
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { value in
                            let base = pinchBaseZoom ?? vm.zoomScale
                            if pinchBaseZoom == nil { pinchBaseZoom = vm.zoomScale }
                            vm.zoomScale = max(0.45, min(5.5, base * value.magnification))
                        }
                        .onEnded { _ in
                            pinchBaseZoom = nil
                        }
                )
                #endif

                // 顶部：垫底搨拼控制悬浮栏 & 找豆高亮横幅
                VStack(spacing: 8) {
                    if vm.hasTracingUnderlay {
                        tracingUnderlayOverlayBar
                    }

                    if let hlId = vm.highlightedBeadId,
                       let hlBead = BeadPaletteLibrary.shared.color(byId: hlId) {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(hlBead.color)
                                .frame(width: 18, height: 18)
                                .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                            Text("定位色号：\(hlBead.code) \(hlBead.name)")
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                            Button("退出") {
                                vm.highlightedBeadId = nil
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.mini)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.1), radius: 6, y: 3)
                    }

                    Spacer()
                }
                .padding(.top, 10)

                // 右下角浮动缩放与快捷状态栏
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        if let h = hoverCoord, horizontalSizeClass != .compact, vm.project.isValid(row: h.row, col: h.col) {
                            let cellBead = vm.project.cells[h.row][h.col].flatMap { BeadPaletteLibrary.shared.color(byId: $0) }
                            Text("行 \(h.row + 1), 列 \(h.col + 1)" + (cellBead.map { " · \($0.code) \($0.name)" } ?? " · 空钉"))
                                .font(.caption.monospacedDigit())
                                .lineLimit(1)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.regularMaterial, in: Capsule())
                        }

                        Spacer()

                        Button {
                            withAnimation(.snappy) {
                                vm.simulatorStage = .ironing
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "flame.fill")
                                Text("去熨烫成型")
                                    .lineLimit(1)
                            }
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                LinearGradient(
                                    colors: [.orange, .red],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                in: Capsule()
                            )
                            .foregroundStyle(.white)
                            .shadow(color: .orange.opacity(0.35), radius: 5, y: 2)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 6) {
                            Button {
                                withAnimation(.snappy) {
                                    vm.zoomScale = max(0.45, vm.zoomScale - 0.2)
                                }
                            } label: {
                                Image(systemName: "minus.magnifyingglass")
                            }
                            .buttonStyle(.plain)

                            Text("\(Int(round(vm.zoomScale * 100)))%")
                                .font(.caption.monospacedDigit().weight(.medium))
                                .frame(minWidth: 42)

                            Button {
                                withAnimation(.snappy) {
                                    vm.zoomScale = min(5.5, vm.zoomScale + 0.25)
                                }
                            } label: {
                                Image(systemName: "plus.magnifyingglass")
                            }
                            .buttonStyle(.plain)

                            Divider().frame(height: 14)

                            Button {
                                vm.resetViewport()
                            } label: {
                                Text("居中适配")
                                    .font(.caption.weight(.medium))
                            }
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

    private struct BoardLayout {
        let cellSize: CGFloat
        let boardRect: CGRect
    }

    // MARK: - 钉板下方「垫底图搨着拼」悬浮控制胶囊
    private var tracingUnderlayOverlayBar: some View {
        let prog = vm.tracingProgress
        return HStack(spacing: 8) {
            Image(systemName: "square.2.layers.3d.bottom.filled")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.indigo)

            if prog.target > 0 {
                Text("搨拼 \(prog.placed)/\(prog.target)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .lineLimit(1)
            } else {
                Text("底图搨拼")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
            }

            Divider().frame(height: 14)

            // 一键切换：拼豆底色 / 原图底色 / 隐藏
            HStack(spacing: 4) {
                if vm.underlayCells != nil {
                    underlayModeChip(title: "色块底", mode: .pixelColor)
                }
                if vm.referenceImage != nil {
                    underlayModeChip(title: "原图底", mode: .originalImage)
                }
                underlayModeChip(title: "隐", mode: .hidden)
            }

            Menu {
                if vm.underlayCells != nil {
                    Toggle("底色格显示色号提示", isOn: $vm.showUnderlayCodes)
                }

                Section("底图深浅浓度") {
                    Button("浅淡底色 (25%)") { vm.underlayOpacity = 0.25 }
                    Button("适中底色 (45% · 推荐)") { vm.underlayOpacity = 0.45 }
                    Button("浓郁底色 (72%)") { vm.underlayOpacity = 0.72 }
                }

                if vm.underlayCells != nil {
                    Divider()
                    Button {
                        vm.autoFillRemainingFromUnderlay()
                    } label: {
                        Label("一键补齐底图剩余拼豆", systemImage: "wand.and.stars")
                    }
                }

                Divider()
                Button(role: .destructive) {
                    vm.clearTracingUnderlay()
                } label: {
                    Label("移除钉板下方的底图", systemImage: "trash")
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.caption.weight(.bold))
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.10), radius: 6, y: 3)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func underlayModeChip(title: String, mode: UnderlayDisplayMode) -> some View {
        let active = (vm.underlayMode == mode)
        return Button {
            withAnimation(.snappy) {
                vm.underlayMode = mode
            }
        } label: {
            Text(title)
                .font(.caption2.weight(.bold))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    active ? Color.indigo : Color.primary.opacity(0.07),
                    in: Capsule()
                )
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private func computeBoardLayout(in container: CGSize) -> BoardLayout {
        let cols = CGFloat(max(1, vm.project.cols))
        let rows = CGFloat(max(1, vm.project.rows))
        let margin: CGFloat = (horizontalSizeClass == .compact) ? 24 : 56
        let availW = max(120, container.width - margin * 2)
        let availH = max(120, container.height - margin * 2)

        let baseCell = min(availW / cols, availH / rows)
        let cellSize = max(6.0, baseCell * vm.zoomScale)
        let boardW = cellSize * cols
        let boardH = cellSize * rows

        let originX = (container.width - boardW) * 0.5 + vm.panOffset.width
        let originY = (container.height - boardH) * 0.5 + vm.panOffset.height

        return BoardLayout(
            cellSize: cellSize,
            boardRect: CGRect(x: originX, y: originY, width: boardW, height: boardH)
        )
    }

    private func gridCoord(at point: CGPoint, boardRect: CGRect, cellSize: CGFloat) -> GridCoord? {
        guard boardRect.contains(point), cellSize > 0 else { return nil }
        let col = Int(floor((point.x - boardRect.minX) / cellSize))
        let row = Int(floor((point.y - boardRect.minY) / cellSize))
        guard vm.project.isValid(row: row, col: col) else { return nil }
        return GridCoord(row: row, col: col)
    }
}

extension StudioViewModel {
    fileprivate func handleTouchBeganIfNeeded(at startLocation: CGPoint, boardRect: CGRect, cellSize: CGFloat) {
        if dragStartCoord == nil && (activeTool == .line || activeTool == .rect) {
            if boardRect.contains(startLocation) {
                let c = Int(floor((startLocation.x - boardRect.minX) / cellSize))
                let r = Int(floor((startLocation.y - boardRect.minY) / cellSize))
                if project.isValid(row: r, col: c) {
                    handleTouchBegan(at: GridCoord(row: r, col: c))
                }
            }
        }
    }
}
