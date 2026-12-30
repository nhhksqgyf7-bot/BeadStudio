import SwiftUI
import Combine

@MainActor
public final class StudioViewModel: ObservableObject {
    // MARK: - 核心项目与历史栈
    @Published public var project: BeadProject
    @Published private(set) var undoStack: [BeadProject] = []
    @Published private(set) var redoStack: [BeadProject] = []

    // MARK: - 两大核心功能板块与子工作区状态
    @Published public var primaryModule: PrimaryModule = .simulator
    @Published public var simulatorStage: SimulatorStage = .pegboard
    @Published public var realToolSection: RealToolSection = .codedPattern

    @Published public var activeTool: StudioTool = .pen
    @Published public var symmetryMode: SymmetryMode = .none
    @Published public var selectedBead: BeadColor
    @Published public var recentBeadIds: [String] = []
    @Published public var selectedFamily: ColorFamily = .all
    @Published public var paletteSearchText: String = ""

    // MARK: - 模拟画板视图与辅助开关
    @Published public var zoomScale: CGFloat = 1.0
    @Published public var panOffset: CGSize = .zero
    @Published public var showColorCodes: Bool = false
    @Published public var showPegboardBase: Bool = true
    @Published public var showMajorGridLines: Bool = true
    /// “找豆定位模式”：非 nil 时仅高亮该色号的豆子，其余变暗，方便现实照着拼
    @Published public var highlightedBeadId: String? = nil

    // MARK: - 现实拼豆跟拼看版专属状态（带色号图纸 & 防串行导轨 & 拼豆打卡）
    @Published public var patternZoomScale: CGFloat = 1.0
    @Published public var patternPanOffset: CGSize = .zero
    /// 当前锁定的防看串行高亮行号 (0..<rows)
    @Published public var guideRow: Int? = nil
    /// 现实拼豆已经拼完打卡的坐标集合
    @Published public var completedRealCoords: Set<GridCoord> = []
    /// 开启后点击带色号图纸上的豆子可直接打钩标记“现实已拼好”
    @Published public var tapToMarkCompleted: Bool = false

    // MARK: - 搨拼垫底图（把图片转拼豆结果或原图垫在透明钉板下方照着拼）
    @Published public var referenceImage: PlatformImage? = nil
    @Published public var underlayCells: [[String?]]? = nil
    @Published public var underlayMode: UnderlayDisplayMode = .pixelColor
    @Published public var underlayOpacity: Double = 0.45
    @Published public var showUnderlayCodes: Bool = false
    @Published public var showReferenceImage: Bool = true

    // MARK: - 几何拖拽实时预览 (直线 / 矩形框)
    @Published public var dragStartCoord: GridCoord? = nil
    @Published public var previewCoords: [GridCoord] = []
    private var lastStrokeCoord: GridCoord? = nil
    private var strokeSnapshotBeforeEdit: BeadProject? = nil

    // MARK: - 熨烫模拟工坊状态
    @Published public var ironZoomScale: CGFloat = 1.0
    @Published public var ironPanOffset: CGSize = .zero
    @Published public var showParchmentPaper: Bool = true
    @Published public var ironTemperature: Double = 0.68      // 0.3 低温 ~ 1.0 高温
    @Published public var ironRadiusInCells: Double = 3.6     // 电熨斗热力作用半径（格）
    @Published public var detachedDisplayMode: Bool = false   // 脱板成品展示模式（带挂件绳环与阴影）
    @Published public var attachKeychainRing: Bool = true

    // MARK: - 备料打卡状态、Steam 风格作品库 & 弹窗控制
    @Published public var libraryStore = ProjectLibraryStore()
    @Published public var activeLibraryEntryId: UUID
    @Published public var showLibrarySheet: Bool = false

    @Published public var preparedBeadIds: Set<String> = []
    @Published public var activeExportPayload: ExportedImagePayload? = nil
    @Published public var isSavingToPhotoAlbum: Bool = false
    @Published public var showNewBoardSheet: Bool = false
    @Published public var showTemplatesSheet: Bool = false
    @Published public var showImageImportSheet: Bool = false
    @Published public var toastMessage: String? = nil

    private let paletteLib = BeadPaletteLibrary.shared
    private let autosaveKey = "BeadStudio.AutosavedProject.v1"

