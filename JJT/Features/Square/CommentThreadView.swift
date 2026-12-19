import SwiftUI

/// 两层评论：一级评论 + 展开时懒加载的二级回复（对齐安卓 CommentThread）
struct CommentThreadView: View {

    let root: CommentInfo
    let replies: [CommentInfo]
    var highlightCommentId: Int64? = nil
    let expanded: Bool
    let loading: Bool
    let currentUserId: Int64?
    let onReply: (CommentInfo) -> Void
    let onUserClick: (Int64) -> Void
    let onLike: (CommentInfo) -> Void
    let onToggleReplies: () -> Void
    let onLoadMoreReplies: () -> Void
    let onDelete: (CommentInfo) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CommentItemView(
                comment: root,
                isReply: false,
                replyLabel: nil,
                highlighted: root.id == highlightCommentId,
                currentUserId: currentUserId,
                onReply: { onReply(root) },
                onUserClick: onUserClick,
                onLike: { onLike(root) },
                onDelete: { onDelete(root) }
            )
            let replyCount = root.replyCount ?? 0
            if replyCount > 0 || expanded {
                HStack(spacing: 0) {
                    Button {
                        onToggleReplies()
                    } label: {
                        Text(loading && replies.isEmpty ? "加载中…" : (expanded ? "收起回复" : "展开 \(replyCount) 条回复"))
                            .font(.system(size: 10))
                            .foregroundStyle(Noir.gold.opacity(0.8))
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 66)
                .padding(.trailing, 20)
                .padding(.top, 2)
                .padding(.bottom, 4)
            }
            if expanded {
                ForEach(replies) { reply in
                    CommentItemView(
                        comment: reply,
                        isReply: true,
                        replyLabel: replyLabel(for: reply),
                        highlighted: reply.id == highlightCommentId,
                        currentUserId: currentUserId,
                        onReply: { onReply(reply) },
                        onUserClick: onUserClick,
                        onLike: { onLike(reply) },
                        onDelete: { onDelete(reply) }
                    )
                }
                if !loading && replies.count < replyCount {
                    HStack(spacing: 0) {
                        Button {
                            onLoadMoreReplies()
                        } label: {
                            Text("加载更多回复")
                                .font(.system(size: 10))
                                .foregroundStyle(Noir.gold.opacity(0.7))
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 66)
                    .padding(.trailing, 20)
                    .padding(.top, 2)
                    .padding(.bottom, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func replyLabel(for reply: CommentInfo) -> String? {
        guard let pid = reply.parentId, pid > 0 else { return nil }
        if pid == root.id { return root.nickname ?? "用户\(root.userId ?? 0)" }
        if let parent = replies.first(where: { $0.id == pid }) {
            return parent.nickname ?? "用户"
        }
        return "用户"
    }
}

/// 单条评论（一级 / 二级共用；白色呼吸高亮 0→0.30→0，每次 0.8s，共 3 次）
struct CommentItemView: View {

    let comment: CommentInfo
    let isReply: Bool
    let replyLabel: String?
    let highlighted: Bool
    let currentUserId: Int64?
    let onReply: () -> Void
    let onUserClick: (Int64) -> Void
    let onLike: () -> Void
    let onDelete: () -> Void

    @State private var highlightAlpha: Double = 0

    private var isOwnComment: Bool {
        guard let uid = comment.userId, let me = currentUserId else { return false }
        return uid == me
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                if let uid = comment.userId, uid > 0 { onUserClick(uid) }
            } label: {
                AppAvatar(url: comment.avatar,
                          size: isReply ? 26 : 32,
                          frameURL: comment.avatarFrame,
                          frameScale: CGFloat(comment.avatarFrameScale ?? 1.2))
                    .frame(width: isReply ? 28 : 36, height: isReply ? 28 : 36)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(comment.nickname ?? "用户\(comment.userId ?? 0)")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.4))
                            .lineLimit(1)
                        if let vip = comment.vipLevel {
                            let c = Noir.tierColor(comment.vipLevelColor)
                            Text("\(vip) · Lv.\(comment.levelInTier ?? 1)")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(c)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color(red: 0x0C/255, green: 0x0C/255, blue: 0x10/255).opacity(0.9))
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(c.opacity(0.55), lineWidth: 1))
                        }
                        Spacer(minLength: 4)
                        Text(comment.createTime.map(PostDetailView.formatTime) ?? "")
                            .font(.system(size: 10))
                            .foregroundStyle(Noir.textFaint)
                    }
                    if let replyLabel, !replyLabel.isEmpty {
                        Text("回复 \(replyLabel)")
                            .font(.system(size: 10))
                            .foregroundStyle(Noir.gold.opacity(0.7))
                    }
                    Text(comment.content)
                        .font(.system(size: 13))
                        .lineSpacing(6)
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { onReply() }
                .onLongPressGesture { if isOwnComment { onDelete() } }
                HStack(spacing: 0) {
                    let liked = comment.liked == true
                    let count = comment.likeCount ?? 0
                    Button {
                        onLike()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: liked ? "heart.fill" : "heart")
                                .font(.system(size: 12))
                            if count > 0 {
                                Text("\(count)")
                                    .font(.system(size: 10))
                            }
                        }
                        .foregroundStyle(liked ? Noir.crimsonHot : Color.white.opacity(0.35))
                        .padding(.horizontal, 2)
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("点赞")

                    Spacer().frame(width: 14)

                    Button {
                        onReply()
                    } label: {
                        Text("回复")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.35))
                            .padding(.horizontal, 2)
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                }
                .padding(.top, 4)
            }
        }
        .padding(.leading, isReply ? 56 : 20)
        .padding(.trailing, 20)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(highlightAlpha)))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(highlighted ? highlightAlpha * 2 : 0), lineWidth: 1)
        )
        .task(id: highlighted) {
            if highlighted {
                highlightAlpha = 0
                for _ in 0..<3 {
                    withAnimation(.easeInOut(duration: 0.4)) { highlightAlpha = 0.30 }
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeInOut(duration: 0.4)) { highlightAlpha = 0 }
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    guard !Task.isCancelled else { return }
                }
            } else {
                highlightAlpha = 0
            }
        }
        .id("comment-\(comment.id)")
    }
}

/// 评论列表「加载更多」行（普通详情页与视频沉浸面板共用）
struct LoadMoreCommentsRow: View {

    let loading: Bool
    let action: () -> Void

    var body: some View {
        Button {
            action()
        } label: {
            Text(loading ? "加载中…" : "加载更多私语")
                .font(.system(size: 11))
                .foregroundStyle(Noir.gold.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 20)
                .padding(.top, 6)
                .padding(.bottom, 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(loading)
    }
}
