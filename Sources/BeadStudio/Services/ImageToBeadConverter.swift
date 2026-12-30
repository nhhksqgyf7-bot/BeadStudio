import SwiftUI
import CoreGraphics

/// 图片转拼豆配置参数
public struct ImageConversionConfig: Equatable, Sendable {
    public var targetCols: Int = 29
    public var keepAspectRatio: Bool = true
    public var targetRows: Int = 29
    public var brand: PaletteBrand = .mard
    public var maxColorCount: Int = 16       // 0 表示不限制色号种数
    public var brightness: Double = 0.0      // -0.35 ... +0.35
    public var contrast: Double = 1.08       // 0.6 ... 1.8
    public var saturation: Double = 1.15     // 0.0 ... 1.8
    public var ditheringStrength: Double = 0.0 // 0.0 关闭抖动(适合卡通) ~ 0.75 照片细腻抖动
    public var removeWhiteBackground: Bool = false
    public var whiteThreshold: Int = 244

    public init() {}
}

/// 图片智能转拼豆转换引擎
public enum ImageToBeadConverter {
    public static func convert(
        cgImage: CGImage,
        title: String = "图片转拼豆作品",
        config: ImageConversionConfig,
        palette: BeadPaletteLibrary = .shared
    ) -> BeadProject {
        let srcW = max(1, cgImage.width)
        let srcH = max(1, cgImage.height)

        let cols = max(8, min(96, config.targetCols))
        let rows: Int = {
            if config.keepAspectRatio {
                let aspect = Double(srcH) / Double(srcW)
                return max(8, min(96, Int(round(Double(cols) * aspect))))
            } else {
                return max(8, min(96, config.targetRows))
            }
        }()

        // 1. 使用 CoreGraphics 高质量缩放到目标 cols × rows 的 RGBA 8-bit 缓冲区
        var rgba = Array<UInt8>(repeating: 0, count: cols * rows * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        rgba.withUnsafeMutableBytes { ptr in
            if let ctx = CGContext(
                data: ptr.baseAddress,
                width: cols,
                height: rows,
                bitsPerComponent: 8,
                bytesPerRow: cols * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) {
                ctx.interpolationQuality = .medium
                ctx.clear(CGRect(x: 0, y: 0, width: cols, height: rows))
                ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: cols, height: rows))
            }
        }

        // 2. 提取浮点 RGB 与有效掩码（过滤透明像素或可选去除纯白背景），并应用亮度/对比度/饱和度调整
        var floatR = Array(repeating: 0.0, count: cols * rows)
        var floatG = Array(repeating: 0.0, count: cols * rows)
        var floatB = Array(repeating: 0.0, count: cols * rows)
        var activeMask = Array(repeating: false, count: cols * rows)

        for r in 0..<rows {
            for c in 0..<cols {
                let idx = r * cols + c
                let offset = idx * 4
                let alpha = Int(rgba[offset + 3])
                if alpha < 68 {
                    activeMask[idx] = false
                    continue
                }

                // 还原非预乘 RGB
                let scaleA = 255.0 / Double(max(1, alpha))
                var nr = min(255.0, Double(rgba[offset]) * scaleA)
                var ng = min(255.0, Double(rgba[offset + 1]) * scaleA)
                var nb = min(255.0, Double(rgba[offset + 2]) * scaleA)

                if config.removeWhiteBackground,
                   Int(nr) >= config.whiteThreshold,
                   Int(ng) >= config.whiteThreshold,
                   Int(nb) >= config.whiteThreshold {
                    activeMask[idx] = false
                    continue
                }

                // 亮度与对比度调整 (归一化 0...1)
                var fr = nr / 255.0 + config.brightness
                var fg = ng / 255.0 + config.brightness
                var fb = nb / 255.0 + config.brightness

                fr = (fr - 0.5) * config.contrast + 0.5
                fg = (fg - 0.5) * config.contrast + 0.5
                fb = (fb - 0.5) * config.contrast + 0.5

                // 饱和度调整
                let lum = 0.299 * fr + 0.587 * fg + 0.114 * fb
                fr = lum + (fr - lum) * config.saturation
                fg = lum + (fg - lum) * config.saturation
                fb = lum + (fb - lum) * config.saturation

                nr = max(0.0, min(255.0, fr * 255.0))
                ng = max(0.0, min(255.0, fg * 255.0))
                nb = max(0.0, min(255.0, fb * 255.0))

                floatR[idx] = nr
                floatG[idx] = ng
                floatB[idx] = nb
                activeMask[idx] = true
            }
        }

        // 3. 若用户设置了色号种数上限 (如最多 12 色 / 16 色)，先做一次初筛提取高频代表色子集，避免零星杂豆
        var allowedSubset: [BeadColor]? = nil
        if config.maxColorCount > 0 {
            var freq: [BeadColor: Int] = [:]
            for idx in 0..<(cols * rows) where activeMask[idx] {
                let matched = palette.nearestBead(
                    r: Int(round(floatR[idx])),
                    g: Int(round(floatG[idx])),
                    b: Int(round(floatB[idx])),
                    brand: config.brand
                )
                freq[matched, default: 0] += 1
            }

            if freq.count > config.maxColorCount {
                // 兼顾出现频次与色彩多样性选出 Top K 色号（防止高对比小眼睛/红腮红被大面积背景色吞掉）
                let sortedByFreq = freq.sorted { $0.value > $1.value }
                var chosen: [BeadColor] = []
                if let top = sortedByFreq.first?.key {
                    chosen.append(top)
                }

                // 优先保住高频色，同时对明显不同的色相给予多样性加分
                var remaining = Array(sortedByFreq.dropFirst())
                while chosen.count < config.maxColorCount && !remaining.isEmpty {
                    var bestIdx = 0
                    var bestScore = -1.0
                    for (i, entry) in remaining.enumerated() {
                        let minLabDist = chosen.map { $0.lab.distanceSquared(to: entry.key.lab) }.min() ?? 0.0
                        // 频次权重 × 色差显著度权重
                        let score = pow(Double(entry.value), 0.72) * (1.0 + sqrt(minLabDist) * 0.08)
                        if score > bestScore {
                            bestScore = score
                            bestIdx = i
                        }
                    }
                    chosen.append(remaining[bestIdx].key)
                    remaining.remove(at: bestIdx)
                }
                allowedSubset = chosen
            }
        }

