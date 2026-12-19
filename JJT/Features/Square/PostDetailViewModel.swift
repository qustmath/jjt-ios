import Foundation

/// 帖子详情状态（对齐安卓 PostDetailViewModel；付费解锁/编辑/分享 + 评论两层 v2/定位高亮）
@MainActor
final class PostDetailViewModel: ObservableObject {

    @Published var post: PostInfo?
    @Published var comments: [CommentInfo] = []
    @Published var isLoading = false
    @Published var isFollowed = false
    @Published var errorMessage: String?
    /// 评论操作轻提示（删除成功/失败等，由页面 toast 展示）
    @Published var toastMessage: String?

    // 两层评论 v2：一级分页 + 二级回复懒加载
    @Published var commentPage = 1
    @Published var hasMoreComments = false
    @Published var isLoadingComments = false
    @Published var replies: [Int64: [CommentInfo]] = [:]
    @Published var expandedRoots: Set<Int64> = []
    @Published var loadingReplies: Set<Int64> = []
    @Published var replyPages: [Int64: Int] = [:]

    // 通知深链：定位/高亮某条评论
    @Published var targetRootId: Int64?
    @Published var highlightCommentId: Int64?
    @Published var commentTargetMissing = false
    @Published var focusScrollKey = 0
    /// 举报通知（report_author）进入：展示最近一条举报反馈
    @Published var reportFeedback: PostReportFeedback?

    let postId: Int64
    let showReportFeedback: Bool
    private let targetCommentId: Int64
    private var didFocusInitialTarget = false
    /// 同一评论点赞请求未返回前忽略重复点击，避免重复计数
    private var likedCommentPending: Set<Int64> = []
    /// 评论列表代次：整表重拉时递增，丢弃旧请求（懒加载/分页/回复）回包
    private var commentEpoch = 0

    init(postId: Int64, targetCommentId: Int64 = 0, showReportFeedback: Bool = false) {
        self.postId = postId
        self.targetCommentId = targetCommentId
        self.showReportFeedback = showReportFeedback
    }

