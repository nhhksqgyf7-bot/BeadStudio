import SwiftUI

/// 支持的拼豆品牌色卡体系
public enum PaletteBrand: String, CaseIterable, Codable, Identifiable, Sendable {
    case mard = "Mard"
    case perler = "Perler"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mard: return "Mard 融合豆色卡"
        case .perler: return "Perler 经典色卡"
        }
    }

    public var subtitle: String {
        switch self {
        case .mard: return "国内主流色号体系 (A~H / M色系，共88色)"
        case .perler: return "国际标准色号体系 (P系列经典48色)"
        }
    }
}

/// 色系分组，方便画板快速筛选颜色
public enum ColorFamily: String, CaseIterable, Codable, Identifiable, Sendable {
    case all = "全部"
    case neutral = "黑白灰"
    case redOrange = "红橙"
    case yellow = "黄系"
    case green = "绿系"
    case blue = "蓝青"
    case purplePink = "紫粉"
    case brownSkin = "棕肤色"

    public var id: String { rawValue }
}

/// 单种拼豆色号定义
public struct BeadColor: Identifiable, Hashable, Codable, Sendable {
    public let id: String          // 唯一标识，如 "Mard-A4" 或 "Perler-P01"
    public let brand: PaletteBrand
    public let code: String        // 显示在图纸上的简短色号，如 "A4", "H2", "P01"
    public let name: String        // 中文名称，如 "柠檬黄"
    public let family: ColorFamily
    public let r: Int              // 0...255
    public let g: Int              // 0...255
    public let b: Int              // 0...255
    public let isTranslucent: Bool // 是否为透明/果冻豆

    public init(
        brand: PaletteBrand,
        code: String,
        name: String,
        family: ColorFamily,
        hex: String,
        isTranslucent: Bool = false
    ) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var intVal: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&intVal)
        let rVal = Int((intVal >> 16) & 0xFF)
        let gVal = Int((intVal >> 8) & 0xFF)
        let bVal = Int(intVal & 0xFF)

        self.id = "\(brand.rawValue)-\(code)"
        self.brand = brand
        self.code = code
        self.name = name
        self.family = family
        self.r = rVal
        self.g = gVal
        self.b = bVal
        self.isTranslucent = isTranslucent
    }

    public var color: Color {
        Color(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: isTranslucent ? 0.78 : 1.0
        )
    }

    public var lab: LABColor {
        LABColor.fromSRGB(r: r, g: g, b: b)
    }

    public var hexString: String {
        String(format: "#%02X%02X%02X", r, g, b)
    }

    /// 相对亮度，决定豆子上方叠加的色号文字用黑色还是白色更清晰
    public var prefersDarkText: Bool {
        let luminance = (0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b)) / 255.0
        return luminance > 0.56
    }

    /// 高光边缘颜色（用于仿真立体珠子渲染）
    public var highlightColor: Color {
        Color(
            .sRGB,
            red: min(1.0, Double(r) / 255.0 + 0.24),
            green: min(1.0, Double(g) / 255.0 + 0.24),
            blue: min(1.0, Double(b) / 255.0 + 0.24),
            opacity: 0.85
        )
    }

    /// 暗部内孔阴影颜色
    public var shadowColor: Color {
        Color(
            .sRGB,
            red: max(0.0, Double(r) / 255.0 * 0.62),
            green: max(0.0, Double(g) / 255.0 * 0.62),
            blue: max(0.0, Double(b) / 255.0 * 0.62),
            opacity: 0.95
        )
    }
}

/// 拼豆色卡仓库与色彩匹配引擎
public final class BeadPaletteLibrary: Sendable {
    public static let shared = BeadPaletteLibrary()

    public let mardColors: [BeadColor]
    public let perlerColors: [BeadColor]
    private let allById: [String: BeadColor]
    private let mardLabCache: [(BeadColor, LABColor)]
    private let perlerLabCache: [(BeadColor, LABColor)]

