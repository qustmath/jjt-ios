import Foundation

// MARK: - 模型（对齐安卓 UserProfileApi.kt / FollowApi.kt）

/// 用户主页公开资料（字段对齐安卓 UserProfileApi.kt；新增字段全部可选，缺省宽容解码）
struct UserProfileInfo: Decodable {
    let id: Int64
    let nickname: String?
    let avatar: String?
    let avatarFrame: String?
    let avatarFrameScale: Double?
    let profileBg: String?
    let sex: Int?
    let areaName: String?
    let mark: String?
    let level: UserLevelInfo?
    let postCount: Int?
    let followCount: Int?
    var fansCount: Int?
    let likeCount: Int?
    var isFollowing: Bool?
    let isMutual: Bool?
    let isSelf: Bool?
    // 主页身份区（票 32 消费）
    let ipLocationName: String?
    let isRealname: Bool?
    let mbtiTag: String?
    let attrTag: String?
    let careerLabel: String?
    let incomeLabel: String?
    // 完善资料（公开字段，票 32 消费 / 后续票复用）
    let age: Int?
    let zodiac: String?
    let hometownName: String?
    let height: Int?
    let weight: Int?
    let roles: [String]?
    let roleLabels: [String]?
    let interests: [String]?
    let customInterests: [String]?
    let interestLabels: [String]?
    let purpose: String?
    let purposeLabel: String?
    let activities: [String]?
    let customActivities: [String]?
    let activityLabels: [String]?
    // 隐私相册（票 34 消费；本票仅定义模型，不渲染 UI）
    let albumCount: Int?
    let albumImages: [ProfileAlbumImage]?
}

/// 主页功能开关（profile-features；读取失败按全 false 语义，由调用方兜底）
struct ProfileFeatures: Decodable {
    let activityEntryEnabled: Bool?
    let albumEnabled: Bool?
    let fengwujiEnabled: Bool?

    static let disabled = ProfileFeatures(activityEntryEnabled: false, albumEnabled: false, fengwujiEnabled: false)
}

/// 隐私相册图片（票 34 接入；本票仅定义模型，不做 UI）
struct ProfileAlbumImage: Decodable {
    let id: Int64?
    let url: String?
}

/// 隐私相册上传请求（票 34；字段对齐安卓 AlbumAddReq）
struct AlbumAddReq: Encodable {
    let url: String
}

/// 隐私相册排序请求（票 34；必须提交当前相册全集 ID，字段对齐安卓 AlbumSortReq）
struct AlbumSortReq: Encodable {
    let ids: [Int64]
}

/// 活动足迹聚合（票 33；字段对齐安卓 UserProfileApi.kt ProfileActivities）
/// 本人返回全量并带 visible 标记；他人由服务端过滤私密项，客户端只渲染返回数据。
struct ProfileActivities: Decodable {
    /// 服务端 JSON 字段为 self（本人视角 true）
    let isSelf: Bool?
    /// 仅本人视角返回：已隐藏投票信息（D12 提示条）
    let voterHidden: Bool?
    let total: Int?
    let pageantEntries: [ProfilePageantEntry]?
    let pageantVoter: ProfileVoterRank?
    let groupEvents: [ProfileGroupEvent]?

    private enum CodingKeys: String, CodingKey {
        case isSelf = "self"
        case voterHidden
        case total
        case pageantEntries
        case pageantVoter
        case groupEvents
    }
}

/// 参赛作品条目（票 33）
struct ProfilePageantEntry: Decodable, Identifiable {
    let id: Int64
    let activityId: Int64?
    let cover: String?
    let votes: Int64?
    let rank: Int?
    let visible: Bool?
}

/// 投票人榜摘要（票 33）
struct ProfileVoterRank: Decodable {
    let rank: Int?
    let votes: Int64?
    let visible: Bool?
}

/// 进行中组局摘要（票 33）
struct ProfileGroupEvent: Decodable, Identifiable {
    let id: Int64
    let title: String?
    let cover: String?
    /// yyyy-MM-dd HH:mm:ss
    let eventTime: String?
    let location: String?
    let currentCount: Int?
    let participantLimit: Int?
    let visible: Bool?
}

