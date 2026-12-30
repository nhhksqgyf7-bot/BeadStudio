import SwiftUI
import CoreGraphics
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#else
import UIKit
import Photos
#endif

/// 导出图片载体（遵循 `Identifiable`，配合 `.sheet(item:)` 实现 100% 原子级稳定弹窗，彻底杜绝 `.fileExporter` 状态不同步或卡死）
public struct ExportedImagePayload: Identifiable {
    public let id = UUID()
    public let title: String
    public let filename: String
    public let pngData: Data
    public let platformImage: PlatformImage
    public let pixelWidth: Int
    public let pixelHeight: Int
}

/// `.beadproj` JSON 工程文件包装器
public struct BeadProjectDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.json] }

    public var project: BeadProject

    public init(project: BeadProject) {
        self.project = project
    }

    public init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.project = try JSONDecoder().decode(BeadProject.self, from: data)
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(project)
        return FileWrapper(regularFileWithContents: data)
    }
}

/// 纯 CoreGraphics 确定性离屏高清图纸与成品海报渲染引擎（零 Metal 纹理溢出、零布局测量失败）
public enum BlueprintExporter {
    public static func physicalSizeDescription(cols: Int, rows: Int) -> (standard5mm: String, mini26mm: String) {
        let w5 = Double(cols) * 0.5
        let h5 = Double(rows) * 0.5
        let w26 = Double(cols) * 0.26
        let h26 = Double(rows) * 0.26
        return (
            String(format: "%.1f × %.1f cm", w5, h5),
            String(format: "%.1f × %.1f cm", w26, h26)
        )
    }

