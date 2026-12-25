import Foundation

// MARK: - 组局模型补充（列表模型 GroupEventInfo 在 HomeAPI.swift）

/// 组局详情（对齐安卓 GroupEventDetailInfo）
struct GroupEventDetailInfo: Decodable {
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
    let status: Int?
    let organizerId: Int64?
    let organizerName: String?
    let organizerAvatar: String?
    let joined: Bool?
    let isOrganizer: Bool?
    let hasGroup: Bool?
    let allowQuit: Int?
    let description: String?
    let images: [String]?
    let remainCount: Int?
    let joinRecords: [JoinRecordItem]?
    let imGroupId: Int64?
    let isInGroup: Bool?
    let imGroupIdStr: String?
    let imGroupName: String?
    let imGroupAvatar: String?
    // ===== 组局 V2（草稿回显 / 详情，对齐安卓 GroupEventDetailInfo） =====
    let mode: Int?
    let auditStatus: Int?
    let recruitDeadline: String?
    let depositRatio: Int?
    let approvalMode: Int?
    let remark: String?
    let endedReason: Int?
    let totalAmount: Int?
    let paidAmount: Int?
    let deductedAmount: Int?
    let orderStatus: Int?
    let autoGroup: Bool?
    let myShareAmount: Int?
    let myPaidAmount: Int?
    let joinAmount: Int?
    let canVerify: Bool?
    let shortfallAmount: Int?
    let canTopup: Bool?
    let canForfeit: Bool?
    let myJoinStatus: Int?
    let pendingApprovals: [JoinRecordItem]?
    let deposits: [V2DepositItem]?
    let refundRecords: [V2RefundItem]?
    let vouchers: [GroupEventVoucherInfo]?
}

/// 履约保证金记录（对齐安卓 `V2DepositItem` / 后端 `AppGroupEventDetailRespVO.DepositItem`）
struct V2DepositItem: Decodable {
    let userId: Int64?
    let amount: Int?
    /// 0处理中 1冻结中 2已退还 3已扣留 4结算中 5失败
    let status: Int?
    let forfeitFlag: Int?
    let forfeitReason: String?
}

/// 付款/退款记录（对齐安卓 `V2RefundItem` / 后端 `AppGroupEventDetailRespVO.RefundItem`）
struct V2RefundItem: Decodable {
    let userId: Int64?
    /// 1本人份额 2发起人补差 3发起人全额
    let type: Int?
    let amount: Int?
    /// 0支付中 1已生效 3退款中 4已退款 5失败
    let status: Int?
    /// 付款人昵称（服务端批量补齐，可能为 null）
    let nickname: String?
    /// 付款人头像（服务端批量补齐，可能为 null）
    let avatar: String?
}

struct JoinRecordItem: Decodable, Identifiable {
    let userId: Int64
    let nickname: String?
    let avatar: String?
    let participantCount: Int?

    var id: Int64 { userId }
}

/// 组局券快照（对齐安卓 GroupEventVoucherInfo）
struct GroupEventVoucherInfo: Decodable {
    let id: Int64?
    let source: Int?
    let spuId: Int64?
    let skuId: Int64?
    let title: String?
    let cover: String?
    let price: Int?
    let quantity: Int?
    let isMain: Int?
    let mallOrderId: Int64?
}

/// 可组局门店
struct StoreOption: Decodable, Identifiable {
    let id: Int64
    let name: String
    let cover: String?
    let detailAddress: String?
    let businessHours: String?
    /// 对应的商城自提门店 ID（已购券过滤用，后端票 10 支撑字段）
    let mallPickupStoreId: Int64?
}

// MARK: - 请求模型

struct CreateGroupEventReq: Encodable {
    let title: String
    let eventType: Int
    let eventTime: String        // "yyyy-MM-dd HH:mm"
    var location: String? = nil
    var cityCode: Int? = nil
    var storeId: Int64? = nil
    let participantLimit: Int
    var rabbitCoinPrice: Int = 0
    var description: String? = nil
    var coverImage: String? = nil
    var images: [String]? = nil
    var allowQuit: Int = 1
    var draft: Bool? = nil
}

