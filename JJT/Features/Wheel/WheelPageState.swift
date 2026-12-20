import Foundation
import CoreGraphics

// MARK: - 页面阶段 / 常量（对齐安卓 WheelPageState.kt）

enum WheelPhase: Equatable {
    case loading
    case failed(String)
    case noActivity
    case notStarted(Int64?)
    case ongoing
    case ended(Int64?)

    var isOngoing: Bool {
        if case .ongoing = self { return true }
        return false
    }
}

let wheelDefaultTitle = "幸运抽奖"
/// 兑换数量上限的硬顶（PRD 第 8 节）
let wheelMaxExchangeCount = 9_999

struct WheelDrawButtonState: Equatable {
    let label: String
    let enabled: Bool
}

/// 获取次数按钮：副标题与可用态由服务端快照与来源规则决定
struct WheelSourceButtonState: Equatable {
    let type: String
    let title: String
    let subtitle: String
    let enabled: Bool
    /// 价格（分享得次为 0）
    let price: Int64
    /// 每日上限（0=不限）
    let dailyLimit: Int
    /// 今日剩余可兑次数（不限时为空）
    let leftToday: Int?
}

/// 保底进度展示。位置只信服务端 pity.pos：
/// 展示「当前周期内已抽数 / 当前段截止序号」，pos >= end 时本次必出。
struct WheelPityView: Equatable {
    let pos: Int
    let end: Int
    let tier: String
    let hint: String
    /// 后台配置的进度条颜色（#RRGGBB，空则按品质默认色）
    let colorHex: String?

    /// 进度条填充比例 = 已抽数 ÷ 段末序号
    var fill: CGFloat {
        guard end > 0 else { return 0 }
        return min(max(CGFloat(pos) / CGFloat(end), 0), 1)
    }
}

/// 兑换面板类型：兔币兑换带步进器与快捷档，萝贝兑换只做一次确认
enum WheelExchangeKind: String, Equatable {
    case coin = "coin"
    case radish = "radish"

    var source: String { rawValue }
}

/**
 * 兑换面板状态：面板开合、输入数量、请求进行中都在这里，界面不另存一份。
 */
struct WheelExchangeSheet: Equatable {
    let kind: WheelExchangeKind
    /// 输入框里的原始数字文本；数量以 count 为准（清空时按 1 计）
    var countInput: String = "1"
    /// 「最大」按钮的上限：余额可兑、今日剩余、9999 三者取小；余额为 0 时可能为 0
    var maxCount: Int = 1
    var balance: Int64 = 0
    var price: Int64 = 0
    /// 每日上限（0=不限）
    var dailyLimit: Int = 0
    /// 今日剩余可兑次数（不限时为空）
    var leftToday: Int? = nil
    /// 兑换请求进行中：确认按钮不可用
    var busy: Bool = false

    init(
        kind: WheelExchangeKind,
        countInput: String = "1",
        maxCount: Int = 1,
        balance: Int64 = 0,
        price: Int64 = 0,
        dailyLimit: Int = 0,
        leftToday: Int? = nil,
        busy: Bool = false
    ) {
        self.kind = kind
        self.countInput = countInput
        self.maxCount = maxCount
        self.balance = balance
        self.price = price
        self.dailyLimit = dailyLimit
        self.leftToday = leftToday
        self.busy = busy
    }

    /**
     * 输入上限：有日限时不超过今日剩余，否则 9999。
     * 余额不参与截断——输入超过余额要显示「兔币不足，去充值」（design 07），
     * 由服务端余额不足错误兜底。
     */
    var inputLimit: Int {
        let daily: Int
        if dailyLimit > 0, let left = leftToday {
            daily = left
        } else {
            daily = wheelMaxExchangeCount
        }
        return min(max(daily, 1), wheelMaxExchangeCount)
    }

    /// 实际兑换次数：数量最小 1，最大到 inputLimit
    var count: Int {
        let parsed = Int(countInput) ?? 1
        return min(max(parsed, 1), inputLimit)
    }

    /// 将消耗的兔币 / 萝贝
    var cost: Int64 {
        price * Int64(count)
    }

    /// 余额不足：余额与消耗变红，兔币面板的确认按钮换成「去充值」
    var insufficient: Bool {
        cost > balance
    }

    /// 快捷档选中：数量与某档相等
    func isQuickSelected(_ quick: Int) -> Bool {
        count == quick
    }
}