    // MARK: - 1. 渲染高清带色号施工图纸 (PNG)
    public static func renderBlueprintPayload(
        project: BeadProject,
        usageItems: [BeadUsageItem],
        palette: BeadPaletteLibrary = .shared
    ) -> ExportedImagePayload? {
        let cols = max(1, project.cols)
        let rows = max(1, project.rows)

        // 根据格子数量自动选择清晰且不爆内存的单格逻辑像素尺寸
        let cellPt: CGFloat = cols > 50 ? 22 : (cols > 34 ? 26 : 30)
        let rulerMargin: CGFloat = 34
        let outerPad: CGFloat = 32

        let boardW = CGFloat(cols) * cellPt
        let boardH = CGFloat(rows) * cellPt
        let boardBoxW = boardW + rulerMargin * 2
        let boardBoxH = boardH + rulerMargin * 2

        let posterW = max(720, boardBoxW + outerPad * 2)
        let headerH: CGFloat = 96

        let legendCols = max(3, min(5, Int(floor((posterW - outerPad * 2 + 10) / 165))))
        let legendRows = usageItems.isEmpty ? 0 : Int(ceil(Double(usageItems.count) / Double(legendCols)))
        let legendRowH: CGFloat = 42
        let legendSectionH: CGFloat = usageItems.isEmpty ? 0 : (38 + CGFloat(legendRows) * (legendRowH + 8))

        let posterH = outerPad + headerH + 16 + boardBoxH + (legendSectionH > 0 ? (24 + legendSectionH) : 0) + outerPad

        // 动态限制最大像素边长 <= 3600px，兼顾超清印刷细节与真机极速生成
        let maxSide = max(posterW, posterH)
        let renderScale: CGFloat = min(2.0, max(1.25, 3400.0 / maxSide))

        let logicalSize = CGSize(width: ceil(posterW), height: ceil(posterH))
        let safeTitle = sanitizeFilename(project.title)

        return renderOffscreen(
            logicalSize: logicalSize,
            scale: renderScale,
            title: "\(project.title) · 施工图纸",
            filename: "\(safeTitle)-带色号施工图.png"
        ) { cg in
            // 1) 纯白背景
            cg.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            cg.fill(CGRect(origin: .zero, size: logicalSize))

            let phys = physicalSizeDescription(cols: cols, rows: rows)
            let boardsX = max(1, Int(ceil(Double(cols) / 29.0)))
            let boardsY = max(1, Int(ceil(Double(rows) / 29.0)))

            // 2) 顶部标题信息头
            drawText(
                project.title,
                at: CGPoint(x: outerPad, y: outerPad),
                fontSize: 26,
                weight: .heavy,
                color: PlatformColorHelper.rgba(0.11, 0.13, 0.18, 1.0)
            )
            drawText(
                "\(project.brand.displayName) · 网格规格 \(cols) × \(rows) · 共 \(project.totalBeadCount) 颗拼豆 (\(usageItems.count) 种色号)",
                at: CGPoint(x: outerPad, y: outerPad + 36),
                fontSize: 13,
                weight: .semibold,
                color: PlatformColorHelper.rgba(0.32, 0.36, 0.44, 1.0)
            )
            drawText(
                "实物尺寸：5mm标准豆约 \(phys.standard5mm)  |  2.6mm小豆约 \(phys.mini26mm)  |  需 \(boardsX)×\(boardsY) 共 \(boardsX * boardsY) 块标准大板(29×29)",
                at: CGPoint(x: outerPad, y: outerPad + 58),
                fontSize: 11.5,
                weight: .regular,
                color: PlatformColorHelper.rgba(0.45, 0.49, 0.56, 1.0)
            )

            drawText(
                "豆豆工坊 BeadStudio",
                at: CGPoint(x: posterW - outerPad, y: outerPad + 4),
                fontSize: 13,
                weight: .bold,
                color: PlatformColorHelper.rgba(0.16, 0.45, 0.90, 1.0),
                alignment: .right
            )
            drawText(
                "高清拼豆施工图纸",
                at: CGPoint(x: posterW - outerPad, y: outerPad + 24),
                fontSize: 11,
                weight: .medium,
                color: PlatformColorHelper.rgba(0.55, 0.58, 0.64, 1.0),
                alignment: .right
            )

            // 3) 中央网格底框
            let boxTop = outerPad + headerH + 10
            let boxRect = CGRect(x: outerPad, y: boxTop, width: posterW - outerPad * 2, height: boardBoxH)
            fillRoundedRect(in: cg, rect: boxRect, radius: 16, r: 0.96, g: 0.97, b: 0.99, a: 1.0)

            let gridOriginX = boxRect.midX - boardW * 0.5
            let gridOriginY = boxRect.midY - boardH * 0.5
            let gridRect = CGRect(x: gridOriginX, y: gridOriginY, width: boardW, height: boardH)

            // 白色钉板衬底
            fillRoundedRect(
                in: cg,
                rect: gridRect.insetBy(dx: -6, dy: -6),
                radius: 8,
                r: 1.0, g: 1.0, b: 1.0, a: 1.0
            )
            strokeRoundedRect(
                in: cg,
                rect: gridRect.insetBy(dx: -6, dy: -6),
                radius: 8,
                lineWidth: 1.2,
                r: 0.82, g: 0.85, b: 0.90, a: 1.0
            )

            // 4) 绘制每一格（1:1 复刻 App 内 100% 熨烫无缝温润高光环质感 + 高对比色号）
            let codeFontSz = max(7.5, min(12.5, cellPt * 0.36))
            for r in 0..<rows {
                let cy = gridOriginY + CGFloat(r) * cellPt
                for c in 0..<cols {
                    let cx = gridOriginX + CGFloat(c) * cellPt
                    let cellRect = CGRect(x: cx, y: cy, width: cellPt, height: cellPt)

                    if let bid = project.cells[r][c],
                       let bead = palette.color(byId: bid) {
                        let neighbors = neighborFlags(in: project, row: r, col: c)
                        drawAppStyleFusedBeadCell(
                            in: cg,
                            bead: bead,
                            cellRect: cellRect,
                            neighbors: neighbors
                        )

                        let txtColor = bead.prefersDarkText
                            ? PlatformColorHelper.rgba(0.06, 0.07, 0.10, 0.94)
                            : PlatformColorHelper.rgba(1.0, 1.0, 1.0, 0.98)
                        drawTextCentered(
                            bead.code,
                            in: cellRect,
                            fontSize: codeFontSz,
                            weight: .heavy,
                            color: txtColor
                        )
                    } else {
                        // 空钉位淡灰小圆点
                        let pegD = cellPt * 0.22
                        let pegRect = CGRect(
                            x: cellRect.midX - pegD * 0.5,
                            y: cellRect.midY - pegD * 0.5,
                            width: pegD,
                            height: pegD
                        )
                        cg.setFillColor(CGColor(red: 0.85, green: 0.88, blue: 0.92, alpha: 1.0))
                        cg.fillEllipse(in: pegRect)
                    }
                }
            }

            // 5) 细网格线、5/10格定位线、29格分板红虚线与四周坐标数字尺
            cg.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.08))
            cg.setLineWidth(0.5)
            for c in 0...cols {
                let x = gridOriginX + CGFloat(c) * cellPt
                cg.move(to: CGPoint(x: x, y: gridOriginY))
                cg.addLine(to: CGPoint(x: x, y: gridRect.maxY))
            }
            for r in 0...rows {
                let y = gridOriginY + CGFloat(r) * cellPt
                cg.move(to: CGPoint(x: gridOriginX, y: y))
                cg.addLine(to: CGPoint(x: gridRect.maxX, y: y))
            }
            cg.strokePath()

