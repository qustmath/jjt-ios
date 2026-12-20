import Foundation

// MARK: - 模型（字段对齐安卓 BannerInfo / PostInfo / GroupEventInfo，首页只用子集）

struct BannerInfo: Decodable {
    let id: Int64?
    let imageUrl: String?
    let linkTarget: String?
    let title: String?
}

struct PostInfo: Decodable, Identifiable {
    let id: Int64
    let userId: Int64?
    let nickname: String?
    let avatar: String?
    /// 会员段位 1...8（后端直接下发；旧接口缺失时按 vipLevel 段位名映射兜底，对齐安卓 PostInfo.levelTier）
    let levelTier: Int?
    let vipLevel: String?
    let vipLevelColor: String?
    let levelInTier: Int?
    let avatarFrame: String?
    let avatarFrameScale: Double?
    let mediaType: String?
    let title: String?
    let content: String?
    let images: [String]?
    let video: String?
    let videoCover: String?
    let topics: [String]?
    let location: String?
    let cityName: String?
    let likeCount: Int?
    let commentCount: Int?
    let favoriteCount: Int?
    let viewCount: Int?
    let liked: Bool?
    let favorited: Bool?
    let unlocked: Bool?
    let paidPrice: Int?
    /// 付费视频试看秒数（null/0 不试看）
    let previewSeconds: Int?
    let auditStatus: Int?
    let createTime: Int64?

    /// 卡片标题：无 title 时取 content 首行（对齐安卓 PostCard）
    var displayTitle: String {
        if let title, !title.isEmpty { return title }
        let c = content ?? ""
        if let nl = c.firstIndex(of: "\n") { return String(c[..<nl]) }
        return c
    }

    /// 付费未解锁（对齐安卓 isPaidLocked）
    var isPaidLocked: Bool { (paidPrice ?? 0) > 0 && unlocked != true }
}

struct GroupEventInfo: Decodable, Identifiable {
    let id: Int64
    let userId: Int64?
    let coverImage: String?
    let title: String?
    let eventType: Int?
    let eventTime: String?
    let location: String?
    let cityCode: Int?
    let storeId: Int64?
    let storeName: String?
    let participantLimit: Int?
    let currentCount: Int?
    let rabbitCoinPrice: Int?
    let status: Int?              // -1 筹备中 0 组局中 1 已满 2 已取消 3 已结束
    let organizerId: Int64?
    let organizerName: String?
    let organizerAvatar: String?
    let joined: Bool?
    let isOrganizer: Bool?
    let hasGroup: Bool?
    let allowQuit: Int?
    /// 组局小群 imGroupId（消息首页把该群会话归到「组局」卡而非「群聊」）
    let imGroupIdStr: String?
    let imGroupName: String?
    let imGroupAvatar: String?
    let isInGroup: Bool?
    /// 已报名成员头像（前 5 个，卡片头像叠层）
    let memberAvatars: [String]?
    // ===== 组局 V2（对齐安卓 GroupEventInfo / 后端 AppGroupEventRespVO） =====
    /// 0-legacy 1-金主局 2-AA众筹局；nil=旧接口未下发
    let mode: Int?
    /// 审核状态 0待审 1通过 2拒绝 3草稿
    let auditStatus: Int?
    let recruitDeadline: String?
    let depositRatio: Int?
    let approvalMode: Int?
    let remark: String?
    let endedReason: Int?
    /// 套餐总额（兔币）
    let totalAmount: Int?
    /// 已付现金（兔币）
    let paidAmount: Int?
    /// 券抵扣（兔币）
    let deductedAmount: Int?
    /// 组局订单状态 0待付 1已付清 2已核销 3退款中 4已退款
    let orderStatus: Int?
}

/// 通用分页壳
struct PageResult<T: Decodable>: Decodable {
    let list: [T]?
    let total: Int64?
}

// MARK: - 首页相关 API（对齐安卓 BannerApi / SocialApi / GroupEventApi）

enum HomeAPI {

    /// 轮播图（默认 position=1 首页；商城「主推活动」传 position=3）
    static func banners(position: Int = 1) async throws -> [BannerInfo] {
        try await APIClient.shared.get("app-api/system/banner/list", query: ["position": "\(position)"])
    }

    /// 广场最新帖子
    static func latestPosts() async throws -> PageResult<PostInfo> {
        try await APIClient.shared.get("app-api/social/post/list", query: ["pageNo": "1", "pageSize": "10", "tab": "newest"])
    }

    /// 首页组局日程：对齐安卓 HomeViewModel.hallV2(pageNo=1, pageSize=4)
    static func hotGroupEvents() async throws -> PageResult<GroupEventInfo> {
        try await APIClient.shared.get("app-api/social/group-event/v2/hall", query: ["pageNo": "1", "pageSize": "4"])
    }
}