struct WheelToast: Equatable, Identifiable {
    let id: Int
    let text: String
}

/**
 * 奖品展示模型：抽取动效层的奖品条与已抽小片、开奖弹窗的卡片共用。
 */
struct WheelPrizeView: Equatable, Hashable {
    var id: Int64? = nil
    var name: String = ""
    var icon: String? = nil
    /// r / sr / ssr / ur
    var tier: String? = nil
    /// 数量：大于 1 时名称显示「名称 ×N」（UI-SPEC 1.4）
    var count: Int? = nil
    /// coin / radish / product / frame（抽奖结果才有）
    var prizeType: String? = nil
    /// 0 已发放 / 1 发放中 / 2 发放失败（抽奖结果才有）
    var grantStatus: Int? = nil
    /// 服务端下发的发放备注（抽奖结果才有，发放失败时为失败原因）
    var remark: String? = nil
    /// 商品核销 / 头像框有效期截止时间（毫秒，抽奖结果才有）
    var expireTime: Int64? = nil
    /// 副标（奖品抽屉）
    var desc: String? = nil
    /// 归一化后的展示概率（百分比，奖品抽屉）
    var rate: Double? = nil
    /// 本人已中次数（奖品抽屉的「已获得 N」）
    var myWins: Int = 0
    /// 本人已达限中上限（奖品抽屉的标识）
    var exhausted: Bool = false

    init(
        id: Int64? = nil,
        name: String = "",
        icon: String? = nil,
        tier: String? = nil,
        count: Int? = nil,
        prizeType: String? = nil,
        grantStatus: Int? = nil,
        remark: String? = nil,
        expireTime: Int64? = nil,
        desc: String? = nil,
        rate: Double? = nil,
        myWins: Int = 0,
        exhausted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.tier = tier
        self.count = count
        self.prizeType = prizeType
        self.grantStatus = grantStatus
        self.remark = remark
        self.expireTime = expireTime
        self.desc = desc
        self.rate = rate
        self.myWins = myWins
        self.exhausted = exhausted
    }

    /// 「名称 ×N」：数量大于 1 才带数量，等于 1 或没有数量只显示名称
    var label: String {
        if let c = count, c > 1 {
            return "\(name) ×\(c)"
        }
        return name
    }
}

/// 奖品条滚动的缓动：落点按 UI-SPEC 2.3，空转匀速
enum WheelSpinEasing: Equatable {
    case linear
    case landing
}

/// 奖品条的一次滚动：绝对下标，只朝一个方向（UI-SPEC 2.3）
struct WheelSpin: Equatable {
    let fromIndex: Int
    let toIndex: Int
    let durationMs: Int64
    var easing: WheelSpinEasing = .landing

    init(fromIndex: Int, toIndex: Int, durationMs: Int64, easing: WheelSpinEasing = .landing) {
        self.fromIndex = fromIndex
        self.toIndex = toIndex
        self.durationMs = durationMs
        self.easing = easing
    }
}

/// 抽取动效层状态（UI-SPEC 2.3）：null 表示不在抽取
struct WheelDrawStage: Equatable {
    /// 本次张数：1 或 10
    var count: Int
    /// 奖品条的一个周期（顺序与活动快照一致）
    var prizes: [WheelPrizeView]
    /// 正在进行的滚动；nil = 静止（空转等待或落点停留）
    var spin: WheelSpin? = nil
    /// 静止时停靠的绝对下标（空转 = 当前格；落点后 = 结果格）
    var stripIndex: Int = 0
    /// 落点后的当前奖品：选中格放大发光、下方显示名字；nil = 还没落点
    var current: WheelPrizeView? = nil
    /// 已抽奖品栏（按落点顺序）
    var collected: [WheelPrizeView] = []

    init(
        count: Int,
        prizes: [WheelPrizeView],
        spin: WheelSpin? = nil,
        stripIndex: Int = 0,
        current: WheelPrizeView? = nil,
        collected: [WheelPrizeView] = []
    ) {
        self.count = count
        self.prizes = prizes
        self.spin = spin
        self.stripIndex = stripIndex
        self.current = current
        self.collected = collected
    }

    var title: String {
        count >= 10 ? "十连抽取中" : "抽取中"
    }