/// 活动可见性保存请求（票 33；scope=pageant_entry/pageant_voter/group_event）
struct ActivityVisibilityReq: Encodable {
    let scope: String
    let refId: Int64
    let visible: Bool

    init(scope: String, refId: Int64 = 0, visible: Bool) {
        self.scope = scope
        self.refId = refId
        self.visible = visible
    }
}

// MARK: - 风物集聚合（票 35；字段对齐安卓 FengwujiApi.kt，供票 36 复用）
// 所有字段可选、缺省宽容解码；lit/total 只消费服务端返回值，客户端不计算/不写死。

/// 风物集聚合响应（服务端已按 viewer 裁剪：他人勋章仅已获得、测验仅 visible=1）
struct FengwujiResp: Decodable {
    /// 服务端 JSON 字段为 self（本人视角 true）
    let isSelf: Bool?
    let litTotal: Int?
    let total: Int?
    let stores: FengwujiStoreModule?
    let knowledge: FengwujiKnowledgeModule?
    let orders: FengwujiOrderModule?
    let badges: FengwujiBadgeModule?
    let quiz: FengwujiQuizModule?

    private enum CodingKeys: String, CodingKey {
        case isSelf = "self"
        case litTotal, total, stores, knowledge, orders, badges, quiz
    }
}

struct FengwujiStoreModule: Decodable {
    let lit: Int?
    let total: Int?
    let cards: [FengwujiStoreCard]?
}

struct FengwujiStoreCard: Decodable {
    let cityCode: Int?
    let cityName: String?
    let cover: String?
    let count: Int64?
    let lastSuccessAt: String?

    private enum CodingKeys: String, CodingKey {
        case cityCode, cityName, cover, count, lastSuccessAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cityCode = try c.decodeIfPresent(Int.self, forKey: .cityCode)
        cityName = try c.decodeIfPresent(String.self, forKey: .cityName)
        cover = try c.decodeIfPresent(String.self, forKey: .cover)
        count = try c.decodeIfPresent(Int64.self, forKey: .count)
        // lastSuccessAt 后端 LocalDateTime 无 @JsonFormat → 毫秒时间戳数字，需宽容解码
        lastSuccessAt = try c.decodeLenientString(forKey: .lastSuccessAt)
    }
}

struct FengwujiKnowledgeModule: Decodable {
    let lit: Int?
    let total: Int?
    let cards: [FengwujiKnowledgeCard]?
}

struct FengwujiKnowledgeCard: Decodable {
    let courseId: Int64?
    let name: String?
    let cover: String?
    let teacherName: String?
    let unlockTime: String?

    private enum CodingKeys: String, CodingKey {
        case courseId, name, cover, teacherName, unlockTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        courseId = try c.decodeIfPresent(Int64.self, forKey: .courseId)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        cover = try c.decodeIfPresent(String.self, forKey: .cover)
        teacherName = try c.decodeIfPresent(String.self, forKey: .teacherName)
        // unlockTime 后端 LocalDateTime 无 @JsonFormat → 毫秒时间戳数字，需宽容解码
        unlockTime = try c.decodeLenientString(forKey: .unlockTime)
    }
}

struct FengwujiOrderModule: Decodable {
    let lit: Int?
    let total: Int?
    let cards: [FengwujiOrderCard]?
}

struct FengwujiOrderCard: Decodable {
    let spuId: Int64?
    let spuName: String?
    let picUrl: String?
    let count: Int?
    let verifyDate: String?

    private enum CodingKeys: String, CodingKey {
        case spuId, spuName, picUrl, count, verifyDate
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        spuId = try c.decodeIfPresent(Int64.self, forKey: .spuId)
        spuName = try c.decodeIfPresent(String.self, forKey: .spuName)
        picUrl = try c.decodeIfPresent(String.self, forKey: .picUrl)
        count = try c.decodeIfPresent(Int.self, forKey: .count)
        // verifyDate 后端 LocalDateTime 无 @JsonFormat → 毫秒时间戳数字，需宽容解码
        verifyDate = try c.decodeLenientString(forKey: .verifyDate)
    }
}

