import SwiftUI

/// 画板网格坐标
public struct GridCoord: Hashable, Codable, Sendable {
    public var row: Int
    public var col: Int

    public init(row: Int, col: Int) {
        self.row = row
        self.col = col
    }
}

/// 画板创作工具枚举
public enum StudioTool: String, CaseIterable, Identifiable, Sendable {
    case pen = "铺豆笔"
    case eraser = "夹豆镊"
    case bucket = "油漆桶"
    case line = "直线"
    case rect = "矩形框"
    case eyedropper = "吸色器"
    case pan = "抓手移动"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .pen: return "paintbrush.pointed.fill"
        case .eraser: return "eraser.fill"
        case .bucket: return "drop.fill"
        case .line: return "line.diagonal"
        case .rect: return "rectangle"
        case .eyedropper: return "eyedropper.halffull"
        case .pan: return "hand.draw.fill"
        }
    }

    public var tipText: String {
        switch self {
        case .pen: return "点击或拖拽连续铺放拼豆"
        case .eraser: return "点击或拖拽夹走指定位置的拼豆"
        case .bucket: return "填充相连的同色区域或空白区"
        case .line: return "按住拖拽拉出笔直拼豆线条"
        case .rect: return "按住拖拽拉出矩形拼豆边框"
        case .eyedropper: return "吸取画板上已有拼豆的品牌色号"
        case .pan: return "拖拽平移画布视角"
        }
    }
}

/// 对称辅助绘制模式
public enum SymmetryMode: String, CaseIterable, Identifiable, Sendable {
    case none = "关闭对称"
    case horizontal = "左右镜像"
    case vertical = "上下镜像"
    case quad = "四向中心对称"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .none: return "circle.dotted"
        case .horizontal: return "arrow.left.and.right.righttriangle.left.righttriangle.right"
        case .vertical: return "arrow.up.and.down.righttriangle.up.righttriangle.down"
        case .quad: return "plus.viewfinder"
        }
    }
}

/// 顶层两大核心功能板块
public enum PrimaryModule: String, CaseIterable, Identifiable, Sendable {
    case simulator = "模拟拼豆"
    case realWorldTools = "现实拼豆工具"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .simulator: return "circle.grid.2x2.fill"
        case .realWorldTools: return "ruler.fill"
        }
    }

    public var subtitle: String {
        switch self {
        case .simulator: return "虚拟铺豆创作 · 助烫纸熨烫融合 · 挂件预览"
        case .realWorldTools: return "图片转拼豆 · 带色号防串行拼豆图 · 备料与导出"
        }
    }
}

/// 大功能一「模拟拼豆」内部的工序步骤
public enum SimulatorStage: String, CaseIterable, Identifiable, Sendable {
    case pegboard = "① 钉板铺豆"
    case ironing = "② 熨烫成型"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .pegboard: return "paintbrush.pointed.fill"
        case .ironing: return "flame.fill"
        }
    }
}

/// 大功能二「现实拼豆工具」内部的子工具箱
public enum RealToolSection: String, CaseIterable, Identifiable, Sendable {
    case photoConverter = "图片转拼豆"
    case codedPattern = "带色号拼豆图"
    case materialsExport = "备料单与导出"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .photoConverter: return "photo.fill"
        case .codedPattern: return "number.square.fill"
        case .materialsExport: return "list.clipboard.fill"
        }
    }
}

/// 模拟画板「垫底图搨着拼」底色显示模式
public enum UnderlayDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case pixelColor = "拼豆底色"
    case originalImage = "原图底色"
    case hidden = "隐藏底图"

    public var id: String { rawValue }
}

/// 防看串行：单行连续同色拼豆分段口诀条目
public struct RowRunSegment: Identifiable, Sendable {
    public let id: String
    public let startCol: Int // 0-indexed
    public let endCol: Int   // 0-indexed inclusive
    public let bead: BeadColor?

    public var count: Int { endCol - startCol + 1 }

    public init(startCol: Int, endCol: Int, bead: BeadColor?) {
        self.id = "\(startCol)-\(endCol)-\(bead?.id ?? "empty")"
        self.startCol = startCol
        self.endCol = endCol
        self.bead = bead
    }
}