    /// 「在全部 N 款奖品中抽取」：N 取当前上架奖品数
    var subtitle: String {
        "在全部 \(prizes.count) 款奖品中抽取"
    }
}

/// 开奖弹窗的一条说明：highlight 那一段用金色强调（UI-SPEC 2.4）
struct WheelResultNote: Equatable {
    let text: String
    let highlight: String?
}

/// 开奖弹窗状态（UI-SPEC 2.4）
struct WheelResultView: Equatable {
    /// 本次张数：1 或 10（「再抽」沿用它）
    var count: Int
    var prizes: [WheelPrizeView]
    /// 十连的「本次最佳」：品质最高的一张，同品质取靠前的；单抽为空
    var best: WheelPrizeView? = nil
    /// 说明条：按奖品类型生成、去重、保持结果顺序
    var notes: [WheelResultNote] = []
    /// 累计抽数（副标题「本次 N 抽 · 累计 M 抽」）
    var totalDraws: Int = 0

    init(
        count: Int,
        prizes: [WheelPrizeView],
        best: WheelPrizeView? = nil,
        notes: [WheelResultNote] = [],
        totalDraws: Int = 0
    ) {
        self.count = count
        self.prizes = prizes
        self.best = best
        self.notes = notes
        self.totalDraws = totalDraws
    }

    var title: String {
        count >= 10 ? "十连开奖" : "恭喜获得"
    }

    var subtitle: String {
        "本次 \(count) 抽 · 累计 \(totalDraws) 抽"
    }

    var againLabel: String {
        count >= 10 ? "再抽十连" : "再抽一次"
    }
}

/// 主界面页面状态：任何阶段都能仅凭本对象完整渲染
struct WheelPageState: Equatable {
    var phase: WheelPhase = .loading
    var title: String = wheelDefaultTitle
    var cover: String? = nil
    var radishBalance: Int64 = 0
    var rabbitCoinBalance: Int64 = 0
    var chances: Int = 0
    var totalDraws: Int = 0
    /// 保底关闭或非进行中时为空（不显示这一块）
    var pity: WheelPityView? = nil
    var singleDraw: WheelDrawButtonState = WheelDrawButtonState(label: "单抽 ×1", enabled: false)
    /// 十连关闭时不显示
    var tenDraw: WheelDrawButtonState? = nil
    var sources: [WheelSourceButtonState] = []
    /// 全部上架奖品（抽取动效层的奖品条与奖品抽屉用它；顺序与快照一致）
    var prizes: [WheelPrizeView] = []
    /// 兑换面板：nil=关闭
    var exchangeSheet: WheelExchangeSheet? = nil
    /// 提示条：nil=不显示
    var toast: WheelToast? = nil
    /// 抽取动效层：nil=不在抽取
    var draw: WheelDrawStage? = nil
    /// 开奖弹窗：nil=关闭
    var result: WheelResultView? = nil
    /// 右侧抽屉：nil=关闭。同一时刻最多开一个
    var drawer: WheelDrawer? = nil
    /// 记录抽屉的分页状态
    var records: WheelRecordList = WheelRecordList()
    /// 规则条目：服务端下发的后台填写规则原文，按行展示
    var rules: [String] = []
    /// 分享上报进行中：分享按钮不可用，防止重复上报
    var sharing: Bool = false

    init(phase: WheelPhase = .loading) {
        self.phase = phase
    }

    /// 活动是否存在（无活动时整页空态，不显示抽屉入口）
    var hasActivity: Bool {
        switch phase {
        case .ongoing, .notStarted(_), .ended(_):
            return true
        case .loading, .failed(_), .noActivity:
            return false
        }
    }

    /// 是否有全屏浮层（兑换面板 / 抽取动效层 / 开奖弹窗 / 右侧抽屉任一打开）
    var hasFullScreenOverlay: Bool {
        exchangeSheet != nil || draw != nil || result != nil || drawer != nil
    }

    /// 全屏浮层淡入时长：动效层 220ms，其他 250ms；没有浮层时为 0
    var fullScreenOverlayFadeMs: Int {
        if draw != nil { return 220 }
        if exchangeSheet != nil || result != nil || drawer != nil { return 250 }
        return 0
    }
}

/// 右侧抽屉：奖品一览 / 抽奖记录 / 活动规则（UI-SPEC 2.5）
enum WheelDrawer: String, Equatable {
    case prize
    case record
    case rule