struct UpdateDraftReq: Encodable {
    let id: Int64
    var title: String? = nil
    var eventType: Int? = nil
    var eventTime: String? = nil
    var cityCode: Int? = nil
    var storeId: Int64? = nil
    var participantLimit: Int? = nil
    var rabbitCoinPrice: Int? = nil
    var description: String? = nil
    var coverImage: String? = nil
    var images: [String]? = nil
    var allowQuit: Int? = nil
}

struct PublishEventReq: Encodable { let id: Int64 }
struct JoinGroupEventReq: Encodable { let id: Int64; let participantCount: Int }
struct BindGroupReq: Encodable { let eventId: Int64; let imGroupId: Int64 }

// MARK: - 组局 V2 请求模型
struct GroupEventV2RetryPayReq: Encodable {
    let id: Int64
    let payPassword: String?
}

/// 组局 V2 创建/编辑草稿（对齐安卓 GroupEventV2SaveReq / 后端 AppGroupEventV2SaveReqVO）
struct GroupEventV2SaveReq: Encodable {
    let id: Int64?
    let title: String?
    let eventType: Int?
    let eventTime: String?
    let storeId: Int64?
    let cityCode: Int?
    let location: String?
    let participantLimit: Int?
    let mode: Int
    let recruitDeadline: String?
    let depositRatio: Int?
    let approvalMode: Int?
    let remark: String?
    let description: String?
    let coverImage: String?
    let images: [String]?
    let vouchers: [GroupEventV2VoucherReq]?
    let autoGroup: Bool?
}

struct GroupEventV2VoucherReq: Encodable {
    let source: String
    let spuId: Int64?
    let skuId: Int64?
    let quantity: Int?
    let isMain: Bool?
    let orderId: Int64?
}

struct GroupEventV2PublishReq: Encodable {
    let id: Int64
    let payPassword: String?
}

struct GroupEventV2ResubmitAuditReq: Encodable {
    let id: Int64
    let title: String?
    let coverImage: String?
    let description: String?
    let images: [String]?
}

struct GroupEventV2JoinReq: Encodable {
    let id: Int64
    let payPassword: String?
}

struct GroupEventV2TopupReq: Encodable {
    let id: Int64
    let payPassword: String?
}

struct GroupEventV2ForfeitReq: Encodable {
    let id: Int64
    let userIds: [Int64]
    let reason: String?
}

/// 金主局报名审批（通过 / 拒绝共用 `id + targetUserId + reason?`，对齐后端 `AppGroupEventV2ApprovalReqVO`）
struct GroupEventV2ApprovalReq: Encodable {
    let id: Int64
    let targetUserId: Int64
    let reason: String?
}

struct V2JoinResp: Decodable {
    let pendingApproval: Bool?
}

struct V2VerifyCodeResp: Decodable {
    let code: String?
}

// MARK: - 群组（组局沟通群用，完整群功能在密语阶段补齐）

struct GroupInfo: Decodable, Identifiable {
    let id: Int64
    let imGroupId: String?
    let name: String?
    let ownerUserId: Int64?
    let avatar: String?
    let maxMemberCount: Int?
    let notice: String?
    let status: Int?
    let banned: Bool?
    let mutedAll: Bool?
    let joinApproval: Bool?
    let memberCount: Int64?
    /// 当前登录用户在该群的活跃成员角色：1 群主 / 2 管理员 / 3 普通；非活跃成员/老后端为空
    let myRole: Int?
    let joined: Bool?
    // 批 2：群资料三件套 + 加入方式 + 建群时间（对齐安卓 GroupInfo）
    let coverImage: String?
    let description: String?
    let tags: [String]?
    /// 0 公开加入 / 1 审核加入 / 2 仅邀请
    let joinType: Int?
    /// 建群时间（毫秒时间戳；「我的群聊」排序兜底用）
    let createTime: Int64?
    /// 群生命周期：0 正常 / 1 组局闭群（技术方案 §10.1；非成员 /get 只回极简字段，可选安全降级）
    let lifecycleStatus: Int?
}

struct GroupPageResult: Decodable {
    let list: [GroupInfo]?
    let total: Int64?
}

struct CreateGroupReq: Encodable {
    let name: String
    let memberUserIds: [Int64]
    let coverImage: String?
    let description: String?
    let tags: [String]?
    /// 0 公开加入 / 1 审核加入 / 2 仅邀请
    let joinType: Int