            for c in 0...cols where c % 5 == 0 {
                let x = gridOriginX + CGFloat(c) * cellPt
                let isTen = (c % 10 == 0) || (c == cols)
                cg.setStrokeColor(
                    isTen
                    ? CGColor(red: 0.14, green: 0.44, blue: 0.88, alpha: 0.45)
                    : CGColor(red: 0, green: 0, blue: 0, alpha: 0.20)
                )
                cg.setLineWidth(isTen ? 1.4 : 0.9)
                cg.move(to: CGPoint(x: x, y: gridOriginY))
                cg.addLine(to: CGPoint(x: x, y: gridRect.maxY))
                cg.strokePath()
            }
            for r in 0...rows where r % 5 == 0 {
                let y = gridOriginY + CGFloat(r) * cellPt
                let isTen = (r % 10 == 0) || (r == rows)
                cg.setStrokeColor(
                    isTen
                    ? CGColor(red: 0.14, green: 0.44, blue: 0.88, alpha: 0.45)
                    : CGColor(red: 0, green: 0, blue: 0, alpha: 0.20)
                )
                cg.setLineWidth(isTen ? 1.4 : 0.9)
                cg.move(to: CGPoint(x: gridOriginX, y: y))
                cg.addLine(to: CGPoint(x: gridRect.maxX, y: y))
                cg.strokePath()
            }

            // 29格标准板拼接红色虚线
            if cols > 29 || rows > 29 {
                cg.saveGState()
                cg.setStrokeColor(CGColor(red: 0.88, green: 0.22, blue: 0.22, alpha: 0.72))
                cg.setLineWidth(1.8)
                cg.setLineDash(phase: 0, lengths: [5, 3])
                if cols > 29 {
                    for c in stride(from: 29, to: cols, by: 29) {
                        let x = gridOriginX + CGFloat(c) * cellPt
                        cg.move(to: CGPoint(x: x, y: gridOriginY))
                        cg.addLine(to: CGPoint(x: x, y: gridRect.maxY))
                    }
                }
                if rows > 29 {
                    for r in stride(from: 29, to: rows, by: 29) {
                        let y = gridOriginY + CGFloat(r) * cellPt
                        cg.move(to: CGPoint(x: gridOriginX, y: y))
                        cg.addLine(to: CGPoint(x: gridRect.maxX, y: y))
                    }
                }
                cg.strokePath()
                cg.restoreGState()
            }