    var title: String {
        switch self {
        case .prize: return "奖品一览"
        case .record: return "抽奖记录"
        case .rule: return "活动规则"
        }
    }
}

/// 商品类记录的核销 / 发放状态
enum WheelProductStatus: Equatable {
    case pending
    case redeemed
    case expired
    case granting
    case failed

    var label: String {
        switch self {
        case .pending: return "待核销"
        case .redeemed: return "已核销"
        case .expired: return "已过期"
        case .granting: return "发放中"
        case .failed: return "发放失败"
        }
    }
}

/// 商品状态行：文案、截止时间、「去核销」是否显示
struct WheelProductStatusView: Equatable {
    let status: WheelProductStatus
    let text: String
    /// 待核销的截止日期（yyyy年M月d日），其余为空
    let deadline: String?
    /// 只有待核销才显示「去核销」
    let showRedeem: Bool

    init(status: WheelProductStatus, text: String, deadline: String? = nil, showRedeem: Bool? = nil) {
        self.status = status
        self.text = text
        self.deadline = deadline
        self.showRedeem = showRedeem ?? (status == .pending)
    }
}

/// 商品状态映射：发放中 / 发放失败优先于核销状态，非商品返回 nil
func mapWheelProductStatus(
    prizeType: String?,
    grantStatus: Int?,
    redeemStatus: Int?,
    expireTime: Int64?
) -> WheelProductStatusView? {
    guard prizeType == "product" else { return nil }
    let status: WheelProductStatus
    if grantStatus == 1 {
        status = .granting
    } else if grantStatus == 2 {
        status = .failed
    } else if redeemStatus == 1 {
        status = .redeemed
    } else if redeemStatus == 2 {
        status = .expired
    } else {
        status = .pending
    }
    let deadline: String?
    if status == .pending, let expireTime {
        deadline = formatWheelDeadlineDate(expireTime)
    } else {
        deadline = nil
    }
    let text: String
    if status == .pending, let deadline {
        text = "待核销 · \(deadline)之前使用有效"
    } else {
        text = status.label
    }
    return WheelProductStatusView(
        status: status,
        text: text,
        deadline: deadline,
        showRedeem: status == .pending
    )
}

/// 记录抽屉的一行（服务端中奖记录的快照）
struct WheelRecordView: Equatable {
    let id: Int64?
    let name: String
    let icon: String?
    /// r / sr / ssr / ur
    let tier: String?
    let count: Int?
    /// 中奖时间（毫秒）
    let time: Int64?
    /// 商品记录的核销状态行；非商品为空
    let status: WheelProductStatusView?
    /// 商品记录的商城订单号（「去核销」跳转用）
    let orderId: Int64?

    /// 「名称 ×N」：数量大于 1 才带数量（UI-SPEC 1.4）
    var label: String {
        if let c = count, c > 1 {
            return "\(name) ×\(c)"
        }
        return name
    }
}

/// 记录抽屉的分页状态：滚动到底加载下一页，刷新时清空重拉
struct WheelRecordList: Equatable {
    var items: [WheelRecordView] = []
    /// 已加载到第几页；0 表示还没拉过
    var pageNo: Int = 0
    var hasMore: Bool = true
    var loading: Bool = false
    /// 第一页成功返回（含空列表）后为 true
    var loaded: Bool = false
    /// 最近一次请求失败（可在列表底部点重试）
    var failed: Bool = false
}

/// 中奖记录 → 记录抽屉的行；商品记录带状态行
func mapWheelRecord(_ record: WheelRecord) -> WheelRecordView {
    WheelRecordView(
        id: record.id,
        name: record.prizeName ?? "",
        icon: record.icon,
        tier: record.tier,
        count: record.prizeCount,
        time: record.createTime,
        status: mapWheelProductStatus(
            prizeType: record.prizeType,
            grantStatus: record.grantStatus,
            redeemStatus: record.redeemStatus,
            expireTime: record.expireTime
        ),
        orderId: record.orderId
    )
}

/// 概率展示（奖品抽屉）：「5」而不是「5.0」，小数保留有效位
func wheelRateText(_ rate: Double?) -> String? {
    guard let rate else { return nil }
    let whole = Int64(rate)
    if rate == Double(whole) {
        return String(whole)
    }
    let formatted = String(format: "%.2f", rate)
    var trimmed = formatted
    while trimmed.hasSuffix("0") { trimmed.removeLast() }
    if trimmed.hasSuffix(".") { trimmed.removeLast() }
    return trimmed
}

