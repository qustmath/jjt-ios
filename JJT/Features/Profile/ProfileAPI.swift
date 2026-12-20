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