    private init() {
        let mard = Self.buildMardPalette()
        let perler = Self.buildPerlerPalette()
        self.mardColors = mard
        self.perlerColors = perler

        var dict: [String: BeadColor] = [:]
        for c in mard { dict[c.id] = c }
        for c in perler { dict[c.id] = c }
        self.allById = dict

        self.mardLabCache = mard.map { ($0, $0.lab) }
        self.perlerLabCache = perler.map { ($0, $0.lab) }
    }

    public func colors(for brand: PaletteBrand) -> [BeadColor] {
        switch brand {
        case .mard: return mardColors
        case .perler: return perlerColors
        }
    }

    public func color(byId id: String) -> BeadColor? {
        allById[id]
    }

    public func color(brand: PaletteBrand, code: String) -> BeadColor? {
        allById["\(brand.rawValue)-\(code)"]
    }

    /// 在指定品牌（或限定候选色集合）中寻找感知色差最接近的拼豆色号
    public func nearestBead(
        r: Int,
        g: Int,
        b: Int,
        brand: PaletteBrand,
        allowedSubset: [BeadColor]? = nil,
        excludeTranslucent: Bool = true
    ) -> BeadColor {
        let targetLab = LABColor.fromSRGB(r: r, g: g, b: b)
        let candidates: [(BeadColor, LABColor)]
        if let subset = allowedSubset, !subset.isEmpty {
            candidates = subset.map { ($0, $0.lab) }
        } else {
            candidates = (brand == .mard) ? mardLabCache : perlerLabCache
        }

        var bestColor = candidates[0].0
        var bestDist = Double.greatestFiniteMagnitude

        for (bead, lab) in candidates {
            if excludeTranslucent && bead.isTranslucent { continue }
            let d = targetLab.distanceSquared(to: lab)
            if d < bestDist {
                bestDist = d
                bestColor = bead
            }
        }
        return bestColor
    }

