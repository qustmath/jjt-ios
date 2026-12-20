import SwiftUI

// MARK: - 我的已购（对齐安卓 MyUnlocksScreen.kt）

/// 我的已购：已解锁课程列表，下架课程也可从这里回看
struct MyUnlocksView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = MyUnlocksViewModel()
    @State private var courseTarget: AcademyCourseTarget?

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                QuizTopBar(title: "我的已购", subtitle: "PURCHASED", onBack: onBack)
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                content
            }
        }
        .task { vm.loadIfNeeded() }
        .fullScreenCover(item: $courseTarget, onDismiss: {
            // 返回后刷新（回看/重新打开时解锁态仍以服务端为准）
            vm.load()
        }) { target in
            AcademyCoursePlayerView(courseId: target.id)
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
            Text("暂无已购课程")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Noir.ivory)
            Text("在学园解锁课程后会显示在这里，下架课程也可回看")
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
                    unlockRow(item)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func unlockRow(_ item: AcademyUnlockItem) -> some View {
        let course = item.course
        let lessonId = item.record?.lessonId ?? 0
        let kindLabel = lessonId > 0 ? "单个视频" : "整套课程"
        let statusLabel: String
        if (course?.status ?? 0) == 1 {
            statusLabel = "已解锁 · 点击回看"
        } else {
            statusLabel = "已解锁 · 课程已下架，仍可回看"
        }
        let targetId = course?.id ?? 0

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
                    Text(statusLabel)
                        .font(.system(size: 9))
                        .foregroundStyle(Color.white.opacity(0.4))
                        .padding(.top, 3)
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

// MARK: - ViewModel（对齐安卓 MyUnlocksViewModel，并补失败重试）

@MainActor
final class MyUnlocksViewModel: ObservableObject {

    @Published var loading = true
    @Published var items: [AcademyUnlockItem] = []
    @Published var error: String?

    private var hasLoaded = false
    private var generation = 0
    private var loadTask: Task<Void, Never>?

    /// 页面首次出现加载；后续由返回刷新/重试显式调用 load()
    func loadIfNeeded() {
        guard !hasLoaded else { return }
        hasLoaded = true
        load()
    }

    func load() {
        generation += 1
        let gen = generation
        loadTask?.cancel()
        loading = true
        error = nil

        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await AcademyAPI.unlockList()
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
        load()
    }

    private static func errorMessage(_ error: Error) -> String {
        let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? "加载失败，请稍后重试" : message
    }
}