/// 标准拼豆钉板预设尺寸
public struct BoardPreset: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let cols: Int
    public let rows: Int

    public static let presets: [BoardPreset] = [
        BoardPreset(id: "15x15", title: "15 × 15 小方板", subtitle: "迷你挂件 / 钥匙扣快速作品", cols: 15, rows: 15),
        BoardPreset(id: "20x20", title: "20 × 20 中方板", subtitle: "表情包 / 冰箱贴常用尺寸", cols: 20, rows: 20),
        BoardPreset(id: "29x29", title: "29 × 29 标准大板", subtitle: "5mm 拼豆单块标准方形大钉板", cols: 29, rows: 29),
        BoardPreset(id: "40x40", title: "40 × 40 进阶画板", subtitle: "中等细节立牌 / 角色头像", cols: 40, rows: 40),
        BoardPreset(id: "58x58", title: "58 × 58 四拼巨幅板", subtitle: "2×2 标准大板拼接，适合照片转拼豆", cols: 58, rows: 58)
    ]
}

/// 色号用量统计条目
public struct BeadUsageItem: Identifiable, Hashable, Sendable {
    public var id: String { bead.id }
    public let bead: BeadColor
    public let count: Int
    public let percentage: Double
    public var isPrepared: Bool
}

/// 拼豆项目快照（用于保存、撤销重做及内置模板）
public struct BeadProject: Codable, Equatable, Sendable {
    public var title: String
    public var cols: Int
    public var rows: Int
    public var brand: PaletteBrand
    /// 二维色号 ID 表：`cells[row][col]`，nil 代表该钉位空置
    public var cells: [[String?]]
    /// 每个格点的熨烫融合程度 `0.0` (未熨烫圆珠) ~ `1.0` (完全熨烫无缝融合)
    public var fusionGrid: [[Double]]

    public init(
        title: String = "未命名拼豆作品",
        cols: Int = 29,
        rows: Int = 29,
        brand: PaletteBrand = .mard,
        cells: [[String?]]? = nil,
        fusionGrid: [[Double]]? = nil
    ) {
        self.title = title
        self.cols = cols
        self.rows = rows
        self.brand = brand
        self.cells = cells ?? Array(repeating: Array(repeating: nil, count: cols), count: rows)
        self.fusionGrid = fusionGrid ?? Array(repeating: Array(repeating: 0.0, count: cols), count: rows)
    }

    public func isValid(row: Int, col: Int) -> Bool {
        row >= 0 && row < rows && col >= 0 && col < cols
    }

    public var totalBeadCount: Int {
        var sum = 0
        for r in 0..<rows {
            for c in 0..<cols where cells[r][c] != nil {
                sum += 1
            }
        }
        return sum
    }

    public var averageFusion: Double {
        var sum = 0.0
        var count = 0
        for r in 0..<rows {
            for c in 0..<cols where cells[r][c] != nil {
                sum += fusionGrid[r][c]
                count += 1
            }
        }
        return count > 0 ? (sum / Double(count)) : 0.0
    }
}