    init(name: String, memberUserIds: [Int64], coverImage: String? = nil,
         description: String? = nil, tags: [String]? = nil, joinType: Int = 0) {
        self.name = name
        self.memberUserIds = memberUserIds
        self.coverImage = coverImage
        self.description = description
        self.tags = tags
        self.joinType = joinType
    }
}

enum GroupAPI {
    /// 建群（对齐安卓 CreateGroupReq：名称 + 初始成员 + 封面/介绍/标签/加入方式）
    static func create(
        name: String,
        memberUserIds: [Int64] = [],
        coverImage: String? = nil,
        description: String? = nil,
        tags: [String]? = nil,
        joinType: Int = 0
    ) async throws -> GroupInfo {
        try await APIClient.shared.post(
            "app-api/im/group/create",
            body: CreateGroupReq(
                name: name, memberUserIds: memberUserIds,
                coverImage: coverImage, description: description,
                tags: tags, joinType: joinType
            )
        )
    }

    /// 返回 String（如需要审批的提示语）
    static func join(groupId: Int64) async throws -> String? {
        try await APIClient.shared.post("app-api/im/group/join", query: ["groupId": String(groupId)])
    }

    /// 按 IM groupId 查内部群信息（专属红包选人用）
    static func get(imGroupId: String) async throws -> GroupInfo {
        try await APIClient.shared.get("app-api/im/group/get", query: ["imGroupId": imGroupId])
    }

    /// 按内部群 id 查群信息（站内通知跳转群聊时换取 imGroupId，对齐安卓 GroupApi.get(id = ...)）
    static func get(id: Int64) async throws -> GroupInfo {
        try await APIClient.shared.get("app-api/im/group/get", query: ["id": String(id)])
    }

    static func list() async throws -> [GroupInfo] {
        try await APIClient.shared.get("app-api/im/group/list")
    }

    static func members(groupId: Int64) async throws -> [GroupMember] {
        try await APIClient.shared.get("app-api/im/group/members", query: ["groupId": String(groupId)])
    }

    /// 群成员分页（服务端一次批量补齐头像框/段位等展示字段，避免客户端逐人补查）。
    /// `lastId` 非空为游标模式：只取 id > lastId 的活跃成员按 id 升序返回（pageNo 被服务端忽略）；
    /// 首屏/刷新不传 lastId 走 pageNo/pageSize offset。`total` 始终为活跃成员总数。
    static func membersPage(
        groupId: Int64,
        pageNo: Int = 1,
        pageSize: Int = 30,
        lastId: Int64? = nil
    ) async throws -> PageResult<GroupMember> {
        var query = [
            "groupId": String(groupId),
            "pageNo": String(pageNo),
            "pageSize": String(pageSize),
        ]
        if let lastId {
            query["lastId"] = String(lastId)
        }
        return try await APIClient.shared.get("app-api/im/group/members/page", query: query)
    }

    // MARK: - 群资料

    static func update(
        id: Int64,
        name: String? = nil,
        notice: String? = nil,
        avatar: String? = nil,
        coverImage: String? = nil,
        description: String? = nil,
        tags: [String]? = nil,
        joinType: Int? = nil
    ) async throws -> GroupInfo {
        struct Req: Encodable {
            let id: Int64
            var name: String? = nil
            var notice: String? = nil
            var avatar: String? = nil
            var coverImage: String? = nil
            var description: String? = nil
            var tags: [String]? = nil
            var joinType: Int? = nil
        }
        return try await APIClient.shared.put(
            "app-api/im/group/update",
            body: Req(
                id: id, name: name, notice: notice, avatar: avatar,
                coverImage: coverImage, description: description,
                tags: tags, joinType: joinType
            )
        )
    }

    // MARK: - 成员管理（对齐安卓 GroupApi）

    static func kick(groupId: Int64, userIds: [Int64]) async throws -> Bool {
        struct Req: Encodable { let groupId: Int64; let memberUserIds: [Int64] }
        return try await APIClient.shared.post("app-api/im/group/kicking", body: Req(groupId: groupId, memberUserIds: userIds))
    }

    static func muteMember(groupId: Int64, userId: Int64, mutedSeconds: Int = 3600) async throws -> Bool {
        struct Req: Encodable { let id: Int64; let userId: Int64; let mutedSeconds: Int }
        return try await APIClient.shared.put("app-api/im/group/mute-member", body: Req(id: groupId, userId: userId, mutedSeconds: mutedSeconds))
    }

