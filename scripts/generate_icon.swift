import AppKit
import CoreGraphics
import Foundation

/// 生成 1024x1024 精美立体彩色拼豆爱心矩阵 App Icon
func generateAppIconPNG(to outputURL: URL) throws {
    let size = 1024
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: cs,
        bitmapInfo: info
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }

    // 圆角渐变底座
    let fullRect = CGRect(x: 36, y: 36, width: 952, height: 952)
    let bgPath = CGPath(roundedRect: fullRect, cornerWidth: 215, cornerHeight: 215, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let gradColors = [
        CGColor(red: 0.14, green: 0.16, blue: 0.24, alpha: 1.0),
        CGColor(red: 0.22, green: 0.25, blue: 0.38, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: gradColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1024, y: 1024), options: [])
    }

    // 5x5 立体空心拼豆矩阵组成一颗像素小爱心
    let pattern: [[(Double, Double, Double)?]] = [
        [nil, (1.0, 0.32, 0.45), nil, (1.0, 0.32, 0.45), nil],
        [(1.0, 0.32, 0.45), (1.0, 0.56, 0.22), (1.0, 0.32, 0.45), (1.0, 0.85, 0.20), (1.0, 0.32, 0.45)],
        [(1.0, 0.56, 0.22), (1.0, 0.85, 0.20), (0.35, 0.86, 0.48), (0.28, 0.72, 1.0), (0.65, 0.46, 0.96)],
        [nil, (0.35, 0.86, 0.48), (0.28, 0.72, 1.0), (0.65, 0.46, 0.96), nil],
        [nil, nil, (0.28, 0.72, 1.0), nil, nil]
    ]

    let gridN = 5
    let cell: CGFloat = 150
    let startX = (CGFloat(size) - CGFloat(gridN) * cell) * 0.5
    let startY = (CGFloat(size) - CGFloat(gridN) * cell) * 0.5

    for r in 0..<gridN {
        // CoreGraphics 原点在左下角，翻转行号使爱心正立
        let drawRow = (gridN - 1) - r
        for c in 0..<gridN {
            let cx = startX + (CGFloat(c) + 0.5) * cell
            let cy = startY + (CGFloat(drawRow) + 0.5) * cell

            if let rgb = pattern[r][c] {
                let outerD = cell * 0.88
                let outerRect = CGRect(x: cx - outerD * 0.5, y: cy - outerD * 0.5, width: outerD, height: outerD)

                // 阴影
                ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
                ctx.fillEllipse(in: outerRect.offsetBy(dx: 0, dy: -8))

                // 珠体
                ctx.setFillColor(CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1.0))
                ctx.fillEllipse(in: outerRect)

                // 高光内环
                ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.42))
                ctx.setLineWidth(10)
                ctx.strokeEllipse(in: outerRect.insetBy(dx: 12, dy: 12))

                // 拼豆中心孔
                let holeD = cell * 0.36
                let holeRect = CGRect(x: cx - holeD * 0.5, y: cy - holeD * 0.5, width: holeD, height: holeD)
                ctx.setFillColor(CGColor(red: 0.16, green: 0.18, blue: 0.26, alpha: 1.0))
                ctx.fillEllipse(in: holeRect)
            } else {
                // 空钉板柱子
                let pegD = cell * 0.26
                let pegRect = CGRect(x: cx - pegD * 0.5, y: cy - pegD * 0.5, width: pegD, height: pegD)
                ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
                ctx.fillEllipse(in: pegRect)
            }
        }
    }

    ctx.restoreGState()
    guard let cgImage = ctx.makeImage() else {
        throw NSError(domain: "IconGen", code: 2)
    }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 3)
    }
    try png.write(to: outputURL)
}

let args = CommandLine.arguments
let outPath = args.count > 1 ? args[1] : "Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
try generateAppIconPNG(to: URL(fileURLWithPath: outPath))
print("Generated AppIcon PNG at \(outPath)")