    public init() {
        let defaultColor = BeadPaletteLibrary.shared.color(brand: .mard, code: "F5")
            ?? BeadPaletteLibrary.shared.mardColors[0]
        self.selectedBead = defaultColor

        let store = ProjectLibraryStore()
        self.libraryStore = store

        if let firstEntry = store.entries.first {
            self.activeLibraryEntryId = firstEntry.id
            self.project = firstEntry.project
            if let firstColor = BeadPaletteLibrary.shared.colors(for: firstEntry.project.brand).first(where: { !$0.isTranslucent }) {
                self.selectedBead = firstColor
            }
        } else {
            let fallback = BuiltinTemplate.all[0].build()
            let added = store.addEntry(project: fallback, isFavorite: true)
            self.activeLibraryEntryId = added.id
            self.project = fallback
        }

        self.recentBeadIds = [
            "Mard-H7", "Mard-H2", "Mard-F5", "Mard-A6",
            "Mard-A4", "Mard-E3", "Mard-C3", "Mard-B3"
        ]

        if CommandLine.arguments.contains("--open-photo-converter") {
            self.primaryModule = .realWorldTools
            self.realToolSection = .photoConverter
        } else if CommandLine.arguments.contains("--open-coded-pattern") {
            self.primaryModule = .realWorldTools
            self.realToolSection = .codedPattern
        } else if CommandLine.arguments.contains("--dump-export-samples") {
            let demo = BuiltinTemplate.all[0].build()
            self.project = demo
            if let bp = BlueprintExporter.renderBlueprintPayload(project: demo, usageItems: self.usageItems) {
                try? bp.pngData.write(to: URL(fileURLWithPath: "/tmp/verify_3d_blueprint.png"))
            }
            if let sc = BlueprintExporter.renderFinishedShowcasePayload(project: demo, attachKeychain: true) {
                try? sc.pngData.write(to: URL(fileURLWithPath: "/tmp/verify_3d_showcase.png"))
            }
            exit(0)
        } else if CommandLine.arguments.contains("--demo-tracing") {
            if let sampleImg = ImageToBeadConverter.makeDemoSampleImage(),
               let cg = ImageHelper.cgImage(from: sampleImg) {
                var cfg = ImageConversionConfig()
                cfg.targetCols = 22
                let conv = ImageToBeadConverter.convert(cgImage: cg, title: "晚霞小企鹅", config: cfg)
                self.startTracingWithConverted(conv, sourceImage: sampleImg)
            }
        }
    }

    // MARK: - 颜色查询与用量统计
    public var currentBrandColors: [BeadColor] {
        let all = paletteLib.colors(for: project.brand)
        return all.filter { bead in
            let matchesFamily = (selectedFamily == .all) || (bead.family == selectedFamily)
            if !matchesFamily { return false }
            let query = paletteSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if query.isEmpty { return true }
            return bead.code.lowercased().contains(query)
                || bead.name.lowercased().contains(query)
                || bead.hexString.lowercased().contains(query)
        }
    }

