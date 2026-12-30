import SwiftUI
import Combine

/// 交互式拼豆熨烫模拟工坊
public struct IroningSimulatorView: View {
    @ObservedObject var vm: StudioViewModel

    @State private var ironPosition: CGPoint? = nil
    @State private var isPressingIron: Bool = false
    @State private var activeBoardRect: CGRect = .zero
    @State private var activeCellSize: CGFloat = 20
    @State private var macPinchBaseZoom: CGFloat? = nil
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let heatTimer = Timer.publish(every: 0.04, on: .main, in: .common).autoconnect()

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        let isCompact: Bool = {
            #if os(iOS)
            return horizontalSizeClass == .compact
            #else
            return false
            #endif
        }()

        Group {
            if isCompact {
                VStack(spacing: 0) {
                    ironingBoardCanvas
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    ironingControlSidebar
                        .frame(height: 250)
                        .background(.background)
                }
            } else {
                HStack(spacing: 0) {
                    ironingBoardCanvas
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    ironingControlSidebar
                        .frame(width: 305)
                        .background(.background)
                }
            }
        }
    }

    private var ironingBoardCanvas: some View {
            // 熨烫交互工作台
            GeometryReader { geo in
                let layout = computeLayout(in: geo.size)

                ZStack {
                    // 背景：脱板展示模式使用暖调手作桌面背景，钉板模式使用耐热熨烫垫背景
                    if vm.detachedDisplayMode {
                        LinearGradient(
                            colors: [
                                Color(red: 0.96, green: 0.93, blue: 0.88),
                                Color(red: 0.90, green: 0.85, blue: 0.78)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .ignoresSafeArea()
                    } else {
                        LinearGradient(
                            colors: [
                                Color(red: 0.23, green: 0.25, blue: 0.30),
                                Color(red: 0.17, green: 0.19, blue: 0.23)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea()
                    }

                    // 拼豆与热熔渲染层 + 双指自由放大拖拽层
                    ZStack {
                        Canvas { context, _ in
                            var opts = BeadCanvasRenderer.RenderOptions()
                            opts.showPegboardBase = !vm.detachedDisplayMode
                            opts.showMajorGridLines = false
                            opts.showColorCodes = false
                            opts.showRulers = false
                            opts.detachedMode = vm.detachedDisplayMode
                            opts.attachKeychainRing = vm.attachKeychainRing

                            if vm.detachedDisplayMode {
                                var shadowCtx = context
                                shadowCtx.addFilter(.shadow(color: .black.opacity(0.24), radius: 14, x: 0, y: 8))
                                BeadCanvasRenderer.drawBoard(
                                    in: &shadowCtx,
                                    project: vm.project,
                                    boardRect: layout.boardRect,
                                    cellSize: layout.cellSize,
                                    options: opts
                                )
                            } else {
                                BeadCanvasRenderer.drawBoard(
                                    in: &context,
                                    project: vm.project,
                                    boardRect: layout.boardRect,
                                    cellSize: layout.cellSize,
                                    options: opts
                                )
                            }

                            // 半透明烘焙硅油助烫纸覆盖效果
                            if vm.showParchmentPaper && !vm.detachedDisplayMode {
                                let paperRect = layout.boardRect.insetBy(
                                    dx: -layout.cellSize * 0.9,
                                    dy: -layout.cellSize * 0.9
                                )
                                let paperPath = Path(roundedRect: paperRect, cornerRadius: 8)
                                context.fill(
                                    paperPath,
                                    with: .color(Color(red: 0.99, green: 0.98, blue: 0.95).opacity(0.24))
                                )
                                context.stroke(
                                    paperPath,
                                    with: .color(Color.white.opacity(0.45)),
                                    style: StrokeStyle(lineWidth: 1.2, dash: [8, 5])
                                )
                            }

                            // 绘制手持虚拟电熨斗与热力光圈
                            if let pos = ironPosition, !vm.detachedDisplayMode {
                                drawVirtualIron(
                                    in: &context,
                                    at: pos,
                                    radiusPx: CGFloat(vm.ironRadiusInCells) * layout.cellSize,
                                    isHeating: isPressingIron,
                                    temperature: vm.ironTemperature
                                )
                            }
                        }

                        #if os(iOS)
                        MultiTouchCanvasOverlay(
                            zoomScale: $vm.ironZoomScale,
                            panOffset: $vm.ironPanOffset,
                            minZoom: 0.5,
                            maxZoom: 5.0,
                            singleFingerPansCanvas: vm.detachedDisplayMode,
                            onSingleTouchBegan: { pt in
                                guard !vm.detachedDisplayMode else { return }
                                activeBoardRect = layout.boardRect
                                activeCellSize = layout.cellSize
                                ironPosition = pt
                                isPressingIron = true
                                vm.beginIronPass()
                                applyHeatAtScreenPoint(pt, layout: layout, dt: 0.03)
                            },
                            onSingleTouchMoved: { pt in
                                guard !vm.detachedDisplayMode else { return }
                                activeBoardRect = layout.boardRect
                                activeCellSize = layout.cellSize
                                ironPosition = pt
                                if !isPressingIron {
                                    isPressingIron = true
                                    vm.beginIronPass()
                                }
                                applyHeatAtScreenPoint(pt, layout: layout, dt: 0.03)
                            },
                            onSingleTouchEnded: { _ in
                                if isPressingIron {
                                    isPressingIron = false
                                    vm.endIronPass()
                                }
                                ironPosition = nil
                            },
                            onSingleTouchCancelled: {
                                isPressingIron = false
                                ironPosition = nil
                                vm.cancelAccidentalStroke()
                            }
                        )
                        #endif
                    }
                    .onAppear {
                        activeBoardRect = layout.boardRect
                        activeCellSize = layout.cellSize
                    }
                    .onChange(of: geo.size) { _, newSize in
                        let updated = computeLayout(in: newSize)
                        activeBoardRect = updated.boardRect
                        activeCellSize = updated.cellSize
                    }
                    #if os(macOS)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        guard !vm.detachedDisplayMode else {
                            ironPosition = nil
                            return
                        }
                        switch phase {
                        case .active(let pt):
                            ironPosition = pt
                        case .ended:
                            if !isPressingIron {
                                ironPosition = nil
                            }
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard !vm.detachedDisplayMode else { return }
                                activeBoardRect = layout.boardRect
                                activeCellSize = layout.cellSize
                                ironPosition = value.location
                                if !isPressingIron {
                                    isPressingIron = true
                                    vm.beginIronPass()
                                }
                                applyHeatAtScreenPoint(value.location, layout: layout, dt: 0.03)
                            }
                            .onEnded { _ in
                                if isPressingIron {
                                    isPressingIron = false
                                    vm.endIronPass()
                                }
                            }
                    )
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let base = macPinchBaseZoom ?? vm.ironZoomScale
                                if macPinchBaseZoom == nil { macPinchBaseZoom = vm.ironZoomScale }
                                vm.ironZoomScale = max(0.5, min(5.0, base * value.magnification))
                            }
                            .onEnded { _ in
                                macPinchBaseZoom = nil
                            }
                    )
                    #endif

                    // 顶部实时融合度仪表胶囊
                    VStack {
                        HStack(spacing: 8) {
                            Image(systemName: vm.detachedDisplayMode ? "sparkles" : "flame.fill")
                                .foregroundStyle(vm.detachedDisplayMode ? .orange : .red)
                            Text(
                                vm.detachedDisplayMode
                                ? "成品预览 · 融合度 \(Int(round(vm.project.averageFusion * 100)))%"
                                : "按住画圈拖动熨斗加热 · 融合度 \(Int(round(vm.project.averageFusion * 100)))%"
                            )
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                        .padding(.top, 12)

                        Spacer()

                        // 右下角熨烫台缩放复位控制胶囊
                        HStack {
                            Spacer()
                            HStack(spacing: 6) {
                                Button {
                                    withAnimation(.snappy) {
                                        vm.ironZoomScale = max(0.5, vm.ironZoomScale - 0.25)
                                    }
                                } label: {
                                    Image(systemName: "minus.magnifyingglass")
                                }
                                .buttonStyle(.plain)

                                Text("\(Int(round(vm.ironZoomScale * 100)))%")
                                    .font(.caption.monospacedDigit().weight(.medium))
                                    .frame(minWidth: 42)

                                Button {
                                    withAnimation(.snappy) {
                                        vm.ironZoomScale = min(5.0, vm.ironZoomScale + 0.25)
                                    }
                                } label: {
                                    Image(systemName: "plus.magnifyingglass")
                                }
                                .buttonStyle(.plain)

                                Divider().frame(height: 14)

                                Button("居中适配") {
                                    vm.resetIronViewport()
                                }
                                .font(.caption.weight(.medium))
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.regularMaterial, in: Capsule())
                            .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
                        }
                        .padding(12)
                    }
                }
            }
            .onReceive(heatTimer) { _ in
                // 当按住电熨斗静止停留时，持续向下方拼豆传导热量
                guard isPressingIron,
                      !vm.detachedDisplayMode,
                      let pos = ironPosition,
                      activeCellSize > 0 else { return }
                let gridCol = Double((pos.x - activeBoardRect.minX) / activeCellSize)
                let gridRow = Double((pos.y - activeBoardRect.minY) / activeCellSize)
                vm.applyIronHeat(gridCol: gridCol, gridRow: gridRow, deltaSeconds: 0.04)
            }
    }

    private var ironingControlSidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("熨烫模拟工坊")
                        .font(.title3.weight(.bold))
                    Text("体验从圆孔颗粒珠受热软化、膨胀粘连，到揭开助烫纸脱板成型的全过程。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                GroupBox("电熨斗参数") {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("熨斗温度")
                                    .font(.caption.weight(.medium))
                                Spacer()
                                Text(temperatureLabel)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(temperatureColor)
                            }
                            Slider(value: $vm.ironTemperature, in: 0.25...1.0)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("热力底板半径")
                                    .font(.caption.weight(.medium))
                                Spacer()
                                Text(String(format: "%.1f 格", vm.ironRadiusInCells))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $vm.ironRadiusInCells, in: 1.8...8.0)
                        }

                        Toggle("铺放半透明烘焙助烫纸", isOn: $vm.showParchmentPaper)
                            .font(.caption)
                            .disabled(vm.detachedDisplayMode)
                    }
                    .padding(4)
                }

                GroupBox("一键快捷熨烫预设") {
                    VStack(spacing: 8) {
                        Button {
                            vm.setUniformFusion(0.0)
                            vm.detachedDisplayMode = false
                            vm.showToast("已恢复至 0% 未熨烫生豆颗粒")
                        } label: {
                            HStack {
                                Image(systemName: "arrow.counterclockwise.circle.fill")
                                Text("0% 还原未熨烫生豆")
                                Spacer()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            vm.setUniformFusion(0.56)
                            vm.showToast("已模拟 56% 单面微融质感（粘连牢固且保留精致微孔）")
                        } label: {
                            HStack {
                                Image(systemName: "circle.dotted.circle.fill")
                                Text("56% 玩家挚爱微融小孔")
                                Spacer()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)

                        Button {
                            vm.setUniformFusion(1.0)
                            vm.showToast("已模拟 100% 完全热熔（无孔复古像素块质感）")
                        } label: {
                            HStack {
                                Image(systemName: "square.grid.2x2.fill")
                                Text("100% 完全融合无孔像素")
                                Spacer()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }
                    .padding(4)
                }

                GroupBox("揭纸脱板 & 成品保存") {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("揭开助烫纸并脱板展示成品", isOn: $vm.detachedDisplayMode.animation(.spring(duration: 0.35)))
                            .font(.subheadline.weight(.semibold))

                        if vm.detachedDisplayMode {
                            Toggle("顶部安装金属钥匙扣挂环", isOn: $vm.attachKeychainRing)
                                .font(.caption)
                        }

                        Button {
                            vm.saveFinishedShowcaseDirectlyToPhotoAlbum()
                        } label: {
                            Label(vm.isSavingToPhotoAlbum ? "正在写入相册…" : "导出成品图到相册", systemImage: "photo.badge.arrow.down.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(vm.project.totalBeadCount == 0 || vm.isSavingToPhotoAlbum)

                        Button {
                            vm.triggerFinishedShowcaseExport()
                        } label: {
                            Label("高清预览 / 更多分享…", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(vm.project.totalBeadCount == 0)

                        Button {
                            withAnimation(.snappy) {
                                vm.simulatorStage = .pegboard
                            }
                        } label: {
                            Label("返回钉板继续修改拼豆", systemImage: "arrow.left")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(4)
                }
            }
            .padding(16)
        }
    }

    private var temperatureLabel: String {
        if vm.ironTemperature < 0.45 {
            return "低温慢融 (约135°C)"
        } else if vm.ironTemperature < 0.78 {
            return "中温标准 (约165°C)"
        } else {
            return "高温速融 (约195°C)"
        }
    }

    private var temperatureColor: Color {
        if vm.ironTemperature < 0.45 { return .blue }
        if vm.ironTemperature < 0.78 { return .orange }
        return .red
    }

    private struct LayoutInfo {
        let cellSize: CGFloat
        let boardRect: CGRect
    }

    private func computeLayout(in container: CGSize) -> LayoutInfo {
        let cols = CGFloat(max(1, vm.project.cols))
        let rows = CGFloat(max(1, vm.project.rows))
        let margin: CGFloat = (horizontalSizeClass == .compact) ? 26 : 68
        let availW = max(100, container.width - margin * 2)
        let availH = max(100, container.height - margin * 2)
        let baseCell = min(availW / cols, availH / rows)
        let cell = max(6.0, baseCell * vm.ironZoomScale)
        let w = cell * cols
        let h = cell * rows
        let rect = CGRect(
            x: (container.width - w) * 0.5 + vm.ironPanOffset.width,
            y: (container.height - h) * 0.5 + vm.ironPanOffset.height,
            width: w,
            height: h
        )
        return LayoutInfo(cellSize: cell, boardRect: rect)
    }

    private func applyHeatAtScreenPoint(_ pt: CGPoint, layout: LayoutInfo, dt: Double) {
        guard layout.cellSize > 0 else { return }
        let gridCol = Double((pt.x - layout.boardRect.minX) / layout.cellSize)
        let gridRow = Double((pt.y - layout.boardRect.minY) / layout.cellSize)
        vm.applyIronHeat(gridCol: gridCol, gridRow: gridRow, deltaSeconds: dt)
    }

    private func drawVirtualIron(
        in context: inout GraphicsContext,
        at center: CGPoint,
        radiusPx: CGFloat,
        isHeating: Bool,
        temperature: Double
    ) {
        let glowRect = CGRect(
            x: center.x - radiusPx,
            y: center.y - radiusPx,
            width: radiusPx * 2,
            height: radiusPx * 2
        )
        let glowColor = Color(
            red: 1.0,
            green: max(0.22, 0.72 - temperature * 0.45),
            blue: 0.12
        )

        // 热辐射光晕
        context.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(
                Gradient(colors: [
                    glowColor.opacity(isHeating ? 0.46 : 0.22),
                    glowColor.opacity(isHeating ? 0.18 : 0.08),
                    Color.clear
                ]),
                center: center,
                startRadius: 2,
                endRadius: radiusPx
            )
        )

        // 熨斗盾形金属底板轮廓
        let w = radiusPx * 1.45
        let h = radiusPx * 1.75
        var shield = Path()
        let topTip = CGPoint(x: center.x, y: center.y - h * 0.56)
        let bl = CGPoint(x: center.x - w * 0.5, y: center.y + h * 0.44)
        let br = CGPoint(x: center.x + w * 0.5, y: center.y + h * 0.44)

        shield.move(to: topTip)
        shield.addQuadCurve(
            to: br,
            control: CGPoint(x: center.x + w * 0.62, y: center.y - h * 0.04)
        )
        shield.addQuadCurve(
            to: bl,
            control: CGPoint(x: center.x, y: center.y + h * 0.54)
        )
        shield.addQuadCurve(
            to: topTip,
            control: CGPoint(x: center.x - w * 0.62, y: center.y - h * 0.04)
        )
        shield.closeSubpath()

        context.fill(
            shield,
            with: .color(Color.white.opacity(isHeating ? 0.28 : 0.18))
        )
        context.stroke(
            shield,
            with: .color(isHeating ? glowColor : Color.white.opacity(0.75)),
            lineWidth: isHeating ? 2.6 : 1.8
        )
    }
}