/**
 * 兑换数量上限：余额可兑次数、今日剩余可兑次数、9999 三者取小。
 * 不限日（dailyLimit 非正或 leftToday 为空）时只看余额与硬顶；价格非正视为余额不限。
 */
func maxExchangeCount(balance: Int64, price: Int64, dailyLimit: Int, leftToday: Int?) -> Int {
    let byBalance: Int
    if price <= 0 {
        byBalance = wheelMaxExchangeCount
    } else {
        let raw = balance / price
        byBalance = Int(min(max(raw, 0), Int64(wheelMaxExchangeCount)))
    }
    let byDaily: Int
    if dailyLimit <= 0 || leftToday == nil {
        byDaily = wheelMaxExchangeCount
    } else {
        byDaily = min(max(leftToday ?? 0, 0), wheelMaxExchangeCount)
    }
    return min(byBalance, byDaily, wheelMaxExchangeCount)
}

/// 品质显示名（品质配色由界面按 tier 取）
func wheelTierName(_ tier: String?) -> String {
    switch tier {
    case "ur": return "至臻"
    case "ssr": return "史诗"
    case "sr": return "稀有"
    case "r": return "普通"
    default: return ""
    }
}

/// 根据服务端 pity 计算进度条与提示文案；关闭或数据不完整时返回 nil
func buildPityView(_ pity: WheelPity?) -> WheelPityView? {
    guard let pity, pity.enabled == true else { return nil }
    let rawSegments = (pity.segments ?? []).compactMap { seg -> (seg: WheelPitySegment, end: Int)? in
        guard let end = seg.end else { return nil }
        return (seg: seg, end: end)
    }
    let segments = rawSegments.enumerated().sorted { a, b in
        if a.element.end != b.element.end { return a.element.end < b.element.end }
        return a.offset < b.offset
    }.map { $0.element }
    guard !segments.isEmpty else { return nil }
    let pos = max(pity.pos ?? 0, 0)
    // 找到当前所处的启用档位（普通档等未启用保底的档位仅展示进度条颜色，不提示保底）
    let enabledSegments = segments.filter { item in
        let seg = item.seg
        guard seg.enabled != false else { return false }
        guard let tier = wheelNonBlank(seg.tier) else { return false }
        return !wheelTierName(tier).isEmpty
    }
    guard !enabledSegments.isEmpty else { return nil }
    guard let chosen = enabledSegments.first(where: { pos <= $0.end }) ?? enabledSegments.last else { return nil }
    guard let tier = wheelNonBlank(chosen.seg.tier) else { return nil }
    let name = wheelTierName(tier)
    guard !name.isEmpty else { return nil }
    let end = chosen.end
    let hint: String
    if pos >= end {
        hint = "本次必出\(name)及以上"
    } else {
        // N 包含必出的那一抽：pos 是已抽数，段末序号那一抽必出（PRD 第 11 节）
        hint = "再 \(end - pos + 1) 抽触发保底 · 必出\(name)及以上"
    }
    return WheelPityView(pos: pos, end: end, tier: tier, hint: hint, colorHex: chosen.seg.color)
}

/// 快照 → 页面状态（整体替换）。nil 快照按无活动处理
func mapSnapshotToPageState(_ snapshot: WheelActivitySnapshot?) -> WheelPageState {
    let state = snapshot?.state
    let phase: WheelPhase
    if state == 1 {
        phase = .ongoing
    } else if state == 0 {
        phase = .notStarted(snapshot?.startTime)
    } else if state == 2 {
        phase = .ended(snapshot?.endTime)
    } else {
        phase = .noActivity
    }
    let ongoing = phase.isOngoing
    let chances = snapshot?.chances ?? 0
    let tenDrawEnabled = snapshot?.tenDrawEnabled == true
    var page = WheelPageState()
    page.phase = phase
    page.title = wheelNonBlank(snapshot?.name) ?? wheelDefaultTitle
    page.cover = wheelNonBlank(snapshot?.cover)
    page.radishBalance = snapshot?.radishBalance ?? 0
    page.rabbitCoinBalance = snapshot?.rabbitCoinBalance ?? 0
    page.chances = chances
    page.totalDraws = snapshot?.totalDraws ?? 0
    page.pity = ongoing ? buildPityView(snapshot?.pity) : nil
    page.singleDraw = WheelDrawButtonState(label: "单抽 ×1", enabled: ongoing && chances >= 1)
    page.tenDraw = tenDrawEnabled
        ? WheelDrawButtonState(label: "十连 ×10", enabled: ongoing && chances >= 10)
        : nil
    page.sources = buildSourceButtons(snapshot?.sources, ongoing: ongoing)
    page.prizes = mapSnapshotPrizes(snapshot?.prizes)
    page.rules = (snapshot?.rules ?? []).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    return page
}