    static func unmuteMember(groupId: Int64, userId: Int64) async throws -> Bool {
        struct Req: Encodable { let id: Int64; let userId: Int64; let mutedSeconds: Int }
        return try await APIClient.shared.put("app-api/im/group/cancel-mute-member", body: Req(id: groupId, userId: userId, mutedSeconds: 0))
    }

    static func addAdmin(groupId: Int64, userIds: [Int64]) async throws -> Bool {
        struct Req: Encodable { let id: Int64; let userIds: [Int64] }
        return try await APIClient.shared.put("app-api/im/group/add-admin", body: Req(id: groupId, userIds: userIds))
    }

    static func removeAdmin(groupId: Int64, userIds: [Int64]) async throws -> Bool {
        struct Req: Encodable { let id: Int64; let userIds: [Int64] }
        return try await APIClient.shared.put("app-api/im/group/remove-admin", body: Req(id: groupId, userIds: userIds))
    }

    static func transferOwner(groupId: Int64, newOwnerUserId: Int64) async throws -> Bool {
        struct Req: Encodable { let id: Int64; let newOwnerUserId: Int64 }
        return try await APIClient.shared.put("app-api/im/group/transfer-owner", body: Req(id: groupId, newOwnerUserId: newOwnerUserId))
    }

    static func muteAll(groupId: Int64, mutedAll: Bool) async throws -> Bool {
        struct Req: Encodable { let id: Int64; let mutedAll: Bool }
        return try await APIClient.shared.put("app-api/im/group/mute-all", body: Req(id: groupId, mutedAll: mutedAll))
    }

    static func setJoinApproval(groupId: Int64, enable: Bool) async throws -> Bool {
        try await APIClient.shared.put("app-api/im/group/join-approval", query: ["groupId": String(groupId), "enable": String(enable)])
    }

    static func dissolve(groupId: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/im/group/dissolve", query: ["groupId": String(groupId)])
    }

    static func quit(groupId: Int64) async throws -> Bool {
        try await APIClient.shared.delete("app-api/im/group/quit", query: ["groupId": String(groupId)])
    }

    // MARK: - 邀请 / 搜索 / 热门

    static func invite(groupId: Int64, userIds: [Int64]) async throws -> Bool {
        struct Req: Encodable { let groupId: Int64; let memberUserIds: [Int64] }
        return try await APIClient.shared.post("app-api/im/group/invite", body: Req(groupId: groupId, memberUserIds: userIds))
    }

    static func hot() async throws -> [GroupInfo] {
        try await APIClient.shared.get("app-api/im/group/hot")
    }

    static func search(keyword: String) async throws -> [GroupInfo] {
        try await APIClient.shared.get("app-api/im/group/search", query: ["keyword": keyword])
    }

    /// 群聊大厅：可发现的群（服务端已排除已加入与「仅邀请」），按成员数降序分页
    static func hall(pageNo: Int = 1, pageSize: Int = 20, keyword: String? = nil) async throws -> GroupPageResult {
        var query = ["pageNo": String(pageNo), "pageSize": String(pageSize)]
        if let kw = keyword?.trimmingCharacters(in: .whitespacesAndNewlines), !kw.isEmpty {
            query["keyword"] = kw
        }
        return try await APIClient.shared.get("app-api/im/group/hall", query: query)
    }

    // MARK: - 加群审批

    static func requests(groupId: Int64) async throws -> [GroupRequest] {
        try await APIClient.shared.get("app-api/im/group/requests", query: ["groupId": String(groupId)])
    }

    static func agreeRequest(requestId: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/im/group/request/agree", query: ["requestId": String(requestId)])
    }

    static func refuseRequest(requestId: Int64, reason: String = "") async throws -> Bool {
        try await APIClient.shared.post("app-api/im/group/request/refuse", query: ["requestId": String(requestId), "reason": reason])
    }
}

struct GroupRequest: Decodable, Identifiable {
    let id: Int64
    let groupId: Int64
    let userId: Int64
    let nickname: String?
    let avatar: String?
    let handleStatus: Int?

    private enum CodingKeys: String, CodingKey {
        case id, groupId, userId
        case nickname = "userNickname"
        case avatar = "userAvatar"
        case handleStatus = "handleResult"
    }
}

