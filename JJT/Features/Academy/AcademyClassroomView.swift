import SwiftUI

// MARK: - 学园教室页（对齐安卓 ClassroomScreen.kt）

/// 教室页：老师资料 + 视频课程 + 合作绳模（关联用户，跳用户主页）+ 合作约场（关联组局，跳组局 V2 详情）
struct AcademyClassroomView: View {

    let teacherUserId: Int64
    var onBack: (() -> Void)? = nil

    @StateObject private var vm = AcademyClassroomViewModel()
    @State private var route: AcademyClassroomRoute?

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                QuizTopBar(title: "教室", subtitle: "CLASSROOM", onBack: onBack)
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                content
            }
        }
        .task(id: teacherUserId) {
            await vm.load(teacherUserId: teacherUserId)
        }
        .fullScreenCover(item: $route) { target in
            destination(for: target)
        }
        .jjtPageGestures()
    }

    // MARK: - 状态区

    @ViewBuilder
    private var content: some View {
        if let detail = vm.detail {
            detailContent(detail)
        } else if vm.loading {
            ProgressView()
                .tint(Noir.gold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            errorContent
        }
    }

    private var errorContent: some View {
        VStack(spacing: 12) {
            Text(vm.error ?? "加载失败，请稍后重试")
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

    private func detailContent(_ detail: AcademyTeacherDetail) -> some View {
        let courses = detail.courses ?? []
        let partners = detail.partners ?? []
        let events = detail.events ?? []

        return ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 14) {
                // 老师资料
                TeacherBioView(teacher: detail.teacher)

                // 视频课程
                if !courses.isEmpty {
                    ClassroomSectionTitle(title: "视频课程", extra: "\(courses.count) 个分类")
                    ForEach(courseRows(courses)) { row in
                        CourseCardView(item: row.item) {
                            guard let id = row.item.course?.id, id > 0 else { return }
                            route = .course(id)
                        }
                    }
                }

                // ==== 合作绳模（关联的其他用户） ====
                if !partners.isEmpty {
                    ClassroomSectionTitle(title: "合作绳模", extra: "\(partners.count) 位")
                    ForEach(partnerRows(partners)) { row in
                        PartnerCardView(item: row.item) {
                            guard let id = row.item.user?.id, id > 0 else { return }
                            route = .user(id)
                        }
                    }
                }

                // ==== 合作约场（关联的组局） ====
                ClassroomSectionTitle(title: "合作约场", extra: "点开可报名")
                if events.isEmpty {
                    Text("暂无合作约场")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.32))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.white.opacity(0.03))
                        )
                } else {
                    ForEach(eventRows(events)) { row in
                        EventCardView(item: row.item) {
                            guard let id = row.item.event?.id, id > 0 else { return }
                            route = .event(id)
                        }
                    }
                }

                Text("先确认经验、风险、费用与停止信号。高阶动作不要仅凭视频自行尝试。")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.35))
                    .padding(.top, 4)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 跳转目标

    @ViewBuilder
    private func destination(for target: AcademyClassroomRoute) -> some View {
        switch target {
        case .course(let courseId):
            AcademyCoursePlayerView(courseId: courseId)
        case .user(let userId):
            UserProfileView(userId: userId)
        case .event(let eventId):
            GroupEventDetailView(eventId: eventId)
        }
    }

    // MARK: - 稳定行标识（实体 id + index 组合，兼容字段缺省/重复，避免 offset 状态错位）

    private func courseRows(_ courses: [AcademyCourseItem]) -> [ClassroomRow<AcademyCourseItem>] {
        courses.enumerated().map { index, item in
            ClassroomRow(id: "course-\(item.course?.id ?? 0)-\(index)", item: item)
        }
    }

    private func partnerRows(_ partners: [AcademyPartnerItem]) -> [ClassroomRow<AcademyPartnerItem>] {
        partners.enumerated().map { index, item in
            ClassroomRow(id: "partner-\(item.user?.id ?? item.link?.partnerUserId ?? 0)-\(index)", item: item)
        }
    }

    private func eventRows(_ events: [AcademyEventItem]) -> [ClassroomRow<AcademyEventItem>] {
        events.enumerated().map { index, item in
            ClassroomRow(id: "event-\(item.event?.id ?? item.link?.eventId ?? 0)-\(index)", item: item)
        }
    }
}

// MARK: - 路由目标

private enum AcademyClassroomRoute: Identifiable {
    case course(Int64)
    case user(Int64)
    case event(Int64)

