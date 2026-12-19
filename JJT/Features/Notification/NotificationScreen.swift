import SwiftUI

/// 系统消息页（对齐安卓 NotificationScreen v239：全部 / 互动消息 / 服务通知三档；
/// 顶栏返回 + 全部已读；互动消息 / 官方消息固定入口卡；长按删除；点击已读并路由跳转）
struct NotificationScreen: View {

    var initialCategory: String? = nil
    var onBack: (() -> Void)? = nil

    @StateObject private var vm = NotificationViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    @State private var deleteTarget: NotificationItem?
    @State private var showInteraction = false
    @State private var showOfficial = false
    @State private var route: NotificationRoute?

    var body: some View {
        ZStack {
            jjtColor(0x0C0D12).ignoresSafeArea()
            ambientBackground

            VStack(spacing: 0) {
                topBar
                Rectangle()
                    .fill(Color.white.opacity(0.065))
                    .frame(height: 1)
                filterTabs
                content
            }
        }
        .notificationToastOverlay()
        .task {
            if initialCategory == "post" { tab = 1 }
            vm.load(reset: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .jjtNotificationUnreadChanged)) { _ in
            vm.refreshUnread()
        }
        .alert("删除这条消息？", isPresented: Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("删除", role: .destructive) {
                if let item = deleteTarget { vm.delete(item) }
                deleteTarget = nil
            }
            Button("取消", role: .cancel) { deleteTarget = nil }
        } message: {
            Text(deleteTarget?.title ?? "")
        }
        .fullScreenCover(isPresented: $showInteraction, onDismiss: { vm.refreshAll() }) {
            InteractionInboxView()
        }
        .fullScreenCover(isPresented: $showOfficial, onDismiss: { vm.refreshAll() }) {
            OfficialInboxView()
        }
        .fullScreenCover(item: $route, onDismiss: { vm.refreshUnread() }) { r in
            NotificationDestinationView(destination: r.destination)
        }
    }

    // MARK: - 背景（.inbox-ambient：左上偏蓝、右侧中部偏酒红的双层环境光）

    private var ambientBackground: some View {
        GeometryReader { geo in
            ZStack {
                RadialGradient(
                    colors: [jjtColor(0x5091BE, opacity: 0x2E / 255), .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: geo.size.width * 0.6
                )
                .frame(width: geo.size.width * 1.2, height: geo.size.width * 1.2)
                .position(x: geo.size.width * 0.12, y: -geo.size.height * 0.08)

                RadialGradient(
                    colors: [jjtColor(0x9C284E, opacity: 0x1C / 255), .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: geo.size.width * 0.55
                )
                .frame(width: geo.size.width * 1.1, height: geo.size.width * 1.1)
                .position(x: geo.size.width, y: geo.size.height * 0.26)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: - 顶栏：返回 + 已读

    private var topBar: some View {
        let canRead = vm.unreadTotal > 0
        return HStack(spacing: 0) {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.045))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.1), lineWidth: 1))
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                vm.markAllRead()
            } label: {
                HStack(spacing: 5) {
                    LucideCheckCheckIcon(
                        size: 15,
                        color: canRead ? Noir.goldLight : Color.white.opacity(0.25)
                    )
                    Text("已读")
                        .font(.system(size: 11))
                        .foregroundStyle(canRead ? Noir.goldLight : Color.white.opacity(0.25))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.035))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.07), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!canRead)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    // MARK: - 三档筛选（全部 / 互动消息 / 服务通知）

    private var filterTabs: some View {
        HStack(spacing: 0) {
            inboxTab("全部", index: 0)
            inboxTab("互动消息", index: 1)
            inboxTab("服务通知", index: 2)
        }
        .padding(4)
        .background(Color.white.opacity(0.035))
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.055), lineWidth: 1))
        .padding(.horizontal, 14)
    }

    private func inboxTab(_ label: String, index: Int) -> some View {
        let selected = tab == index
        return Button {
            tab = index
        } label: {
            Text(label)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? jjtColor(0xF8F3ED) : jjtColor(0xF2F0F6, opacity: 0.5))
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(selected ? jjtColor(0x292832) : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 11))
                .shadow(color: selected ? Color.black.opacity(0.2) : Color.clear, radius: 3, x: 0, y: 1)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 列表内容

    private var visibleItems: [NotificationItem] {
        var seen = Set<Int64>()
        return vm.list.filter { item in
            let matches: Bool
            switch tab {
            case 1:
                matches = item.category == "post"
            case 2:
                matches = item.category != "post" && item.category != "official"
            default:
                matches = item.category != "official"
            }
            return matches && seen.insert(item.id).inserted
        }
    }

    private var featureCards: some View {
        let latestInteraction = vm.list.first(where: { $0.category == "post" })?.content
        let latestOfficial = vm.list.first(where: { $0.category == "official" })?.content
        return VStack(spacing: 0) {
            InboxFeatureCard(
                title: "互动消息",
                preview: latestInteraction ?? "帖子点赞、评论与收藏",
                accent: jjtColor(0xFF7598),
                icon: "heart",
                unread: Int(vm.byCategory["post"] ?? 0),
                wineBackdrop: true
            ) {
                showInteraction = true
            }
            if tab == 0 {
                Spacer().frame(height: 8)
                InboxFeatureCard(
                    title: "官方消息",
                    preview: latestOfficial ?? "官方后台主动通知",
                    accent: jjtColor(0x8FCDF2),
                    icon: "checkmark.shield",
                    unread: Int(vm.byCategory["official"] ?? 0)
                ) {
                    showOfficial = true
                }
            }
            Spacer().frame(height: 12)
        }
    }

    @ViewBuilder
    private var content: some View {
        if vm.loading && vm.list.isEmpty {
            VStack(spacing: 0) {
                Spacer()
                ProgressView().tint(Noir.crimson)
                Spacer()
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    featureCards
                    if visibleItems.isEmpty {
                        Text("暂无通知")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.white.opacity(0.28))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else {
                        ForEach(visibleItems) { item in
                            NotificationRow(
                                item: item,
                                onClick: { open(item) },
                                onLongPress: { deleteTarget = item }
                            )
                            .padding(.bottom, 10)
                        }
                        if vm.hasMore {
                            Button {
                                vm.load()
                            } label: {
                                Text(vm.loadingMore ? "加载中…" : "加载更多")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Noir.goldLight)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(Color.white.opacity(0.04))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .disabled(vm.loadingMore)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 10)
            }
        }
    }

    private func open(_ item: NotificationItem) {
        // 已读是导航前置动作：不阻塞跳转，失败由 viewModel 提示且不误标本地已读
        vm.markRead(item)
        Task {
            let dest = await NotificationRouter.resolve(item)
            route = NotificationRoute(destination: dest)
        }
    }
}

