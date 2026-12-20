import Foundation

// MARK: - 幸运抽奖 v2 接口契约（对齐安卓 WheelApi.kt，字段名逐字一致）

/// 次数来源：radish 萝贝兑换 / coin 兔币兑换 / share 分享得次
struct WheelSourceItem: Decodable, Sendable {
    let type: String?
    let enabled: Bool?
    /// 价格（分享得次为 0）
    let price: Int64?
    /// 每人每日次数上限（0=不限）
    let dailyLimit: Int?
    let usedToday: Int?
    /// 今日剩余次数（不限时为空）
    let leftToday: Int?
}

/// 保底分段：保证品质 r / sr / ssr / ur，start、end 均为周期内序号（含，0 起算）
struct WheelPitySegment: Decodable, Sendable {
    let tier: String?
    let start: Int?
    let end: Int?
    /// 档位名称（后台可配）
    let name: String?
    /// 进度条颜色（#RRGGBB，后台可配）
    let color: String?
    /// 该档保底是否启用（普通档默认关闭，仅展示进度条颜色）
    let enabled: Bool?
}

struct WheelPity: Decodable, Sendable {
    let enabled: Bool?
    let cycle: Int?
    /// 当前周期内已抽数
    let pos: Int?
    let segments: [WheelPitySegment]?
}

/// 上架奖品（带本人已中次数与限中上限）
struct WheelPrize: Decodable, Sendable {
    let id: Int64?
    let name: String?
    /// 副标
    let desc: String?
    let icon: String?
    /// r / sr / ssr / ur
    let tier: String?
    /// 归一化后的展示概率（百分比）
    let rate: Double?
    /// coin / radish / product / frame
    let prizeType: String?
    let prizeCount: Int?
    let winLimit: Int?
    let myWins: Int?
    let exhausted: Bool?
}

/// 活动快照：客户端整体替换本地状态，不零散拼字段
struct WheelActivitySnapshot: Decodable, Sendable {
    let activityId: Int64?
    let name: String?
    let cover: String?
    /// 0 未开始 / 1 进行中 / 2 已结束 / 3 无活动
    let state: Int?
    let tenDrawEnabled: Bool?
    /// 毫秒时间戳
    let startTime: Int64?
    /// 毫秒时间戳
    let endTime: Int64?
    let radishBalance: Int64?
    let rabbitCoinBalance: Int64?
    let chances: Int?
    let totalDraws: Int?
    let sources: [WheelSourceItem]?
    let pity: WheelPity?
    let prizes: [WheelPrize]?
    let rules: [String]?
}

/// 单张抽取结果
struct WheelDrawResult: Decodable {
    let recordId: Int64?
    /// 抽取序号（从 1 开始）
    let seq: Int?
    let prizeId: Int64?
    let prizeName: String?
    let icon: String?
    let tier: String?
    let prizeType: String?
    let prizeCount: Int?
    /// 0 已发放 / 1 发放中 / 2 发放失败
    let grantStatus: Int?
    let remark: String?
    /// 商品核销截止时间 / 头像框有效期截止时间（毫秒时间戳）
    let expireTime: Int64?
    let orderId: Int64?
    /// 0 待核销 / 1 已核销 / 2 已过期（仅商品）
    let redeemStatus: Int?
}

/// 抽奖返回：results 按抽取顺序，activity 为写操作后的最新快照
struct WheelDrawResponse: Decodable {
    let results: [WheelDrawResult]?
    let activity: WheelActivitySnapshot?
}

/// 中奖记录（v2：本人全部幸运抽奖记录，跨活动、按时间倒序）
struct WheelRecord: Decodable {
    let id: Int64?
    let prizeId: Int64?
    let prizeName: String?
    let icon: String?
    let tier: String?
    let prizeType: String?
    let prizeCount: Int?
    let grantStatus: Int?
    let createTime: Int64?
    let expireTime: Int64?
    let redeemStatus: Int?
    let orderId: Int64?
}

struct WheelDrawRequest: Encodable {
    let count: Int
}

struct WheelChanceExchangeRequest: Encodable {
    /// radish / coin
    let source: String
    let count: Int
    /// 兔币兑换且已设置支付密码时必填
    let payPassword: String?

    init(source: String, count: Int, payPassword: String? = nil) {
        self.source = source
        self.count = count
        self.payPassword = payPassword
    }
}

enum WheelAPI {
    /// 记录抽屉每页条数（对齐安卓 RECORD_PAGE_SIZE）
    static let recordPageSize = 20

    static func activity() async throws -> WheelActivitySnapshot {
        try await APIClient.shared.get("app-api/member/wheel/v2/activity")
    }

    static func draw(count: Int) async throws -> WheelDrawResponse {
        try await APIClient.shared.post(
            "app-api/member/wheel/v2/draw",
            body: WheelDrawRequest(count: count)
        )
    }

    static func exchangeChance(
        source: String,
        count: Int,
        payPassword: String? = nil
    ) async throws -> WheelActivitySnapshot {
        try await APIClient.shared.post(
            "app-api/member/wheel/v2/chance/exchange",
            body: WheelChanceExchangeRequest(source: source, count: count, payPassword: payPassword)
        )
    }

    /// share-earn 无请求体（对齐安卓 @POST 无 @Body）
    static func shareEarn() async throws -> WheelActivitySnapshot {
        try await APIClient.shared.post("app-api/member/wheel/v2/share-earn", query: [:])
    }

    static func recordPage(pageNo: Int, pageSize: Int = WheelAPI.recordPageSize) async throws -> PageResult<WheelRecord> {
        try await APIClient.shared.get("app-api/member/wheel/v2/record/page", query: [
            "pageNo": String(pageNo),
            "pageSize": String(pageSize)
        ])
    }
}