struct GroupMember: Decodable, Identifiable {
    var id: Int64
    var userId: Int64
    var groupId: Int64
    var role: Int?            // 1=群主 2=管理员 3=普通
    var nickname: String?
    var avatar: String?
    var muteEndTime: Int64?
    // 展示增强（成员接口不含，客户端用 /member/user/list 批量补）：
    // 头像框 + 会员段位，群聊信息页成员网格展示用
    var avatarFrame: String?
    var avatarFrameScale: Double?
    var levelName: String?
    var levelNum: Int?
    var levelColor: String?
}

// MARK: - 组局 API（对齐安卓 GroupEventApi）

enum GroupEventAPI {

    /// legacy 列表（旧链路已退出主链路，保留方法对齐安卓 GroupEventApi）
    static func list(pageNo: Int = 1, pageSize: Int = 20, tab: String = "hot") async throws -> PageResult<GroupEventInfo> {
        try await APIClient.shared.get("app-api/social/group-event/list", query: [
            "pageNo": String(pageNo), "pageSize": String(pageSize), "tab": tab
        ])
    }

    /// 我的组局（V2）：mine_created / mine_joined / all（聊天「活动」面板复用 mine_joined）
    static func v2List(pageNo: Int = 1, pageSize: Int = 20, tab: String = "mine_created") async throws -> PageResult<GroupEventInfo> {
        try await APIClient.shared.get("app-api/social/group-event/v2/list", query: [
            "tab": tab, "pageNo": String(pageNo), "pageSize": String(pageSize)
        ])
    }

    /// 组局大厅（V2）：审核通过 + 群就绪 + 订单付清 + 未过期；我参与的置顶
    static func v2Hall(pageNo: Int = 1, pageSize: Int = 50) async throws -> PageResult<GroupEventInfo> {
        try await APIClient.shared.get("app-api/social/group-event/v2/hall", query: [
            "pageNo": String(pageNo), "pageSize": String(pageSize)
        ])
    }

    /// 组局历史（V2）：scope=mine 我参与过的 / all 往期组局
    static func v2History(scope: String = "all", pageNo: Int = 1, pageSize: Int = 20) async throws -> PageResult<GroupEventInfo> {
        try await APIClient.shared.get("app-api/social/group-event/v2/history", query: [
            "scope": scope, "pageNo": String(pageNo), "pageSize": String(pageSize)
        ])
    }

    /// 组局详情（V2；legacy 由服务端委托旧详情只读返回）
    static func v2Detail(id: Int64) async throws -> GroupEventDetailInfo {
        try await APIClient.shared.get("app-api/social/group-event/v2/detail", query: ["id": String(id)])
    }

    /// 支付失败/超时后同键同金额重试（现金应付为 0 时可不传支付密码）
    static func v2RetryPay(id: Int64, payPassword: String?) async throws -> Bool {
        try await APIClient.shared.post(
            "app-api/social/group-event/v2/retry-pay",
            body: GroupEventV2RetryPayReq(id: id, payPassword: payPassword)
        )
    }

    /// 创建组局草稿（券只校验可用，不锁单）
    static func v2Create(_ req: GroupEventV2SaveReq) async throws -> GroupEventInfo {
        try await APIClient.shared.post("app-api/social/group-event/v2/create", body: req)
    }

    /// 更新组局草稿
    static func v2UpdateDraft(_ req: GroupEventV2SaveReq) async throws -> GroupEventInfo {
        try await APIClient.shared.put("app-api/social/group-event/v2/update-draft", body: req)
    }

    /// 发布组局（锁券 → 建单 → 发起人首份付款；现金应付为 0 时可不传支付密码）
    static func v2Publish(id: Int64, payPassword: String?) async throws -> Bool {
        try await APIClient.shared.post(
            "app-api/social/group-event/v2/publish",
            body: GroupEventV2PublishReq(id: id, payPassword: payPassword)
        )
    }

    /// 拒审后重新提交审核（仅名称/封面/介绍/图集，不重复扣款）
    static func v2ResubmitAudit(_ req: GroupEventV2ResubmitAuditReq) async throws -> Bool {
        try await APIClient.shared.post("app-api/social/group-event/v2/resubmit-audit", body: req)
    }