    // MARK: - Mard 融合豆 88 色精选真实色卡
    private static func buildMardPalette() -> [BeadColor] {
        let b: PaletteBrand = .mard
        return [
            // H 系：黑白灰基础系 (12色)
            BeadColor(brand: b, code: "H1", name: "透明豆", family: .neutral, hex: "#EEF4F8", isTranslucent: true),
            BeadColor(brand: b, code: "H2", name: "纯白", family: .neutral, hex: "#FFFFFF"),
            BeadColor(brand: b, code: "H3", name: "浅暖白", family: .neutral, hex: "#F5F2EB"),
            BeadColor(brand: b, code: "H4", name: "银白灰", family: .neutral, hex: "#E1E3E6"),
            BeadColor(brand: b, code: "H5", name: "浅灰", family: .neutral, hex: "#C2C6CC"),
            BeadColor(brand: b, code: "H6", name: "中灰", family: .neutral, hex: "#9499A1"),
            BeadColor(brand: b, code: "H7", name: "纯黑", family: .neutral, hex: "#1E2024"),
            BeadColor(brand: b, code: "H8", name: "深炭灰", family: .neutral, hex: "#4A4E57"),
            BeadColor(brand: b, code: "H9", name: "蓝灰", family: .neutral, hex: "#6E7B8B"),
            BeadColor(brand: b, code: "H10", name: "暖岩灰", family: .neutral, hex: "#7E7873"),
            BeadColor(brand: b, code: "H11", name: "象牙白", family: .neutral, hex: "#FAF5E4"),
            BeadColor(brand: b, code: "H12", name: "玄铁黑", family: .neutral, hex: "#2F3238"),

            // A 系：明黄与奶黄系 (11色)
            BeadColor(brand: b, code: "A1", name: "奶白黄", family: .yellow, hex: "#FFF9C8"),
            BeadColor(brand: b, code: "A2", name: "浅鹅黄", family: .yellow, hex: "#FFF296"),
            BeadColor(brand: b, code: "A3", name: "柠檬黄", family: .yellow, hex: "#FFEA4F"),
            BeadColor(brand: b, code: "A4", name: "正明黄", family: .yellow, hex: "#FFD800"),
            BeadColor(brand: b, code: "A5", name: "向日葵黄", family: .yellow, hex: "#FFC107"),
            BeadColor(brand: b, code: "A6", name: "金盏黄", family: .yellow, hex: "#FFA800"),
            BeadColor(brand: b, code: "A7", name: "琥珀橙黄", family: .yellow, hex: "#F28C00"),
            BeadColor(brand: b, code: "A8", name: "香草黄", family: .yellow, hex: "#F8E59A"),
            BeadColor(brand: b, code: "A9", name: "姜黄色", family: .yellow, hex: "#D99B26"),
            BeadColor(brand: b, code: "A10", name: "芥末黄", family: .yellow, hex: "#C8A632"),
            BeadColor(brand: b, code: "A11", name: "蜂蜜金", family: .yellow, hex: "#E5A124"),

            // F 系：红与活力橙系 (12色)
            BeadColor(brand: b, code: "F1", name: "浅蜜橘", family: .redOrange, hex: "#FFB677"),
            BeadColor(brand: b, code: "F2", name: "活力橙", family: .redOrange, hex: "#FF8826"),
            BeadColor(brand: b, code: "F3", name: "柿子橙", family: .redOrange, hex: "#FA6419"),
            BeadColor(brand: b, code: "F4", name: "朱砂红", family: .redOrange, hex: "#F24423"),
            BeadColor(brand: b, code: "F5", name: "正鲜红", family: .redOrange, hex: "#E02424"),
            BeadColor(brand: b, code: "F6", name: "樱桃红", family: .redOrange, hex: "#C2182B"),
            BeadColor(brand: b, code: "F7", name: "深酒红", family: .redOrange, hex: "#8C1823"),
            BeadColor(brand: b, code: "F8", name: "珊瑚红", family: .redOrange, hex: "#FF6B5B"),
            BeadColor(brand: b, code: "F9", name: "西瓜红", family: .redOrange, hex: "#F45363"),
            BeadColor(brand: b, code: "F10", name: "砖红色", family: .redOrange, hex: "#B53D2E"),
            BeadColor(brand: b, code: "F11", name: "栗子红", family: .redOrange, hex: "#6B191E"),
            BeadColor(brand: b, code: "F12", name: "西柚橙", family: .redOrange, hex: "#FF926B"),

            // E 系：樱花粉与玫红系 (11色)
            BeadColor(brand: b, code: "E1", name: "樱花浅粉", family: .purplePink, hex: "#FFE0E9"),
            BeadColor(brand: b, code: "E2", name: "水蜜桃粉", family: .purplePink, hex: "#FFC2D4"),
            BeadColor(brand: b, code: "E3", name: "甜心粉", family: .purplePink, hex: "#FF99B8"),
            BeadColor(brand: b, code: "E4", name: "芭比粉", family: .purplePink, hex: "#FA6E9E"),
            BeadColor(brand: b, code: "E5", name: "玫瑰粉", family: .purplePink, hex: "#E84582"),
            BeadColor(brand: b, code: "E6", name: "火龙果色", family: .purplePink, hex: "#C92466"),
            BeadColor(brand: b, code: "E7", name: "腮红粉", family: .purplePink, hex: "#F7B0AA"),
            BeadColor(brand: b, code: "E8", name: "豆沙粉", family: .purplePink, hex: "#D17B88"),
            BeadColor(brand: b, code: "E9", name: "干枯玫瑰", family: .purplePink, hex: "#AD5C6A"),
            BeadColor(brand: b, code: "E10", name: "梅子紫红", family: .purplePink, hex: "#8A2452"),
            BeadColor(brand: b, code: "E11", name: "贝壳淡粉", family: .purplePink, hex: "#FDECEF"),

            // D 系：薰衣草与紫罗兰系 (9色)
            BeadColor(brand: b, code: "D1", name: "冰晶浅紫", family: .purplePink, hex: "#EADCF8"),
            BeadColor(brand: b, code: "D2", name: "香芋紫", family: .purplePink, hex: "#CEB2F0"),
            BeadColor(brand: b, code: "D3", name: "薰衣草紫", family: .purplePink, hex: "#AD85E6"),
            BeadColor(brand: b, code: "D4", name: "紫罗兰", family: .purplePink, hex: "#8856D6"),
            BeadColor(brand: b, code: "D5", name: "葡萄深紫", family: .purplePink, hex: "#5F31A8"),
            BeadColor(brand: b, code: "D6", name: "暗夜紫", family: .purplePink, hex: "#3F1E78"),
            BeadColor(brand: b, code: "D7", name: "丁香紫", family: .purplePink, hex: "#C59CD9"),
            BeadColor(brand: b, code: "D8", name: "兰花紫", family: .purplePink, hex: "#A855B5"),
            BeadColor(brand: b, code: "D9", name: "烟灰紫", family: .purplePink, hex: "#7D6A91"),

            // C 系：天空蓝与海洋青系 (11色)
            BeadColor(brand: b, code: "C1", name: "冰川浅蓝", family: .blue, hex: "#D6F0FF"),
            BeadColor(brand: b, code: "C2", name: "晴空蓝", family: .blue, hex: "#9ED8FF"),
            BeadColor(brand: b, code: "C3", name: "天蓝色", family: .blue, hex: "#5CB8FF"),
            BeadColor(brand: b, code: "C4", name: "蔚海蓝", family: .blue, hex: "#2388F5"),
            BeadColor(brand: b, code: "C5", name: "宝蓝色", family: .blue, hex: "#145CD1"),
            BeadColor(brand: b, code: "C6", name: "深海藏蓝", family: .blue, hex: "#13357A"),
            BeadColor(brand: b, code: "C7", name: "午夜墨蓝", family: .blue, hex: "#0F2147"),
            BeadColor(brand: b, code: "C8", name: "蒂芙尼青", family: .blue, hex: "#6FE3D6"),
            BeadColor(brand: b, code: "C9", name: "松石绿蓝", family: .blue, hex: "#22B8B2"),
            BeadColor(brand: b, code: "C10", name: "孔雀青", family: .blue, hex: "#10828C"),
            BeadColor(brand: b, code: "C11", name: "雾霾灰蓝", family: .blue, hex: "#6B8EAD"),

            // B 系：嫩绿与森林绿系 (11色)
            BeadColor(brand: b, code: "B1", name: "薄荷浅绿", family: .green, hex: "#D6F7D6"),
            BeadColor(brand: b, code: "B2", name: "苹果嫩绿", family: .green, hex: "#A3EB8E"),
            BeadColor(brand: b, code: "B3", name: "青草绿", family: .green, hex: "#66D154"),
            BeadColor(brand: b, code: "B4", name: "翡翠绿", family: .green, hex: "#2FB344"),
            BeadColor(brand: b, code: "B5", name: "森林深绿", family: .green, hex: "#1D8032"),
            BeadColor(brand: b, code: "B6", name: "墨松绿", family: .green, hex: "#124F24"),
            BeadColor(brand: b, code: "B7", name: "青柠黄绿", family: .green, hex: "#C2E838"),
            BeadColor(brand: b, code: "B8", name: "抹茶绿", family: .green, hex: "#8AB84B"),
            BeadColor(brand: b, code: "B9", name: "牛油果绿", family: .green, hex: "#658C3B"),
            BeadColor(brand: b, code: "B10", name: "橄榄绿", family: .green, hex: "#52632A"),
            BeadColor(brand: b, code: "B11", name: "豆青鼠尾草", family: .green, hex: "#8FB59B"),

            // G 系：肤色、奶茶与棕咖系 (11色)
            BeadColor(brand: b, code: "G1", name: "白皙肤色", family: .brownSkin, hex: "#FFE8D6"),
            BeadColor(brand: b, code: "G2", name: "自然肤色", family: .brownSkin, hex: "#FFD2B0"),
            BeadColor(brand: b, code: "G3", name: "暖杏肤色", family: .brownSkin, hex: "#F5B78A"),
            BeadColor(brand: b, code: "G4", name: "小麦奶茶", family: .brownSkin, hex: "#E09B6B"),
            BeadColor(brand: b, code: "G5", name: "焦糖浅棕", family: .brownSkin, hex: "#C77B46"),
            BeadColor(brand: b, code: "G6", name: "肉桂棕", family: .brownSkin, hex: "#A35829"),
            BeadColor(brand: b, code: "G7", name: "可可深棕", family: .brownSkin, hex: "#753B19"),
            BeadColor(brand: b, code: "G8", name: "黑巧浓棕", family: .brownSkin, hex: "#4A2310"),
            BeadColor(brand: b, code: "G9", name: "燕麦米咖", family: .brownSkin, hex: "#DEC7AD"),
            BeadColor(brand: b, code: "G10", name: "卡其驼色", family: .brownSkin, hex: "#B89772"),
            BeadColor(brand: b, code: "G11", name: "摩卡灰棕", family: .brownSkin, hex: "#876A54")
        ]
    }