        // 4. 正式匹配拼豆色号（可选开启 Floyd-Steinberg 误差扩散抖动）
        var cells: [[String?]] = Array(repeating: Array(repeating: nil, count: cols), count: rows)
        let dither = max(0.0, min(0.85, config.ditheringStrength))

        var workR = floatR
        var workG = floatG
        var workB = floatB

        for r in 0..<rows {
            for c in 0..<cols {
                let idx = r * cols + c
                guard activeMask[idx] else { continue }

                let curR = Int(max(0.0, min(255.0, round(workR[idx]))))
                let curG = Int(max(0.0, min(255.0, round(workG[idx]))))
                let curB = Int(max(0.0, min(255.0, round(workB[idx]))))

                let bead = palette.nearestBead(
                    r: curR,
                    g: curG,
                    b: curB,
                    brand: config.brand,
                    allowedSubset: allowedSubset
                )
                cells[r][c] = bead.id

                if dither > 0.01 {
                    let errR = (Double(curR - bead.r)) * dither
                    let errG = (Double(curG - bead.g)) * dither
                    let errB = (Double(curB - bead.b)) * dither

                    func distribute(toRow nr: Int, toCol nc: Int, weight: Double) {
                        guard nr >= 0 && nr < rows && nc >= 0 && nc < cols else { return }
                        let nIdx = nr * cols + nc
                        guard activeMask[nIdx] else { return }
                        workR[nIdx] = max(0.0, min(255.0, workR[nIdx] + errR * weight))
                        workG[nIdx] = max(0.0, min(255.0, workG[nIdx] + errG * weight))
                        workB[nIdx] = max(0.0, min(255.0, workB[nIdx] + errB * weight))
                    }

                    distribute(toRow: r, toCol: c + 1, weight: 7.0 / 16.0)
                    distribute(toRow: r + 1, toCol: c - 1, weight: 3.0 / 16.0)
                    distribute(toRow: r + 1, toCol: c, weight: 5.0 / 16.0)
                    distribute(toRow: r + 1, toCol: c + 1, weight: 1.0 / 16.0)
                }
            }
        }

        return BeadProject(
            title: title,
            cols: cols,
            rows: rows,
            brand: config.brand,
            cells: cells
        )
    }

    /// 生成一张内置的趣味彩色示例原图（当用户手里暂时没有图片时也能一键体验图片转拼豆调节效果）
    public static func makeDemoSampleImage() -> PlatformImage? {
        let size = 180
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        // 绘制一只圆滚滚的渐变小企鹅日落插画，专门测试高饱和渐变与色彩精简
        let bgColors = [
            CGColor(red: 0.16, green: 0.25, blue: 0.62, alpha: 1.0),
            CGColor(red: 0.96, green: 0.48, blue: 0.36, alpha: 1.0),
            CGColor(red: 1.00, green: 0.84, blue: 0.38, alpha: 1.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.58, 1.0]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 90, y: 175),
                end: CGPoint(x: 90, y: 5),
                options: []
            )
        }

        // 企鹅身体
        ctx.setFillColor(CGColor(red: 0.14, green: 0.17, blue: 0.24, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 38, y: 20, width: 104, height: 124))

        // 白肚皮
        ctx.setFillColor(CGColor(red: 0.98, green: 0.98, blue: 1.0, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 54, y: 26, width: 72, height: 92))

        // 眼睛
        ctx.setFillColor(CGColor(red: 0.1, green: 0.1, blue: 0.12, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 64, y: 98, width: 14, height: 14))
        ctx.fillEllipse(in: CGRect(x: 102, y: 98, width: 14, height: 14))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: 68, y: 103, width: 5, height: 5))
        ctx.fillEllipse(in: CGRect(x: 106, y: 103, width: 5, height: 5))

        // 小黄嘴与脚丫
        ctx.setFillColor(CGColor(red: 1.0, green: 0.66, blue: 0.12, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 79, y: 86, width: 22, height: 13))
        ctx.fillEllipse(in: CGRect(x: 50, y: 12, width: 28, height: 14))
        ctx.fillEllipse(in: CGRect(x: 102, y: 12, width: 28, height: 14))

        // 粉红腮红
        ctx.setFillColor(CGColor(red: 0.98, green: 0.52, blue: 0.65, alpha: 0.9))
        ctx.fillEllipse(in: CGRect(x: 52, y: 86, width: 16, height: 10))
        ctx.fillEllipse(in: CGRect(x: 112, y: 86, width: 16, height: 10))

        guard let cg = ctx.makeImage() else { return nil }
        return ImageHelper.platformImage(from: cg)
    }
}
