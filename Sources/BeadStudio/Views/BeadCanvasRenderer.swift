import SwiftUI

/// 高性能拼豆与钉板物理视觉渲染器（供画板、熨烫台及高清导出共用）
public enum BeadCanvasRenderer {
    public struct RenderOptions {
        public var showPegboardBase: Bool = true
        public var showMajorGridLines: Bool = true
        public var showColorCodes: Bool = false
        public var showRulers: Bool = true
        public var highlightedBeadId: String? = nil
        public var symmetryMode: SymmetryMode = .none
        public var previewCoords: Set<GridCoord> = []
        public var previewBead: BeadColor? = nil
        public var detachedMode: Bool = false
        public var attachKeychainRing: Bool = false
        /// 现实施工图纸扁平高对比模式（隐藏中心圆孔，放大清晰显示每格色号）
        public var flatBlueprintStyle: Bool = false
        /// 防看串行高亮行导轨 (0..<rows)
        public var guideRow: Int? = nil
        /// 现实已拼好打钩标记的坐标集合
        public var completedCoords: Set<GridCoord> = []
        /// 模拟画板下方垫着的拼豆底色矩阵（供玩家照着底色搨着拼）
        public var underlayCells: [[String?]]? = nil
        public var underlayImage: Image? = nil
        public var underlayMode: UnderlayDisplayMode = .hidden
        public var underlayOpacity: Double = 0.45
        public var showUnderlayCodes: Bool = false

        public init() {}
    }