            // 四周行列标尺数字
            let rulerFont = max(8.0, min(10.5, cellPt * 0.35))
            for c in 0..<cols {
                let num = c + 1
                let isMajor = (num % 5 == 0) || (num == 1)
                let colCenter = gridOriginX + (CGFloat(c) + 0.5) * cellPt
                let topRulerRect = CGRect(x: colCenter - cellPt * 0.5, y: gridOriginY - 22, width: cellPt, height: 14)
                let botRulerRect = CGRect(x: colCenter - cellPt * 0.5, y: gridRect.maxY + 8, width: cellPt, height: 14)
                let rColor = isMajor
                    ? PlatformColorHelper.rgba(0.15, 0.18, 0.24, 0.9)
                    : PlatformColorHelper.rgba(0.48, 0.52, 0.58, 0.8)
                drawTextCentered("\(num)", in: topRulerRect, fontSize: rulerFont, weight: isMajor ? .bold : .regular, color: rColor)
                drawTextCentered("\(num)", in: botRulerRect, fontSize: rulerFont, weight: isMajor ? .bold : .regular, color: rColor)
            }
            for r in 0..<rows {
                let num = r + 1
                let isMajor = (num % 5 == 0) || (num == 1)
                let rowCenter = gridOriginY + (CGFloat(r) + 0.5) * cellPt
                let leftRect = CGRect(x: gridOriginX - 28, y: rowCenter - 7, width: 22, height: 14)
                let rightRect = CGRect(x: gridRect.maxX + 6, y: rowCenter - 7, width: 22, height: 14)
                let rColor = isMajor
                    ? PlatformColorHelper.rgba(0.15, 0.18, 0.24, 0.9)
                    : PlatformColorHelper.rgba(0.48, 0.52, 0.58, 0.8)
                drawTextCentered("\(num)", in: leftRect, fontSize: rulerFont, weight: isMajor ? .bold : .regular, color: rColor)
                drawTextCentered("\(num)", in: rightRect, fontSize: rulerFont, weight: isMajor ? .bold : .regular, color: rColor)
            }

            // 6) 底部色号备料汇总表
            if !usageItems.isEmpty {
                let legendTop = boxRect.maxY + 22
                drawText(
                    "色号备料汇总清单（共 \(usageItems.count) 种色号 · 合计 \(project.totalBeadCount) 颗）",
                    at: CGPoint(x: outerPad, y: legendTop),
                    fontSize: 15,
                    weight: .bold,
                    color: PlatformColorHelper.rgba(0.14, 0.16, 0.22, 1.0)
                )

                let gap: CGFloat = 10
                let itemW = (posterW - outerPad * 2 - CGFloat(legendCols - 1) * gap) / CGFloat(legendCols)
                let cardsStartY = legendTop + 28

                for (idx, item) in usageItems.enumerated() {
                    let lr = idx / legendCols
                    let lc = idx % legendCols
                    let ix = outerPad + CGFloat(lc) * (itemW + gap)
                    let iy = cardsStartY + CGFloat(lr) * (legendRowH + 8)
                    let cardRect = CGRect(x: ix, y: iy, width: itemW, height: legendRowH)

                    fillRoundedRect(in: cg, rect: cardRect, radius: 9, r: 0.95, g: 0.96, b: 0.98, a: 1.0)

                    // 色珠圆块
                    let dotD: CGFloat = 22
                    let dotRect = CGRect(x: ix + 10, y: cardRect.midY - dotD * 0.5, width: dotD, height: dotD)
                    cg.setFillColor(
                        CGColor(
                            red: CGFloat(item.bead.r) / 255.0,
                            green: CGFloat(item.bead.g) / 255.0,
                            blue: CGFloat(item.bead.b) / 255.0,
                            alpha: 1.0
                        )
                    )
                    cg.fillEllipse(in: dotRect)
                    cg.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.18))
                    cg.setLineWidth(1.0)
                    cg.strokeEllipse(in: dotRect)