struct FengwujiBadgeModule: Decodable {
    let lit: Int?
    let total: Int?
    let cards: [FengwujiBadgeCard]?
    let groups: [FengwujiBadgeGroup]?
}

struct FengwujiBadgeGroup: Decodable {
    let windGroup: String?
    let lit: Int?
    let total: Int?
}

struct FengwujiBadgeCard: Decodable {
    let badgeId: Int64?
    let windGroup: String?
    let name: String?
    let icon: String?
    let rarity: String?
    let stages: Int?
    let stage: Int?
    let owned: Bool?
    let acquiredAt: String?

    private enum CodingKeys: String, CodingKey {
        case badgeId, windGroup, name, icon, rarity, stages, stage, owned, acquiredAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        badgeId = try c.decodeIfPresent(Int64.self, forKey: .badgeId)
        windGroup = try c.decodeIfPresent(String.self, forKey: .windGroup)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        rarity = try c.decodeIfPresent(String.self, forKey: .rarity)
        stages = try c.decodeIfPresent(Int.self, forKey: .stages)
        stage = try c.decodeIfPresent(Int.self, forKey: .stage)
        owned = try c.decodeIfPresent(Bool.self, forKey: .owned)
        // acquiredAt 后端 LocalDateTime 无 @JsonFormat → 毫秒时间戳数字，需宽容解码
        acquiredAt = try c.decodeLenientString(forKey: .acquiredAt)
    }
}

struct FengwujiQuizModule: Decodable {
    let lit: Int?
    let total: Int?
    let cards: [FengwujiQuizCard]?
}

struct FengwujiQuizCard: Decodable {
    let quizId: Int64?
    let name: String?
    let label: String?
    let visible: Bool?
    let updatedAt: String?

    private enum CodingKeys: String, CodingKey {
        case quizId, name, label, visible, updatedAt
    }

    /// 显式保留成员构造（自定义 init(from:) 会抑制合成成员构造，本文件 withQuizVisible 依赖）
    init(
        quizId: Int64?,
        name: String?,
        label: String?,
        visible: Bool?,
        updatedAt: String?
    ) {
        self.quizId = quizId
        self.name = name
        self.label = label
        self.visible = visible
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        quizId = try c.decodeIfPresent(Int64.self, forKey: .quizId)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        label = try c.decodeIfPresent(String.self, forKey: .label)
        visible = try c.decodeIfPresent(Bool.self, forKey: .visible)
        // updatedAt 后端 LocalDateTime 无 @JsonFormat → 毫秒时间戳数字，需宽容解码
        updatedAt = try c.decodeLenientString(forKey: .updatedAt)
    }
}

// MARK: - 风物集快照本地更新（票 37；对齐安卓 FengwujiResp.withQuizVisible）

extension FengwujiResp {
    /// 只替换对应测验卡，其他模块/卡片保持不变
    func withQuizVisible(quizId: Int64, visible: Bool) -> FengwujiResp {
        guard let module = quiz, let cards = module.cards else { return self }
        let updatedCards = cards.map { card in
            guard card.quizId == quizId else { return card }
            return FengwujiQuizCard(
                quizId: card.quizId,
                name: card.name,
                label: card.label,
                visible: visible,
                updatedAt: card.updatedAt
            )
        }
        return FengwujiResp(
            isSelf: isSelf,
            litTotal: litTotal,
            total: total,
            stores: stores,
            knowledge: knowledge,
            orders: orders,
            badges: badges,
            quiz: FengwujiQuizModule(
                lit: module.lit,
                total: module.total,
                cards: updatedCards
            )
        )
    }
}

struct FollowUser: Decodable, Identifiable {
    let userId: Int64
    let nickname: String?
    let avatar: String?
    let mark: String?
    var isMutual: Bool?
    let createTime: String?
    let avatarFrame: String?
    let avatarFrameScale: Double?
    let vipLevel: String?
    let vipLevelColor: String?
    let levelInTier: Int?
    /// 星标圈友（通讯录置顶；聊天信息页「星标圈友」开关 / 通讯录本地切换需可变）
    var starred: Bool?
    /// 「荆棘之火」连续互动天数（0=未点亮；已按 48h 宽限折算，对齐安卓 FollowUser.continuousDays）
    let continuousDays: Int?