/// 快照奖品 → 展示模型（数量、概率、已获得与顺序原样保留）
func mapSnapshotPrizes(_ prizes: [WheelPrize]?) -> [WheelPrizeView] {
    (prizes ?? []).map { prize in
        WheelPrizeView(
            id: prize.id,
            name: prize.name ?? "",
            icon: prize.icon,
            tier: prize.tier,
            count: prize.prizeCount,
            desc: prize.desc,
            rate: prize.rate,
            myWins: prize.myWins ?? 0,
            exhausted: prize.exhausted == true
        )
    }
}

/// 抽奖结果 → 展示模型（顺序与服务端 results 一致）
func mapDrawResults(_ results: [WheelDrawResult]?) -> [WheelPrizeView] {
    (results ?? []).map { result in
        WheelPrizeView(
            id: result.prizeId,
            name: result.prizeName ?? "",
            icon: result.icon,
            tier: result.tier,
            count: result.prizeCount,
            prizeType: result.prizeType,
            grantStatus: result.grantStatus,
            remark: result.remark,
            expireTime: result.expireTime
        )
    }
}

/// 抽奖结果 → 开奖弹窗状态：卡片顺序不变，十连带本次最佳
func buildResultView(count: Int, results: [WheelDrawResult]?, totalDraws: Int) -> WheelResultView {
    let prizes = mapDrawResults(results)
    return WheelResultView(
        count: count,
        prizes: prizes,
        best: count >= 10 ? bestPrize(prizes) : nil,
        notes: buildResultNotes(prizes),
        totalDraws: totalDraws
    )
}

private let wheelTierOrder: [String: Int] = ["r": 0, "sr": 1, "ssr": 2, "ur": 3]

/// 本次最佳：品质最高的一张，同品质取靠前的（与演示页一致）
func bestPrize(_ prizes: [WheelPrizeView]) -> WheelPrizeView? {
    var best: WheelPrizeView?
    var bestRank = Int.min
    for prize in prizes {
        let rank = wheelTierOrder[prize.tier ?? ""] ?? -1
        if best == nil || rank > bestRank {
            best = prize
            bestRank = rank
        }
    }
    return best
}

/**
 * 奖品抽屉的展示顺序：品质从高到低（至臻 → 史诗 → 稀有 → 普通），
 * 同品质保持服务端下发的顺序。
 */
func sortPrizesByTierDesc(_ prizes: [WheelPrizeView]) -> [WheelPrizeView] {
    prizes.enumerated().sorted { a, b in
        let ra = wheelTierOrder[a.element.tier ?? ""] ?? -1
        let rb = wheelTierOrder[b.element.tier ?? ""] ?? -1
        if ra != rb { return ra > rb }
        return a.offset < b.offset
    }.map { $0.element }
}

/// 说明条（PRD 第 11 节开奖弹窗）：按奖品类型生成，同文案去重并保持结果顺序
func buildResultNotes(_ prizes: [WheelPrizeView]) -> [WheelResultNote] {
    var seen = Set<String>()
    var notes: [WheelResultNote] = []
    for prize in prizes {
        guard let note = prizeResultNote(prize) else { continue }
        if seen.insert(note.text).inserted {
            notes.append(note)
        }
    }
    return notes
}