    var id: String {
        switch self {
        case .course(let id): return "course-\(id)"
        case .user(let id): return "user-\(id)"
        case .event(let id): return "event-\(id)"
        }
    }
}

private struct ClassroomRow<Item>: Identifiable {
    let id: String
    let item: Item
}

// MARK: - 文本 / 时间格式化

private enum AcademyClassroomFormat {

    static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// eventTime 可能是毫秒时间戳字符串（后端 LocalDateTime 数字序列化）或日期字符串；
    /// 统一格式化为本地时区「MM.dd EEE HH:mm」，禁止把裸毫秒数字直接展示给用户。
    static func eventTime(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let date: Date?
        if trimmed.allSatisfy({ $0.isNumber }) {
            if let ms = Double(trimmed) {
                date = Date(timeIntervalSince1970: ms / 1000.0)
            } else {
                date = nil
            }
        } else {
            date = parseDateString(trimmed)
        }

        guard let date else { return trimmed }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = .current
        formatter.dateFormat = "MM.dd EEE HH:mm"
        return formatter.string(from: date)
    }

    private static func parseDateString(_ text: String) -> Date? {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = .current
        for pattern in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm"] {
            parser.dateFormat = pattern
            if let date = parser.date(from: text) { return date }
            if text.count > pattern.count {
                let prefix = String(text.prefix(pattern.count))
                if let date = parser.date(from: prefix) { return date }
            }
        }
        return nil
    }
}

// MARK: - 分区标题（对齐安卓 SectionTitle）

private struct ClassroomSectionTitle: View {

    let title: String
    let extra: String

    var body: some View {
        HStack(alignment: .bottom) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Noir.ivory)
            Spacer(minLength: 8)
            Text(extra)
                .font(.system(size: 10))
                .foregroundStyle(Noir.gold)
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 老师资料（对齐安卓 TeacherBio）

private struct TeacherBioView: View {

    let teacher: AcademyUser?

    var body: some View {
        HStack(spacing: 0) {
            AppAvatar(url: teacher?.avatar, size: 58)

            Spacer().frame(width: 12)

            VStack(alignment: .leading, spacing: 0) {
                Text(teacher?.nickname ?? "")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Noir.ivory)

                if let city = AcademyClassroomFormat.nonEmpty(teacher?.teacherCity) {
                    Text(city)
                        .font(.system(size: 10))
                        .foregroundStyle(Noir.gold)
                        .padding(.top, 3)
                }

                if let bio = AcademyClassroomFormat.nonEmpty(teacher?.teacherBio) {
                    Text(bio)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .lineLimit(3)
                        .truncationMode(.tail)
                        .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Noir.noir2)
        )
    }
}

// MARK: - 课程卡（对齐安卓 CourseCard）

private struct CourseCardView: View {

    let item: AcademyCourseItem
    let onTap: () -> Void