    var id: Int64 { userId }

    // createTime 是 LocalDateTime → 后端序列化为毫秒时间戳数字，需宽容解码（与红包同款）
    private enum CodingKeys: String, CodingKey {
        case userId, nickname, avatar, mark, isMutual, createTime
        case avatarFrame, avatarFrameScale, vipLevel, vipLevelColor, levelInTier
        case starred, continuousDays
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = try c.decode(Int64.self, forKey: .userId)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
        avatar = try c.decodeIfPresent(String.self, forKey: .avatar)
        mark = try c.decodeIfPresent(String.self, forKey: .mark)
        isMutual = try c.decodeIfPresent(Bool.self, forKey: .isMutual)
        createTime = try c.decodeLenientString(forKey: .createTime)
        avatarFrame = try c.decodeIfPresent(String.self, forKey: .avatarFrame)
        avatarFrameScale = try c.decodeIfPresent(Double.self, forKey: .avatarFrameScale)
        vipLevel = try c.decodeIfPresent(String.self, forKey: .vipLevel)
        vipLevelColor = try c.decodeIfPresent(String.self, forKey: .vipLevelColor)
        levelInTier = try c.decodeIfPresent(Int.self, forKey: .levelInTier)
        starred = try c.decodeIfPresent(Bool.self, forKey: .starred)
        continuousDays = try c.decodeIfPresent(Int.self, forKey: .continuousDays)
    }
}

struct FollowPage: Decodable {
    let list: [FollowUser]?
    let total: Int64?
}

struct FriendApplyInfo: Decodable, Identifiable {
    let id: Int64
    let peerUserId: Int64
    let nickname: String?
    let avatar: String?
    let createTime: String?

    private enum CodingKeys: String, CodingKey {
        case id, peerUserId, nickname, avatar, createTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        peerUserId = try c.decode(Int64.self, forKey: .peerUserId)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
        avatar = try c.decodeIfPresent(String.self, forKey: .avatar)
        createTime = try c.decodeLenientString(forKey: .createTime)
    }
}

struct IntimateRelation: Decodable, Identifiable {
    let id: Int64
    let peerUserId: Int64
    let peerNickname: String?
    let peerAvatar: String?
    let myRole: String?
    let peerRole: String?
    let intimacy: Int?
}

struct IntimateInviteReq: Encodable {
    let peerUserId: Int64
    let role: String
}

// MARK: - SocialAPI 扩展（个人主页帖子/删帖）

extension SocialAPI {
    /// 指定用户的帖子列表
    static func userPostList(userId: Int64, pageNo: Int = 1, pageSize: Int = 20) async throws -> PageResult<PostInfo> {
        try await APIClient.shared.get("app-api/social/post/user-list", query: [
            "userId": String(userId), "pageNo": String(pageNo), "pageSize": String(pageSize)
        ])
    }

    /// 删除自己的帖子（连带删除云端媒体）
    static func deletePost(id: Int64) async throws -> Bool {
        try await APIClient.shared.delete("app-api/social/post/delete", query: ["id": String(id)])
    }
}

// MARK: - UserAPI 扩展（公开主页资料）

extension UserAPI {
    static func getProfile(userId: Int64) async throws -> UserProfileInfo {
        try await APIClient.shared.get("app-api/member/user/profile", query: ["userId": String(userId)])
    }

    /// 主页功能开关（活动/相册/风物集入口显隐；读取失败由调用方按全 false 处理）
    static func getProfileFeatures() async throws -> ProfileFeatures {
        try await APIClient.shared.get("app-api/member/user/profile-features")
    }

    /// 活动足迹聚合（票 33；唯一出网口，对齐安卓 UserProfileApi.getActivities）
    static func getActivities(userId: Int64) async throws -> ProfileActivities {
        try await APIClient.shared.get(
            "app-api/member/profile/activities",
            query: ["userId": String(userId)]
        )
    }