    // MARK: - Perler 国际经典 48 色卡
    private static func buildPerlerPalette() -> [BeadColor] {
        let b: PaletteBrand = .perler
        return [
            BeadColor(brand: b, code: "P01", name: "White 纯白", family: .neutral, hex: "#FFFFFF"),
            BeadColor(brand: b, code: "P02", name: "Cream 奶油白", family: .yellow, hex: "#F9F0C7"),
            BeadColor(brand: b, code: "P03", name: "Yellow 正黄", family: .yellow, hex: "#F7D917"),
            BeadColor(brand: b, code: "P04", name: "Orange 鲜橙", family: .redOrange, hex: "#F57E20"),
            BeadColor(brand: b, code: "P05", name: "Red 经典红", family: .redOrange, hex: "#DF2527"),
            BeadColor(brand: b, code: "P06", name: "Bubblegum 泡泡糖粉", family: .purplePink, hex: "#F06498"),
            BeadColor(brand: b, code: "P07", name: "Purple 经典紫", family: .purplePink, hex: "#6F3E98"),
            BeadColor(brand: b, code: "P08", name: "Dark Blue 深蓝", family: .blue, hex: "#1F3B82"),
            BeadColor(brand: b, code: "P09", name: "Light Blue 浅蓝", family: .blue, hex: "#3892D6"),
            BeadColor(brand: b, code: "P10", name: "Dark Green 深绿", family: .green, hex: "#177B42"),
            BeadColor(brand: b, code: "P11", name: "Light Green 浅绿", family: .green, hex: "#5BC266"),
            BeadColor(brand: b, code: "P12", name: "Brown 棕色", family: .brownSkin, hex: "#6A3D22"),
            BeadColor(brand: b, code: "P17", name: "Grey 中灰", family: .neutral, hex: "#8B9096"),
            BeadColor(brand: b, code: "P18", name: "Black 纯黑", family: .neutral, hex: "#1D1F22"),
            BeadColor(brand: b, code: "P19", name: "Clear 透明", family: .neutral, hex: "#EAF1F6", isTranslucent: true),
            BeadColor(brand: b, code: "P20", name: "Rust 铁锈红", family: .redOrange, hex: "#9F3524"),
            BeadColor(brand: b, code: "P21", name: "Light Brown 浅棕", family: .brownSkin, hex: "#A36B3E"),
            BeadColor(brand: b, code: "P33", name: "Peach 蜜桃肤色", family: .brownSkin, hex: "#FCC9A8"),
            BeadColor(brand: b, code: "P35", name: "Tan 浅驼色", family: .brownSkin, hex: "#D6AD83"),
            BeadColor(brand: b, code: "P38", name: "Magenta 品红", family: .purplePink, hex: "#D42A78"),
            BeadColor(brand: b, code: "P48", name: "Neon Orange 荧光橙", family: .redOrange, hex: "#FF671F"),
            BeadColor(brand: b, code: "P52", name: "Pastel Blue 粉蓝", family: .blue, hex: "#76B9EA"),
            BeadColor(brand: b, code: "P53", name: "Pastel Green 粉绿", family: .green, hex: "#8CD98E"),
            BeadColor(brand: b, code: "P54", name: "Pastel Lavender 粉紫", family: .purplePink, hex: "#B297D9"),
            BeadColor(brand: b, code: "P56", name: "Pastel Yellow 粉黄", family: .yellow, hex: "#FDF08A"),
            BeadColor(brand: b, code: "P57", name: "Cheddar 芝士黄", family: .yellow, hex: "#FBA91E"),
            BeadColor(brand: b, code: "P58", name: "Toothpaste 薄荷青", family: .blue, hex: "#97E2DC"),
            BeadColor(brand: b, code: "P59", name: "Turquoise 绿松石", family: .blue, hex: "#1B9CC4"),
            BeadColor(brand: b, code: "P60", name: "Plum 梅子紫", family: .purplePink, hex: "#9E468E"),
            BeadColor(brand: b, code: "P61", name: "Kiwi Lime 奇异果绿", family: .green, hex: "#80CC28"),
            BeadColor(brand: b, code: "P62", name: "Cyan 青蓝", family: .blue, hex: "#1BA8E0"),
            BeadColor(brand: b, code: "P63", name: "Blush 腮红粉", family: .purplePink, hex: "#FA9E9E"),
            BeadColor(brand: b, code: "P70", name: "Periwinkle 长春花蓝", family: .blue, hex: "#6A82C7"),
            BeadColor(brand: b, code: "P79", name: "Apricot 杏桃色", family: .redOrange, hex: "#FCB472"),
            BeadColor(brand: b, code: "P80", name: "Evergreen 常青树", family: .green, hex: "#174B31"),
            BeadColor(brand: b, code: "P81", name: "Light Gray 浅灰", family: .neutral, hex: "#C2C6CA"),
            BeadColor(brand: b, code: "P82", name: "Lavender 薰衣草", family: .purplePink, hex: "#9673C4"),
            BeadColor(brand: b, code: "P83", name: "Pink 甜粉", family: .purplePink, hex: "#EC7DAE"),
            BeadColor(brand: b, code: "P85", name: "Gold 金属金", family: .yellow, hex: "#C9962B"),
            BeadColor(brand: b, code: "P88", name: "Raspberry 树莓红", family: .purplePink, hex: "#B01E56"),
            BeadColor(brand: b, code: "P90", name: "Butterscotch 奶油糖", family: .brownSkin, hex: "#DE9444"),
            BeadColor(brand: b, code: "P91", name: "Parrot Green 鹦鹉绿", family: .green, hex: "#159B7E"),
            BeadColor(brand: b, code: "P92", name: "Dark Grey 深灰", family: .neutral, hex: "#4D5157"),
            BeadColor(brand: b, code: "P93", name: "Blueberry 蓝莓色", family: .blue, hex: "#4667B0"),
            BeadColor(brand: b, code: "P96", name: "Cranberry 蔓越莓", family: .redOrange, hex: "#942132"),
            BeadColor(brand: b, code: "P97", name: "Prickly Pear 仙人掌绿", family: .green, hex: "#B5C927"),
            BeadColor(brand: b, code: "P98", name: "Sand 沙米色", family: .brownSkin, hex: "#E8CFAF"),
            BeadColor(brand: b, code: "P99", name: "Fawn 小鹿棕", family: .brownSkin, hex: "#BA8E63")
        ]
    }
}