                    drawText(
                        "\(item.bead.code) \(item.bead.name)",
                        at: CGPoint(x: ix + 40, y: iy + 7),
                        fontSize: 12,
                        weight: .bold,
                        color: PlatformColorHelper.rgba(0.12, 0.14, 0.18, 1.0)
                    )
                    drawText(
                        "\(item.count) 颗",
                        at: CGPoint(x: ix + 40, y: iy + 23),
                        fontSize: 11,
                        weight: .semibold,
                        color: PlatformColorHelper.rgba(0.18, 0.44, 0.86, 1.0)
                    )
                }
            }
        }
    }

    // MARK: - 2. 渲染仿真熨烫成品挂件分享海报 (PNG)
    public static func renderFinishedShowcasePayload(
        project: BeadProject,
        attachKeychain: Bool = true,
        palette: BeadPaletteLibrary = .shared
    ) -> ExportedImagePayload? {
        let cols = max(1, project.cols)
        let rows = max(1, project.rows)
        let cellPt: CGFloat = cols > 45 ? 20 : 28
        let boardW = CGFloat(cols) * cellPt
        let boardH = CGFloat(rows) * cellPt

        let cardW = max(540, boardW + 140)
        let cardH = boardH + 200
        let maxSide = max(cardW, cardH)
        let renderScale: CGFloat = min(2.0, max(1.3, 3000.0 / maxSide))
        let logicalSize = CGSize(width: ceil(cardW), height: ceil(cardH))
        let safeTitle = sanitizeFilename(project.title)

        return renderOffscreen(
            logicalSize: logicalSize,
            scale: renderScale,
            title: "\(project.title) · 熨烫成品图",
            filename: "\(safeTitle)-熨烫成品图.png"
        ) { cg in
            // 暖调手作木桌渐变卡片背景
            let cs = CGColorSpaceCreateDeviceRGB()
            let bgColors = [
                CGColor(red: 0.97, green: 0.94, blue: 0.89, alpha: 1.0),
                CGColor(red: 0.91, green: 0.86, blue: 0.78, alpha: 1.0)
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0]) {
                cg.drawLinearGradient(
                    grad,
                    start: .zero,
                    end: CGPoint(x: logicalSize.width, y: logicalSize.height),
                    options: []
                )
            }

            let originX = (cardW - boardW) * 0.5
            let originY: CGFloat = 68

            // 立体金属光泽钥匙扣圆环
            if attachKeychain {
                outerLoop: for r in 0..<rows {
                    let mid = cols / 2
                    var bestCol: Int? = nil
                    var bestDist = Int.max
                    for c in 0..<cols where project.cells[r][c] != nil {
                        let d = abs(c - mid)
                        if d < bestDist { bestDist = d; bestCol = c }
                    }
                    if let col = bestCol {
                        let ringX = originX + (CGFloat(col) + 0.5) * cellPt
                        let ringY = originY + CGFloat(r) * cellPt - cellPt * 0.42
                        let rad = cellPt * 0.70
                        let ringRect = CGRect(x: ringX - rad, y: ringY - rad, width: rad * 2, height: rad * 2)
                        let lineW = max(3.2, cellPt * 0.22)
                        cg.saveGState()
                        let shadowOffsetH: CGFloat = {
                            #if os(macOS)
                            return -5
                            #else
                            return 5
                            #endif
                        }()
                        cg.setShadow(offset: CGSize(width: 0, height: shadowOffsetH), blur: 7, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
                        cg.setStrokeColor(CGColor(red: 0.58, green: 0.62, blue: 0.69, alpha: 1.0))
                        cg.setLineWidth(lineW)
                        cg.strokeEllipse(in: ringRect)
                        cg.restoreGState()

                        // 金属环顶部银白高光圈
                        cg.setStrokeColor(CGColor(red: 0.93, green: 0.95, blue: 0.98, alpha: 0.88))
                        cg.setLineWidth(lineW * 0.42)
                        cg.strokeEllipse(in: ringRect.insetBy(dx: lineW * 0.14, dy: lineW * 0.14))
                        break outerLoop
                    }
                }
            }

            // 1:1 复刻 App 内 100% 熨烫成型效果：纯净柔和投影 + 无孔无缝粘连 + 温润内圈环形高光描边！
            let shadowOffY: CGFloat = {
                #if os(macOS)
                return -6
                #else
                return 6
                #endif
            }()
            cg.saveGState()
            cg.setShadow(
                offset: CGSize(width: 0, height: shadowOffY),
                blur: 14,
                color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.16)
            )
            cg.beginTransparencyLayer(auxiliaryInfo: nil)

            for r in 0..<rows {
                let cy = originY + CGFloat(r) * cellPt
                for c in 0..<cols {
                    guard let bid = project.cells[r][c],
                          let bead = palette.color(byId: bid) else { continue }
                    let cx = originX + CGFloat(c) * cellPt
                    let cellRect = CGRect(x: cx, y: cy, width: cellPt, height: cellPt)
                    let neighbors = neighborFlags(in: project, row: r, col: c)

                    drawAppStyleFusedBeadCell(
                        in: cg,
                        bead: bead,
                        cellRect: cellRect,
                        neighbors: neighbors
                    )
                }
            }

            cg.endTransparencyLayer()
            cg.restoreGState()

            // 底部手作铭牌信息
            let phys = physicalSizeDescription(cols: cols, rows: rows)
            let footerY = originY + boardH + 42
            drawText(
                project.title,
                at: CGPoint(x: 36, y: footerY),
                fontSize: 22,
                weight: .bold,
                color: PlatformColorHelper.rgba(0.22, 0.18, 0.14, 1.0)
            )
            drawText(
                "\(project.totalBeadCount) 颗拼豆 · 融合度 100% · 5mm实物约 \(phys.standard5mm)",
                at: CGPoint(x: 36, y: footerY + 29),
                fontSize: 12.5,
                weight: .medium,
                color: PlatformColorHelper.rgba(0.45, 0.39, 0.33, 1.0)
            )
            drawText(
                "豆豆工坊",
                at: CGPoint(x: cardW - 36, y: footerY + 12),
                fontSize: 14,
                weight: .heavy,
                color: PlatformColorHelper.rgba(0.32, 0.26, 0.20, 0.9),
                alignment: .right
            )
        }
    }

    // MARK: - 跨平台统一左上角原点离屏渲染核心
    private static func renderOffscreen(
        logicalSize: CGSize,
        scale: CGFloat,
        title: String,
        filename: String,
        drawBlock: (CGContext) -> Void
    ) -> ExportedImagePayload? {
        let pxW = max(1, Int(ceil(logicalSize.width * scale)))
        let pxH = max(1, Int(ceil(logicalSize.height * scale)))

        #if os(iOS)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: logicalSize, format: format)
        let uiImage = renderer.image { rendererCtx in
            drawBlock(rendererCtx.cgContext)
        }
        guard let pngData = uiImage.pngData() else { return nil }
        return ExportedImagePayload(
            title: title,
            filename: filename,
            pngData: pngData,
            platformImage: uiImage,
            pixelWidth: pxW,
            pixelHeight: pxH
        )
        #else
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxW,
            pixelsHigh: pxH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ),
        let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
            return nil
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        let cg = nsCtx.cgContext
        // 翻转坐标系使 macOS 与 iOS 统一使用左上角 (0, 0) 向下为正的排版坐标
        cg.translateBy(x: 0, y: CGFloat(pxH))
        cg.scaleBy(x: scale, y: -scale)

        drawBlock(cg)

        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else { return nil }
        let nsImg = NSImage(size: logicalSize)
        nsImg.addRepresentation(rep)
        return ExportedImagePayload(
            title: title,
            filename: filename,
            pngData: pngData,
            platformImage: nsImg,
            pixelWidth: pxW,
            pixelHeight: pxH
        )
        #endif
    }

    // MARK: - 3D 熨烫热熔无缝立体微凸质感渲染核心
    private typealias NeighborFlags = (top: Bool, right: Bool, bottom: Bool, left: Bool)

    private static func neighborFlags(in project: BeadProject, row r: Int, col c: Int) -> NeighborFlags {
        let hasTop = (r > 0) && (project.cells[r - 1][c] != nil)
        let hasBottom = (r < project.rows - 1) && (project.cells[r + 1][c] != nil)
        let hasLeft = (c > 0) && (project.cells[r][c - 1] != nil)
        let hasRight = (c < project.cols - 1) && (project.cells[r][c + 1] != nil)
        return (hasTop, hasRight, hasBottom, hasLeft)
    }

    /// 生成内部相邻处 100% 紧密无缝贴合、仅在作品外边缘暴露角处保留温润塑料张力圆角的路径
    private static func makeSeamlessFusedPath(
        cellRect: CGRect,
        neighbors: NeighborFlags,
        outerCornerRadius: CGFloat
    ) -> CGPath {
        // 对有相邻豆子的方向做 0.35pt 微出血覆盖，彻底消灭相邻格之间的任何发丝缝隙
        let bleed: CGFloat = 0.35
        let minX = cellRect.minX - (neighbors.left ? bleed : 0)
        let maxX = cellRect.maxX + (neighbors.right ? bleed : 0)
        let minY = cellRect.minY - (neighbors.top ? bleed : 0)
        let maxY = cellRect.maxY + (neighbors.bottom ? bleed : 0)

        let rTL: CGFloat = (!neighbors.top && !neighbors.left) ? outerCornerRadius : 0
        let rTR: CGFloat = (!neighbors.top && !neighbors.right) ? outerCornerRadius : 0
        let rBR: CGFloat = (!neighbors.bottom && !neighbors.right) ? outerCornerRadius : 0
        let rBL: CGFloat = (!neighbors.bottom && !neighbors.left) ? outerCornerRadius : 0

        let path = CGMutablePath()
        path.move(to: CGPoint(x: minX + rTL, y: minY))
        path.addLine(to: CGPoint(x: maxX - rTR, y: minY))
        if rTR > 0 {
            path.addArc(tangent1End: CGPoint(x: maxX, y: minY), tangent2End: CGPoint(x: maxX, y: minY + rTR), radius: rTR)
        }
        path.addLine(to: CGPoint(x: maxX, y: maxY - rBR))
        if rBR > 0 {
            path.addArc(tangent1End: CGPoint(x: maxX, y: maxY), tangent2End: CGPoint(x: maxX - rBR, y: maxY), radius: rBR)
        }
        path.addLine(to: CGPoint(x: minX + rBL, y: maxY))
        if rBL > 0 {
            path.addArc(tangent1End: CGPoint(x: minX, y: maxY), tangent2End: CGPoint(x: minX, y: maxY - rBL), radius: rBL)
        }
        path.addLine(to: CGPoint(x: minX, y: minY + rTL))
        if rTL > 0 {
            path.addArc(tangent1End: CGPoint(x: minX, y: minY), tangent2End: CGPoint(x: minX + rTL, y: minY), radius: rTL)
        }
        path.closeSubpath()
        return path
    }

    /// 1:1 复刻 App 内 `BeadCanvasRenderer.drawSingleBead(fusion: 1.0)` 的纯净无缝内环渐变高光质感
    private static func drawAppStyleFusedBeadCell(
        in cg: CGContext,
        bead: BeadColor,
        cellRect: CGRect,
        neighbors: NeighborFlags
    ) {
        let size = cellRect.width
        let outerR = size * 0.18
        let bodyPath = makeSeamlessFusedPath(
            cellRect: cellRect,
            neighbors: neighbors,
            outerCornerRadius: outerR
        )

        let baseR = CGFloat(bead.r) / 255.0
        let baseG = CGFloat(bead.g) / 255.0
        let baseB = CGFloat(bead.b) / 255.0
        let alpha: CGFloat = bead.isTranslucent ? 0.78 : 1.0

        // 1) 纯净饱满的主体填充（无中心孔、无多余黑边、无缝粘连）
        cg.setFillColor(CGColor(red: baseR, green: baseG, blue: baseB, alpha: alpha))
        cg.addPath(bodyPath)
        cg.fillPath()

        // 2) 与 App 内完全一致的内圈环形斜面高光（左上柔和白光 0.19 -> 右下本色暗影 0.11）
        let innerInset = size * 0.08
        let innerRim = cellRect.insetBy(dx: innerInset, dy: innerInset)
        if innerRim.width > 2 {
            let rimRadius = max(1.5, innerRim.width * 0.125)
            let rimStrokeW = max(0.8, size * 0.07)
            let rimPath = CGPath(roundedRect: innerRim, cornerWidth: rimRadius, cornerHeight: rimRadius, transform: nil)

            cg.saveGState()
            cg.addPath(rimPath)
            cg.setLineWidth(rimStrokeW)
            cg.replacePathWithStrokedPath()
            cg.clip()

            let cs = CGColorSpaceCreateDeviceRGB()
            let hiOpacity: CGFloat = 0.24
            let shadowR = max(0.0, baseR * 0.62)
            let shadowG = max(0.0, baseG * 0.62)
            let shadowB = max(0.0, baseB * 0.62)
            let rimColors = [
                CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: hiOpacity),
                CGColor(red: shadowR, green: shadowG, blue: shadowB, alpha: hiOpacity * 0.55)
            ] as CFArray

            if let grad = CGGradient(colorsSpace: cs, colors: rimColors, locations: [0.0, 1.0]) {
                cg.drawLinearGradient(
                    grad,
                    start: CGPoint(x: innerRim.minX, y: innerRim.minY),
                    end: CGPoint(x: innerRim.maxX, y: innerRim.maxY),
                    options: []
                )
            }
            cg.restoreGState()
        }
    }

    // MARK: - CoreGraphics 几何与文字绘制辅助
    private static func fillRoundedRect(
        in cg: CGContext,
        rect: CGRect,
        radius: CGFloat,
        r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat
    ) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        cg.setFillColor(CGColor(red: r, green: g, blue: b, alpha: a))
        cg.addPath(path)
        cg.fillPath()
    }

    private static func strokeRoundedRect(
        in cg: CGContext,
        rect: CGRect,
        radius: CGFloat,
        lineWidth: CGFloat,
        r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat
    ) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        cg.setStrokeColor(CGColor(red: r, green: g, blue: b, alpha: a))
        cg.setLineWidth(lineWidth)
        cg.addPath(path)
        cg.strokePath()
    }

    private enum TextAlign {
        case left, right
    }

    fileprivate enum FontWeight {
        case regular, medium, semibold, bold, heavy
    }

    private static func drawText(
        _ string: String,
        at point: CGPoint,
        fontSize: CGFloat,
        weight: FontWeight,
        color: PlatformColorHelper.NativeColor,
        alignment: TextAlign = .left
    ) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: PlatformColorHelper.systemFont(size: fontSize, weight: weight),
            .foregroundColor: color
        ]
        let nsStr = string as NSString
        let size = nsStr.size(withAttributes: attrs)
        let drawPt = (alignment == .right)
            ? CGPoint(x: point.x - size.width, y: point.y)
            : point

        #if os(macOS)
        if let cg = NSGraphicsContext.current?.cgContext {
            cg.saveGState()
            cg.translateBy(x: drawPt.x, y: drawPt.y + size.height)
            cg.scaleBy(x: 1.0, y: -1.0)
            nsStr.draw(at: .zero, withAttributes: attrs)
            cg.restoreGState()
            return
        }
        #endif
        nsStr.draw(at: drawPt, withAttributes: attrs)
    }

    private static func drawTextCentered(
        _ string: String,
        in rect: CGRect,
        fontSize: CGFloat,
        weight: FontWeight,
        color: PlatformColorHelper.NativeColor
    ) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: PlatformColorHelper.systemFont(size: fontSize, weight: weight),
            .foregroundColor: color
        ]
        let nsStr = string as NSString
        let size = nsStr.size(withAttributes: attrs)
        let pt = CGPoint(
            x: rect.midX - size.width * 0.5,
            y: rect.midY - size.height * 0.5
        )

        #if os(macOS)
        if let cg = NSGraphicsContext.current?.cgContext {
            cg.saveGState()
            cg.translateBy(x: pt.x, y: pt.y + size.height)
            cg.scaleBy(x: 1.0, y: -1.0)
            nsStr.draw(at: .zero, withAttributes: attrs)
            cg.restoreGState()
            return
        }
        #endif
        nsStr.draw(at: pt, withAttributes: attrs)
    }

    private static func sanitizeFilename(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "拼豆作品" }
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        return trimmed.components(separatedBy: forbidden).joined(separator: "_")
    }

    fileprivate enum PlatformColorHelper {
        #if os(macOS)
        typealias NativeColor = NSColor
        typealias NativeFont = NSFont

        static func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> NSColor {
            NSColor(srgbRed: r, green: g, blue: b, alpha: a)
        }

        static func systemFont(size: CGFloat, weight: FontWeight) -> NSFont {
            let w: NSFont.Weight = {
                switch weight {
                case .regular: return .regular
                case .medium: return .medium
                case .semibold: return .semibold
                case .bold: return .bold
                case .heavy: return .heavy
                }
            }()
            return NSFont.systemFont(ofSize: size, weight: w)
        }
        #else
        typealias NativeColor = UIColor
        typealias NativeFont = UIFont

        static func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> UIColor {
            UIColor(red: r, green: g, blue: b, alpha: a)
        }

        static func systemFont(size: CGFloat, weight: FontWeight) -> UIFont {
            let w: UIFont.Weight = {
                switch weight {
                case .regular: return .regular
                case .medium: return .medium
                case .semibold: return .semibold
                case .bold: return .bold
                case .heavy: return .heavy
                }
            }()
            return UIFont.systemFont(ofSize: size, weight: w)
        }
        #endif
    }
}