    private var course: AcademyCourse? { item.course }
    private var lessons: [AcademyLessonItem] { item.lessons ?? [] }
    private var packagePrice: Int { course?.packagePrice ?? 0 }
    private var lessonPrice: Int { course?.lessonPrice ?? 0 }
    private var saving: Int {
        guard packagePrice > 0 else { return 0 }
        let singleTotal = lessons.reduce(0) { $0 + ($1.price ?? 0) }
        return max(0, singleTotal - packagePrice)
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 0) {
                WebImage(url: webImageURL(course?.coverImage)) { Noir.noir2 }
                    .frame(width: 58, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Spacer().frame(width: 11)

                VStack(alignment: .leading, spacing: 0) {
                    Text(course?.title ?? "")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text("\(lessons.count) 个视频")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.white.opacity(0.4))
                        .padding(.top, 4)

                    priceRow
                        .padding(.top, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var priceRow: some View {
        if item.ownedAll == true {
            Text("整套已解锁")
                .font(.system(size: 10))
                .foregroundStyle(Noir.gold)
        } else if packagePrice > 0 {
            HStack(spacing: 0) {
                Text("整套 \(packagePrice) 兔币")
                    .font(.system(size: 10))
                    .foregroundStyle(Noir.goldLight)
                if saving > 0 {
                    Text(" · 整套省 \(saving) 兔币")
                        .font(.system(size: 9))
                        .foregroundStyle(Noir.gold)
                }
            }
        } else {
            Text(lessonPrice > 0 ? "单视频 \(lessonPrice) 兔币" : "免费")
                .font(.system(size: 10))
                .foregroundStyle(Noir.goldLight)
        }
    }
}

// MARK: - 合作绳模卡（对齐安卓 PartnerCard）

private struct PartnerCardView: View {

    let item: AcademyPartnerItem
    let onTap: () -> Void

    private var user: AcademyUser? { item.user }
    private var link: AcademyPartnerLink? { item.link }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 0) {
                AppAvatar(url: user?.avatar, size: 46)

                Spacer().frame(width: 12)

                VStack(alignment: .leading, spacing: 0) {
                    Text(user?.nickname ?? "")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let focus = AcademyClassroomFormat.nonEmpty(link?.focus) {
                        Text(focus)
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .padding(.top, 4)
                    }

                    HStack(spacing: 0) {
                        Text("合作 \(link?.sessionCount ?? 0) 场")
                            .font(.system(size: 9))
                            .foregroundStyle(Noir.gold)
                        if let since = AcademyClassroomFormat.nonEmpty(link?.since) {
                            Text(" · 自 \(since)")
                                .font(.system(size: 9))
                                .foregroundStyle(Noir.gold.opacity(0.7))
                        }
                    }
                    .padding(.top, 5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text("›")
                    .font(.system(size: 18))
                    .foregroundStyle(Noir.gold.opacity(0.6))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 合作约场卡（对齐安卓 EventCard）

private struct EventCardView: View {

    let item: AcademyEventItem
    let onTap: () -> Void

    private var event: AcademyGroupEvent? { item.event }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 0) {
                eventCover

                Spacer().frame(width: 11)

                VStack(alignment: .leading, spacing: 0) {
                    Text(event?.title ?? "")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let time = AcademyClassroomFormat.eventTime(event?.eventTime) {
                        Text(time)
                            .font(.system(size: 10))
                            .foregroundStyle(Noir.gold)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.top, 4)
                    }

                    HStack(spacing: 0) {
                        Text("\(event?.currentCount ?? 0)/\(event?.participantLimit ?? 0) 人")
                            .font(.system(size: 9))
                            .foregroundStyle(Color.white.opacity(0.45))
                        if let price = event?.rabbitCoinPrice, price > 0 {
                            Text(" · \(price) 兔币/人")
                                .font(.system(size: 9))
                                .foregroundStyle(Noir.gold.opacity(0.85))
                        }
                    }
                    .padding(.top, 4)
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

    @ViewBuilder
    private var eventCover: some View {
        if let url = webImageURL(event?.coverImage) {
            WebImage(url: url) { coverFallback }
                .frame(width: 52, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 9))
        } else {
            coverFallback
                .frame(width: 52, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
    }

    private var coverFallback: some View {
        ZStack {
            Noir.crimson.opacity(0.18)
            Text("局")
                .font(.system(size: 15))
                .foregroundStyle(Noir.goldLight)
        }
    }
}

// MARK: - ViewModel（对齐安卓 ClassroomViewModel，并补失败重试）

@MainActor
final class AcademyClassroomViewModel: ObservableObject {

    /// 初始 true，避免首帧先闪空态
    @Published var loading = true
    @Published var detail: AcademyTeacherDetail?
    @Published var error: String?

    private var generation = 0
    private var currentTeacherUserId: Int64?
    private var loadedTeacherUserId: Int64?
    private var retryTask: Task<Void, Never>?

    /// 页面出现 / teacherUserId 变化时加载；同一老师重进静默刷新，保留旧数据不闪空
    func load(teacherUserId: Int64) async {
        currentTeacherUserId = teacherUserId
        retryTask?.cancel()
        retryTask = nil
        await fetch(teacherUserId: teacherUserId)
    }

    func retry() {
        guard !loading, let id = currentTeacherUserId else { return }
        loading = true
        error = nil
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            guard let self else { return }
            await self.fetch(teacherUserId: id)
        }
    }

    private func fetch(teacherUserId: Int64) async {
        if Task.isCancelled { return }
        generation += 1
        let gen = generation

        // 切换老师时清空旧老师数据，避免串台；同一老师刷新保留旧数据
        if loadedTeacherUserId != teacherUserId {
            detail = nil
            loadedTeacherUserId = nil
        }
        loading = true
        error = nil

        do {
            let result = try await AcademyAPI.teacherDetail(teacherUserId: teacherUserId)
            guard !Task.isCancelled, gen == generation else { return }
            detail = result
            loadedTeacherUserId = teacherUserId
            loading = false
            error = nil
        } catch {
            guard gen == generation else { return }
            if Task.isCancelled || error is CancellationError { return }
            loading = false
            self.error = Self.errorMessage(error)
        }
    }

    private static func errorMessage(_ error: Error) -> String {
        let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? "加载失败，请稍后重试" : message
    }
}
