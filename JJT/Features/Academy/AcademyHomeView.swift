import SwiftUI

// MARK: - 学园首页（对齐安卓 AcademyListScreen.kt）

/// 已选筛选标签（类型化，避免类别 code 与难度 L{n} 冲突）
enum AcademyFilterTag: Identifiable, Equatable {
    case category(code: String, label: String)
    case level(rank: Int, label: String)

    var id: String {
        switch self {
        case .category(let code, _): return "category:\(code)"
        case .level(let rank, _): return "level:\(rank)"
        }
    }

    var label: String {
        switch self {
        case .category(_, let label): return label
        case .level(_, let label): return label
        }
    }
}

struct AcademyTeacherTarget: Identifiable {
    let id: Int64
}

struct AcademyHomeView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = AcademyListViewModel()
    @State private var filtersOpen = false
    @State private var teacherTarget: AcademyTeacherTarget?
    @State private var showMyUnlocks = false

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                QuizTopBar(
                    title: "学园",
                    subtitle: "ACADEMY",
                    onBack: onBack,
                    actionIcon: "bag",
                    onAction: { showMyUnlocks = true }
                )
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                searchField
                filterRow
                listContent
            }

            if filtersOpen && (!vm.categories.isEmpty || !vm.levels.isEmpty) {
                AcademyFilterSheet(
                    categories: vm.categories,
                    levels: vm.levels,
                    selectedCategories: vm.selectedCategories,
                    selectedLevels: vm.selectedLevels,
                    resultCount: vm.items.count,
                    onToggleCategory: { vm.toggleCategory($0) },
                    onToggleLevel: { vm.toggleLevel($0) },
                    onClear: {
                        vm.clearFilters()
                        vm.applyFilters()
                        filtersOpen = false
                    },
                    onViewResult: {
                        vm.applyFilters()
                        filtersOpen = false
                    },
                    onClose: { filtersOpen = false }
                )
                .zIndex(1)
            }
        }
        .task { vm.loadInitialIfNeeded() }
        .onDisappear { vm.cancelInFlight() }
        .fullScreenCover(item: $teacherTarget) { target in
            AcademyClassroomView(teacherUserId: target.id)
        }
        .fullScreenCover(isPresented: $showMyUnlocks) {
            MyUnlocksView()
        }
        .jjtPageGestures()
    }

    // MARK: - 搜索框

    private var searchField: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                // 占位文案保持稳定存在（用透明度切换），避免 TextField 结构身份变化导致失焦
                Text("搜索课程、老师或合作绳模")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.35))
                    .lineLimit(1)
                    .opacity(vm.keyword.isEmpty ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                TextField("", text: $vm.keyword)
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                    .tint(Noir.crimsonHot)
                    .submitLabel(.search)
                    .onSubmit { vm.submitSearch() }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("搜索课程、老师或合作绳模")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !vm.keyword.isEmpty {
                Button { vm.submitSearch() } label: {
                    Text("搜索")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("搜索")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - 筛选行

    private var filterRow: some View {
        let tags = vm.activeFilterTags
        let activeCount = vm.activeFilterCount
        return HStack(spacing: 10) {
            Button {
                jjtDismissKeyboard()
                filtersOpen.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text("☰")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                    Text("筛选课程")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.ivory)
                    if activeCount > 0 {
                        CountBadge(count: activeCount, background: Noir.crimson)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(filtersOpen ? Noir.crimson.opacity(0.25) : Color.white.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(filtersOpen ? Noir.crimson.opacity(0.55) : Noir.hairlineGold, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("筛选课程")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if tags.isEmpty {
                        Text("按课程内容与难度筛选")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.35))
                    } else {
                        ForEach(tags) { tag in
                            Button {
                                vm.removeFilterTag(tag)
                            } label: {
                                HStack(spacing: 3) {
                                    Text(tag.label)
                                        .font(.system(size: 10))
                                        .foregroundStyle(Noir.goldLight)
                                        .lineLimit(1)
                                    Text("×")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color.white.opacity(0.6))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Noir.crimson.opacity(0.22))
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    // MARK: - 列表区

    @ViewBuilder
    private var listContent: some View {
        if vm.loading {
            ProgressView()
                .tint(Noir.gold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if vm.items.isEmpty {
            VStack(spacing: 12) {
                if vm.academyDisabled {
                    Text("学园暂未开放")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.4))
                } else if let error = vm.error {
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.4))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Button {
                        vm.retry()
                    } label: {
                        Text("重试")
                            .font(.system(size: 12))
                            .foregroundStyle(Noir.goldLight)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.white.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Noir.hairlineGold, lineWidth: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("重试")
                } else {
                    Text("暂无老师，稍后再来看看")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.4))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            teacherGrid
        }
    }

    private var teacherGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10)
                ],
                spacing: 10
            ) {
                ForEach(Array(vm.items.enumerated()), id: \.offset) { index, item in
                    TeacherCard(item: item) {
                        openTeacher(item)
                    }
                    .onAppear {
                        if index == vm.items.count - 1 {
                            vm.loadMore()
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if vm.loadingMore {
                ProgressView()
                    .tint(Noir.gold)
                    .padding(.vertical, 12)
            } else if vm.loadMoreError != nil {
                Button {
                    vm.retryLoadMore()
                } label: {
                    Text("加载失败，点击重试")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollDismissesKeyboard(.interactively)
    }

    private func openTeacher(_ item: AcademyTeacherListItem) {
        guard let id = item.teacher?.id, id > 0 else { return }
        teacherTarget = AcademyTeacherTarget(id: id)
    }
}

// MARK: - ViewModel（对齐安卓 AcademyListViewModel）

@MainActor
final class AcademyListViewModel: ObservableObject {

    static let pageSize = 20

    @Published var keyword = ""
    @Published var selectedCategories: Set<String> = []
    @Published var selectedLevels: Set<Int> = []
    @Published var categories: [AcademyCategory] = []
    @Published var levels: [AcademyLevel] = []
    @Published var items: [AcademyTeacherListItem] = []
    @Published var total = 0
    @Published var pageNo = 1
    @Published var loading = true
    @Published var loadingMore = false
    @Published var error: String?
    @Published var loadMoreError: String?
    @Published var academyDisabled = false

    private var hasLoaded = false
    private var endReached = false
    private var generation = 0
    private var firstPageTask: Task<Void, Never>?
    private var loadMoreTask: Task<Void, Never>?
    /// 上次实际应用到列表的查询条件快照（loadMore 只能沿用它，不能读编辑中的 UI 状态）
    private var appliedKeyword: String?
    private var appliedCategories: [String] = []
    private var appliedLevels: [Int] = []

    var activeFilterCount: Int {
        selectedCategories.count + selectedLevels.count
    }

    /// 按服务端 categories / levels 原始顺序生成已选标签（标签文案用 name）
    var activeFilterTags: [AcademyFilterTag] {
        var tags: [AcademyFilterTag] = []
        for category in categories {
            guard let code = category.code, !code.isEmpty,
                  selectedCategories.contains(code) else { continue }
            tags.append(.category(code: code, label: Self.categoryLabel(category)))
        }
        for level in levels {
            guard let rank = level.rank, selectedLevels.contains(rank) else { continue }
            tags.append(.level(rank: rank, label: Self.levelLabel(level)))
        }
        return tags
    }

    static func categoryLabel(_ category: AcademyCategory) -> String {
        let name = (category.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        return (category.code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func levelLabel(_ level: AcademyLevel) -> String {
        let name = (level.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        if let rank = level.rank { return "L\(rank)" }
        return (level.code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 加载 / 搜索 / 筛选

    func loadInitialIfNeeded() {
        guard !hasLoaded else { return }
        hasLoaded = true
        reload()
    }

    func submitSearch() {
        reload()
    }

    func applyFilters() {
        reload()
    }

    func retry() {
        reload()
    }

    func toggleCategory(_ code: String) {
        if selectedCategories.contains(code) {
            selectedCategories.remove(code)
        } else {
            selectedCategories.insert(code)
        }
    }

    func toggleLevel(_ rank: Int) {
        if selectedLevels.contains(rank) {
            selectedLevels.remove(rank)
        } else {
            selectedLevels.insert(rank)
        }
    }

    func removeFilterTag(_ tag: AcademyFilterTag) {
        switch tag {
        case .category(let code, _):
            toggleCategory(code)
        case .level(let rank, _):
            toggleLevel(rank)
        }
    }

    /// 仅清空已选条件，不主动请求（确认/清空按钮流程由调用方触发 reload）
    func clearFilters() {
        selectedCategories = []
        selectedLevels = []
    }

    /// 页面关闭/销毁时取消在途请求并让旧响应失效
    func cancelInFlight() {
        let hadFirstPageInFlight = firstPageTask != nil
        generation += 1
        firstPageTask?.cancel()
        firstPageTask = nil
        loadMoreTask?.cancel()
        loadMoreTask = nil
        loading = false
        loadingMore = false
        // 首屏/重载被取消且列表为空时允许下次出现重新加载
        if hadFirstPageInFlight && items.isEmpty {
            hasLoaded = false
        }
    }

    /// 回到第 1 页重载（搜索 / 应用筛选 / 清空 / 重试共用）；旧在途请求以 generation 丢弃
    func reload() {
        generation += 1
        let gen = generation
        firstPageTask?.cancel()
        loadMoreTask?.cancel()
        loadMoreTask = nil

        appliedKeyword = normalizedKeyword
        appliedCategories = Array(selectedCategories).sorted()
        appliedLevels = Array(selectedLevels).sorted()
        let keywordSnapshot = appliedKeyword
        let categorySnapshot = appliedCategories
        let levelSnapshot = appliedLevels

        items = []
        total = 0
        pageNo = 1
        endReached = false
        loading = true
        loadingMore = false
        error = nil
        loadMoreError = nil
        academyDisabled = false

        firstPageTask = Task { [weak self] in
            guard let self else { return }
            do {
                let filters = try await AcademyAPI.filters()
                guard !Task.isCancelled, gen == self.generation else { return }
                self.categories = filters.categories
                self.levels = filters.levels
                guard filters.enabled else {
                    self.academyDisabled = true
                    self.items = []
                    self.total = 0
                    self.pageNo = 1
                    self.endReached = true
                    self.loading = false
                    self.firstPageTask = nil
                    return
                }

                let result = try await AcademyAPI.teacherList(
                    keyword: keywordSnapshot,
                    categoryCodes: categorySnapshot,
                    levelRanks: levelSnapshot,
                    pageNo: 1,
                    pageSize: Self.pageSize
                )
                guard !Task.isCancelled, gen == self.generation else { return }
                let list = result.list ?? []
                self.items = list
                self.pageNo = 1
                self.total = result.total ?? list.count
                self.endReached = result.total == nil
                    || list.isEmpty
                    || list.count < Self.pageSize
                    || list.count >= self.total
                self.academyDisabled = false
                self.error = nil
                self.loading = false
                self.firstPageTask = nil
            } catch {
                guard gen == self.generation else { return }
                self.loading = false
                self.firstPageTask = nil
                if Task.isCancelled || error is CancellationError { return }
                self.error = Self.errorMessage(error)
            }
        }
    }

    /// 触底加载下一页（最后一项 onAppear 触发；加载中/已结束/待重试错误不重复触发）
    func loadMore() {
        guard !loading,
              !loadingMore,
              loadMoreTask == nil,
              loadMoreError == nil,
              !academyDisabled,
              error == nil,
              !endReached,
              items.count < total else { return }

        let nextPage = pageNo + 1
        let gen = generation
        // 分页必须沿用当前列表所对应的已应用条件，避免未确认的搜索/筛选污染下一页
        let keywordSnapshot = appliedKeyword
        let categorySnapshot = appliedCategories
        let levelSnapshot = appliedLevels

        loadingMore = true
        loadMoreError = nil

        loadMoreTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await AcademyAPI.teacherList(
                    keyword: keywordSnapshot,
                    categoryCodes: categorySnapshot,
                    levelRanks: levelSnapshot,
                    pageNo: nextPage,
                    pageSize: Self.pageSize
                )
                guard !Task.isCancelled, gen == self.generation else { return }
                let list = result.list ?? []
                self.items.append(contentsOf: list)
                self.pageNo = nextPage
                if let serverTotal = result.total {
                    self.total = serverTotal
                }
                if list.isEmpty || list.count < Self.pageSize || self.items.count >= self.total {
                    self.endReached = true
                }
                self.loadingMore = false
                self.loadMoreError = nil
                self.loadMoreTask = nil
            } catch {
                guard gen == self.generation else { return }
                self.loadingMore = false
                self.loadMoreTask = nil
                if Task.isCancelled || error is CancellationError { return }
                self.loadMoreError = Self.errorMessage(error)
            }
        }
    }

    func retryLoadMore() {
        guard !loading, !loadingMore, loadMoreTask == nil else { return }
        loadMoreError = nil
        loadMore()
    }

    private var normalizedKeyword: String? {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func errorMessage(_ error: Error) -> String {
        let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? "加载失败，请稍后重试" : message
    }
}

// MARK: - 老师卡（对齐安卓 TeacherCard）

private struct TeacherCard: View {

    let item: AcademyTeacherListItem
    let onTap: () -> Void

    var body: some View {
        let teacher = item.teacher
        let coursesCount = item.courses?.count ?? 0
        let partners = item.partners ?? []
        let eventCount = item.eventCount ?? 0
        let bio = teacher?.teacherBio ?? ""

        Button(action: onTap) {
            VStack(spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    Color.clear
                        .aspectRatio(4.0 / 5.0, contentMode: .fit)
                        .overlay {
                            WebImage(url: webImageURL(item.courses?.first?.coverImage)) { Noir.noir2 }
                        }
                        .clipped()

                    if !partners.isEmpty {
                        HStack(spacing: 0) {
                            ForEach(Array(partners.prefix(3).enumerated()), id: \.offset) { _, partner in
                                AppAvatar(url: partner.user?.avatar, size: 20)
                            }
                            Spacer().frame(width: 4)
                            Text("绳模 \(partners.count)")
                                .font(.system(size: 9))
                                .foregroundStyle(Noir.goldLight)
                                .lineLimit(1)
                        }
                        .padding(.leading, 3)
                        .padding(.trailing, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.black.opacity(0.72)))
                        .padding(8)
                    }
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text(teacher?.nickname ?? "")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if !bio.isEmpty {
                        Text(bio)
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .padding(.top, 5)
                    }

                    Text("课程 \(coursesCount) 门 · 合作绳模 \(partners.count) 位")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.white.opacity(0.35))
                        .padding(.top, 6)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(eventCount > 0 ? Noir.gold : Color.white.opacity(0.3))
                            .frame(width: 5, height: 5)
                        Text(eventCount > 0 ? "近期 \(eventCount) 场约场" : "暂无近期约场")
                            .font(.system(size: 9))
                            .foregroundStyle(eventCount > 0 ? Noir.gold : Color.white.opacity(0.3))
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 筛选弹层（对齐安卓 AcademyFilterSheet）

private struct AcademyFilterSheet: View {

    let categories: [AcademyCategory]
    let levels: [AcademyLevel]
    let selectedCategories: Set<String>
    let selectedLevels: Set<Int>
    let resultCount: Int
    let onToggleCategory: (String) -> Void
    let onToggleLevel: (Int) -> Void
    let onClear: () -> Void
    let onViewResult: () -> Void
    let onClose: () -> Void

    private var sheetBackground: Color {
        Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x1A / 255)
    }

    private var bottomSafeInset: CGFloat {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
            .windows.first?.safeAreaInsets.bottom ?? 0
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.55)
                .contentShape(Rectangle())
                .onTapGesture { onClose() }

            sheet
        }
        .ignoresSafeArea()
    }

    private var sheet: some View {
        ViewThatFits(in: .vertical) {
            contentBody
            ScrollView(.vertical, showsIndicators: false) {
                contentBody
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, bottomSafeInset)
        .background(sheetBackground)
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 28,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 28
            )
        )
    }

    private var contentBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("课程筛选条件")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Noir.ivory)
            Spacer().frame(height: 14)

            if !categories.isEmpty {
                Text("课程内容")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.45))
                Spacer().frame(height: 8)
                FlowRow(spacing: 8) {
                    ForEach(Array(categories.enumerated()), id: \.offset) { _, category in
                        categoryChip(category)
                    }
                }
                Spacer().frame(height: 16)
            }

            if !levels.isEmpty {
                Text("适合难度")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.45))
                Spacer().frame(height: 8)
                FlowRow(spacing: 8) {
                    ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                        levelChip(level)
                    }
                }
            }

            Spacer().frame(height: 20)
            HStack(spacing: 10) {
                Spacer(minLength: 0)
                Button(action: onClear) {
                    Text("清空条件")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Noir.hairlineGold, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                Button(action: onViewResult) {
                    Text("查看 \(resultCount) 门课程")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Noir.crimson))
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func categoryChip(_ category: AcademyCategory) -> some View {
        let code = category.code ?? ""
        return AcademyFilterChip(
            label: AcademyListViewModel.categoryLabel(category),
            isSelected: !code.isEmpty && selectedCategories.contains(code),
            onTap: {
                if !code.isEmpty { onToggleCategory(code) }
            }
        )
    }

    private func levelChip(_ level: AcademyLevel) -> some View {
        let rank = level.rank
        return AcademyFilterChip(
            label: AcademyListViewModel.levelLabel(level),
            isSelected: rank.map { selectedLevels.contains($0) } ?? false,
            onTap: {
                if let rank { onToggleLevel(rank) }
            }
        )
    }
}

private struct AcademyFilterChip: View {

    let label: String
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                if isSelected {
                    Text("✓")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.goldLight)
                }
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(isSelected ? Noir.goldPale : Color.white.opacity(0.6))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected
                          ? Color(red: 0x3A / 255, green: 0x19 / 255, blue: 0x23 / 255)
                          : Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Noir.crimsonHot : Color.white.opacity(0.1), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}