private func prizeResultNote(_ prize: WheelPrizeView) -> WheelResultNote? {
    switch prize.prizeType {
    case "coin":
        if let count = prize.count {
            return WheelResultNote(text: "兔币 +\(count) 已入账", highlight: "+\(count)")
        }
        return WheelResultNote(text: "兔币已入账", highlight: nil)
    case "radish":
        if let count = prize.count {
            return WheelResultNote(text: "萝贝 +\(count) 已入账", highlight: "+\(count)")
        }
        return WheelResultNote(text: "萝贝已入账", highlight: nil)
    case "frame":
        if let expireTime = prize.expireTime {
            let expire = formatWheelTime(expireTime)
            return WheelResultNote(text: "头像框已到账，有效期至 \(expire)", highlight: expire)
        }
        return WheelResultNote(text: "头像框已到账", highlight: nil)
    case "product":
        let status = prize.grantStatus ?? 0
        let expire = prize.expireTime.map { formatWheelDeadlineDate($0) }
        if status == 2 {
            return WheelResultNote(text: wheelNonBlank(prize.remark) ?? "商品发放失败，请稍后在记录中查看", highlight: nil)
        }
        if status == 1 || expire == nil {
            return WheelResultNote(text: "商品发放中，请稍后在记录中查看", highlight: nil)
        }
        if let expire = expire {
            return WheelResultNote(text: "\(expire)之前使用有效", highlight: expire)
        }
        return WheelResultNote(text: "商品发放中，请稍后在记录中查看", highlight: nil)
    default:
        return nil
    }
}

/// 时间格式沿用记录抽屉的「MM-dd HH:mm」
func formatWheelTime(_ time: Int64) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale.current
    formatter.dateFormat = "MM-dd HH:mm"
    return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(time) / 1000))
}

/// 固定截止日期文案：yyyy年M月d日
func formatWheelDeadlineDate(_ time: Int64) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "yyyy年M月d日"
    return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(time) / 1000))
}

/// 来源按钮固定按设计稿顺序：萝贝兑换、分享得次、兔币兑换；后台关闭的来源不占位
private let wheelSourceOrder = ["radish", "share", "coin"]

private func buildSourceButtons(_ sources: [WheelSourceItem]?, ongoing: Bool) -> [WheelSourceButtonState] {
    var byType: [String: WheelSourceItem] = [:]
    for item in sources ?? [] where item.enabled == true {
        if let type = item.type { byType[type] = item }
    }
    return wheelSourceOrder.compactMap { type in
        guard let item = byType[type] else { return nil }
        let leftToday = item.leftToday
        let usedUp = leftToday.map { $0 <= 0 } ?? false
        let title: String
        switch type {
        case "radish": title = "萝贝兑换"
        case "share": title = "分享得次"
        default: title = "兔币兑换"
        }
        return WheelSourceButtonState(
            type: type,
            title: title,
            subtitle: usedUp ? "今日已用完" : sourceSubtitle(type: type, item: item),
            enabled: ongoing && !usedUp,
            price: item.price ?? 0,
            dailyLimit: item.dailyLimit ?? 0,
            leftToday: leftToday
        )
    }
}

private func sourceSubtitle(type: String, item: WheelSourceItem) -> String {
    let price = item.price ?? 0
    let left = item.leftToday
    switch type {
    case "radish":
        if let left { return "\(price)萝贝 剩\(left)" }
        return "\(price)萝贝=1次"
    case "share":
        if let left { return "免费 剩\(left)" }
        return "免费"
    default:
        if let left { return "\(price)兔币 剩\(left)" }
        return "\(price)兔币=1次"
    }
}

/// 非空（非纯空白）字符串，对应 Kotlin `takeIf { it.isNotBlank() }`
func wheelNonBlank(_ value: String?) -> String? {
    guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    return value
}

/// 业务错误展示服务端 msg；网络错误按类型兜底文案（对齐安卓 reportError）
func wheelErrorMessage(_ error: Error) -> String {
    if let apiError = error as? APIError {
        switch apiError {
        case .business(_, let message):
            return message
        case .unauthorized:
            return apiError.errorDescription ?? "登录已过期，请重新登录"
        case .network(let underlying):
            if let urlError = underlying as? URLError {
                switch urlError.code {
                case .timedOut:
                    return "网络超时，请重试"
                case .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                    return "网络连接失败，请检查网络"
                case .secureConnectionFailed, .serverCertificateUntrusted,
                     .serverCertificateHasBadDate, .serverCertificateNotYetValid,
                     .serverCertificateHasUnknownRoot, .clientCertificateRejected:
                    return "网络连接异常，请重试"
                case .cancelled:
                    return "操作已取消"
                default:
                    return "网络异常"
                }
            }
            return "网络异常"
        case .decoding:
            return "网络异常"
        }
    }
    if error is CancellationError {
        return "操作已取消"
    }
    return "网络异常"
}