    /// 风物集聚合（票 35；对齐安卓 FengwujiApi.getFengwuji。服务端已按 viewer 裁剪）
    static func getFengwuji(userId: Int64) async throws -> FengwujiResp {
        try await APIClient.shared.get(
            "app-api/member/profile/fengwuji",
            query: ["userId": String(userId)]
        )
    }

    /// 设置单项活动可见性（票 33；对齐安卓 UserProfileApi.updateActivityVisibility）
    static func updateActivityVisibility(scope: String, refId: Int64, visible: Bool) async throws -> Bool {
        try await APIClient.shared.put(
            "app-api/member/profile/activity-visibility",
            body: ActivityVisibilityReq(scope: scope, refId: refId, visible: visible)
        )
    }

    /// 上传隐私相册图片（票 34；URL 来自文件上传接口，对齐安卓 UserProfileApi.addAlbumImage）
    static func addAlbumImage(url: String) async throws -> ProfileAlbumImage {
        try await APIClient.shared.post("app-api/member/profile/album", body: AlbumAddReq(url: url))
    }

    /// 删除隐私相册图片（票 34；物理删，对齐安卓 UserProfileApi.deleteAlbumImage）
    static func deleteAlbumImage(id: Int64) async throws -> Bool {
        try await APIClient.shared.delete("app-api/member/profile/album/\(id)")
    }

    /// 保存隐私相册顺序（票 34；必须提交全部相册 ID，对齐安卓 UserProfileApi.sortAlbum）
    static func sortAlbum(ids: [Int64]) async throws -> Bool {
        try await APIClient.shared.put(
            "app-api/member/profile/album/sort",
            body: AlbumSortReq(ids: ids)
        )
    }
}

// MARK: - FollowAPI 扩展（关注/粉丝/好友/好友申请/亲密关系）
// 基础件 check/follow/unfollow/friendStatus/friendApply 在 SquareAPI.swift

extension FollowAPI {
    static func followers(pageNo: Int = 1, pageSize: Int = 20) async throws -> FollowPage {
        try await APIClient.shared.get("app-api/member/follow/followers", query: [
            "pageNo": String(pageNo), "pageSize": String(pageSize)
        ])
    }

    static func following(pageNo: Int = 1, pageSize: Int = 20) async throws -> FollowPage {
        try await APIClient.shared.get("app-api/member/follow/following", query: [
            "pageNo": String(pageNo), "pageSize": String(pageSize)
        ])
    }

    /// 好友列表（互关）
    static func friends() async throws -> FollowPage {
        try await APIClient.shared.get("app-api/member/follow/friends")
    }

    /// 星标/取消星标圈友（通讯录置顶，对齐安卓 FollowApi.star）
    static func star(userId: Int64, starred: Bool) async throws -> Bool {
        try await APIClient.shared.put("app-api/member/follow/star", query: [
            "targetUserId": String(userId), "starred": String(starred)
        ])
    }

    // ---- 好友申请 ----

    static func friendApplyReceived() async throws -> [FriendApplyInfo] {
        try await APIClient.shared.get("app-api/member/friend-apply/received")
    }

    static func friendApplySent() async throws -> [FriendApplyInfo] {
        try await APIClient.shared.get("app-api/member/friend-apply/sent")
    }

    static func friendApplyAgree(id: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/member/friend-apply/agree", query: ["id": String(id)])
    }

    static func friendApplyReject(id: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/member/friend-apply/reject", query: ["id": String(id)])
    }

    // ---- 亲密关系 ----

    static func intimateInvite(peerUserId: Int64, role: String) async throws -> Int64 {
        try await APIClient.shared.post("app-api/member/intimate/invite", body: IntimateInviteReq(peerUserId: peerUserId, role: role))
    }

    static func intimateAccept(peerUserId: Int64, role: String) async throws -> Bool {
        try await APIClient.shared.post("app-api/member/intimate/accept", body: IntimateInviteReq(peerUserId: peerUserId, role: role))
    }

    static func intimateList() async throws -> [IntimateRelation] {
        try await APIClient.shared.get("app-api/member/intimate/list")
    }

    static func intimatePending() async throws -> [IntimateRelation] {
        try await APIClient.shared.get("app-api/member/intimate/pending")
    }
}