// MARK: - 内置精致拼豆预设模板库
public struct BuiltinTemplate: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let description: String
    public let build: @Sendable () -> BeadProject

    public static let all: [BuiltinTemplate] = [
        BuiltinTemplate(
            id: "shiba",
            name: "开心小柴犬",
            category: "萌宠挂件 (19×19)",
            description: "暖萌柴犬头像，适合做书包钥匙扣挂件",
            build: makeShibaTemplate
        ),
        BuiltinTemplate(
            id: "mushroom",
            name: "红白机能量蘑菇",
            category: "经典像素 (16×16)",
            description: "复古像素风经典入门必拼图案",
            build: makeMushroomTemplate
        ),
        BuiltinTemplate(
            id: "rainbow_heart",
            name: "霓虹渐变爱心",
            category: "治愈小物 (17×15)",
            description: "多色阶过渡爱心，熨烫后色彩融合感极佳",
            build: makeRainbowHeartTemplate
        ),
        BuiltinTemplate(
            id: "lucky_cat",
            name: "元气小橘猫",
            category: "萌宠挂件 (21×21)",
            description: "带粉嫩肉垫与铃铛的小橘猫",
            build: makeCatTemplate
        )
    ]

    private static func parseAsciiArt(
        title: String,
        art: [String],
        legend: [Character: String],
        padding: Int = 2
    ) -> BeadProject {
        let artRows = art.count
        let artCols = art.map { $0.count }.max() ?? 1
        let totalRows = artRows + padding * 2
        let totalCols = artCols + padding * 2

        var project = BeadProject(title: title, cols: totalCols, rows: totalRows, brand: .mard)
        for (rIdx, line) in art.enumerated() {
            for (cIdx, ch) in line.enumerated() {
                if let code = legend[ch] {
                    project.cells[rIdx + padding][cIdx + padding] = "Mard-\(code)"
                }
            }
        }
        return project
    }

    @Sendable private static func makeShibaTemplate() -> BeadProject {
        let art = [
            "..OO.......OO..",
            ".OAAO.....OAAO.",
            ".OAPAO...OAPAO.",
            "OAAAAOOOOOAAAAO",
            "OAAAAAAAAAAAAAO",
            "OAAAWAAAAAWAAAO",
            "OAAKWWAAAKWWAAO",
            "OAAKKAAAAAKKAAO",
            "OAAAAWWWWWAAAAO",
            "OAAAWWWKWWWAAAO",
            ".OFPWWWWWWWPFO.",
            ".OWWWWKWWWWWO..",
            "..OWWWKKKWWWO..",
            "...OOOOOOOOO...",
            "....ORRRRRO...."
        ]
        let legend: [Character: String] = [
            "O": "G8",  // 深棕描边
            "A": "A6",  // 柴犬橘黄毛色
            "W": "H2",  // 白色脸颊
            "K": "H7",  // 黑色眼睛鼻子
            "P": "E3",  // 腮红耳廓粉
            "F": "A2",  // 浅奶黄过渡
            "R": "F5"   // 红色项圈
        ]
        return parseAsciiArt(title: "开心小柴犬", art: art, legend: legend, padding: 2)
    }

    @Sendable private static func makeMushroomTemplate() -> BeadProject {
        let art = [
            "....KKKKKK....",
            "..KKRRRRRRKK..",
            ".KWWWRRRRWWWK.",
            ".KWWWWRRWWWWK.",
            "KWWWWWRRWWWWWK",
            "KWRRRRRRRRRRWK",
            "KRRRRWWWWWRRRK",
            "KRRRWWWWWWWRRK",
            "KRRRWWWWWWWRRK",
            "KKKKSSSSSSKKKK",
            "..KSSSSSSSSK..",
            "..KSSKSSKSSK..",
            "..KSSKSSKSSK..",
            "..KSSSSSSSSK..",
            "...KKKKKKKK..."
        ]
        let legend: [Character: String] = [
            "K": "H7",  // 黑边
            "R": "F5",  // 正鲜红
            "W": "H2",  // 纯白斑点
            "S": "G2"   // 蘑菇柄肤色
        ]
        return parseAsciiArt(title: "红白机能量蘑菇", art: art, legend: legend, padding: 1)
    }

    @Sendable private static func makeRainbowHeartTemplate() -> BeadProject {
        let art = [
            "..KKK...KKK..",
            ".KRRRK.KRRRK.",
            "KRRRRRKRWWWRK",
            "KOOOOOOOOOWOK",
            "KYYYYYYYYYYYK",
            ".KGGGGGGGGGK.",
            "..KCCCCCCCK..",
            "...KBBBBBK...",
            "....KDDDK....",
            ".....KKK.....",
            "......K......"
        ]
        let legend: [Character: String] = [
            "K": "H7",
            "R": "F5",
            "W": "H2",
            "O": "F2",
            "Y": "A4",
            "G": "B3",
            "C": "C3",
            "B": "C5",
            "D": "D4"
        ]
        return parseAsciiArt(title: "霓虹渐变爱心", art: art, legend: legend, padding: 2)
    }

    @Sendable private static func makeCatTemplate() -> BeadProject {
        let art = [
            "..KK.........KK..",
            ".KFFK.......KFFK.",
            ".KFKKK.....KKKFK.",
            ".KFFFFKKKKKFFFFK.",
            "KFFFFFFOKOFFFFFFK",
            "KFFFFFFKOKFFFFFFK",
            "KFFWWFFFFFFFWWFFK",
            "KFFKWKFFFFFKWKFFK",
            "KFFWWWFFPFFWWWFFK",
            "KPEWWWWWKWWWWWEPK",
            ".KWWWWWWKWWWWWWK.",
            "..KCCCCCCCCCCCK..",
            "...KCCCCYCCCCK...",
            "..KWWWWWWWWWWWK..",
            "..KWWKWWWWWKWWK..",
            "..KWWKWWWWWKWWK..",
            "...KKKKKKKKKKK..."
        ]
        let legend: [Character: String] = [
            "K": "H7",
            "F": "A6",
            "O": "F3",
            "W": "H2",
            "P": "E3",
            "E": "E2",
            "C": "C4",
            "Y": "A4"
        ]
        return parseAsciiArt(title: "元气小橘猫", art: art, legend: legend, padding: 2)
    }
}
