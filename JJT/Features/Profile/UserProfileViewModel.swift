import Foundation

@MainActor
final class UserProfileViewModel: ObservableObject {

    @Published var profile: UserProfileInfo?
    @Published var posts: [PostInfo] = []
    /// 仅主资料首屏转圈（动态/礼物/功能开关后台填充，不阻塞首屏）
    @Published var isLoading = false
    @Published var postsLoading = true
    @Published var postsError = false
    @Published var isLoadingMore = false
    @Published var loadMoreError = false
    /// 关注/取关请求中（防连点重入）
    @Published var followSaving = false
    @Published var hasMore = true
    @Published var page = 1
    @Published var error: String?
    /// 宠爱礼物箱（gift-wall/user 前 4；失败静默）
    @Published var wallGifts: [GiftWallItem] = []
    /// 主页功能开关（profile-features；读取失败为 disabled 全 false）
    @Published var features: ProfileFeatures?
    /// 活动足迹聚合（票 33；后台静默加载，失败保持 nil 不渲染入口卡）
    @Published var activities: ProfileActivities?
    /// 风物集聚合（票 35；开关开启时后台静默加载，失败保持 nil 只展示静态封面）
    @Published var fengwuji: FengwujiResp?
    /// 头像框选项与保存态（本人点头像更换，对齐安卓 frameOptions/frameSaving）
    @Published var frameOptions: AvatarFrameOptions?
    @Published var frameSaving = false

    private var userId: Int64 = 0
    /// 请求代次：重复 load / 切换用户后，旧请求的回写一律丢弃
    private var loadGeneration = 0

    var isSelf: Bool {
        if profile?.isSelf == true { return true }
        guard let currentUserId = TokenManager.shared.userId else { return false }
        return profile?.id == currentUserId
    }

    /// 首屏只等主资料；features / 礼物墙 / 动态首页并行后台填充
    func load(userId: Int64) {
        self.userId = userId
        loadGeneration += 1
        let generation = loadGeneration

        profile = nil
        posts = []
        isLoading = true
        postsLoading = true
        postsError = false
        isLoadingMore = false
        loadMoreError = false
        followSaving = false
        hasMore = true
        page = 1
        error = nil
        wallGifts = []
        features = nil
        activities = nil
        fengwuji = nil
        frameOptions = nil
        frameSaving = false

        // 主资料：唯一驱动整屏 isLoading 的请求
        Task {
            defer {
                if generation == self.loadGeneration { self.isLoading = false }
            }
            do {
                let p = try await UserAPI.getProfile(userId: userId)
                guard generation == self.loadGeneration else { return }
                self.profile = p
            } catch {
                guard generation == self.loadGeneration else { return }
                self.error = error.localizedDescription
            }
        }

        // 功能开关：读取失败静默按全 false（不抛错、不阻塞主页）
        // 风物集入口先按开关显隐（静态封面），仅开关为 true 时再后台拉聚合计数；失败静默保持 nil
        Task {
            let fetched = try? await UserAPI.getProfileFeatures()
            guard generation == self.loadGeneration else { return }
            let resolved = fetched ?? ProfileFeatures.disabled
            self.features = resolved
            guard resolved.fengwujiEnabled == true else { return }
            let data = try? await UserAPI.getFengwuji(userId: userId)
            guard generation == self.loadGeneration else { return }
            if let data {
                self.fengwuji = data
            }
        }

        // 活动足迹聚合：失败静默（动态 Tab 入口卡不渲染）；不阻塞首屏
        Task {
            let fetched = try? await UserAPI.getActivities(userId: userId)
            guard generation == self.loadGeneration else { return }
            if let fetched {
                self.activities = fetched
            }
        }

        // 礼物墙：失败静默（资料 Tab 不显示礼物箱）
        Task {
            let fetched = try? await GiftAPI.userGiftWall(userId: userId)
            guard generation == self.loadGeneration else { return }
            if let fetched {
                self.wallGifts = fetched
            }
        }

        // 动态第 1 页：失败用独立错误态表达，不伪装成「暂无动态」
        Task {
            do {
                let result = try await SocialAPI.userPostList(userId: userId, pageNo: 1, pageSize: 20)
                guard generation == self.loadGeneration else { return }
                let list = result.list ?? []
                self.posts = list
                self.page = 1
                self.hasMore = list.count >= 20
                self.postsLoading = false
                self.postsError = false
            } catch {
                guard generation == self.loadGeneration else { return }
                self.postsLoading = false
                self.postsError = true
            }
        }
    }

