import SwiftUI
import CoreGraphics

#if os(macOS)
import AppKit
public typealias PlatformImage = NSImage
#else
import UIKit
public typealias PlatformImage = UIImage
#endif

/// CIELAB 色彩空间结构，用于符合人眼视觉感知的拼豆色号匹配
public struct LABColor: Sendable, Equatable {
    public let l: Double
    public let a: Double
    public let b: Double

    public init(l: Double, a: Double, b: Double) {
        self.l = l
        self.a = a
        self.b = b
    }

    /// 从 0...255 的 sRGB 值转换到 CIELAB (D65 标准光源)
    public static func fromSRGB(r: Int, g: Int, b: Int) -> LABColor {
        func pivotRGB(_ n: Double) -> Double {
            return (n > 0.04045) ? pow((n + 0.055) / 1.055, 2.4) : (n / 12.92)
        }

        let rf = pivotRGB(Double(r) / 255.0) * 100.0
        let gf = pivotRGB(Double(g) / 255.0) * 100.0
        let bf = pivotRGB(Double(b) / 255.0) * 100.0

        // Observer = 2°, Illuminant = D65
        let x = rf * 0.4124564 + gf * 0.3575761 + bf * 0.1804375
        let y = rf * 0.2126729 + gf * 0.7151522 + bf * 0.0721750
        let z = rf * 0.0193339 + gf * 0.1191920 + bf * 0.9503041

        func pivotXYZ(_ n: Double) -> Double {
            return (n > 0.008856) ? pow(n, 1.0 / 3.0) : ((7.787 * n) + (16.0 / 116.0))
        }

        let xr = pivotXYZ(x / 95.047)
        let yr = pivotXYZ(y / 100.000)
        let zr = pivotXYZ(z / 108.883)

        let lVal = max(0.0, (116.0 * yr) - 16.0)
        let aVal = 500.0 * (xr - yr)
        let bVal = 200.0 * (yr - zr)

        return LABColor(l: lVal, a: aVal, b: bVal)
    }

    /// 感知色差平方（CIEDE94 简化加权，比纯欧氏距离更能保护饱和度与肤色）
    @inline(__always)
    public func distanceSquared(to other: LABColor) -> Double {
        let dl = self.l - other.l
        let da = self.a - other.a
        let db = self.b - other.b
        let c1 = sqrt(self.a * self.a + self.b * self.b)
        let c2 = sqrt(other.a * other.a + other.b * other.b)
        let dc = c1 - c2
        let dhSq = max(0.0, da * da + db * db - dc * dc)
        let sc = 1.0 + 0.045 * ((c1 + c2) * 0.5)
        let sh = 1.0 + 0.015 * ((c1 + c2) * 0.5)
        let termL = dl
        let termC = dc / sc
        let termH = dhSq / (sh * sh)
        return termL * termL + termC * termC + termH
    }
}

/// 跨平台图像与 CGImage 转换工具
public enum ImageHelper {
    public static func cgImage(from image: PlatformImage) -> CGImage? {
        #if os(macOS)
        var rect = CGRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        #else
        return image.cgImage
        #endif
    }

    public static func platformImage(from cgImage: CGImage, size: CGSize? = nil) -> PlatformImage {
        let targetSize = size ?? CGSize(width: cgImage.width, height: cgImage.height)
        #if os(macOS)
        return NSImage(cgImage: cgImage, size: targetSize)
        #else
        return UIImage(cgImage: cgImage)
        #endif
    }

    public static func pngData(from cgImage: CGImage) -> Data? {
        #if os(macOS)
        let rep = NSBitmapImageRep(cgImage: cgImage)
        return rep.representation(using: .png, properties: [:])
        #else
        let uiImage = UIImage(cgImage: cgImage)
        return uiImage.pngData()
        #endif
    }

    public static func swiftUIImage(from platformImage: PlatformImage) -> Image {
        #if os(macOS)
        return Image(nsImage: platformImage)
        #else
        return Image(uiImage: platformImage)
        #endif
    }
}
