import SwiftUI

/// Steam 风格的拼豆作品库：支持多作品永久保存、收藏星标、分类筛选、海报墙与大按钮详情页
public struct BeadLibraryView: View {
    @ObservedObject var vm: StudioViewModel
    @ObservedObject var store: ProjectLibraryStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var selectedFilter: LibraryFilter = .all
    @State private var searchText: String = ""
    @State private var selectedEntryId: UUID? = nil
    @State private var mobileDetailEntry: LibraryEntry? = nil

    @State private var renamingEntry: LibraryEntry? = nil
    @State private var renameDraft: String = ""
    @State private var entryPendingDelete: LibraryEntry? = nil

    public init(vm: StudioViewModel) {
        self.vm = vm
        self._store = ObservedObject(wrappedValue: vm.libraryStore)
    }

    private var isCompact: Bool {
        #if os(iOS)
        return horizontalSizeClass == .compact
        #else
        return false
        #endif
    }

    private var filteredEntries: [LibraryEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.entries.filter { entry in
            switch selectedFilter {
            case .all: break
            case .favorites: if !entry.isFavorite { return false }
            case .inProgress: if entry.status != .inProgress { return false }
            case .completed: if entry.status != .ironed { return false }
            case .templates: return false
            }
            if q.isEmpty { return true }
            return entry.project.title.lowercased().contains(q)
                || entry.project.brand.rawValue.lowercased().contains(q)
        }
    }

