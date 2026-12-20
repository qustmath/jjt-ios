import SwiftUI

// MARK: - 我的课程收藏（对齐安卓 CourseFavoritesScreen.kt）

/// 我的课程收藏：全部 / 课程分类 / 单个视频筛选 + 点击回课程播放页
struct CourseFavoritesView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = AcademyCourseFavoritesViewModel()
    @State private var courseTarget: AcademyCourseTarget?

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                QuizTopBar(title: "收藏", subtitle: "FAVORITES", onBack: onBack)
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                filterTabs
                content
            }
        }
        .task { vm.loadInitialIfNeeded() }
        .fullScreenCover(item: $courseTarget, onDismiss: {
            // 从播放页返回时重载当前筛选，同步在播放页取消收藏后的结果
            vm.load(kind: vm.filter)
        }) { target in
            AcademyCoursePlayerView(courseId: target.id)
        }
        .jjtPageGestures()
    }

    // MARK: - 筛选 tabs

    private var filterTabs: some View {
        let tabs: [FavoriteFilterTab] = [
            FavoriteFilterTab(kind: "all", label: "全部"),
            FavoriteFilterTab(kind: "category", label: "课程分类"),
            FavoriteFilterTab(kind: "lesson", label: "单个视频")
        ]
        return HStack(spacing: 8) {
            ForEach(tabs) { tab in
                let selected = vm.filter == tab.kind
                Button {
                    guard !vm.loading, vm.filter != tab.kind else { return }
                    vm.load(kind: tab.kind)
                } label: {
                    Text(tab.label)
                        .font(.system(size: 11))
                        .foregroundStyle(selected ? Noir.goldLight : Color.white.opacity(0.55))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(selected ? Noir.crimson.opacity(0.2) : Color.white.opacity(0.04))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .disabled(vm.loading)
                .accessibilityLabel(tab.label)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - 状态分发

    @ViewBuilder
    private var content: some View {
        if vm.loading {
            ProgressView()
                .tint(Noir.gold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if vm.items.isEmpty {
            if let error = vm.error {
                errorContent(error)
            } else {
                emptyContent
            }
        } else {
            listContent
        }
    }

    private var emptyContent: some View {
        VStack(spacing: 0) {
            Text("暂无收藏")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Noir.ivory)
            Text("在教室页收藏课程分类或单个视频后会显示在这里")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.35))
                .multilineTextAlignment(.center)
                .padding(.top, 8)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    // MARK: - 列表

    private var listContent: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 10) {
                ForEach(Array(vm.items.enumerated()), id: \.offset) { _, item in
                    favoriteRow(item)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func favoriteRow(_ item: AcademyFavoriteItem) -> some View {
        let course = item.course
        let lessonId = item.favorite?.lessonId ?? 0
        let kindLabel = lessonId > 0 ? "单个视频" : "课程分类"
        let favCourseId = item.favorite?.courseId ?? 0
        let targetId = favCourseId > 0 ? favCourseId : (course?.id ?? 0)

        return Button {
            guard targetId > 0 else { return }
            courseTarget = AcademyCourseTarget(id: targetId)
        } label: {
            HStack(spacing: 0) {
                WebImage(url: webImageURL(course?.coverImage)) { Noir.noir2 }
                    .frame(width: 60, height: 68)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Spacer().frame(width: 11)

                VStack(alignment: .leading, spacing: 0) {
                    Text(kindLabel)
                        .font(.system(size: 9))
                        .foregroundStyle(Noir.gold)
                    Text(course?.title ?? "")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.top, 5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text("›")
                    .font(.system(size: 18))
                    .foregroundStyle(Noir.gold.opacity(0.6))
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 筛选 tab 模型

private struct FavoriteFilterTab: Identifiable {
    let kind: String
    let label: String
    var id: String { kind }
}

// MARK: - ViewModel（对齐安卓 CourseFavoritesViewModel，并补失败重试）

@MainActor
final class AcademyCourseFavoritesViewModel: ObservableObject {

    @Published var loading = true
    @Published var items: [AcademyFavoriteItem] = []
    @Published var filter = "all"
    @Published var error: String?

    private var hasLoaded = false
    private var generation = 0
    private var loadTask: Task<Void, Never>?

    /// 页面首次出现加载全部
    func loadInitialIfNeeded() {
        guard !hasLoaded else { return }
        hasLoaded = true
        load(kind: "all")
    }

    /// 按 kind（all/category/lesson）请求收藏列表；旧请求取消且以 generation 丢弃过期响应
    func load(kind: String) {
        generation += 1
        let gen = generation
        loadTask?.cancel()
        filter = kind
        loading = true
        error = nil
        items = []

        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await AcademyAPI.favoriteList(kind: kind)
                guard !Task.isCancelled, gen == self.generation else { return }
                self.items = result
                self.loading = false
                self.error = nil
                self.loadTask = nil
            } catch {
                guard gen == self.generation else { return }
                self.loading = false
                self.loadTask = nil
                if Task.isCancelled || error is CancellationError { return }
                self.error = Self.errorMessage(error)
            }
        }
    }

    func retry() {
        guard !loading else { return }
        load(kind: filter)
    }

    private static func errorMessage(_ error: Error) -> String {
        let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? "加载失败，请稍后重试" : message
    }
}