// MARK: - 通知 ViewModel（对齐安卓 NotificationViewModel）

@MainActor
final class NotificationViewModel: ObservableObject {

    @Published var list: [NotificationItem] = []
    @Published var total: Int64 = 0
    @Published var page: Int = 1
    @Published var loading = true
    @Published var loadingMore = false
    @Published var unreadTotal: Int64 = 0
    @Published var byCategory: [String: Int64] = [:]

    var hasMore: Bool { Int64(list.count) < total }

    /// 进入 / 子页返回：重置列表并刷新未读
    func refreshAll() {
        load(reset: true)
    }

    func refreshUnread() {
        Task { await loadUnread() }
    }

    /// 列表一次取全量（分类只影响前端三档筛选，服务通知是多 category 组合，对齐安卓）
    func load(reset: Bool = false) {
        let pageNo = reset ? 1 : page + 1
        if !reset && (!hasMore || loadingMore) { return }
        if reset { loading = true } else { loadingMore = true }
        Task {
            do {
                let result = try await NotificationAPI.list(category: nil, pageNo: pageNo, pageSize: 20)
                let items = result.list ?? []
                list = reset ? items : list + items
                total = result.total ?? 0
                page = pageNo
                loading = false
                loadingMore = false
            } catch {
                loading = false
                loadingMore = false
                if reset {
                    NotificationToastCenter.shared.show("消息加载失败，请稍后重试")
                }
            }
            await loadUnread()
        }
    }

    private func loadUnread() async {
        do {
            let unread = try await NotificationAPI.unreadCount()
            unreadTotal = unread.total ?? 0
            byCategory = unread.byCategory ?? [:]
        } catch {
            // 未读失败静默（对齐安卓 loadUnread catch {}），列表仍可用
        }
    }

    /// 点击已读：接口成功后才本地置已读（失败不误标 + 错误提示），并刷新未读数
    func markRead(_ item: NotificationItem) {
        guard item.isUnread else { return }
        Task {
            do {
                _ = try await NotificationAPI.markRead(ids: [item.id])
                if let idx = list.firstIndex(where: { $0.id == item.id }) {
                    list[idx] = list[idx].withReadStatus(1)
                }
                if unreadTotal > 0 { unreadTotal -= 1 }
                if let cat = item.category, let cur = byCategory[cat], cur > 0 {
                    byCategory[cat] = cur - 1
                }
                NotificationCenter.default.post(name: .jjtNotificationUnreadChanged, object: nil)
                await loadUnread()
            } catch {
                NotificationToastCenter.shared.show("标记已读失败，请稍后重试")
            }
        }
    }

    func markAllRead() {
        guard unreadTotal > 0 else { return }
        Task {
            do {
                _ = try await NotificationAPI.markAllRead(category: nil)
                list = list.map { $0.withReadStatus(1) }
                unreadTotal = 0
                byCategory = byCategory.mapValues { _ in 0 }
                NotificationCenter.default.post(name: .jjtNotificationUnreadChanged, object: nil)
                await loadUnread()
            } catch {
                NotificationToastCenter.shared.show("全部已读失败，请稍后重试")
            }
        }
    }