    public var usageItems: [BeadUsageItem] {
        var counts: [String: Int] = [:]
        var total = 0
        for r in 0..<project.rows {
            for c in 0..<project.cols {
                if let id = project.cells[r][c] {
                    counts[id, default: 0] += 1
                    total += 1
                }
            }
        }
        guard total > 0 else { return [] }
        var result: [BeadUsageItem] = []
        for (id, count) in counts {
            if let bead = paletteLib.color(byId: id) {
                result.append(
                    BeadUsageItem(
                        bead: bead,
                        count: count,
                        percentage: Double(count) / Double(total),
                        isPrepared: preparedBeadIds.contains(id)
                    )
                )
            }
        }
        return result.sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            return $0.bead.code < $1.bead.code
        }
    }

    public func selectBead(_ bead: BeadColor) {
        selectedBead = bead
        recentBeadIds.removeAll { $0 == bead.id }
        recentBeadIds.insert(bead.id, at: 0)
        if recentBeadIds.count > 14 {
            recentBeadIds = Array(recentBeadIds.prefix(14))
        }
        if activeTool == .eraser || activeTool == .eyedropper || activeTool == .pan {
            activeTool = .pen
        }
    }

    public func togglePrepared(for beadId: String) {
        if preparedBeadIds.contains(beadId) {
            preparedBeadIds.remove(beadId)
        } else {
            preparedBeadIds.insert(beadId)
        }
    }

    // MARK: - 历史撤销与重做
    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    public func pushUndoSnapshot(_ snapshot: BeadProject) {
        guard snapshot != project else { return }
        undoStack.append(snapshot)
        if undoStack.count > 60 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
        autosave()
    }

    public func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(project)
        project = previous
        autosave()
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(project)
        project = next
        autosave()
    }

    public func autosave() {
        if let data = try? JSONEncoder().encode(project) {
            UserDefaults.standard.set(data, forKey: autosaveKey)
        }
        libraryStore.updateProject(
            id: activeLibraryEntryId,
            project: project,
            completedRealCount: realCompletedCount
        )
    }

    // MARK: - Steam 风格作品库操作
    public func openLibraryEntry(
        _ entry: LibraryEntry,
        targetModule: PrimaryModule = .simulator,
        stage: SimulatorStage = .pegboard,
        realSection: RealToolSection = .codedPattern
    ) {
        // 先保存当前正在编辑的作品
        libraryStore.updateProject(id: activeLibraryEntryId, project: project, completedRealCount: realCompletedCount)

        activeLibraryEntryId = entry.id
        project = entry.project
        underlayCells = nil
        referenceImage = nil
        undoStack.removeAll()
        redoStack.removeAll()
        preparedBeadIds.removeAll()
        completedRealCoords.removeAll()
        guideRow = nil
        highlightedBeadId = nil
        resetViewport()
        resetPatternViewport()
        resetIronViewport()

        if selectedBead.brand != entry.project.brand,
           let first = paletteLib.colors(for: entry.project.brand).first(where: { !$0.isTranslucent }) {
            selectedBead = first
        }

        primaryModule = targetModule
        simulatorStage = stage
        realToolSection = realSection
        showLibrarySheet = false
        showToast("已打开「\(entry.project.title)」")
    }

    public func addTemplateToLibraryAndOpen(_ template: BuiltinTemplate) {
        let proj = template.build()
        let entry = libraryStore.addEntry(project: proj, isFavorite: false)
        openLibraryEntry(entry)
    }

    public func duplicateLibraryEntry(_ entry: LibraryEntry) {
        if let copy = libraryStore.duplicate(id: entry.id) {
            showToast("已创建副本「\(copy.project.title)」")
        }
    }

    public func deleteLibraryEntry(_ entry: LibraryEntry) {
        libraryStore.delete(id: entry.id)
        if activeLibraryEntryId == entry.id {
            if let next = libraryStore.entries.first {
                activeLibraryEntryId = next.id
                project = next.project
            } else {
                let fresh = BuiltinTemplate.all[0].build()
                let added = libraryStore.addEntry(project: fresh, isFavorite: true)
                activeLibraryEntryId = added.id
                project = fresh
            }
        }
        showToast("已从作品库移除「\(entry.project.title)」")
    }

    public func showToast(_ text: String) {
        withAnimation(.spring(duration: 0.28)) {
            toastMessage = text
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self.toastMessage == text {
                withAnimation(.easeOut(duration: 0.25)) {
                    self.toastMessage = nil
                }
            }
        }
    }

    // MARK: - 新建画板、切换模板与切换品牌色卡
    public func createNewBoard(title: String, cols: Int, rows: Int, brand: PaletteBrand) {
        libraryStore.updateProject(id: activeLibraryEntryId, project: project, completedRealCount: realCompletedCount)
        let clampedCols = max(5, min(100, cols))
        let clampedRows = max(5, min(100, rows))
        let fresh = BeadProject(
            title: title.isEmpty ? "我的拼豆作品" : title,
            cols: clampedCols,
            rows: clampedRows,
            brand: brand
        )
        let entry = libraryStore.addEntry(project: fresh, isFavorite: false)
        openLibraryEntry(entry, targetModule: .simulator, stage: .pegboard)
        showToast("已新建并入库 \(clampedCols)×\(clampedRows) 拼豆作品")
    }

    public func loadTemplate(_ template: BuiltinTemplate) {
        let snapshot = project
        project = template.build()
        preparedBeadIds.removeAll()
        completedRealCoords.removeAll()
        guideRow = nil
        highlightedBeadId = nil
        resetViewport()
        if selectedBead.brand != project.brand,
           let first = paletteLib.colors(for: project.brand).first(where: { !$0.isTranslucent }) {
            selectedBead = first
        }
        pushUndoSnapshot(snapshot)
        showToast("已载入模板「\(template.name)」")
    }

    public func clearAllBeads() {
        guard project.totalBeadCount > 0 else { return }
        let snapshot = project
        project.cells = Array(repeating: Array(repeating: nil, count: project.cols), count: project.rows)
        project.fusionGrid = Array(repeating: Array(repeating: 0.0, count: project.cols), count: project.rows)
        highlightedBeadId = nil
        pushUndoSnapshot(snapshot)
        showToast("已清空画板上的所有拼豆")
    }

    /// 切换品牌色卡并智能将画板上已有豆子重映射为新品牌的最接近色号
    public func switchPaletteBrand(to newBrand: PaletteBrand) {
        guard project.brand != newBrand else { return }
        let snapshot = project
        var remapCache: [String: String] = [:]

        for r in 0..<project.rows {
            for c in 0..<project.cols {
                if let oldId = project.cells[r][c] {
                    if let cached = remapCache[oldId] {
                        project.cells[r][c] = cached
                    } else if let oldBead = paletteLib.color(byId: oldId) {
                        let mapped = paletteLib.nearestBead(
                            r: oldBead.r,
                            g: oldBead.g,
                            b: oldBead.b,
                            brand: newBrand,
                            excludeTranslucent: !oldBead.isTranslucent
                        )
                        remapCache[oldId] = mapped.id
                        project.cells[r][c] = mapped.id
                    }
                }
            }
        }
        project.brand = newBrand
        let mappedSelected = paletteLib.nearestBead(
            r: selectedBead.r,
            g: selectedBead.g,
            b: selectedBead.b,
            brand: newBrand,
            excludeTranslucent: !selectedBead.isTranslucent
        )
        selectedBead = mappedSelected
        highlightedBeadId = nil
        pushUndoSnapshot(snapshot)
        showToast("已切换至 \(newBrand.displayName) 并智能匹配现有豆子色号")
    }

    public enum ConvertedDestination {
        case codedPattern
        case simulatorBoard
        case simulatorTracingUnderlay
    }

    public func applyConvertedProject(
        _ converted: BeadProject,
        destination: ConvertedDestination = .codedPattern,
        sourceImage: PlatformImage? = nil
    ) {
        if destination == .simulatorTracingUnderlay {
            startTracingWithConverted(converted, sourceImage: sourceImage)
            return
        }

        let snapshot = project
        project = converted
        underlayCells = nil
        if let src = sourceImage {
            referenceImage = src
        }
        preparedBeadIds.removeAll()
        completedRealCoords.removeAll()
        guideRow = nil
        highlightedBeadId = nil
        resetViewport()
        resetPatternViewport()
        if selectedBead.brand != converted.brand,
           let first = paletteLib.colors(for: converted.brand).first(where: { !$0.isTranslucent }) {
            selectedBead = first
        }
        pushUndoSnapshot(snapshot)

        switch destination {
        case .codedPattern:
            primaryModule = .realWorldTools
            realToolSection = .codedPattern
            showToast("已生成 \(converted.cols)×\(converted.rows) 带色号拼豆图纸（共 \(converted.totalBeadCount) 颗）")
        case .simulatorBoard:
            primaryModule = .simulator
            simulatorStage = .pegboard
            showToast("已直接铺满模拟拼豆画板（共 \(converted.totalBeadCount) 颗）")
        case .simulatorTracingUnderlay:
            break
        }
    }

    // MARK: - 垫底图「搨着拼」核心方法与进度统计
    public var hasTracingUnderlay: Bool {
        underlayCells != nil || referenceImage != nil
    }

    /// 将转换好的拼豆图案（及原图）垫在一块全新空白透明钉板正下方，供玩家亲手一颗颗搨着拼
    public func startTracingWithConverted(_ converted: BeadProject, sourceImage: PlatformImage?) {
        let snapshot = project
        // 创建一块同规格空白透明钉板
        project = BeadProject(
            title: converted.title,
            cols: converted.cols,
            rows: converted.rows,
            brand: converted.brand
        )
        underlayCells = converted.cells
        referenceImage = sourceImage
        underlayMode = .pixelColor
        showReferenceImage = true
        preparedBeadIds.removeAll()
        completedRealCoords.removeAll()
        guideRow = nil
        highlightedBeadId = nil
        activeTool = .pen
        symmetryMode = .none
        resetViewport()

        // 自动拿起底图里用量最多的第一种拼豆颜色
        if let firstTray = underlayTrayItems.first {
            selectBead(firstTray.bead)
        } else if let fallback = paletteLib.colors(for: converted.brand).first(where: { !$0.isTranslucent }) {
            selectBead(fallback)
        }

        pushUndoSnapshot(snapshot)
        primaryModule = .simulator
        simulatorStage = .pegboard
        showToast("底图已垫在透明钉板下方！选颜色照着底色一格格搨着拼吧")
    }

    /// 将当前画板已有图案转为钉板下方的底色并清空钉板，方便重头体验手拼乐趣
    public func convertCurrentBoardToTracingUnderlay() {
        guard project.totalBeadCount > 0 else { return }
        let snapshot = project
        underlayCells = project.cells
        underlayMode = .pixelColor
        project.cells = Array(repeating: Array(repeating: nil, count: project.cols), count: project.rows)
        project.fusionGrid = Array(repeating: Array(repeating: 0.0, count: project.cols), count: project.rows)
        activeTool = .pen
        symmetryMode = .none
        if let firstTray = underlayTrayItems.first {
            selectBead(firstTray.bead)
        }
        pushUndoSnapshot(snapshot)
        showToast("已将图案垫到钉板下方，现在可以照着底色亲手搨着拼了")
    }

    /// 一键将底图中尚未铺放拼豆的空位全部自动补齐
    public func autoFillRemainingFromUnderlay() {
        guard let uCells = underlayCells else { return }
        let snapshot = project
        let maxR = min(project.rows, uCells.count)
        for r in 0..<maxR {
            let maxC = min(project.cols, uCells[r].count)
            for c in 0..<maxC {
                if project.cells[r][c] == nil, let targetId = uCells[r][c] {
                    project.cells[r][c] = targetId
                    project.fusionGrid[r][c] = 0.0
                }
            }
        }
        pushUndoSnapshot(snapshot)
        showToast("已按底色一键补齐剩余拼豆，可以直接去熨烫成型啦！")
    }

    public func clearTracingUnderlay() {
        underlayCells = nil
        referenceImage = nil
        showToast("已移除钉板下方的垫底图")
    }

    /// 搨拼进度：(当前钉板已拼颗数, 底图目标总颗数)
    public var tracingProgress: (placed: Int, target: Int) {
        guard let uCells = underlayCells else {
            return (project.totalBeadCount, 0)
        }
        var target = 0
        var placedOnTarget = 0
        let maxR = min(project.rows, uCells.count)
        for r in 0..<maxR {
            let maxC = min(project.cols, uCells[r].count)
            for c in 0..<maxC {
                if uCells[r][c] != nil {
                    target += 1
                    if project.cells[r][c] != nil {
                        placedOnTarget += 1
                    }
                }
            }
        }
        return (placedOnTarget, target)
    }

    /// 底图专属快捷豆盒：统计底图需要的每种色号、总颗数以及还剩几颗没拼
    public struct UnderlayTrayItem: Identifiable {
        public var id: String { bead.id }
        public let bead: BeadColor
        public let remaining: Int
        public let total: Int
    }

    public var underlayTrayItems: [UnderlayTrayItem] {
        guard let uCells = underlayCells else { return [] }
        var totalByColor: [String: Int] = [:]
        var matchedByColor: [String: Int] = [:]

        let maxR = min(project.rows, uCells.count)
        for r in 0..<maxR {
            let maxC = min(project.cols, uCells[r].count)
            for c in 0..<maxC {
                if let uid = uCells[r][c] {
                    totalByColor[uid, default: 0] += 1
                    if project.cells[r][c] == uid {
                        matchedByColor[uid, default: 0] += 1
                    }
                }
            }
        }

        var items: [UnderlayTrayItem] = []
        for (id, total) in totalByColor {
            if let bead = paletteLib.color(byId: id) {
                let done = matchedByColor[id, default: 0]
                items.append(
                    UnderlayTrayItem(
                        bead: bead,
                        remaining: max(0, total - done),
                        total: total
                    )
                )
            }
        }
        return items.sorted {
            if $0.total != $1.total { return $0.total > $1.total }
            return $0.bead.code < $1.bead.code
        }
    }

    public func resetPatternViewport() {
        withAnimation(.spring(duration: 0.3)) {
            patternZoomScale = 1.0
            patternPanOffset = .zero
        }
    }

    // MARK: - 现实拼豆实用辅助计算（防串行连豆口诀、打钩进度、所需标准大板数）
    public var requiredStandardBoardsText: String {
        let boardsX = max(1, Int(ceil(Double(project.cols) / 29.0)))
        let boardsY = max(1, Int(ceil(Double(project.rows) / 29.0)))
        let total = boardsX * boardsY
        if total == 1 {
            return "1 块标准大板 (29×29)"
        } else {
            return "\(boardsX)×\(boardsY) 共 \(total) 块标准大板拼接"
        }
    }

    public var realCompletedCount: Int {
        var cnt = 0
        for coord in completedRealCoords {
            if project.isValid(row: coord.row, col: coord.col),
               project.cells[coord.row][coord.col] != nil {
                cnt += 1
            }
        }
        return cnt
    }

    public var realProgressRatio: Double {
        let total = project.totalBeadCount
        guard total > 0 else { return 0.0 }
        return Double(realCompletedCount) / Double(total)
    }

    public func isColorFullyCompletedInReal(_ beadId: String) -> Bool {
        var foundAny = false
        for r in 0..<project.rows {
            for c in 0..<project.cols where project.cells[r][c] == beadId {
                foundAny = true
                if !completedRealCoords.contains(GridCoord(row: r, col: c)) {
                    return false
                }
            }
        }
        return foundAny
    }

    public func toggleColorCompletedInReal(_ beadId: String) {
        let alreadyAllDone = isColorFullyCompletedInReal(beadId)
        for r in 0..<project.rows {
            for c in 0..<project.cols where project.cells[r][c] == beadId {
                let coord = GridCoord(row: r, col: c)
                if alreadyAllDone {
                    completedRealCoords.remove(coord)
                } else {
                    completedRealCoords.insert(coord)
                }
            }
        }
    }

    public func toggleCellCompletedInReal(_ coord: GridCoord) {
        guard project.isValid(row: coord.row, col: coord.col),
              project.cells[coord.row][coord.col] != nil else { return }
        if completedRealCoords.contains(coord) {
            completedRealCoords.remove(coord)
        } else {
            completedRealCoords.insert(coord)
        }
    }

    /// 生成指定行的连续同色分段口诀（帮助现实拼豆快速数豆不串行）
    public func rowRunSegments(for row: Int) -> [RowRunSegment] {
        guard row >= 0 && row < project.rows && project.cols > 0 else { return [] }
        var segments: [RowRunSegment] = []
        var runStart = 0
        var currentId = project.cells[row][0]

        if project.cols > 1 {
            for c in 1..<project.cols {
                let cid = project.cells[row][c]
                if cid != currentId {
                    let bead = currentId.flatMap { paletteLib.color(byId: $0) }
                    segments.append(RowRunSegment(startCol: runStart, endCol: c - 1, bead: bead))
                    runStart = c
                    currentId = cid
                }
            }
        }
        let lastBead = currentId.flatMap { paletteLib.color(byId: $0) }
        segments.append(RowRunSegment(startCol: runStart, endCol: project.cols - 1, bead: lastBead))

        let hasAnyBead = segments.contains { $0.bead != nil }
        if !hasAnyBead {
            return [RowRunSegment(startCol: 0, endCol: project.cols - 1, bead: nil)]
        }
        return segments
    }

    public func resetViewport() {
        withAnimation(.spring(duration: 0.3)) {
            zoomScale = 1.0
            panOffset = .zero
        }
    }

    public func resetIronViewport() {
        withAnimation(.spring(duration: 0.3)) {
            ironZoomScale = 1.0
            ironPanOffset = .zero
        }
    }

    // MARK: - 统一稳定高清图片导出触发器 & 一键直存系统相册
    public func triggerBlueprintExport() {
        let items = usageItems
        guard !items.isEmpty else {
            showToast("当前还没有拼豆，请先铺放豆子或导入图片")
            return
        }
        if let payload = BlueprintExporter.renderBlueprintPayload(project: project, usageItems: items) {
            activeExportPayload = payload
        } else {
            showToast("生成图纸失败，请重试")
        }
    }

    public func triggerFinishedShowcaseExport() {
        guard project.totalBeadCount > 0 else {
            showToast("画板上还没有拼豆可导出")
            return
        }
        if let payload = BlueprintExporter.renderFinishedShowcasePayload(
            project: project,
            attachKeychain: attachKeychainRing
        ) {
            activeExportPayload = payload
        } else {
            showToast("生成成品海报失败，请重试")
        }
    }

    /// 一步直达：生成高清带色号施工图并直接无损存入手机/电脑系统相册
    public func saveBlueprintDirectlyToPhotoAlbum() {
        guard !isSavingToPhotoAlbum else { return }
        let items = usageItems
        guard !items.isEmpty else {
            showToast("当前还没有拼豆，请先铺放豆子或导入图片")
            return
        }
        guard let payload = BlueprintExporter.renderBlueprintPayload(project: project, usageItems: items) else {
            showToast("生成图纸失败，请重试")
            return
        }
        isSavingToPhotoAlbum = true
        PhotoLibrarySaver.savePayloadToPhotoAlbum(payload) { [weak self] result in
            guard let self else { return }
            self.isSavingToPhotoAlbum = false
            switch result {
            case .success:
                self.showToast("✓ 高清带色号施工图已成功导出到相册！")
            case .failure(let err):
                self.showToast(err.localizedDescription)
                // 若因未开相册权限失败，自动弹出预览分享面板方便用户用系统分享兜底保存
                self.activeExportPayload = payload
            }
        }
    }

    /// 一步直达：生成仿真熨烫成品海报并直接无损存入手机/电脑系统相册
    public func saveFinishedShowcaseDirectlyToPhotoAlbum() {
        guard !isSavingToPhotoAlbum else { return }
        guard project.totalBeadCount > 0 else {
            showToast("画板上还没有拼豆可导出")
            return
        }
        guard let payload = BlueprintExporter.renderFinishedShowcasePayload(
            project: project,
            attachKeychain: attachKeychainRing
        ) else {
            showToast("生成成品图失败，请重试")
            return
        }
        isSavingToPhotoAlbum = true
        PhotoLibrarySaver.savePayloadToPhotoAlbum(payload) { [weak self] result in
            guard let self else { return }
            self.isSavingToPhotoAlbum = false
            switch result {
            case .success:
                self.showToast("✓ 仿真熨烫成品图已成功导出到相册！")
            case .failure(let err):
                self.showToast(err.localizedDescription)
                self.activeExportPayload = payload
            }
        }
    }

    /// 双指落下防误触：若第一根手指刚滑出 1 颗误触豆（<140ms）即变成双指缩放，无痕回滚本次未提交笔画
    public func cancelAccidentalStroke() {
        if let before = strokeSnapshotBeforeEdit {
            project = before
            strokeSnapshotBeforeEdit = nil
        }
        previewCoords = []
        dragStartCoord = nil
        lastStrokeCoord = nil
    }

    // MARK: - 画板手势与笔画绘制引擎
    public func handleTouchBegan(at coord: GridCoord) {
        guard project.isValid(row: coord.row, col: coord.col) else { return }

        if activeTool == .eyedropper {
            if let beadId = project.cells[coord.row][coord.col],
               let picked = paletteLib.color(byId: beadId) {
                selectBead(picked)
                showToast("已吸取豆子色号 \(picked.code) \(picked.name)")
            } else if let uCells = underlayCells,
                      coord.row < uCells.count,
                      coord.col < uCells[coord.row].count,
                      let underId = uCells[coord.row][coord.col],
                      let picked = paletteLib.color(byId: underId) {
                selectBead(picked)
                showToast("已吸取底图色号 \(picked.code) \(picked.name)，可直接铺豆")
            }
            return
        }

        if strokeSnapshotBeforeEdit == nil {
            strokeSnapshotBeforeEdit = project
        }

        switch activeTool {
        case .pen:
            paintPoint(coord, beadId: selectedBead.id)
            lastStrokeCoord = coord
        case .eraser:
            paintPoint(coord, beadId: nil)
            lastStrokeCoord = coord
        case .bucket:
            floodFill(from: coord, replacementId: selectedBead.id)
            commitCurrentStroke()
        case .line, .rect:
            dragStartCoord = coord
            previewCoords = [coord]
        case .eyedropper, .pan:
            break
        }
    }

    public func handleTouchMoved(to coord: GridCoord) {
        guard project.isValid(row: coord.row, col: coord.col) else { return }

        switch activeTool {
        case .pen:
            let from = lastStrokeCoord ?? coord
            for pt in Self.bresenhamLine(from: from, to: coord) {
                paintPoint(pt, beadId: selectedBead.id)
            }
            lastStrokeCoord = coord
        case .eraser:
            let from = lastStrokeCoord ?? coord
            for pt in Self.bresenhamLine(from: from, to: coord) {
                paintPoint(pt, beadId: nil)
            }
            lastStrokeCoord = coord
        case .line:
            if let start = dragStartCoord {
                previewCoords = expandWithSymmetry(Self.bresenhamLine(from: start, to: coord))
            }
        case .rect:
            if let start = dragStartCoord {
                previewCoords = expandWithSymmetry(Self.rectangleOutline(from: start, to: coord))
            }
        case .eyedropper:
            if let beadId = project.cells[coord.row][coord.col],
               let picked = paletteLib.color(byId: beadId),
               picked.id != selectedBead.id {
                selectedBead = picked
            }
        case .bucket, .pan:
            break
        }
    }

    public func handleTouchEnded(at coord: GridCoord?) {
        if activeTool == .line || activeTool == .rect {
            for pt in previewCoords where project.isValid(row: pt.row, col: pt.col) {
                project.cells[pt.row][pt.col] = selectedBead.id
                project.fusionGrid[pt.row][pt.col] = 0.0
            }
            previewCoords = []
            dragStartCoord = nil
        }
        lastStrokeCoord = nil
        commitCurrentStroke()
    }

    private func commitCurrentStroke() {
        if let before = strokeSnapshotBeforeEdit {
            strokeSnapshotBeforeEdit = nil
            pushUndoSnapshot(before)
        }
    }

    private func paintPoint(_ coord: GridCoord, beadId: String?) {
        for pt in symmetricCoords(for: coord) {
            guard project.isValid(row: pt.row, col: pt.col) else { continue }
            if project.cells[pt.row][pt.col] != beadId {
                project.cells[pt.row][pt.col] = beadId
                project.fusionGrid[pt.row][pt.col] = 0.0
            }
        }
    }

    private func symmetricCoords(for coord: GridCoord) -> [GridCoord] {
        let mirrorCol = project.cols - 1 - coord.col
        let mirrorRow = project.rows - 1 - coord.row
        switch symmetryMode {
        case .none:
            return [coord]
        case .horizontal:
            return [coord, GridCoord(row: coord.row, col: mirrorCol)]
        case .vertical:
            return [coord, GridCoord(row: mirrorRow, col: coord.col)]
        case .quad:
            return [
                coord,
                GridCoord(row: coord.row, col: mirrorCol),
                GridCoord(row: mirrorRow, col: coord.col),
                GridCoord(row: mirrorRow, col: mirrorCol)
            ]
        }
    }

    private func expandWithSymmetry(_ coords: [GridCoord]) -> [GridCoord] {
        var seen = Set<GridCoord>()
        var out: [GridCoord] = []
        for c in coords {
            for sc in symmetricCoords(for: c) where project.isValid(row: sc.row, col: sc.col) {
                if seen.insert(sc).inserted {
                    out.append(sc)
                }
            }
        }
        return out
    }

    private func floodFill(from start: GridCoord, replacementId: String?) {
        let seeds = symmetricCoords(for: start)
        for seed in seeds where project.isValid(row: seed.row, col: seed.col) {
            let targetId = project.cells[seed.row][seed.col]
            if targetId == replacementId { continue }

            var queue: [GridCoord] = [seed]
            var head = 0
            project.cells[seed.row][seed.col] = replacementId
            project.fusionGrid[seed.row][seed.col] = 0.0

            let dirs = [(0, 1), (0, -1), (1, 0), (-1, 0)]
            while head < queue.count {
                let cur = queue[head]
                head += 1
                for (dr, dc) in dirs {
                    let nr = cur.row + dr
                    let nc = cur.col + dc
                    if project.isValid(row: nr, col: nc), project.cells[nr][nc] == targetId {
                        project.cells[nr][nc] = replacementId
                        project.fusionGrid[nr][nc] = 0.0
                        queue.append(GridCoord(row: nr, col: nc))
                    }
                }
            }
        }
    }

    // MARK: - 熨烫模拟加热算法
    public func beginIronPass() {
        if strokeSnapshotBeforeEdit == nil {
            strokeSnapshotBeforeEdit = project
        }
    }

    /// 在浮点网格坐标 `(gridCol, gridRow)` 处施加电熨斗局部热力
    public func applyIronHeat(gridCol: Double, gridRow: Double, deltaSeconds: Double = 0.035) {
        let radius = max(1.2, ironRadiusInCells)
        let minR = max(0, Int(floor(gridRow - radius - 1)))
        let maxR = min(project.rows - 1, Int(ceil(gridRow + radius + 1)))
        let minC = max(0, Int(floor(gridCol - radius - 1)))
        let maxC = min(project.cols - 1, Int(ceil(gridCol + radius + 1)))

        guard minR <= maxR && minC <= maxC else { return }
        let heatRate = ironTemperature * 2.4 * deltaSeconds

        for r in minR...maxR {
            for c in minC...maxC {
                guard project.cells[r][c] != nil else { continue }
                let dr = (Double(r) + 0.5) - gridRow
                let dc = (Double(c) + 0.5) - gridCol
                let dist = sqrt(dr * dr + dc * dc)
                if dist <= radius {
                    // 平滑余弦热力衰减核：熨斗中心温度最高，边缘柔和过渡
                    let falloff = 0.5 * (1.0 + cos(Double.pi * dist / radius))
                    let updated = min(1.0, project.fusionGrid[r][c] + heatRate * falloff)
                    project.fusionGrid[r][c] = updated
                }
            }
        }
    }

    public func endIronPass() {
        commitCurrentStroke()
    }

    public func setUniformFusion(_ level: Double) {
        let clamped = max(0.0, min(1.0, level))
        let snapshot = project
        for r in 0..<project.rows {
            for c in 0..<project.cols {
                project.fusionGrid[r][c] = (project.cells[r][c] != nil) ? clamped : 0.0
            }
        }
        pushUndoSnapshot(snapshot)
    }

    // MARK: - 像素几何插值辅助
    public static func bresenhamLine(from p0: GridCoord, to p1: GridCoord) -> [GridCoord] {
        var coords: [GridCoord] = []
        var x0 = p0.col
        var y0 = p0.row
        let x1 = p1.col
        let y1 = p1.row

        let dx = abs(x1 - x0)
        let dy = -abs(y1 - y0)
        let sx = x0 < x1 ? 1 : -1
        let sy = y0 < y1 ? 1 : -1
        var err = dx + dy

        while true {
            coords.append(GridCoord(row: y0, col: x0))
            if x0 == x1 && y0 == y1 { break }
            let e2 = 2 * err
            if e2 >= dy {
                err += dy
                x0 += sx
            }
            if e2 <= dx {
                err += dx
                y0 += sy
            }
        }
        return coords
    }

    public static func rectangleOutline(from p0: GridCoord, to p1: GridCoord) -> [GridCoord] {
        let minR = min(p0.row, p1.row)
        let maxR = max(p0.row, p1.row)
        let minC = min(p0.col, p1.col)
        let maxC = max(p0.col, p1.col)

        var coords: [GridCoord] = []
        for c in minC...maxC {
            coords.append(GridCoord(row: minR, col: c))
            if maxR != minR {
                coords.append(GridCoord(row: maxR, col: c))
            }
        }
        if maxR - minR >= 2 {
            for r in (minR + 1)...(maxR - 1) {
                coords.append(GridCoord(row: r, col: minC))
                if maxC != minC {
                    coords.append(GridCoord(row: r, col: maxC))
                }
            }
        }
        return coords
    }
}
