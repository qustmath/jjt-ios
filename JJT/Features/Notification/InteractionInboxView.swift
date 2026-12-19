import SwiftUI

/// 互动消息（对齐安卓 InteractionInboxScreen）：
/// 按帖子聚合（互动事件按最新倒序 + 帖子卡点赞/评论/收藏计数）、操作人头像框/段位、
/// 点击事件进入帖子并按 comment/reply/mention 带 commentId 定位评论。
struct InteractionInboxView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = InteractionInboxViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var route: NotificationRoute?

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Rectangle()
                    .fill(Color.white.opacity(0.06))
                    .frame(height: 1)
                content
            }
        }
        .notificationToastOverlay()
        .task { await vm.load() }
        .fullScreenCover(item: $route) { r in
            NotificationDestinationView(destination: r.destination)
        }
    }

    // MARK: - 顶栏：互动消息 / 帖子点赞、评论与收藏

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text("互动消息")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Noir.ivory)
                Text("帖子点赞、评论与收藏")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.4))
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    // MARK: - 列表内容

    @ViewBuilder
    private var content: some View {
        if vm.loading {
            VStack(spacing: 0) {
                Spacer()
                ProgressView().tint(Noir.crimson)
                Spacer()
            }
        } else if vm.groups.isEmpty {
            VStack(spacing: 0) {
                Spacer()
                Text("暂无互动消息")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.3))
                Spacer()
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 16) {
                    ForEach(vm.groups) { group in
                        VStack(spacing: 16) {
                            InteractionPostCard(group: group) {
                                openPost(group.postId)
                            }
                            HStack {
                                Text("最新互动")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(jjtColor(0xF0E7D9))
                                Spacer()
                                Text("\(group.events.count) 条")
                                    .font(.system(size: 9))
                                    .foregroundStyle(Color.white.opacity(0.25))
                            }
                            ForEach(group.events) { event in
                                InteractionEventRow(event: event) {
                                    openEvent(event, group: group)
                                }
                            }
                            Button {
                                openPost(group.postId)
                            } label: {
                                HStack(spacing: 4) {
                                    Text("查看帖子与全部互动")
                                        .font(.system(size: 12))
                                        .foregroundStyle(jjtColor(0xF7E3EA))
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(jjtColor(0xF7E3EA))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(jjtColor(0xC5365E, opacity: 0x33 / 255))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer().frame(height: 12)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
            }
        }
    }

    private func openPost(_ postId: Int64) {
        Task {
            let dest = await NotificationRouter.postDestination(
                postId: postId,
                commentId: 0,
                reportFeedback: false,
                fallbackItem: nil
            )
            route = NotificationRoute(destination: dest)
        }
    }

    private func openEvent(_ event: InteractionEvent, group: InteractionGroup) {
        let item = event.item
        Task { await vm.markRead(item) }
        // 只有评论类事件带定位；点赞/收藏/分享落在帖子顶部即可（对齐安卓）
        let type = item.type ?? ""
        let isCommentEvent = ["comment", "reply", "mention"].contains(type)
        let commentId: Int64 = isCommentEvent ? (item.extraLong("commentId") ?? 0) : 0
        Task {
            let dest = await NotificationRouter.postDestination(
                postId: group.postId,
                commentId: commentId,
                reportFeedback: false,
                fallbackItem: item
            )
            route = NotificationRoute(destination: dest)
        }
    }
}

// MARK: - 模型与 ViewModel

struct InteractionEvent: Identifiable {
    let item: NotificationItem
    let actor: UserInfoResp?
    var id: Int64 { item.id }
}

struct InteractionGroup: Identifiable {
    let postId: Int64
    let post: PostInfo?
    let events: [InteractionEvent]
    var id: Int64 { postId }
}

@MainActor
final class InteractionInboxViewModel: ObservableObject {

    @Published var loading = true
    @Published var groups: [InteractionGroup] = []

    func load() async {
        loading = true
        do {
            let page = try await NotificationAPI.list(category: "post", pageNo: 1, pageSize: 50)
            let items = page.list ?? []
            var byPost: [Int64: [NotificationItem]] = [:]
            var postOrder: [Int64] = []
            for item in items {
                guard let bizId = item.bizId else { continue }
                if byPost[bizId] == nil { postOrder.append(bizId) }
                byPost[bizId, default: []].append(item)
            }
            // 对齐安卓：只预取前 12 个帖子详情（控制并发接口数）
            let postIds = Array(postOrder.prefix(12))
            let postMap = await Self.fetchPosts(ids: postIds)
            let actorIds = Array(Set(items.compactMap { $0.extraLong("operatorUserId") }))
            var userMap: [Int64: UserInfoResp] = [:]
            if !actorIds.isEmpty, let users = try? await UserAPI.getUserInfoList(ids: actorIds) {
                userMap = Dictionary(uniqueKeysWithValues: users.map { ($0.id, $0) })
            }
            let built: [InteractionGroup] = postOrder.compactMap { postId in
                guard let list = byPost[postId] else { return nil }
                let sorted = list.sorted { $0.id > $1.id }
                let events = sorted.map { item in
                    InteractionEvent(
                        item: item,
                        actor: item.extraLong("operatorUserId").flatMap { userMap[$0] }
                    )
                }
                return InteractionGroup(postId: postId, post: postMap[postId], events: events)
            }
            groups = built.sorted {
                ($0.events.first?.item.id ?? 0) > ($1.events.first?.item.id ?? 0)
            }
            loading = false
        } catch {
            loading = false
            groups = []
        }
    }

    func markRead(_ item: NotificationItem) async {
        guard item.isUnread else { return }
        do {
            _ = try await NotificationAPI.markRead(ids: [item.id])
            NotificationCenter.default.post(name: .jjtNotificationUnreadChanged, object: nil)
        } catch {
            NotificationToastCenter.shared.show("标记已读失败，请稍后重试")
        }
    }

    private static func fetchPosts(ids: [Int64]) async -> [Int64: PostInfo] {
        guard !ids.isEmpty else { return [:] }
        return await withTaskGroup(of: (Int64, PostInfo?).self) { group in
            for id in ids {
                group.addTask {
                    let post = try? await SocialAPI.postDetail(id: id)
                    return (id, post)
                }
            }
            var map: [Int64: PostInfo] = [:]
            for await (id, post) in group {
                if let post { map[id] = post }
            }
            return map
        }
    }
}

// MARK: - 帖子聚合卡

private struct InteractionPostCard: View {

    let group: InteractionGroup
    let onClick: () -> Void

    private var cover: String? {
        group.post?.videoCover ?? group.post?.images?.first
    }

    private var titleText: String {
        if let title = group.post?.title { return title }
        if let content = group.post?.content { return String(content.prefix(24)) }
        return "帖子已删除或不可见"
    }

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                jjtColor(0x2A1720)
                if let cover, !cover.isEmpty, let url = webImageURL(cover) {
                    WebImage(url: url) { Color.clear }
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Spacer().frame(width: 12)

            VStack(alignment: .leading, spacing: 0) {
                Text("你的帖子")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.35))
                Spacer().frame(height: 4)
                Text(titleText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(jjtColor(0xF5EFEB))
                    .lineLimit(1)
                Spacer().frame(height: 6)
                Text("\(group.post?.likeCount ?? 0) 次点赞 · \(group.post?.commentCount ?? 0) 条评论 · \(group.post?.favoriteCount ?? 0) 次收藏")
                    .font(.system(size: 10))
                    .foregroundStyle(jjtColor(0xFF8FA6))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.25))
        }
        .padding(12)
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture { onClick() }
    }
}