    /// 组局 V2 报名（验密：AA 预交份额 / 金主局冻结保证金；开启审批时返回 pendingApproval）
    static func v2Join(id: Int64, payPassword: String?) async throws -> V2JoinResp {
        try await APIClient.shared.post(
            "app-api/social/group-event/v2/join",
            body: GroupEventV2JoinReq(id: id, payPassword: payPassword)
        )
    }

    /// 组局 V2 AA 发起人补差（服务端算金额，验密；失败后同 seq 重试）
    static func v2Topup(id: Int64, payPassword: String?) async throws -> Bool {
        try await APIClient.shared.post(
            "app-api/social/group-event/v2/topup",
            body: GroupEventV2TopupReq(id: id, payPassword: payPassword)
        )
    }

    /// 组局 V2 审批通过（金主局报名审批；仅发起人）
    static func v2Approve(id: Int64, targetUserId: Int64, reason: String? = nil) async throws -> Bool {
        try await APIClient.shared.post(
            "app-api/social/group-event/v2/approve",
            body: GroupEventV2ApprovalReq(id: id, targetUserId: targetUserId, reason: reason)
        )
    }

    /// 组局 V2 拒绝报名（解冻该报名人保证金；reason 最多 120 字，仅发起人）
    static func v2Reject(id: Int64, targetUserId: Int64, reason: String? = nil) async throws -> Bool {
        try await APIClient.shared.post(
            "app-api/social/group-event/v2/reject",
            body: GroupEventV2ApprovalReq(id: id, targetUserId: targetUserId, reason: reason)
        )
    }

    /// 组局 V2 退出（截止前；待审批视为拒绝）
    static func v2Quit(id: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/social/group-event/v2/quit", query: ["id": String(id)])
    }

    /// 组局 V2 取消（发起人，任意未核销阶段；逐笔退款/解冻/解锁）
    static func v2Cancel(id: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/social/group-event/v2/cancel", query: ["id": String(id)])
    }

    /// 组局 V2 覆盖式爽约名单（空列表 = 撤销全部标记）
    static func v2Forfeit(id: Int64, userIds: [Int64], reason: String? = nil) async throws -> Bool {
        try await APIClient.shared.post(
            "app-api/social/group-event/v2/forfeit",
            body: GroupEventV2ForfeitReq(id: id, userIds: userIds, reason: reason)
        )
    }

    /// 组局 V2 取核销码（仅发起人；失败不泄露订单信息）
    static func v2VerifyCode(id: Int64) async throws -> V2VerifyCodeResp {
        try await APIClient.shared.get("app-api/social/group-event/v2/verify-code", query: ["id": String(id)])
    }

    static func detail(id: Int64) async throws -> GroupEventDetailInfo {
        try await APIClient.shared.get("app-api/social/group-event/detail", query: ["id": String(id)])
    }

    static func create(_ req: CreateGroupEventReq) async throws -> GroupEventInfo {
        try await APIClient.shared.post("app-api/social/group-event/create", body: req)
    }

    static func updateDraft(_ req: UpdateDraftReq) async throws -> GroupEventInfo {
        try await APIClient.shared.put("app-api/social/group-event/update-draft", body: req)
    }

    static func publish(id: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/social/group-event/publish", body: PublishEventReq(id: id))
    }

    static func join(id: Int64, participantCount: Int = 1) async throws -> Bool {
        try await APIClient.shared.post("app-api/social/group-event/join", body: JoinGroupEventReq(id: id, participantCount: participantCount))
    }

    static func quit(id: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/social/group-event/quit", query: ["id": String(id)])
    }

    static func cancel(id: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/social/group-event/cancel", query: ["id": String(id)])
    }

    static func finish(id: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/social/group-event/finish", query: ["id": String(id)])
    }

    /// legacy 兼容保留：V2 客户端已移除手动绑定沟通群入口（对齐 Android GroupEventApi 仍保留方法但无 UI 调用）
    static func bindGroup(eventId: Int64, imGroupId: Int64) async throws -> Bool {
        try await APIClient.shared.post("app-api/social/group-event/bind-group", body: BindGroupReq(eventId: eventId, imGroupId: imGroupId))
    }

    /// 可组局门店（按城市）
    static func storesByCity(_ cityCode: Int) async throws -> [StoreOption] {
        try await APIClient.shared.get("app-api/social/store/list-by-city", query: ["cityCode": String(cityCode)])
    }
}
