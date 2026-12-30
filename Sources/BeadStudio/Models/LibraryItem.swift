import Foundation
import SwiftUI

/// 作品库中的进度状态标签（类似 Steam 的「未开始 / 游玩中 / 已通关」）
public enum LibraryStatus: String, CaseIterable, Codable, Identifiable, Sendable {
    case notStarted = "未开始"
    case inProgress = "拼制中"
    case ironed = "已熨烫完成"

    public var id: String { rawValue }

    public var badgeColor: Color {
        switch self {
        case .notStarted: return .secondary
        case .inProgress: return .blue
        case .ironed: return .green
        }
    }

    public var iconName: String {
        switch self {
        case .notStarted: return "circle.dotted"
        case .inProgress: return "clock.fill"
        case .ironed: return "checkmark.seal.fill"
        }
    }
}

/// 作品库分类筛选标签（类似 Steam 左侧库分类）
public enum LibraryFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "全部作品"
    case favorites = "我的收藏"
    case inProgress = "正在拼"
    case completed = "已完成"
    case templates = "官方模板"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .favorites: return "star.fill"
        case .inProgress: return "play.circle.fill"
        case .completed: return "checkmark.seal.fill"
        case .templates: return "sparkles.rectangle.stack.fill"
        }
    }
}

/// 单个入库作品条目
public struct LibraryEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var project: BeadProject
    public var isFavorite: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var completedRealCount: Int
    public var totalTargetCount: Int

    public init(
        id: UUID = UUID(),
        project: BeadProject,
        isFavorite: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        completedRealCount: Int = 0,
        totalTargetCount: Int = 0
    ) {
        self.id = id
        self.project = project
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.completedRealCount = completedRealCount
        self.totalTargetCount = totalTargetCount > 0 ? totalTargetCount : project.totalBeadCount
    }

    public var colorKindCount: Int {
        var set = Set<String>()
        for r in 0..<project.rows {
            for c in 0..<project.cols {
                if let id = project.cells[r][c] {
                    set.insert(id)
                }
            }
        }
        return set.count
    }

    public var status: LibraryStatus {
        let total = project.totalBeadCount
        if total == 0 {
            return .notStarted
        }
        if project.averageFusion >= 0.45 {
            return .ironed
        }
        return .inProgress
    }

    public var progressRatio: Double {
        let avgFusion = project.averageFusion
        if avgFusion >= 0.45 { return 1.0 }
        if totalTargetCount > 0 && completedRealCount > 0 {
            return min(1.0, Double(completedRealCount) / Double(totalTargetCount))
        }
        return max(0.0, min(1.0, avgFusion))
    }

    public var formattedUpdatedDate: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: updatedAt, relativeTo: Date())
    }
}

/// 本地持久化作品库仓库（保存在沙盒 Application Support/BeadStudioLibrary/library.json）
@MainActor
public final class ProjectLibraryStore: ObservableObject {
    @Published public private(set) var entries: [LibraryEntry] = []

    private let fileURL: URL

    public init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let dir = appSupport.appendingPathComponent("BeadStudioLibrary", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("library.json")

        loadFromDisk()
    }

    private func loadFromDisk() {
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([LibraryEntry].self, from: data),
           !decoded.isEmpty {
            self.entries = decoded.sorted { $0.updatedAt > $1.updatedAt }
            return
        }

        // 首次升级迁移：如果旧版本 UserDefaults 中有自动保存的作品，自动收录进作品库
        var initial: [LibraryEntry] = []
        if let legacyData = UserDefaults.standard.data(forKey: "BeadStudio.AutosavedProject.v1"),
           let legacyProject = try? JSONDecoder().decode(BeadProject.self, from: legacyData) {
            initial.append(LibraryEntry(project: legacyProject, isFavorite: true))
        }

        // 若库里还没有其他作品，预装几张精致官方作品到库中，打开即有丰富的 Steam 海报墙效果
        let existingTitles = Set(initial.map { $0.project.title })
        for tpl in BuiltinTemplate.all {
            let proj = tpl.build()
            if !existingTitles.contains(proj.title) {
                var entry = LibraryEntry(project: proj, isFavorite: tpl.id == "shiba")
                // 稍微错开时间顺序使展示整齐
                entry.updatedAt = Date().addingTimeInterval(Double(-initial.count * 3600))
                initial.append(entry)
            }
        }

        self.entries = initial
        saveToDisk()
    }

    public func saveToDisk() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(entries) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    @discardableResult
    public func addEntry(project: BeadProject, isFavorite: Bool = false) -> LibraryEntry {
        let entry = LibraryEntry(
            project: project,
            isFavorite: isFavorite,
            createdAt: Date(),
            updatedAt: Date(),
            completedRealCount: 0,
            totalTargetCount: project.totalBeadCount
        )
        entries.insert(entry, at: 0)
        saveToDisk()
        return entry
    }

    public func updateProject(id: UUID, project: BeadProject, completedRealCount: Int) {
        if let idx = entries.firstIndex(where: { $0.id == id }) {
            entries[idx].project = project
            entries[idx].updatedAt = Date()
            entries[idx].completedRealCount = completedRealCount
            entries[idx].totalTargetCount = max(entries[idx].totalTargetCount, project.totalBeadCount)
            let updated = entries.remove(at: idx)
            entries.insert(updated, at: 0)
            saveToDisk()
        } else {
            let newEntry = LibraryEntry(
                id: id,
                project: project,
                completedRealCount: completedRealCount,
                totalTargetCount: project.totalBeadCount
            )
            entries.insert(newEntry, at: 0)
            saveToDisk()
        }
    }

    public func toggleFavorite(id: UUID) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].isFavorite.toggle()
        saveToDisk()
    }

    public func rename(id: UUID, newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].project.title = trimmed
        entries[idx].updatedAt = Date()
        saveToDisk()
    }

    @discardableResult
    public func duplicate(id: UUID) -> LibraryEntry? {
        guard let source = entries.first(where: { $0.id == id }) else { return nil }
        var copyProj = source.project
        copyProj.title = "\(source.project.title) 副本"
        return addEntry(project: copyProj, isFavorite: false)
    }

    public func delete(id: UUID) {
        entries.removeAll { $0.id == id }
        saveToDisk()
    }

    public func entry(byId id: UUID) -> LibraryEntry? {
        entries.first { $0.id == id }
    }
}