// MARK: - 互动事件行

private struct InteractionEventRow: View {

    let event: InteractionEvent
    let onClick: () -> Void

    private var actorName: String {
        if let nickname = event.actor?.nickname { return nickname }
        if let raw = event.item.content {
            let after = raw.components(separatedBy: "「").dropFirst().first ?? raw
            return after.components(separatedBy: "」").first ?? after
        }
        return "同好"
    }

    private var actionText: String {
        switch event.item.type ?? "" {
        case "like": return "赞了你的帖子"
        case "comment": return "评论了你的帖子"
        case "reply": return "回复了你的评论"
        case "favorite": return "收藏了你的帖子"
        case "share": return "分享了你的帖子"
        default: return "与你的帖子互动"
        }
    }

    private var actionIcon: String {
        switch event.item.type ?? "" {
        case "like": return "heart"
        case "favorite": return "bookmark"
        case "share": return "square.and.arrow.up"
        default: return "message"
        }
    }

    private var detailText: String? {
        guard let raw = event.item.content else { return nil }
        let parsed: String
        switch event.item.type ?? "" {
        case "comment", "reply":
            parsed = Self.after(raw, "：")
        case "like", "favorite":
            parsed = Self.after(raw, "了你的帖子")
        case "share":
            parsed = Self.after(raw, "分享了你的帖子")
        default:
            parsed = raw
        }
        let trimmed = parsed.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func after(_ text: String, _ marker: String) -> String {
        guard let range = text.range(of: marker) else { return "" }
        return String(text[range.upperBound...])
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            AppAvatar(
                url: event.actor?.avatar,
                size: 39,
                frameURL: event.actor?.avatarFrame,
                frameScale: CGFloat(event.actor?.avatarFrameScale ?? 1.0)
            )

            Spacer().frame(width: 10)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(actorName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(jjtColor(0xF5EFEB))
                        .lineLimit(1)
                    if let level = event.actor?.level, let name = level.name, !name.isEmpty {
                        NotificationVipChip(
                            name: name,
                            levelInTier: level.levelInTier,
                            colorHex: level.color,
                            tier: level.tier
                        )
                    }
                    Text(actionText)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                if let detail = detailText {
                    Spacer().frame(height: 4)
                    Text(detail)
                        .font(.system(size: 11))
                        .lineSpacing(5)
                        .foregroundStyle(Color.white.opacity(0.4))
                        .lineLimit(2)
                }
                Spacer().frame(height: 4)
                Text(formatInteractionTime(event.item.createTime))
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.25))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer().frame(width: 8)

            Image(systemName: actionIcon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(jjtColor(0xFF8FA6))
                .padding(.top, 2)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture { onClick() }
    }
}

private func formatInteractionTime(_ ms: Int64?) -> String {
    guard let ms, ms > 0 else { return "" }
    let now = Int64(Date().timeIntervalSince1970 * 1000)
    let diff = now - ms
    if diff < 60_000 { return "刚刚" }
    if diff < 3_600_000 { return "\(diff / 60_000) 分钟前" }
    if diff < 86_400_000 { return "\(diff / 3_600_000) 小时前" }
    if diff < 7 * 86_400_000 { return "\(diff / 86_400_000) 天前" }
    let f = DateFormatter()
    f.dateFormat = "MM-dd HH:mm"
    return f.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
}