    func load() {
        isLoading = true
        Task {
            do {
                let p = try await SocialAPI.postDetail(id: postId)
                post = p
                isLoading = false
                errorMessage = nil
                if showReportFeedback {
                    reportFeedback = try? await SocialAPI.reportFeedback(postId: postId)
                }
                async let f: () = checkFollow(authorId: p.userId)
                await loadComments()
                if !didFocusInitialTarget, targetCommentId > 0 {
                    didFocusInitialTarget = true
                    await focusComment(targetId: targetCommentId)
                }
                _ = await f
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func deduped(_ list: [CommentInfo]) -> [CommentInfo] {
        var seen = Set<Int64>()
        return list.filter { seen.insert($0.id).inserted }
    }

    private func loadComments() async {
        commentEpoch += 1
        let epoch = commentEpoch
        loadingReplies = []
        isLoadingComments = false

        // 两层评论 v2：一级分页（likeCount/replyCount/liked）
        if let page = try? await SocialAPI.commentsV2(postId: postId, pageNo: 1, pageSize: 20) {
            guard epoch == commentEpoch else { return }
            let list = deduped(page.list ?? [])
            let total = page.total ?? Int64(list.count)
            comments = list
            commentPage = 1
            hasMoreComments = Int64(list.count) < total
            replies = [:]
            expandedRoots = []
            replyPages = [:]
            return
        }
        guard epoch == commentEpoch else { return }

        // 兜底：v2 不可用时退回老平铺列表，评论区不空白
        // 老接口不返回 rootId，按 parentId 在客户端还原两层（历史最多两层）
        guard let flat = try? await SocialAPI.comments(postId: postId) else { return }
        guard epoch == commentEpoch else { return }
        let roots = flat.filter { ($0.parentId ?? 0) == 0 }
        let nonRoots = flat.filter { ($0.parentId ?? 0) != 0 }
        var grouped: [Int64: [CommentInfo]] = [:]
        for c in nonRoots {
            let parent = flat.first { $0.id == c.parentId }
            let rootKey: Int64
            if let parent {
                if (parent.parentId ?? 0) == 0 {
                    rootKey = parent.id
                } else {
                    rootKey = parent.parentId ?? parent.id
                }
            } else {
                rootKey = c.parentId ?? 0
            }
            grouped[rootKey, default: []].append(c)
        }
        let mappedRoots: [CommentInfo] = roots.map { root -> CommentInfo in
            var r = root
            r.replyCount = grouped[root.id]?.count ?? 0
            return r
        }
        comments = deduped(mappedRoots)
        replies = grouped.mapValues { deduped($0) }
        commentPage = 1
        hasMoreComments = false
        expandedRoots = []
        replyPages = [:]
    }

    /**
     通知深链定位评论：
     - 老平铺接口返回全部可见评论，用它兜底找目标（不新增后端接口）
     - 一级评论：不在首屏就插到列表头；二级回复：补 root + 其全部可见回复并展开
     - 找不到（已删/待审）→ commentTargetMissing，帖子照常展示、评论区顶部提示
     */
    private func focusComment(targetId: Int64) async {
        let flat = (try? await SocialAPI.comments(postId: postId)) ?? []
        let all = flat.isEmpty ? (comments + replies.values.flatMap { $0 }) : flat
        guard let target = all.first(where: { $0.id == targetId }) else {
            commentTargetMissing = true
            return
        }
        var byId: [Int64: CommentInfo] = [:]
        for c in all { byId[c.id] = c }
        var root = target
        var climb = 0
        while let pid = root.parentId, pid > 0, climb < 20 {
            guard let parent = byId[pid] else { break }
            root = parent
            climb += 1
        }
        if !comments.contains(where: { $0.id == root.id }) {
            comments.insert(root, at: 0)
        }
        if root.id != target.id {
            func ancestorId(_ c: CommentInfo) -> Int64 {
                var cur = c
                var steps = 0
                while let pid = cur.parentId, pid > 0, steps < 20 {
                    guard let parent = byId[pid] else { break }
                    cur = parent
                    steps += 1
                }
                return cur.id
            }
            let rootReplies = all.filter { $0.id != root.id && ancestorId($0) == root.id }
            let existingReplies = replies[root.id] ?? []
            replies[root.id] = deduped(rootReplies + existingReplies)
            expandedRoots.insert(root.id)
        }
        targetRootId = root.id
        highlightCommentId = target.id
        commentTargetMissing = false
        focusScrollKey += 1
    }

    func clearCommentHighlight(id: Int64) {
        if highlightCommentId == id { highlightCommentId = nil }
    }

    func loadMoreComments() {
        guard post != nil, hasMoreComments, !isLoadingComments else { return }
        isLoadingComments = true
        let next = commentPage + 1
        let epoch = commentEpoch
        Task {
            defer {
                if epoch == commentEpoch { isLoadingComments = false }
            }
            guard let page = try? await SocialAPI.commentsV2(postId: postId, pageNo: next, pageSize: 20) else { return }
            guard epoch == commentEpoch else { return }
            let merged = deduped(comments + (page.list ?? []))
            let total = page.total ?? Int64(merged.count)
            comments = merged
            commentPage = next
            hasMoreComments = Int64(merged.count) < total
        }
    }

    /// 展开/收起某条一级评论的回复；首次展开拉第一页
    func toggleReplies(root: CommentInfo) {
        if expandedRoots.contains(root.id) {
            expandedRoots.remove(root.id)
            return
        }
        expandedRoots.insert(root.id)
        if (replies[root.id] ?? []).isEmpty {
            loadReplyPage(rootId: root.id, pageNo: 1)
        }
    }

    func loadMoreReplies(root: CommentInfo) {
        loadReplyPage(rootId: root.id, pageNo: (replyPages[root.id] ?? 0) + 1)
    }

    private func loadReplyPage(rootId: Int64, pageNo: Int) {
        guard !loadingReplies.contains(rootId) else { return }
        loadingReplies.insert(rootId)
        let epoch = commentEpoch
        Task {
            defer {
                if epoch == commentEpoch { _ = loadingReplies.remove(rootId) }
            }
            guard let page = try? await SocialAPI.commentReplies(rootId: rootId, pageNo: pageNo, pageSize: 50) else { return }
            guard epoch == commentEpoch else { return }
            let existing = pageNo == 1 ? [] : (replies[rootId] ?? [])
            let merged = deduped(existing + (page.list ?? []))
            replies[rootId] = merged
            replyPages[rootId] = pageNo
        }
    }

    private func findComment(id: Int64) -> CommentInfo? {
        if let c = comments.first(where: { $0.id == id }) { return c }
        for list in replies.values {
            if let c = list.first(where: { $0.id == id }) { return c }
        }
        return nil
    }

    private func applyCommentLike(id: Int64, liked: Bool, likeCount: Int) {
        for i in comments.indices where comments[i].id == id {
            comments[i].liked = liked
            comments[i].likeCount = likeCount
        }
        for rootId in Array(replies.keys) {
            guard var updated = replies[rootId],
                  let idx = updated.firstIndex(where: { $0.id == id }) else { continue }
            updated[idx].liked = liked
            updated[idx].likeCount = likeCount
            replies[rootId] = updated
        }
    }

    /**
     评论点赞/取消：
     - 乐观更新，失败回滚
     - 同一评论请求未返回前忽略重复点击，不重复计数
     - 成功后以服务端返回的 liked 收敛（相对当前展示态校正计数）
     */
    func toggleCommentLike(_ comment: CommentInfo) {
        let commentId = comment.id
        guard !likedCommentPending.contains(commentId) else { return }
        guard let current = findComment(id: commentId) else { return }
        let oldLiked = current.liked == true
        let oldCount = current.likeCount ?? 0
        let targetLiked = !oldLiked
        likedCommentPending.insert(commentId)
        applyCommentLike(id: commentId, liked: targetLiked,
                         likeCount: max(0, oldCount + (targetLiked ? 1 : -1)))
        Task {
            defer { _ = likedCommentPending.remove(commentId) }
            do {
                let serverLiked = try await SocialAPI.likeComment(commentId: commentId)
                let base = findComment(id: commentId) ?? current
                let baseLiked = base.liked == true
                let baseCount = base.likeCount ?? 0
                let delta = serverLiked == baseLiked ? 0 : (serverLiked ? 1 : -1)
                applyCommentLike(id: commentId, liked: serverLiked,
                                 likeCount: max(0, baseCount + delta))
            } catch {
                applyCommentLike(id: commentId, liked: oldLiked, likeCount: oldCount)
                toastMessage = error.localizedDescription
            }
        }
    }

    private func checkFollow(authorId: Int64?) async {
        guard let authorId, authorId != TokenManager.shared.userId else { return }
        if let r = try? await FollowAPI.check(userId: authorId) { isFollowed = r }
    }

    /// 关注/取关（对齐安卓 toggleFollow）
    func toggleFollow() {
        guard let uid = post?.userId, uid != TokenManager.shared.userId else { return }
        Task {
            let ok = isFollowed
                ? try? await FollowAPI.unfollow(userId: uid)
                : try? await FollowAPI.follow(userId: uid)
            if ok != nil { isFollowed.toggle() }
        }
    }

    /// 点赞（乐观更新，失败回滚）
    func toggleLike() {
        guard var p = post else { return }
        let old = p
        p = p.updating(liked: !(p.liked ?? false), likeDelta: (p.liked ?? false) ? -1 : 1)
        post = p
        Task {
            if (try? await SocialAPI.like(postId: postId)) == nil { post = old }
        }
    }

    func toggleFavorite() {
        guard var p = post else { return }
        let old = p
        p = p.updating(favorited: !(p.favorited ?? false), favoriteDelta: (p.favorited ?? false) ? -1 : 1)
        post = p
        Task {
            if (try? await SocialAPI.favorite(postId: postId)) == nil { post = old }
        }
    }

    /// 发评论/回复：成功后重拉列表（保留已展开的楼）并同步计数
    func addComment(content: String, parentId: Int64?) async -> Bool {
        let c = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !c.isEmpty else { return false }
        do {
            _ = try await SocialAPI.addComment(postId: postId, parentId: parentId, content: c)
            let expanded = expandedRoots
            await loadComments()
            expandedRoots = expanded
            for rootId in expanded {
                loadReplyPage(rootId: rootId, pageNo: 1)
            }
            if var p = post {
                p = p.updating(commentDelta: 1)
                post = p
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// 删除自己的评论（v2）：一级级联删回复；删后重拉列表与帖子计数（服务端口径为准）
    func deleteComment(_ commentId: Int64) {
        Task {
            do {
                _ = try await SocialAPI.deleteCommentV2(id: commentId)
                let root = comments.first { $0.id == commentId }
                // 一级评论实际带走 1 + replyCount 条；二级只删 1 条（仅详情接口不可用时的兜底）
                let removed = root != nil ? 1 + (root?.replyCount ?? 0) : 1
                let expanded = expandedRoots
                await loadComments()
                expandedRoots = expanded
                for rootId in expanded {
                    loadReplyPage(rootId: rootId, pageNo: 1)
                }
                // 重拉帖子拿权威 commentCount（含待审回复的原口径本地算不准）
                if let fresh = try? await SocialAPI.postDetail(id: postId) {
                    post = fresh
                } else if var p = post {
                    p = p.updating(commentDelta: -removed)
                    post = p
                }
                toastMessage = "已删除"
            } catch {
                toastMessage = error.localizedDescription
            }
        }
    }

    /// 付费解锁（由支付密码守卫回调传入密码；成功抛错交给守卫展示）。
    /// 解锁成功后重拉详情拿全文/完整视频。
    func unlock(payPassword: String) async throws {
        _ = try await SocialAPI.unlock(postId: postId, payPassword: payPassword)
        load()
    }
}

/// 局部更新辅助（PostInfo 是值类型且字段 let，复制改值）
private extension PostInfo {
    func updating(liked: Bool? = nil, likeDelta: Int = 0,
                  favorited: Bool? = nil, favoriteDelta: Int = 0,
                  commentDelta: Int = 0) -> PostInfo {
        PostInfo(
            id: id, userId: userId, nickname: nickname, avatar: avatar,
            levelTier: levelTier,
            vipLevel: vipLevel, vipLevelColor: vipLevelColor, levelInTier: levelInTier,
            avatarFrame: avatarFrame, avatarFrameScale: avatarFrameScale,
            mediaType: mediaType, title: title, content: content,
            images: images, video: video, videoCover: videoCover,
            topics: topics, location: location, cityName: cityName,
            likeCount: max(0, (likeCount ?? 0) + likeDelta),
            commentCount: max(0, (commentCount ?? 0) + commentDelta),
            favoriteCount: max(0, (favoriteCount ?? 0) + favoriteDelta),
            viewCount: viewCount,
            liked: liked ?? self.liked,
            favorited: favorited ?? self.favorited,
            unlocked: unlocked, paidPrice: paidPrice, previewSeconds: previewSeconds, auditStatus: auditStatus,
            createTime: createTime
        )
    }
}