    /// 加载更多（失败后禁止自动重试，等底部按钮手动触发）
    func loadMore(userId: Int64) {
        guard !isLoadingMore, hasMore else { return }
        let generation = loadGeneration
        let nextPage = page + 1
        isLoadingMore = true
        loadMoreError = false
        Task {
            defer {
                if generation == self.loadGeneration { self.isLoadingMore = false }
            }
            do {
                let result = try await SocialAPI.userPostList(userId: userId, pageNo: nextPage, pageSize: 20)
                guard generation == self.loadGeneration else { return }
                let list = result.list ?? []
                self.posts += list
                self.page = nextPage
                self.hasMore = list.count >= 20
            } catch {
                guard generation == self.loadGeneration else { return }
                self.loadMoreError = true
            }
        }
    }

    /// 关注/取关：目标状态在请求前固定，成功后同步 isFollowing 与 fansCount
    func toggleFollow() {
        guard !followSaving, let current = profile else { return }
        let targetId = current.id
        let generation = loadGeneration
        let targetFollowing = current.isFollowing != true
        followSaving = true
        Task {
            defer {
                if generation == self.loadGeneration { self.followSaving = false }
            }
            do {
                if targetFollowing {
                    _ = try await FollowAPI.follow(userId: targetId)
                } else {
                    _ = try await FollowAPI.unfollow(userId: targetId)
                }
                guard generation == self.loadGeneration else { return }
                if var p = self.profile, p.id == targetId {
                    p.isFollowing = targetFollowing
                    p.fansCount = (p.fansCount ?? 0) + (targetFollowing ? 1 : -1)
                    self.profile = p
                }
            } catch {
                guard generation == self.loadGeneration else { return }
                self.error = error.localizedDescription
            }
        }
    }

    /// 删除自己的帖子（后端连带删除云端媒体），成功从列表移除并重拉资料刷新统计
    func deletePost(_ postId: Int64, onComplete: (() -> Void)? = nil) {
        let generation = loadGeneration
        let uid = profile?.id
        Task {
            defer { onComplete?() }
            do {
                _ = try await SocialAPI.deletePost(id: postId)
                guard generation == self.loadGeneration else { return }
                self.posts.removeAll { $0.id == postId }
                if let uid {
                    let result = try? await UserAPI.getProfile(userId: uid)
                    if let updated = result, generation == self.loadGeneration {
                        self.profile = updated
                    }
                }
            } catch {
                guard generation == self.loadGeneration else { return }
                self.error = error.localizedDescription
            }
        }
    }

    /// 本人资料更新（头像/封面/昵称/签名），成功后刷新
    func updateSelf(_ req: UpdateUserReq) {
        let uid = userId
        let generation = loadGeneration
        Task {
            do {
                _ = try await UserAPI.updateUserInfo(req)
                let p = try await UserAPI.getProfile(userId: uid)
                guard generation == self.loadGeneration else { return }
                self.profile = p
            } catch {
                guard generation == self.loadGeneration else { return }
                self.error = error.localizedDescription
            }
        }
    }

    /// 加载头像框选项（默认框 + 段位专属框含解锁态；失败静默）
    func loadFrameOptions() {
        let generation = loadGeneration
        Task {
            let fetched = try? await AvatarFrameAPI.options()
            guard generation == self.loadGeneration else { return }
            if let fetched {
                self.frameOptions = fetched
            }
        }
    }

    /// 更换头像框（url 空串 = 摘下），成功后刷新资料与选项
    func selectFrame(url: String) {
        let uid = userId
        let generation = loadGeneration
        frameSaving = true
        Task {
            defer {
                if generation == self.loadGeneration { self.frameSaving = false }
            }
            do {
                _ = try await UserAPI.updateUserInfo(UpdateUserReq(avatarFrame: url))
                jjtShowToast(url.isEmpty ? "已摘下头像框" : "已更换头像框")
                let p = try await UserAPI.getProfile(userId: uid)
                guard generation == self.loadGeneration else { return }
                self.profile = p
                let fetchedOptions = try? await AvatarFrameAPI.options()
                if let options = fetchedOptions, generation == self.loadGeneration {
                    self.frameOptions = options
                }
            } catch {
                guard generation == self.loadGeneration else { return }
                self.error = error.localizedDescription
            }
        }
    }

    func clearError() { error = nil }
}