    private var selectedDesktopEntry: LibraryEntry? {
        if let sid = selectedEntryId, let match = filteredEntries.first(where: { $0.id == sid }) {
            return match
        }
        if let current = filteredEntries.first(where: { $0.id == vm.activeLibraryEntryId }) {
            return current
        }
        return filteredEntries.first
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidAmbientBackground(style: .studio)

                Group {
                    if isCompact {
                        compactPosterWallLayout
                    } else {
                        desktopSteamSplitLayout
                    }
                }
            }
            .navigationTitle("我的拼豆库")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            vm.showNewBoardSheet = true
                        }
                    } label: {
                        Label("新建作品", systemImage: "plus")
                            .fontWeight(.bold)
                    }
                }
            }
            .sheet(item: $mobileDetailEntry) { entry in
                NavigationStack {
                    steamDetailView(for: entry)
                        .navigationTitle(entry.project.title)
                        #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                        #endif
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { mobileDetailEntry = nil }
                            }
                        }
                }
            }
            .alert("重命名作品", isPresented: Binding(
                get: { renamingEntry != nil },
                set: { if !$0 { renamingEntry = nil } }
            )) {
                TextField("输入新名称", text: $renameDraft)
                Button("取消", role: .cancel) { renamingEntry = nil }
                Button("保存") {
                    if let target = renamingEntry {
                        store.rename(id: target.id, newTitle: renameDraft)
                        if vm.activeLibraryEntryId == target.id {
                            vm.project.title = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                        if mobileDetailEntry?.id == target.id {
                            mobileDetailEntry = store.entry(byId: target.id)
                        }
                    }
                    renamingEntry = nil
                }
            }
            .confirmationDialog(
                "确认从作品库删除「\(entryPendingDelete?.project.title ?? "")」？",
                isPresented: Binding(
                    get: { entryPendingDelete != nil },
                    set: { if !$0 { entryPendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("永久删除", role: .destructive) {
                    if let target = entryPendingDelete {
                        if mobileDetailEntry?.id == target.id { mobileDetailEntry = nil }
                        vm.deleteLibraryEntry(target)
                    }
                    entryPendingDelete = nil
                }
                Button("取消", role: .cancel) { entryPendingDelete = nil }
            }
        }
        #if os(macOS)
        .frame(minWidth: 880, minHeight: 580)
        #endif
        .onAppear {
            if selectedEntryId == nil {
                selectedEntryId = vm.activeLibraryEntryId
            }
        }
    }

    // MARK: - iPad / Mac 经典 Steam 左右分栏布局
    private var desktopSteamSplitLayout: some View {
        HStack(spacing: 0) {
            // 左侧：分类与作品列表栏
            VStack(spacing: 10) {
                // 搜索框
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索作品名称 / 品牌", text: $searchText)
                        .textFieldStyle(.plain)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .liquidGlassCapsule(interactive: true)
                .padding(.horizontal, 12)
                .padding(.top, 12)

                // 分类筛选标签
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(LibraryFilter.allCases) { f in
                            filterChip(f)
                        }
                    }
                    .padding(.horizontal, 12)
                }

                Divider()

                // 列表内容
                if selectedFilter == .templates {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(BuiltinTemplate.all) { tpl in
                                templateRowCard(tpl)
                            }
                        }
                        .padding(10)
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 5) {
                            ForEach(filteredEntries) { entry in
                                let isSelected = (selectedDesktopEntry?.id == entry.id)
                                Button {
                                    selectedEntryId = entry.id
                                } label: {
                                    HStack(spacing: 10) {
                                        BeadThumbnailCanvas(project: entry.project)
                                            .frame(width: 40, height: 40)
                                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))

                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 4) {
                                                Text(entry.project.title)
                                                    .font(.subheadline.weight(isSelected ? .bold : .medium))
                                                    .lineLimit(1)
                                                if entry.isFavorite {
                                                    Image(systemName: "star.fill")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(.yellow)
                                                }
                                            }
                                            HStack(spacing: 6) {
                                                Text("\(entry.project.cols)×\(entry.project.rows)")
                                                Text("·")
                                                Text("\(entry.project.totalBeadCount)颗")
                                                if entry.id == vm.activeLibraryEntryId {
                                                    Text("当前")
                                                        .font(.system(size: 9, weight: .bold))
                                                        .padding(.horizontal, 5)
                                                        .padding(.vertical, 1)
                                                        .background(Color.green.opacity(0.2), in: Capsule())
                                                        .foregroundStyle(.green)
                                                }
                                            }
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                    }
                                    .padding(8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9)
                                            .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 8)
                    }
                }
            }
            .frame(width: 274)
            .liquidGlassCard(cornerRadius: 22)
            .padding(.leading, 10)
            .padding(.vertical, 10)

            Divider()

            // 右侧：Steam 风格 Hero 详情页或官方模板画廊
            if selectedFilter == .templates {
                templatesWallView
            } else if let entry = selectedDesktopEntry {
                steamDetailView(for: entry)
            } else {
                ContentUnavailableView(
                    "暂无匹配的作品",
                    systemImage: "square.grid.2x2",
                    description: Text("点击右上角「新建作品」或切到「官方模板」添加作品入库。")
                )
            }
        }
    }

    // MARK: - iPhone 手机端 Steam 封面海报墙布局
    private var compactPosterWallLayout: some View {
        VStack(spacing: 0) {
            // 搜索框与分类胶囊条
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索我的拼豆作品…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 14)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(LibraryFilter.allCases) { f in
                            filterChip(f)
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }
            .padding(.vertical, 10)
            .background(.bar)

            Divider()

            if selectedFilter == .templates {
                templatesWallView
            } else if filteredEntries.isEmpty {
                ContentUnavailableView(
                    "这个分类下还没有作品",
                    systemImage: "tray",
                    description: Text("新建作品、用图片转拼豆，或去「官方模板」一键入库吧！")
                )
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)
                        ],
                        spacing: 12
                    ) {
                        ForEach(filteredEntries) { entry in
                            posterCard(for: entry)
                        }
                    }
                    .padding(14)
                }
            }
        }
    }

    // MARK: - 单个 Steam 海报封面卡片
    private func posterCard(for entry: LibraryEntry) -> some View {
        let isCurrent = (entry.id == vm.activeLibraryEntryId)
        return Button {
            mobileDetailEntry = entry
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    BeadThumbnailCanvas(project: entry.project)
                        .frame(height: 132)
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.14, green: 0.17, blue: 0.24),
                                    Color(red: 0.20, green: 0.24, blue: 0.34)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 12)
                        )

                    HStack(spacing: 4) {
                        if entry.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.yellow)
                                .padding(5)
                                .background(.black.opacity(0.45), in: Circle())
                        }
                        if isCurrent {
                            Text("当前")
                                .font(.system(size: 10, weight: .heavy))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.green, in: Capsule())
                                .foregroundStyle(.white)
                        }
                    }
                    .padding(7)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.project.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack {
                        Text("\(entry.project.cols)×\(entry.project.rows) · \(entry.project.totalBeadCount)颗")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(entry.status.rawValue)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(entry.status.badgeColor)
                    }

                    // Steam 风格底部进度条
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.1))
                            Capsule()
                                .fill(entry.status == .ironed ? Color.green : Color.blue)
                                .frame(width: max(6, geo.size.width * entry.progressRatio))
                        }
                    }
                    .frame(height: 4)
                    .padding(.top, 2)
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isCurrent ? Color.green.opacity(0.65) : Color.primary.opacity(0.06), lineWidth: isCurrent ? 1.8 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Steam 经典作品详情页（大横幅 + 绿色「继续拼豆」主按钮 + 数据栏）
    private func steamDetailView(for entry: LibraryEntry) -> some View {
        let phys = BlueprintExporter.physicalSizeDescription(cols: entry.project.cols, rows: entry.project.rows)
        let latest = store.entry(byId: entry.id) ?? entry

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Hero 大海报横幅
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(
                        colors: [
                            Color(red: 0.10, green: 0.13, blue: 0.20),
                            Color(red: 0.18, green: 0.24, blue: 0.36),
                            Color(red: 0.12, green: 0.16, blue: 0.25)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    HStack {
                        Spacer()
                        BeadThumbnailCanvas(project: latest.project)
                            .frame(width: isCompact ? 190 : 250, height: isCompact ? 190 : 230)
                            .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
                        Spacer()
                    }
                    .padding(.vertical, 20)

                    // 左下角标题与状态徽章
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Label(latest.status.rawValue, systemImage: latest.status.iconName)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(latest.status.badgeColor, in: Capsule())
                                .foregroundStyle(.white)

                            Text(latest.project.brand.displayName)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.white.opacity(0.18), in: Capsule())
                                .foregroundStyle(.white)
                        }

                        Text(latest.project.title)
                            .font(.title2.weight(.heavy))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                    }
                    .padding(16)
                }
                .frame(height: isCompact ? 240 : 270)
                .clipShape(RoundedRectangle(cornerRadius: 18))

                // Steam 标志性操作按钮栏
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            mobileDetailEntry = nil
                            vm.openLibraryEntry(latest, targetModule: .simulator, stage: .pegboard)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "play.fill")
                                Text(latest.project.totalBeadCount > 0 ? "继续拼豆" : "开始拼豆")
                                    .lineLimit(1)
                            }
                            .font(.headline.weight(.heavy))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(
                                LinearGradient(
                                    colors: [Color(red: 0.24, green: 0.72, blue: 0.24), Color(red: 0.14, green: 0.58, blue: 0.18)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                in: RoundedRectangle(cornerRadius: 12)
                            )
                            .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)

                        Button {
                            store.toggleFavorite(id: latest.id)
                            if mobileDetailEntry?.id == latest.id {
                                mobileDetailEntry = store.entry(byId: latest.id)
                            }
                        } label: {
                            Image(systemName: latest.isFavorite ? "star.fill" : "star")
                                .font(.title3)
                                .frame(width: 48, height: 48)
                                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(latest.isFavorite ? .yellow : .primary)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        quickActionPill("去熨烫成型", icon: "flame.fill", tint: .orange) {
                            mobileDetailEntry = nil
                            vm.openLibraryEntry(latest, targetModule: .simulator, stage: .ironing)
                        }
                        quickActionPill("带色号施工图", icon: "number.square.fill", tint: .teal) {
                            mobileDetailEntry = nil
                            vm.openLibraryEntry(latest, targetModule: .realWorldTools, realSection: .codedPattern)
                        }
                        quickActionPill("备料与导出", icon: "list.clipboard.fill", tint: .blue) {
                            mobileDetailEntry = nil
                            vm.openLibraryEntry(latest, targetModule: .realWorldTools, realSection: .materialsExport)
                        }
                    }
                }

                // 统计信息格（类 Steam 游玩时长 / 成就数卡片）
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)
                    ],
                    spacing: 10
                ) {
                    statCard("总拼豆颗数", value: "\(latest.project.totalBeadCount) 颗", icon: "circle.grid.3x3.fill", color: .blue)
                    statCard("使用色号", value: "\(latest.colorKindCount) 种", icon: "paintpalette.fill", color: .purple)
                    statCard("网格 / 实物", value: "\(latest.project.cols)×\(latest.project.rows) (\(phys.standard5mm))", icon: "ruler.fill", color: .orange)
                    statCard("最近编辑", value: latest.formattedUpdatedDate, icon: "clock.fill", color: .green)
                }

                // 管理操作区（重命名、复制、删除）
                HStack(spacing: 10) {
                    Button {
                        renameDraft = latest.project.title
                        renamingEntry = latest
                    } label: {
                        Label("重命名", systemImage: "pencil")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)

                    Button {
                        vm.duplicateLibraryEntry(latest)
                    } label: {
                        Label("复制副本", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)

                    Button(role: .destructive) {
                        entryPendingDelete = latest
                    } label: {
                        Label("删除", systemImage: "trash")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
        }
    }

    // MARK: - 官方模板分区（「入库」即可开拼）
    private var templatesWallView: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 190), spacing: 14)],
                spacing: 14
            ) {
                ForEach(BuiltinTemplate.all) { tpl in
                    let proj = tpl.build()
                    VStack(alignment: .leading, spacing: 10) {
                        BeadThumbnailCanvas(project: proj)
                            .frame(height: 140)
                            .frame(maxWidth: .infinity)
                            .padding(10)
                            .background(
                                LinearGradient(
                                    colors: [Color(red: 0.16, green: 0.19, blue: 0.27), Color(red: 0.23, green: 0.27, blue: 0.38)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: RoundedRectangle(cornerRadius: 12)
                            )

                        Text(tpl.name)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                        Text(tpl.description)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)

                        Button {
                            vm.addTemplateToLibraryAndOpen(tpl)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus.circle.fill")
                                Text("添加到库并开拼")
                                    .lineLimit(1)
                            }
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .padding(16)
        }
    }

    private func templateRowCard(_ tpl: BuiltinTemplate) -> some View {
        Button {
            vm.addTemplateToLibraryAndOpen(tpl)
        } label: {
            HStack(spacing: 10) {
                BeadThumbnailCanvas(project: tpl.build())
                    .frame(width: 38, height: 38)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 2) {
                    Text(tpl.name).font(.subheadline.weight(.semibold))
                    Text(tpl.category).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "plus.circle.fill").foregroundStyle(Color.accentColor)
            }
            .padding(8)
            .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }

    private func filterChip(_ f: LibraryFilter) -> some View {
        let active = (selectedFilter == f)
        return Button {
            withAnimation(.snappy(duration: 0.2)) {
                selectedFilter = f
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: f.iconName)
                    .font(.system(size: 11, weight: .bold))
                Text(f.rawValue)
                    .lineLimit(1)
            }
            .font(.caption.weight(active ? .bold : .medium))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(active ? Color.accentColor : Color.primary.opacity(0.07), in: Capsule())
            .foregroundStyle(active ? .white : .primary)
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.plain)
    }

    private func quickActionPill(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                Text(title)
                    .lineLimit(1)
            }
            .font(.caption.weight(.bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }

    private func statCard(_ title: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Text(value).font(.caption.weight(.bold)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// 轻量高速拼豆作品缩略图渲染组件（供作品库海报墙与侧栏列表使用）
public struct BeadThumbnailCanvas: View {
    public let project: BeadProject

    public init(project: BeadProject) {
        self.project = project
    }

    public var body: some View {
        Canvas { context, size in
            let cols = max(1, project.cols)
            let rows = max(1, project.rows)
            let pad: CGFloat = 4
            let availW = max(8, size.width - pad * 2)
            let availH = max(8, size.height - pad * 2)
            let cell = min(availW / CGFloat(cols), availH / CGFloat(rows))
            let bw = cell * CGFloat(cols)
            let bh = cell * CGFloat(rows)
            let ox = (size.width - bw) * 0.5
            let oy = (size.height - bh) * 0.5

            let palette = BeadPaletteLibrary.shared
            for r in 0..<rows {
                let y = oy + CGFloat(r) * cell
                for c in 0..<cols {
                    guard let bid = project.cells[r][c],
                          let bead = palette.color(byId: bid) else { continue }
                    let x = ox + CGFloat(c) * cell
                    let fusion = CGFloat(project.fusionGrid[r][c])
                    let inset = cell * (0.08 * (1.0 - fusion))
                    let rect = CGRect(x: x + inset, y: y + inset, width: cell - inset * 2, height: cell - inset * 2)
                    let corner = rect.width * (0.5 * (1.0 - fusion) + 0.14 * fusion)
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: max(0.5, corner)),
                        with: .color(bead.color)
                    )
                }
            }
        }
    }
}
