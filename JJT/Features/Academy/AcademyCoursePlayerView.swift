import AVKit
import SwiftUI

// MARK: - 课程播放页（对齐安卓 CoursePlayerScreen.kt）

/// 全屏打开课程播放页的目标包装（fullScreenCover(item:) 需要 Identifiable）
struct AcademyCourseTarget: Identifiable {
    let id: Int64
}

/// 课程播放页：真实数据 + 付费解锁 + 收藏。
///
/// 价格与解锁态由后端 `/course/{id}` 下发（服务端已把「整套已购」合成进每个视频 unlocked，
/// 并已按 resolveLessonPrice 算好 price / singleTotal / saving），客户端只渲染，不自行重算。
struct AcademyCoursePlayerView: View {

    let courseId: Int64
    var onBack: (() -> Void)? = nil

    @StateObject private var vm = AcademyCoursePlayerViewModel()
    @StateObject private var payGuard = PayPasswordGuard()
    @State private var showPaySettings = false
    @State private var showRecharge = false

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                QuizTopBar(title: "课程播放", subtitle: "PLAY", onBack: onBack)
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                content
            }

            if let toast = vm.toast {
                toastOverlay(toast)
            }
        }
        .task(id: courseId) {
            await vm.load(courseId: courseId)
        }
        // 支付密码守卫（付费解锁）；余额不足 → 充值引导；未设置 → 去设置
        .payPasswordGuard(payGuard) {
            showPaySettings = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .jjtInsufficientBalance)) { _ in
            showRecharge = true
        }
        .fullScreenCover(isPresented: $showPaySettings) {
            PayPasswordSettingsView()
        }
        .fullScreenCover(isPresented: $showRecharge) {
            CoinRechargeView()
        }
        .jjtPageGestures()
    }

    // MARK: - 状态分发

    @ViewBuilder
    private var content: some View {
        if vm.loading {
            ProgressView()
                .tint(Noir.gold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let detail = vm.detail {
            detailContent(detail)
        } else if let error = vm.error {
            errorContent(error)
        } else {
            Text("暂无内容")
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.4))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func errorContent(_ message: String) -> some View {
        VStack(spacing: 12) {
            Text(message)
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 详情内容

    private func detailContent(_ detail: AcademyCourseDetail) -> some View {
        let lessons = detail.lessons ?? []
        let course = detail.course
        let packagePrice = course?.packagePrice ?? 0
        let saving = detail.saving ?? 0
        let current = vm.currentLesson
        // 多视频照常展示列表；单视频仅当不开放整套购买且该视频需付费解锁时展示列表（提供解锁入口）
        let showsLessonList = lessons.count > 1
            || lessons.contains(where: { !vm.isUnlocked($0) && ($0.price ?? 0) > 0 })

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                playerArea(detail: detail, current: current)

                titleRow(detail: detail, current: current, lessons: lessons)

                if !vm.ownedAll && packagePrice > 0 {
                    packageBar(packagePrice: packagePrice, saving: saving, lessonCount: lessons.count)
                }

                if showsLessonList {
                    lessonList(lessons)
                }

                Spacer().frame(height: 24)

                Text("课程解锁为真实扣费，兔币按老师 50% / 平台 50% 分账。已购课程不受下架影响，可随时回看。")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.32))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 播放区（16:10 满宽）

    private func playerArea(detail: AcademyCourseDetail, current: AcademyLessonItem?) -> some View {
        let rawVideoURL = (current?.lesson?.videoUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // 复用 WebImage 的 URL 归一化：绝对地址原样、相对路径补 API 域名（与 VideoFeedView 播放视频一致）
        let videoURL = webImageURL(rawVideoURL)
        // 未解锁但免费试看（price==0）可播放；已解锁以服务端 unlocked（含整套已购合成）为准
        let canWatch = current.map { vm.isUnlocked($0) || ($0.price ?? 0) == 0 } ?? false
        let playable = current != nil && canWatch && videoURL != nil
        let identity = "\(vm.currentIndex)-\(current?.lesson?.id ?? 0)"

        return Color.clear
            .aspectRatio(16.0 / 10.0, contentMode: .fit)
            .overlay {
                if playable, let url = videoURL {
                    // 切换视频/索引变化时按 .id 重建子视图：旧播放器 onDisappear 停播释放，新播放器重新起播
                    AcademyLessonVideoPlayer(
                        url: url,
                        active: !showPaySettings && !showRecharge
                    )
                    .id(identity)
                } else {
                    lockedCover(detail: detail, current: current)
                }
            }
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func lockedCover(detail: AcademyCourseDetail, current: AcademyLessonItem?) -> some View {
        let poster = nonEmpty(current?.lesson?.poster) ?? detail.course?.coverImage
        return ZStack {
            WebImage(url: webImageURL(poster)) { Noir.noir2 }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Color.black.opacity(0.55)

            VStack(spacing: 0) {
                Text("🔒")
                    .font(.system(size: 26))
                Text("付费视频")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Noir.goldLight)
                Text("解锁后观看完整内容")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 标题 + 收藏

    private func titleRow(detail: AcademyCourseDetail, current: AcademyLessonItem?, lessons: [AcademyLessonItem]) -> some View {
        let favorited = vm.isCurrentFavorited
        let duration = current?.lesson?.duration ?? ""
        let subtitle = "第 \(vm.currentIndex + 1) / \(lessons.count) 个视频 · \(duration)"

        return HStack(alignment: .center, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(detail.course?.title ?? "")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Noir.ivory)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.4))
                    .padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                vm.toggleFavorite()
            } label: {
                Text(favorited ? "♥ 已收藏" : "♡ 收藏")
                    .font(.system(size: 11))
                    .foregroundStyle(favorited ? Noir.crimsonHot : Color.white.opacity(0.6))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.white.opacity(0.05)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(vm.favoriteSaving)
            .accessibilityLabel(favorited ? "已收藏" : "收藏")
        }
        .padding(.top, 14)
    }

    // MARK: - 整套购买条（省额由后端算好）

    private func packageBar(packagePrice: Int, saving: Int, lessonCount: Int) -> some View {
        let subtitle = "共 \(lessonCount) 个视频" + (saving > 0 ? " · 整套省 \(saving) 兔币" : "")

        return HStack(alignment: .center, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("整套课程")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                Text(subtitle)
                    .font(.system(size: 9))
                    .foregroundStyle(Noir.gold.opacity(0.8))
                    .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                payGuard.require { pwd in
                    try await vm.unlock(lessonId: 0, payPassword: pwd)
                }
            } label: {
                Text("\(packagePrice) 兔币解锁")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Noir.crimson))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(vm.unlocking)
            .accessibilityLabel("\(packagePrice) 兔币解锁整套课程")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Noir.crimson.opacity(0.1))
        )
        .padding(.top, 12)
    }

    // MARK: - 视频列表（多视频，或单视频未解锁且需付费时展示以提供解锁入口）

    private func lessonList(_ lessons: [AcademyLessonItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("课程视频")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Noir.ivory)
                .padding(.top, 16)

            ForEach(Array(lessons.enumerated()), id: \.offset) { idx, item in
                lessonRow(idx: idx, item: item)
            }
        }
    }

    @ViewBuilder
    private func lessonRow(idx: Int, item: AcademyLessonItem) -> some View {
        let isCurrent = idx == vm.currentIndex
        let unlocked = vm.isUnlocked(item)
        let price = item.price ?? 0
        let needsUnlock = !unlocked && price > 0

        if needsUnlock {
            // 解锁按钮独立于整行点击，避免内嵌 Button 与行点击冲突
            HStack(spacing: 0) {
                Button {
                    vm.selectIndex(idx)
                } label: {
                    lessonRowMain(idx: idx, item: item, isCurrent: isCurrent, unlocked: unlocked)
                }
                .buttonStyle(.plain)

                Button {
                    // lessonId=0 后端按整套包价扣款；lesson.id 缺失/非法时不发请求（对齐安卓非空 lesson.id）
                    guard let lessonId = item.lesson?.id, lessonId > 0 else { return }
                    payGuard.require { pwd in
                        try await vm.unlock(lessonId: lessonId, payPassword: pwd)
                    }
                } label: {
                    Text("解锁")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Noir.crimson.opacity(0.85)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(vm.unlocking)
                .accessibilityLabel("解锁第 \(idx + 1) 个视频")
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(lessonRowBackground(isCurrent: isCurrent))
            .padding(.top, 8)
        } else {
            Button {
                vm.selectIndex(idx)
            } label: {
                HStack(spacing: 0) {
                    lessonRowMain(idx: idx, item: item, isCurrent: isCurrent, unlocked: unlocked)
                    Text(isCurrent ? "▶" : "›")
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.gold.opacity(0.7))
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(lessonRowBackground(isCurrent: isCurrent))
                .contentShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
        }
    }

    private func lessonRowMain(idx: Int, item: AcademyLessonItem, isCurrent: Bool, unlocked: Bool) -> some View {
        HStack(spacing: 0) {
            Text("\(idx + 1)")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isCurrent ? Noir.goldLight : Color.white.opacity(0.4))

            Spacer().frame(width: 11)

            VStack(alignment: .leading, spacing: 0) {
                Text(item.lesson?.title ?? "")
                    .font(.system(size: 12))
                    .foregroundStyle(Noir.ivory)
                    .lineLimit(1)
                    .truncationMode(.tail)

                lessonStatusText(item: item, unlocked: unlocked)
                    .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func lessonStatusText(item: AcademyLessonItem, unlocked: Bool) -> some View {
        let price = item.price ?? 0
        let text: String
        let color: Color
        if unlocked {
            text = "已解锁 · 点击观看"
            color = Noir.gold
        } else if price == 0 {
            text = "免费试看"
            color = Noir.gold
        } else {
            text = "\(price) 兔币"
            color = Color.white.opacity(0.35)
        }
        return Text(text)
            .font(.system(size: 9))
            .foregroundStyle(color)
    }

    private func lessonRowBackground(isCurrent: Bool) -> some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(isCurrent ? Noir.crimson.opacity(0.12) : Color.white.opacity(0.03))
    }

    // MARK: - Toast / 工具

    private func toastOverlay(_ message: String) -> some View {
        VStack {
            Spacer()
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Noir.goldLight)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(Capsule().fill(Noir.noir3))
                .padding(.bottom, 80)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - 播放器子视图（独立生命周期：切源重建 / 退出停播释放）

private struct AcademyLessonVideoPlayer: View {

    let url: URL
    let active: Bool

    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .onAppear {
                start()
            }
            .onChange(of: url) { _, _ in
                // 同一索引视频地址变化时先停旧源再建新播放器
                stop()
                start()
            }
            .onChange(of: active) { _, isActive in
                if isActive {
                    player?.play()
                } else {
                    player?.pause()
                }
            }
            .onDisappear {
                stop()
            }
    }

    private func start() {
        guard player == nil else { return }
        let p = AVPlayer(url: url)
        p.actionAtItemEnd = .pause
        player = p
        if active {
            p.play()
        }
    }

    private func stop() {
        player?.pause()
        player = nil
    }
}

// MARK: - ViewModel（对齐安卓 CoursePlayerViewModel，并补失败重试 / 收藏乐观更新回滚）

@MainActor
final class AcademyCoursePlayerViewModel: ObservableObject {

    @Published var loading = true
    @Published var detail: AcademyCourseDetail?
    @Published var currentIndex = 0
    @Published var error: String?
    @Published var toast: String?
    @Published var unlocking = false
    @Published var favoriteSaving = false
    /// 已收藏集合：0=整套课程收藏，>0=对应 lessonId 收藏
    @Published var favoritedIds: Set<Int64> = []

    /// 解锁成功但刷新失败时的本地兜底（服务端已确认扣费成功，仅 UI 立即生效；刷新成功即清空）
    @Published private var localOwnedAll = false
    @Published private var localUnlockedLessonIds: Set<Int64> = []

    private var courseId: Int64 = 0
    private var generation = 0
    private var favoriteRevision = 0
    private var retryTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    var lessons: [AcademyLessonItem] { detail?.lessons ?? [] }

    var currentLesson: AcademyLessonItem? {
        let list = lessons
        guard currentIndex >= 0, currentIndex < list.count else { return nil }
        return list[currentIndex]
    }

    var currentLessonId: Int64? { currentLesson?.lesson?.id }

    /// 收藏态：整套课程已收藏（0）或当前视频已收藏，对齐安卓 `d.favorited || current?.favorited == true`
    var isCurrentFavorited: Bool {
        if favoritedIds.contains(0) { return true }
        if let id = currentLessonId, favoritedIds.contains(id) { return true }
        return false
    }

    var ownedAll: Bool {
        detail?.ownedAll == true || localOwnedAll
    }

    /// 解锁态以服务端下发的 lesson.unlocked 为准（整套已购由后端合成到每个视频）；
    /// 仅兜底「解锁成功但刷新失败」时使用本地标记（服务端已确认扣费成功），刷新成功即清空
    func isUnlocked(_ item: AcademyLessonItem) -> Bool {
        if item.unlocked == true { return true }
        if localOwnedAll { return true }
        if let id = item.lesson?.id, localUnlockedLessonIds.contains(id) { return true }
        return false
    }

    // MARK: - 加载 / 重试

    /// 页面出现 / courseId 变化时加载；同一课程刷新保留旧 detail
    func load(courseId: Int64) async {
        if self.courseId != courseId {
            detail = nil
            currentIndex = 0
            favoritedIds = []
            error = nil
            localOwnedAll = false
            localUnlockedLessonIds = []
        }
        self.courseId = courseId
        retryTask?.cancel()
        retryTask = nil
        _ = await fetch(courseId: courseId)
    }

    func retry() {
        guard !loading, courseId > 0 else { return }
        loading = true
        error = nil
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            guard let self else { return }
            _ = await self.fetch(courseId: self.courseId)
        }
    }

    @discardableResult
    private func fetch(courseId: Int64) async -> Bool {
        if Task.isCancelled { return false }
        generation += 1
        let gen = generation
        loading = true
        error = nil

        do {
            let result = try await AcademyAPI.courseDetail(courseId: courseId)
            guard !Task.isCancelled, gen == generation else { return false }
            apply(detail: result)
            loading = false
            error = nil
            retryTask = nil
            startFavoriteCheck(courseId: courseId, gen: gen)
            return true
        } catch {
            guard gen == generation else { return false }
            if Task.isCancelled || error is CancellationError { return false }
            loading = false
            retryTask = nil
            // 已有详情时刷新失败保留旧 detail，不闪错误态
            if detail == nil {
                self.error = Self.errorMessage(error)
            }
            return false
        }
    }

    private func apply(detail: AcademyCourseDetail) {
        self.detail = detail
        let list = detail.lessons ?? []
        if list.isEmpty {
            currentIndex = 0
        } else {
            currentIndex = min(max(currentIndex, 0), list.count - 1)
        }
        localOwnedAll = false
        localUnlockedLessonIds = []

        var ids: Set<Int64> = []
        if detail.favorited == true { ids.insert(0) }
        for item in list {
            if item.favorited == true, let id = item.lesson?.id {
                ids.insert(id)
            }
        }
        favoritedIds = ids
    }

    /// 收藏态检查：失败静默保留 detail 里的 favorited 标记，不阻塞播放、不弹错误；
    /// 与用户新发起的收藏操作（favoriteRevision）或过期加载（generation）竞态时丢弃旧结果
    private func startFavoriteCheck(courseId: Int64, gen: Int) {
        let revision = favoriteRevision
        Task { [weak self] in
            guard let self else { return }
            do {
                let checked = try await AcademyAPI.checkFavorited(courseId: courseId)
                guard !Task.isCancelled,
                      gen == self.generation,
                      revision == self.favoriteRevision,
                      !self.favoriteSaving else { return }
                self.favoritedIds = checked
            } catch {
                // 静默失败：保留 detail 的 favorited 结果
            }
        }
    }

    // MARK: - 付费解锁

    /// 支付密码确认后调用（挂起；失败抛异常交给 PayPasswordGuard 弹窗展示服务端文案）
    func unlock(lessonId: Int64, payPassword: String) async throws {
        guard !unlocking, detail != nil else { return }
        let price = unlockPrice(for: lessonId)
        unlocking = true
        defer { unlocking = false }

        _ = try await AcademyAPI.unlock(
            courseId: courseId,
            lessonId: lessonId,
            payPassword: payPassword
        )

        // 刷新解锁态/播放地址；刷新失败时保留旧 detail 并在本地标记刚解锁的内容
        let refreshed = await fetch(courseId: courseId)
        if !refreshed {
            if lessonId > 0 {
                localUnlockedLessonIds.insert(lessonId)
            } else {
                localOwnedAll = true
            }
        }
        showToast("已解锁 · 扣减 \(price) 兔币")
    }

    private func unlockPrice(for lessonId: Int64) -> Int {
        guard let detail else { return 0 }
        if lessonId > 0 {
            return detail.lessons?.first(where: { $0.lesson?.id == lessonId })?.price ?? 0
        }
        return detail.course?.packagePrice ?? 0
    }

    // MARK: - 播放索引 / 收藏

    func selectIndex(_ index: Int) {
        guard lessons.indices.contains(index) else { return }
        currentIndex = index
    }

    /// 收藏/取消收藏：乐观更新 + 失败回滚；目标 lessonId 对齐安卓（当前视频 id，无则 0）
    func toggleFavorite() {
        guard !favoriteSaving else { return }
        let lessonId = currentLesson?.lesson?.id ?? 0
        let wasFavorited = favoritedIds.contains(lessonId)

        var optimistic = favoritedIds
        if wasFavorited {
            optimistic.remove(lessonId)
        } else {
            optimistic.insert(lessonId)
        }
        favoritedIds = optimistic
        favoriteRevision += 1
        favoriteSaving = true

        Task { [weak self] in
            guard let self else { return }
            do {
                let saved = try await AcademyAPI.toggleFavorite(courseId: self.courseId, lessonId: lessonId)
                guard !Task.isCancelled else {
                    self.favoriteSaving = false
                    return
                }
                // 以服务端返回的当前结果为准校正（true=已收藏 / false=已取消收藏）
                if saved {
                    self.favoritedIds.insert(lessonId)
                } else {
                    self.favoritedIds.remove(lessonId)
                }
                self.favoriteRevision += 1
                self.favoriteSaving = false
                self.showToast(saved ? "已收藏" : "已取消收藏")
            } catch {
                if Task.isCancelled || error is CancellationError {
                    self.favoriteSaving = false
                    return
                }
                // 失败回滚到点击前状态
                if wasFavorited {
                    self.favoritedIds.insert(lessonId)
                } else {
                    self.favoritedIds.remove(lessonId)
                }
                self.favoriteRevision += 1
                self.favoriteSaving = false
                if let apiError = error as? APIError,
                   case .business(_, let message) = apiError,
                   !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.showToast(message)
                } else {
                    self.showToast("收藏失败，请稍后重试")
                }
            }
        }
    }

    // MARK: - Toast

    private func showToast(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: 2_200_000_000)
            } catch {
                return
            }
            self?.toast = nil
        }
    }

    private static func errorMessage(_ error: Error) -> String {
        let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? "加载失败，请稍后重试" : message
    }
}