    /// 在 SwiftUI `GraphicsContext` 中绘制完整的拼豆画板或熨烫成品
    public static func drawBoard(
        in context: inout GraphicsContext,
        project: BeadProject,
        boardRect: CGRect,
        cellSize: CGFloat,
        options: RenderOptions,
        palette: BeadPaletteLibrary = .shared
    ) {
        let cols = project.cols
        let rows = project.rows

        // 1. 绘制亚克力钉板底座、垫底搨拼图纸与立体小圆钉 (Pegs)
        if options.showPegboardBase && !options.detachedMode {
            let plateOuter = boardRect.insetBy(dx: -cellSize * 0.45, dy: -cellSize * 0.45)
            let platePath = Path(roundedRect: plateOuter, cornerRadius: max(8, cellSize * 0.55))

            let hasVisibleUnderlay: Bool = {
                switch options.underlayMode {
                case .hidden:
                    return false
                case .pixelColor:
                    return options.underlayCells != nil || options.underlayImage != nil
                case .originalImage:
                    return options.underlayImage != nil || options.underlayCells != nil
                }
            }()

            // 钉板白色桌面衬底与阴影
            var shadowCtx = context
            shadowCtx.addFilter(.shadow(color: .black.opacity(0.16), radius: 10, x: 0, y: 5))
            shadowCtx.fill(
                platePath,
                with: .color(hasVisibleUnderlay ? Color.white : Color(red: 0.94, green: 0.95, blue: 0.97))
            )

            // 1.1 若垫有底图，在透明亚克力钉板正下方绘制对准网格的底色或原图！
            if hasVisibleUnderlay {
                if (options.underlayMode == .originalImage || options.underlayCells == nil),
                   let uImg = options.underlayImage {
                    var imgCtx = context
                    imgCtx.opacity = options.underlayOpacity
                    imgCtx.draw(uImg, in: boardRect)
                } else if let uCells = options.underlayCells {
                    let hlId = options.highlightedBeadId
                    let maxR = min(rows, uCells.count)
                    for r in 0..<maxR {
                        let y = boardRect.minY + CGFloat(r) * cellSize
                        let maxC = min(cols, uCells[r].count)
                        for c in 0..<maxC {
                            guard let uid = uCells[r][c],
                                  let uBead = palette.color(byId: uid) else { continue }
                            let x = boardRect.minX + CGFloat(c) * cellSize
                            let cellRect = CGRect(x: x, y: y, width: cellSize, height: cellSize)
                            let pad = max(0.6, cellSize * 0.05)
                            let boxRect = cellRect.insetBy(dx: pad, dy: pad)
                            let underBox = Path(
                                roundedRect: boxRect,
                                cornerRadius: max(2, cellSize * 0.18)
                            )

                            let isMatch = (hlId == uid)
                            let isDimmedByHighlight = (hlId != nil && !isMatch)

                            var underCtx = context
                            if isMatch {
                                underCtx.opacity = min(1.0, max(0.88, options.underlayOpacity + 0.44))
                            } else if isDimmedByHighlight {
                                underCtx.opacity = max(0.06, options.underlayOpacity * 0.16)
                            } else {
                                underCtx.opacity = options.underlayOpacity
                            }
                            underCtx.fill(underBox, with: .color(uBead.color))

                            // 高亮同色号待铺位置时，加上醒目的双层指示边框，白豆/浅色豆也能一眼看清！
                            if isMatch && project.cells[r][c] == nil {
                                let ringWidth = max(1.6, cellSize * 0.11)
                                context.stroke(
                                    underBox,
                                    with: .color(Color.white.opacity(0.95)),
                                    lineWidth: ringWidth + 1.0
                                )
                                context.stroke(
                                    underBox,
                                    with: .color(uBead.prefersDarkText ? Color.orange : Color.yellow),
                                    lineWidth: ringWidth
                                )
                            }

                            // 如果该格还没有铺上真豆子，仅在用户手动开启了底图色号辅助时显示色号
                            if options.showUnderlayCodes && project.cells[r][c] == nil && cellSize >= 12 {
                                let fontSz = max(7.0, min(12.0, cellSize * 0.34))
                                let codeColor: Color = uBead.prefersDarkText
                                    ? Color.black.opacity(0.72)
                                    : Color.white.opacity(0.92)
                                let txt = Text(uBead.code)
                                    .font(.system(size: fontSz, weight: .bold, design: .rounded))
                                    .foregroundStyle(codeColor)
                                underCtx.draw(txt, at: CGPoint(x: cellRect.midX, y: cellRect.midY), anchor: .center)
                            }
                        }
                    }
                }

                // 叠加一层清透亚克力磨砂质感薄膜
                context.fill(platePath, with: .color(Color.white.opacity(0.12)))
            }

            // 亚克力微磨砂外边框
            context.stroke(
                platePath,
                with: .color(Color(red: 0.82, green: 0.85, blue: 0.89)),
                lineWidth: 1.5
            )

            // 绘制每个空钉位的立体凸起透明小圆钉 (Pegs)
            let pegDiameter = cellSize * 0.32
            for r in 0..<rows {
                let cy = boardRect.minY + (CGFloat(r) + 0.5) * cellSize
                for c in 0..<cols {
                    // 若已经铺上真豆子则无需重复画底层圆钉，提升性能且画面更干净
                    if project.cells[r][c] != nil { continue }
                    let cx = boardRect.minX + (CGFloat(c) + 0.5) * cellSize
                    let pegRect = CGRect(
                        x: cx - pegDiameter * 0.5,
                        y: cy - pegDiameter * 0.5,
                        width: pegDiameter,
                        height: pegDiameter
                    )
                    let pegCircle = Path(ellipseIn: pegRect)
                    if hasVisibleUnderlay {
                        // 有底色时，圆钉呈现高透水晶环质感，绝不挡住底色！
                        context.fill(pegCircle, with: .color(Color.white.opacity(0.28)))
                        context.stroke(
                            pegCircle,
                            with: .color(Color.black.opacity(0.18)),
                            lineWidth: max(0.6, cellSize * 0.035)
                        )
                    } else {
                        context.fill(pegCircle, with: .color(Color(red: 0.86, green: 0.88, blue: 0.91)))
                        context.stroke(
                            pegCircle,
                            with: .color(Color.white.opacity(0.9)),
                            lineWidth: max(0.6, cellSize * 0.04)
                        )
                    }
                }
            }
        }

        // 2. 若开启脱板挂件展示模式，在顶部最高一颗拼豆上方绘制金属钥匙扣挂环
        if options.detachedMode && options.attachKeychainRing {
            if let topCoord = findTopmostBead(in: project) {
                let ringCenterX = boardRect.minX + (CGFloat(topCoord.col) + 0.5) * cellSize
                let ringCenterY = boardRect.minY + CGFloat(topCoord.row) * cellSize - cellSize * 0.45
                let outerR = cellSize * 0.72
                let outerRect = CGRect(
                    x: ringCenterX - outerR,
                    y: ringCenterY - outerR,
                    width: outerR * 2,
                    height: outerR * 2
                )
                var ringPath = Path()
                ringPath.addEllipse(in: outerRect)
                context.stroke(
                    ringPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(red: 0.86, green: 0.88, blue: 0.92),
                            Color(red: 0.55, green: 0.58, blue: 0.65),
                            Color(red: 0.92, green: 0.94, blue: 0.97)
                        ]),
                        startPoint: CGPoint(x: outerRect.minX, y: outerRect.minY),
                        endPoint: CGPoint(x: outerRect.maxX, y: outerRect.maxY)
                    ),
                    lineWidth: max(2.5, cellSize * 0.2)
                )
            }
        }

        // 3. 绘制所有拼豆颗粒（支持 0%~100% 连续热熔变形与相邻融合）
        for r in 0..<rows {
            let cellTop = boardRect.minY + CGFloat(r) * cellSize
            for c in 0..<cols {
                guard let beadId = project.cells[r][c],
                      let bead = palette.color(byId: beadId) else {
                    continue
                }
                let cellLeft = boardRect.minX + CGFloat(c) * cellSize
                let cellRect = CGRect(x: cellLeft, y: cellTop, width: cellSize, height: cellSize)
                let fusion = CGFloat(project.fusionGrid[r][c])

                // 判断找豆定位模式是否调暗非目标色号
                let isDimmed: Bool = {
                    guard let target = options.highlightedBeadId else { return false }
                    return target != beadId
                }()

                let hasTop = (r > 0) && (project.cells[r - 1][c] != nil)
                let hasBottom = (r < rows - 1) && (project.cells[r + 1][c] != nil)
                let hasLeft = (c > 0) && (project.cells[r][c - 1] != nil)
                let hasRight = (c < cols - 1) && (project.cells[r][c + 1] != nil)

                let isCompleted = options.completedCoords.contains(GridCoord(row: r, col: c))

                if options.flatBlueprintStyle {
                    drawBlueprintCell(
                        in: &context,
                        bead: bead,
                        cellRect: cellRect,
                        dimmed: isDimmed,
                        isCompleted: isCompleted,
                        showCode: options.showColorCodes || (options.highlightedBeadId == beadId)
                    )
                } else {
                    drawSingleBead(
                        in: &context,
                        bead: bead,
                        cellRect: cellRect,
                        fusion: fusion,
                        neighbors: (hasTop, hasRight, hasBottom, hasLeft),
                        dimmed: isDimmed,
                        showCode: options.showColorCodes
                    )
                }
            }
        }

        // 4. 绘制直线 / 矩形工具的半透明实时预览豆
        if let previewBead = options.previewBead, !options.previewCoords.isEmpty {
            for coord in options.previewCoords where project.isValid(row: coord.row, col: coord.col) {
                let cellRect = CGRect(
                    x: boardRect.minX + CGFloat(coord.col) * cellSize,
                    y: boardRect.minY + CGFloat(coord.row) * cellSize,
                    width: cellSize,
                    height: cellSize
                )
                var previewCtx = context
                previewCtx.opacity = 0.68
                drawSingleBead(
                    in: &previewCtx,
                    bead: previewBead,
                    cellRect: cellRect,
                    fusion: 0.0,
                    neighbors: (false, false, false, false),
                    dimmed: false,
                    showCode: false
                )
            }
        }

        // 5. 辅助网格分割线（每 5 格细线、每 10 格与 29 格大板拼接线）及对称轴提示线
        if options.showMajorGridLines && !options.detachedMode {
            drawGridOverlays(
                in: &context,
                boardRect: boardRect,
                cols: cols,
                rows: rows,
                cellSize: cellSize,
                symmetry: options.symmetryMode,
                showRulers: options.showRulers,
                alwaysShowFineGrid: options.flatBlueprintStyle
            )
        }

        // 6. 防看串行：高亮当前锁定行导轨并柔和遮罩上下非锁定行
        if let gRow = options.guideRow, gRow >= 0 && gRow < rows {
            let rowY = boardRect.minY + CGFloat(gRow) * cellSize
            if gRow > 0 {
                let topDim = CGRect(
                    x: boardRect.minX,
                    y: boardRect.minY,
                    width: boardRect.width,
                    height: CGFloat(gRow) * cellSize
                )
                context.fill(Path(topDim), with: .color(Color.black.opacity(0.28)))
            }
            if gRow < rows - 1 {
                let bottomY = rowY + cellSize
                let bottomDim = CGRect(
                    x: boardRect.minX,
                    y: bottomY,
                    width: boardRect.width,
                    height: boardRect.maxY - bottomY
                )
                context.fill(Path(bottomDim), with: .color(Color.black.opacity(0.28)))
            }

            let highlightBar = CGRect(
                x: boardRect.minX - 4,
                y: rowY - 1.5,
                width: boardRect.width + 8,
                height: cellSize + 3
            )
            context.stroke(
                Path(roundedRect: highlightBar, cornerRadius: 4),
                with: .color(Color.orange),
                lineWidth: 2.8
            )
        }
    }

    /// 现实看图跟拼专用：高对比扁平带色号方格绘制（无中心圆孔干扰，带现实已拼完打钩状态）
    public static func drawBlueprintCell(
        in context: inout GraphicsContext,
        bead: BeadColor,
        cellRect: CGRect,
        dimmed: Bool,
        isCompleted: Bool,
        showCode: Bool
    ) {
        let size = cellRect.width
        var drawCtx = context
        if dimmed {
            drawCtx.opacity = 0.16
        } else if isCompleted {
            drawCtx.opacity = 0.36
        }

        let inset = max(0.8, size * 0.045)
        let boxRect = cellRect.insetBy(dx: inset, dy: inset)
        let boxPath = Path(roundedRect: boxRect, cornerRadius: max(2, size * 0.16))

        drawCtx.fill(boxPath, with: .color(bead.color))
        drawCtx.stroke(
            boxPath,
            with: .color(bead.prefersDarkText ? Color.black.opacity(0.18) : Color.white.opacity(0.22)),
            lineWidth: 0.8
        )

        let textColor: Color = bead.prefersDarkText
            ? Color.black.opacity(0.88)
            : Color.white.opacity(0.96)

        if isCompleted {
            let checkFont = max(8.0, min(16.0, size * 0.48))
            let check = Text("✓")
                .font(.system(size: checkFont, weight: .black, design: .rounded))
                .foregroundStyle(textColor)
            drawCtx.draw(check, at: CGPoint(x: cellRect.midX, y: cellRect.midY), anchor: .center)
        } else if showCode && size >= 10.5 {
            let fontSize = max(7.0, min(14.5, size * 0.39))
            let text = Text(bead.code)
                .font(.system(size: fontSize, weight: .heavy, design: .rounded))
                .foregroundStyle(textColor)
            drawCtx.draw(text, at: CGPoint(x: cellRect.midX, y: cellRect.midY), anchor: .center)
        }
    }

    /// 绘制单颗拼豆：支持从立体空心圆筒珠 (fusion=0) 到软化方形微孔珠 (fusion=0.5) 再到无缝融合块 (fusion=1.0)
    public static func drawSingleBead(
        in context: inout GraphicsContext,
        bead: BeadColor,
        cellRect: CGRect,
        fusion: CGFloat,
        neighbors: (top: Bool, right: Bool, bottom: Bool, left: Bool),
        dimmed: Bool,
        showCode: Bool
    ) {
        let size = cellRect.width
        var drawCtx = context
        if dimmed {
            drawCtx.opacity = 0.20
        }

        // 珠体尺寸随熨烫受热向外膨胀填满缝隙
        let scale: CGFloat = 0.88 + 0.135 * fusion
        let beadSize = size * scale
        let inset = (size - beadSize) * 0.5
        let bodyRect = cellRect.insetBy(dx: inset, dy: inset)

        // 计算四个角的独立圆角：若相邻方向有豆且受热融合，接触角趋向直角粘连；外边缘保留圆润塑料张力角
        let circleRadius = beadSize * 0.5
        let outerFusedRadius = beadSize * 0.18
        let innerFusedRadius: CGFloat = 0.5

        let tlTarget = (neighbors.top || neighbors.left) ? innerFusedRadius : outerFusedRadius
        let trTarget = (neighbors.top || neighbors.right) ? innerFusedRadius : outerFusedRadius
        let blTarget = (neighbors.bottom || neighbors.left) ? innerFusedRadius : outerFusedRadius
        let brTarget = (neighbors.bottom || neighbors.right) ? innerFusedRadius : outerFusedRadius

        let rTL = circleRadius * (1.0 - fusion) + tlTarget * fusion
        let rTR = circleRadius * (1.0 - fusion) + trTarget * fusion
        let rBL = circleRadius * (1.0 - fusion) + blTarget * fusion
        let rBR = circleRadius * (1.0 - fusion) + brTarget * fusion

        let bodyPath = Path(
            roundedRect: bodyRect,
            cornerRadii: RectangleCornerRadii(
                topLeading: max(0, rTL),
                bottomLeading: max(0, rBL),
                bottomTrailing: max(0, rBR),
                topTrailing: max(0, rTR)
            )
        )

        // 未完全融合时带微弱立体颗粒阴影
        if fusion < 0.75 && size >= 10 {
            let shadowOffset = size * 0.04 * (1.0 - fusion)
            let shadowRect = bodyRect.offsetBy(dx: shadowOffset, dy: shadowOffset * 1.4)
            let shadowPath = Path(roundedRect: shadowRect, cornerRadius: max(2, rTL))
            drawCtx.fill(shadowPath, with: .color(.black.opacity(0.14 * Double(1.0 - fusion))))
        }

        // 填充拼豆主体颜色
        drawCtx.fill(bodyPath, with: .color(bead.color))

        // 立体塑胶环形斜面高光（随着熨烫压平逐渐过渡为柔和的平面烘焙光泽）
        if size >= 9 {
            let highlightOpacity = Double(0.55 * (1.0 - fusion * 0.65))
            let innerRim = bodyRect.insetBy(dx: size * 0.08, dy: size * 0.08)
            if innerRim.width > 2 {
                let rimPath = Path(
                    roundedRect: innerRim,
                    cornerRadius: max(1.5, innerRim.width * 0.5 * (1.0 - fusion * 0.75))
                )
                drawCtx.stroke(
                    rimPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color.white.opacity(highlightOpacity),
                            bead.shadowColor.opacity(highlightOpacity * 0.55)
                        ]),
                        startPoint: CGPoint(x: innerRim.minX, y: innerRim.minY),
                        endPoint: CGPoint(x: innerRim.maxX, y: innerRim.maxY)
                    ),
                    lineWidth: max(0.8, size * 0.07)
                )
            }
        }

        // 中心圆孔：随熨烫程度从 0.40 线性收缩，到 fusion >= 0.94 完全闭合无孔
        let holeRatio = max(0.0, 0.40 * (1.0 - pow(fusion, 1.15) * 1.06))
        if holeRatio > 0.025 {
            let holeDiameter = size * holeRatio
            let holeRect = CGRect(
                x: cellRect.midX - holeDiameter * 0.5,
                y: cellRect.midY - holeDiameter * 0.5,
                width: holeDiameter,
                height: holeDiameter
            )
            let holePath = Path(ellipseIn: holeRect)

            // 孔洞内壁暗部
            drawCtx.fill(
                holePath,
                with: .color(Color(red: 0.87, green: 0.89, blue: 0.92).opacity(0.92))
            )
            drawCtx.stroke(
                holePath,
                with: .color(bead.shadowColor.opacity(0.82)),
                lineWidth: max(0.8, size * 0.055)
            )
        }

        // 叠加品牌色号文字（如 "F5", "H2"）
        if showCode && size >= 15 {
            let fontSize = max(7.5, min(13.0, size * 0.34))
            let textColor: Color = bead.prefersDarkText
                ? Color.black.opacity(0.86)
                : Color.white.opacity(0.95)
            let text = Text(bead.code)
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .foregroundStyle(textColor)

            // 若有明显中心孔，放个微半透明胶囊底衬保证文字清晰易读
            if holeRatio > 0.12 {
                let pillW = min(size * 0.82, CGFloat(bead.code.count) * fontSize * 0.68 + 4)
                let pillH = fontSize * 1.18
                let pillRect = CGRect(
                    x: cellRect.midX - pillW * 0.5,
                    y: cellRect.midY - pillH * 0.5,
                    width: pillW,
                    height: pillH
                )
                drawCtx.fill(
                    Path(roundedRect: pillRect, cornerRadius: pillH * 0.35),
                    with: .color(bead.color.opacity(0.88))
                )
            }
            drawCtx.draw(text, at: CGPoint(x: cellRect.midX, y: cellRect.midY), anchor: .center)
        }
    }

    private static func drawGridOverlays(
        in context: inout GraphicsContext,
        boardRect: CGRect,
        cols: Int,
        rows: Int,
        cellSize: CGFloat,
        symmetry: SymmetryMode,
        showRulers: Bool,
        alwaysShowFineGrid: Bool = false
    ) {
        // 每格微弱细线
        if alwaysShowFineGrid || cellSize >= 18 {
            var fineGrid = Path()
            for c in 0...cols {
                let x = boardRect.minX + CGFloat(c) * cellSize
                fineGrid.move(to: CGPoint(x: x, y: boardRect.minY))
                fineGrid.addLine(to: CGPoint(x: x, y: boardRect.maxY))
            }
            for r in 0...rows {
                let y = boardRect.minY + CGFloat(r) * cellSize
                fineGrid.move(to: CGPoint(x: boardRect.minX, y: y))
                fineGrid.addLine(to: CGPoint(x: boardRect.maxX, y: y))
            }
            context.stroke(fineGrid, with: .color(.black.opacity(alwaysShowFineGrid ? 0.09 : 0.055)), lineWidth: 0.5)
        }

        // 每 29 格标准大钉板物理拼接分界线（大尺寸图纸拼板对位神器）
        if cols > 29 {
            for c in stride(from: 29, to: cols, by: 29) {
                let x = boardRect.minX + CGFloat(c) * cellSize
                var plateLine = Path()
                plateLine.move(to: CGPoint(x: x, y: boardRect.minY))
                plateLine.addLine(to: CGPoint(x: x, y: boardRect.maxY))
                context.stroke(
                    plateLine,
                    with: .color(Color.red.opacity(0.65)),
                    style: StrokeStyle(lineWidth: 1.8, dash: [5, 3])
                )
            }
        }
        if rows > 29 {
            for r in stride(from: 29, to: rows, by: 29) {
                let y = boardRect.minY + CGFloat(r) * cellSize
                var plateLine = Path()
                plateLine.move(to: CGPoint(x: boardRect.minX, y: y))
                plateLine.addLine(to: CGPoint(x: boardRect.maxX, y: y))
                context.stroke(
                    plateLine,
                    with: .color(Color.red.opacity(0.65)),
                    style: StrokeStyle(lineWidth: 1.8, dash: [5, 3])
                )
            }
        }

        // 每 5 格 / 10 格辅助定位线
        for c in 0...cols where c % 5 == 0 {
            let x = boardRect.minX + CGFloat(c) * cellSize
            var line = Path()
            line.move(to: CGPoint(x: x, y: boardRect.minY))
            line.addLine(to: CGPoint(x: x, y: boardRect.maxY))
            let isTen = (c % 10 == 0) || (c == cols)
            context.stroke(
                line,
                with: .color(isTen ? Color.blue.opacity(0.32) : Color.black.opacity(0.14)),
                lineWidth: isTen ? 1.3 : 0.8
            )
        }

        for r in 0...rows where r % 5 == 0 {
            let y = boardRect.minY + CGFloat(r) * cellSize
            var line = Path()
            line.move(to: CGPoint(x: boardRect.minX, y: y))
            line.addLine(to: CGPoint(x: boardRect.maxX, y: y))
            let isTen = (r % 10 == 0) || (r == rows)
            context.stroke(
                line,
                with: .color(isTen ? Color.blue.opacity(0.32) : Color.black.opacity(0.14)),
                lineWidth: isTen ? 1.3 : 0.8
            )
        }

        // 对称镜像中心参考虚线
        if symmetry != .none {
            let dashStyle = StrokeStyle(lineWidth: 1.6, dash: [6, 4])
            if symmetry == .horizontal || symmetry == .quad {
                var vAxis = Path()
                vAxis.move(to: CGPoint(x: boardRect.midX, y: boardRect.minY - 6))
                vAxis.addLine(to: CGPoint(x: boardRect.midX, y: boardRect.maxY + 6))
                context.stroke(vAxis, with: .color(.pink.opacity(0.75)), style: dashStyle)
            }
            if symmetry == .vertical || symmetry == .quad {
                var hAxis = Path()
                hAxis.move(to: CGPoint(x: boardRect.minX - 6, y: boardRect.midY))
                hAxis.addLine(to: CGPoint(x: boardRect.maxX + 6, y: boardRect.midY))
                context.stroke(hAxis, with: .color(.pink.opacity(0.75)), style: dashStyle)
            }
        }

        // 顶部与左侧行列数字标尺
        if showRulers && cellSize >= 13 {
            let rulerFontSize = max(8.0, min(11.0, cellSize * 0.36))
            let step = (cellSize < 17) ? 5 : 1
            for c in 0..<cols {
                let num = c + 1
                if step > 1 && num != 1 && num % step != 0 { continue }
                let x = boardRect.minX + (CGFloat(c) + 0.5) * cellSize
                let y = boardRect.minY - cellSize * 0.68
                let txt = Text("\(num)")
                    .font(.system(size: rulerFontSize, weight: num % 5 == 0 ? .bold : .regular, design: .monospaced))
                    .foregroundStyle(num % 5 == 0 ? Color.primary.opacity(0.8) : Color.secondary.opacity(0.7))
                context.draw(txt, at: CGPoint(x: x, y: y), anchor: .center)
            }
            for r in 0..<rows {
                let num = r + 1
                if step > 1 && num != 1 && num % step != 0 { continue }
                let x = boardRect.minX - cellSize * 0.72
                let y = boardRect.minY + (CGFloat(r) + 0.5) * cellSize
                let txt = Text("\(num)")
                    .font(.system(size: rulerFontSize, weight: num % 5 == 0 ? .bold : .regular, design: .monospaced))
                    .foregroundStyle(num % 5 == 0 ? Color.primary.opacity(0.8) : Color.secondary.opacity(0.7))
                context.draw(txt, at: CGPoint(x: x, y: y), anchor: .center)
            }
        }
    }

    private static func findTopmostBead(in project: BeadProject) -> GridCoord? {
        for r in 0..<project.rows {
            // 优先选该行靠近水平居中的那颗豆挂钥匙扣
            let mid = project.cols / 2
            var bestCol: Int? = nil
            var bestDist = Int.max
            for c in 0..<project.cols where project.cells[r][c] != nil {
                let d = abs(c - mid)
                if d < bestDist {
                    bestDist = d
                    bestCol = c
                }
            }
            if let col = bestCol {
                return GridCoord(row: r, col: col)
            }
        }
        return nil
    }
}