    func delete(_ item: NotificationItem) {
        Task {
            do {
                _ = try await NotificationAPI.delete(id: item.id)
                list.removeAll { $0.id == item.id }
                if total > 0 { total -= 1 }
                if item.isUnread, unreadTotal > 0 { unreadTotal -= 1 }
                if item.isUnread, let cat = item.category, let cur = byCategory[cat], cur > 0 {
                    byCategory[cat] = cur - 1
                }
                NotificationCenter.default.post(name: .jjtNotificationUnreadChanged, object: nil)
                await loadUnread()
            } catch {
                NotificationToastCenter.shared.show("删除失败，请稍后重试")
            }
        }
    }
}

// MARK: - 入口卡（互动消息 / 官方消息）

private struct InboxFeatureCard: View {

    let title: String
    let preview: String
    let accent: Color
    let icon: String
    let unread: Int
    var wineBackdrop: Bool = false
    let onClick: () -> Void

    private var backgroundFill: LinearGradient {
        if wineBackdrop {
            return LinearGradient(
                stops: [
                    .init(color: jjtColor(0x96254A, opacity: 0x3D / 255), location: 0),
                    .init(color: jjtColor(0x19151D), location: 0.72),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            stops: [
                .init(color: lerpColor(jjtColor(0x171920), accent, 0.08), location: 0),
                .init(color: jjtColor(0x131419), location: 0.72),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 15).fill(accent.opacity(0.11))
                RoundedRectangle(cornerRadius: 15).stroke(accent.opacity(0.25), lineWidth: 1)
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(accent)
            }
            .frame(width: 45, height: 45)

            Spacer().frame(width: 12)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(jjtColor(0xF5F0EA))
                    .lineLimit(1)
                Text(preview)
                    .font(.system(size: 12))
                    .foregroundStyle(jjtColor(0xF1EFF4, opacity: 0.57))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer().frame(width: 8)

            if unread > 0 {
                CountBadge(count: unread, background: jjtColor(0xD01F3E))
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.25))
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .background(backgroundFill)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(accent.opacity(unread > 0 ? 0.43 : 0.20), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture { onClick() }
    }
}

// MARK: - 通知行

private struct NotificationRow: View {

    let item: NotificationItem
    let onClick: () -> Void
    let onLongPress: () -> Void

    private var accent: Color {
        switch item.category ?? "" {
        case "post": return jjtColor(0xFF7598)
        case "mall": return jjtColor(0x72DBC2)
        case "message", "group_event": return jjtColor(0xB8A6FF)
        default: return jjtColor(0x8FCDF2)
        }
    }

    private var icon: String {
        switch item.category ?? "" {
        case "post": return "heart"
        case "group_event": return "party.popper"
        case "mall": return "bag"
        case "message": return "message"
        case "activity": return "sparkles"
        case "square": return "star"
        default: return "checkmark.shield"
        }
    }

    private var backgroundFill: LinearGradient {
        if item.category == "post" {
            return LinearGradient(
                stops: [
                    .init(color: jjtColor(0x96254A, opacity: 0x3D / 255), location: 0),
                    .init(color: jjtColor(0x19151D), location: 0.72),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            stops: [
                .init(color: lerpColor(jjtColor(0x171920), accent, 0.08), location: 0),
                .init(color: jjtColor(0x131419), location: 0.72),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 15).fill(accent.opacity(0.11))
                RoundedRectangle(cornerRadius: 15).stroke(accent.opacity(0.25), lineWidth: 1)
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(accent)
            }
            .frame(width: 45, height: 45)

            Spacer().frame(width: 12)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(item.title ?? "")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(jjtColor(0xF5F0EA))
                        .lineLimit(1)
                    if item.isUnread {
                        Text("•")
                            .font(.system(size: 14))
                            .foregroundStyle(jjtColor(0xE53252))
                    }
                    Spacer(minLength: 0)
                }
                if let content = item.content, !content.isEmpty {
                    Spacer().frame(height: 4)
                    Text(content)
                        .font(.system(size: 12))
                        .foregroundStyle(jjtColor(0xF1EFF4, opacity: 0.57))
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer().frame(width: 8)

            VStack(alignment: .trailing, spacing: 8) {
                Text(formatNotifyTime(item.createTime))
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.3))
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.25))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(backgroundFill)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(accent.opacity(item.isUnread ? 0.43 : 0.20), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture { onClick() }
        .onLongPressGesture(minimumDuration: 0.5) { onLongPress() }
    }
}

private func formatNotifyTime(_ ms: Int64?) -> String {
    guard let ms, ms > 0 else { return "" }
    let now = Int64(Date().timeIntervalSince1970 * 1000)
    let diff = now - ms
    if diff < 60_000 { return "刚刚" }
    if diff < 3_600_000 { return "\(diff / 60_000)分钟前" }
    if diff < 86_400_000 { return "\(diff / 3_600_000)小时前" }
    if diff < 7 * 86_400_000 { return "\(diff / 86_400_000)天前" }
    let f = DateFormatter()
    f.dateFormat = "MM-dd"
    return f.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
}
