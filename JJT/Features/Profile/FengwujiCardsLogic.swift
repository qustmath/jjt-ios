import CoreGraphics
import Foundation

// MARK: - 风物集卡片模型（对齐安卓 FengwujiCards.kt）

enum WindCardKind: Equatable {
    case stores
    case knowledge
    case orders
    case badges
    case quiz
    case empty
}

struct WindLevel: Equatable {
    let tier: Int
    let name: String
}

/// 徽章芯片：id 优先用服务端 badgeId，缺省时用分组内稳定序号键。
struct WindBadgeChip: Identifiable {
    let id: String
    let name: String
    let icon: String?
    let owned: Bool
    let stage: Int
    let stages: Int
}

/// 风物集模块卡片（纯数据映射，对齐安卓 WindCardUi）。
struct WindCardUi: Identifiable {
    let id: String
    let kind: WindCardKind
    let title: String
    /// 属性测试原始 quizId（详情复用现有结果内容用；其他模块为 nil）
    let quizId: Int64?
    let eyebrow: String
    let subtitle: String
    let imageUrl: String?
    let dateText: String?
    let count: Int
    let level: WindLevel?
    let teacherName: String?
    let proof: String?
    let caption: String?
    let badges: [WindBadgeChip]
    let wallLit: Int
    let wallTotal: Int
    let quizVisible: Bool?
    let placeholder: Bool
    let startQuiz: Bool
    /// 首载失败的重试占位
    let retry: Bool
    /// 首载中占位（不伪装成业务空态）
    let loading: Bool

    init(
        id: String,
        kind: WindCardKind,
        title: String = "",
        quizId: Int64? = nil,
        eyebrow: String = "",
        subtitle: String = "",
        imageUrl: String? = nil,
        dateText: String? = nil,
        count: Int = 0,
        level: WindLevel? = nil,
        teacherName: String? = nil,
        proof: String? = nil,
        caption: String? = nil,
        badges: [WindBadgeChip] = [],
        wallLit: Int = 0,
        wallTotal: Int = 0,
        quizVisible: Bool? = nil,
        placeholder: Bool = false,
        startQuiz: Bool = false,
        retry: Bool = false,
        loading: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.quizId = quizId
        self.eyebrow = eyebrow
        self.subtitle = subtitle
        self.imageUrl = imageUrl
        self.dateText = dateText
        self.count = count
        self.level = level
        self.teacherName = teacherName
        self.proof = proof
        self.caption = caption
        self.badges = badges
        self.wallLit = wallLit
        self.wallTotal = wallTotal
        self.quizVisible = quizVisible
        self.placeholder = placeholder
        self.startQuiz = startQuiz
        self.retry = retry
        self.loading = loading
    }
}

// MARK: - 等级与日期（对齐安卓 FengwujiCards.kt）

/// 门店等级：1 初访 / 3 熟客 / 6 常客 / 10 城市典藏（0=未点亮）
func storeLevel(count: Int64) -> WindLevel {
    if count <= 0 { return WindLevel(tier: 0, name: "未点亮") }
    if count >= 10 { return WindLevel(tier: 4, name: "城市典藏") }
    if count >= 6 { return WindLevel(tier: 3, name: "常客") }
    if count >= 3 { return WindLevel(tier: 2, name: "熟客") }
    return WindLevel(tier: 1, name: "初访")
}

/// 集物等级（按同 SPU 累计件数）：1 初藏 / 2 复购 / 3 典藏 / 5 馆藏臻品（0=未收藏）
func orderLevel(count: Int) -> WindLevel {
    if count <= 0 { return WindLevel(tier: 0, name: "未收藏") }
    if count >= 5 { return WindLevel(tier: 4, name: "馆藏臻品") }
    if count >= 3 { return WindLevel(tier: 3, name: "典藏") }
    if count >= 2 { return WindLevel(tier: 2, name: "复购") }
    return WindLevel(tier: 1, name: "初藏")
}

/// yyyy.MM.dd；兼容 ISO / "yyyy-MM-dd HH:mm:ss" / 毫秒或秒时间戳（纯数字 length<=10 按秒）。
func formatWindDate(raw: String?) -> String? {
    guard let raw else { return nil }
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { return nil }
    // 全数字时间戳（ASCII 0-9，与安卓 isDigit + toLongOrNull 口径一致）
    if value.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }) {
        guard let number = Int64(value) else { return nil }
        let millis: Int64 = value.count <= 10 ? number * 1000 : number
        // 超出 yyyy.MM.dd 可表示范围（9999 年末）按解析失败处理，避免极端时间戳计算异常
        guard millis <= 253_402_300_799_999 else { return nil }
        let date = Date(timeIntervalSince1970: Double(millis) / 1000.0)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = comps.year, let month = comps.month, let day = comps.day,
              (0...9999).contains(year) else { return nil }
        return String(format: "%04ld.%02ld.%02ld", year, month, day)
    }
    let beforeT = value.split(separator: "T", maxSplits: 1, omittingEmptySubsequences: false)
        .first.map { String($0) } ?? value
    let beforeSpace = beforeT.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
        .first.map { String($0) } ?? beforeT
    let datePart = String(beforeSpace.prefix(10))
    if datePart.count == 10 {
        return datePart.replacingOccurrences(of: "-", with: ".")
    }
    return value
}

// MARK: - 五模块卡片构建（严格对齐安卓 buildWindCards）

func buildWindCards(moduleId: String, data: FengwujiResp) -> [WindCardUi] {
    switch moduleId {
    case "stores":
        return buildStoreCards(data: data)
    case "knowledge":
        return buildKnowledgeCards(data: data)
    case "orders":
        return buildOrderCards(data: data)
    case "medals":
        return buildBadgeCards(data: data)
    case "tests":
        return buildQuizCards(data: data)
    default:
        return []
    }
}

private func buildStoreCards(data: FengwujiResp) -> [WindCardUi] {
    var cards: [WindCardUi] = (data.stores?.cards ?? []).map { card in
        let countValue = card.count ?? 0
        let cityKey: String
        if let cityCode = card.cityCode {
            cityKey = String(cityCode)
        } else if let cityName = card.cityName {
            cityKey = cityName
        } else {
            cityKey = "unknown"
        }
        return WindCardUi(
            id: "store-\(cityKey)",
            kind: .stores,
            title: card.cityName ?? "未知城市",
            eyebrow: "门店足迹 · \(card.cityName ?? "")",
            imageUrl: card.cover,
            dateText: formatWindDate(raw: card.lastSuccessAt),
            count: Int(countValue),
            level: storeLevel(count: countValue)
        )
    }
    if cards.isEmpty {
        cards.append(WindCardUi(
            id: "stores-empty",
            kind: .empty,
            title: "还没有门店足迹",
            eyebrow: "门店足迹 · 待续",
            subtitle: "组局成功后会在这里留下城市的坐标",
            placeholder: true
        ))
    }
    // 无论是否有数据都在末尾追加「更多门店」占位（对齐安卓）
    cards.append(WindCardUi(
        id: "more-stores",
        kind: .empty,
        title: "更多门店",
        eyebrow: "门店足迹 · 待续",
        subtitle: "新的城市坐标，等待与你相遇",
        placeholder: true
    ))
    return cards
}

private func buildKnowledgeCards(data: FengwujiResp) -> [WindCardUi] {
    let cards: [WindCardUi] = (data.knowledge?.cards ?? []).map { card in
        let key: String
        if let courseId = card.courseId {
            key = String(courseId)
        } else if let name = card.name {
            key = name
        } else {
            key = "unknown"
        }
        return WindCardUi(
            id: "course-\(key)",
            kind: .knowledge,
            title: card.name ?? "课程",
            eyebrow: "知识探索 · 学习解锁证明",
            imageUrl: card.cover,
            dateText: formatWindDate(raw: card.unlockTime),
            teacherName: card.teacherName,
            proof: card.name,
            caption: "已解锁课程 · 盖章收录"
        )
    }
    if cards.isEmpty {
        return [WindCardUi(
            id: "knowledge-empty",
            kind: .empty,
            title: "还没有解锁课程",
            eyebrow: "知识探索 · 待解锁",
            subtitle: "完成课程解锁后，这里会盖上学习证明",
            placeholder: true
        )]
    }
    return cards
}

private func buildOrderCards(data: FengwujiResp) -> [WindCardUi] {
    let cards: [WindCardUi] = (data.orders?.cards ?? []).map { card in
        let countValue = card.count ?? 0
        let key: String
        if let spuId = card.spuId {
            key = String(spuId)
        } else if let spuName = card.spuName {
            key = spuName
        } else {
            key = "unknown"
        }
        return WindCardUi(
            id: "spu-\(key)",
            kind: .orders,
            title: card.spuName ?? "商品",
            eyebrow: "集物印记 · 购物证明",
            imageUrl: card.picUrl,
            dateText: formatWindDate(raw: card.verifyDate),
            count: countValue,
            level: orderLevel(count: countValue),
            proof: card.spuName,
            caption: "完成购物核销 · 盖章收录"
        )
    }
    if cards.isEmpty {
        return [WindCardUi(
            id: "orders-empty",
            kind: .empty,
            title: "还没有集物证明",
            eyebrow: "集物印记 · 待收录",
            subtitle: "到店自提核销后，这里会留下专属印记",
            placeholder: true
        )]
    }
    return cards
}

private func buildBadgeCards(data: FengwujiResp) -> [WindCardUi] {
    let groups = data.badges?.groups ?? []
    let allCards = data.badges?.cards ?? []
    let wallTitle: [String: String] = [
        "stores": "城市足迹成就墙",
        "knowledge": "知识探索成就墙",
        "orders": "集物珍藏成就墙"
    ]
    let wallShort: [String: String] = [
        "stores": "到店",
        "knowledge": "学习",
        "orders": "集物"
    ]
    let cards: [WindCardUi] = groups.map { group in
        let groupId = group.windGroup ?? ""
        // 对齐安卓：allCards.filter { it.windGroup == groupId }（null 不匹配空串）
        let matched = allCards.filter { badge in
            guard let windGroup = badge.windGroup else { return false }
            return windGroup == groupId
        }
        let chips: [WindBadgeChip] = matched.enumerated().map { index, badge in
            let chipId: String
            if let badgeId = badge.badgeId {
                chipId = String(badgeId)
            } else {
                chipId = "\(groupId)-badge-\(index)"
            }
            return WindBadgeChip(
                id: chipId,
                name: badge.name ?? "勋章",
                icon: badge.icon,
                owned: badge.owned == true,
                stage: badge.stage ?? 0,
                stages: badge.stages ?? 1
            )
        }
        return WindCardUi(
            id: "wall-\(groupId)",
            kind: .badges,
            title: wallTitle[groupId] ?? "风物徽章墙",
            eyebrow: "勋章典藏 · \(wallShort[groupId] ?? "珍藏")",
            caption: "星光所至，皆为珍藏",
            badges: chips,
            wallLit: group.lit ?? 0,
            wallTotal: group.total ?? 0
        )
    }
    if cards.isEmpty {
        return [WindCardUi(
            id: "badges-empty",
            kind: .empty,
            title: "勋章墙整理中",
            eyebrow: "勋章典藏 · 待归类",
            subtitle: "运营完成风物集勋章归类后，这里会亮起星光",
            placeholder: true
        )]
    }
    return cards
}

private func buildQuizCards(data: FengwujiResp) -> [WindCardUi] {
    let cards: [WindCardUi] = (data.quiz?.cards ?? []).map { quiz in
        let key: String
        if let quizId = quiz.quizId {
            key = String(quizId)
        } else if let name = quiz.name {
            key = name
        } else {
            key = "unknown"
        }
        return WindCardUi(
            id: "quiz-\(key)",
            kind: .quiz,
            title: quiz.name ?? "属性测试",
            quizId: quiz.quizId,
            eyebrow: "属性测试 · 最近一次结果",
            subtitle: quiz.label ?? "已完成",
            dateText: formatWindDate(raw: quiz.updatedAt),
            caption: "每一次作答，都是认识自己的另一种方式",
            quizVisible: quiz.visible == true
        )
    }
    if !cards.isEmpty {
        return cards
    }
    let selfView = data.isSelf == true
    return [WindCardUi(
        id: "quiz-empty",
        kind: .empty,
        title: selfView ? "欲望人格档案" : "暂无公开结果",
        eyebrow: "属性测试 · 私密探索",
        subtitle: selfView ? "44 道正式题 · 完成后仅保留最近一次结果" : "TA 还没有公开的属性测试结果",
        placeholder: true,
        startQuiz: selfView
    )]
}

/// 首载中：不把网络未完成伪装成「还没有数据」
func buildLoadingCard(moduleId: String) -> WindCardUi {
    WindCardUi(
        id: "\(moduleId)-loading",
        kind: .empty,
        title: "正在加载风物集",
        eyebrow: "风物集 · 正在同步",
        subtitle: "星轨数据同步中，请稍候",
        placeholder: true,
        loading: true
    )
}

/// 首载失败：明确失败并提供重试，不显示业务空态
func buildErrorCard(moduleId: String) -> WindCardUi {
    WindCardUi(
        id: "\(moduleId)-error",
        kind: .empty,
        title: "星轨暂时失联",
        eyebrow: "风物集 · 加载失败",
        subtitle: "网络开小差了，点击下方重新加载",
        placeholder: true,
        retry: true
    )
}

/// 未点亮勋章统一灰度/降透明
func badgeIconNeedsGrayscale(owned: Bool) -> Bool { !owned }
func badgeIconAlpha(owned: Bool) -> Double { owned ? 1 : 0.45 }

/// 卡片数 1...7 用点状指示器，超过则用「当前 / 总数」，避免大量卡片溢出
func useDotIndicators(total: Int) -> Bool {
    (1...7).contains(total)
}

func pageIndicatorText(current: Int, total: Int) -> String {
    "\(current + 1) / \(total)"
}

/// 只有真实内容卡可进详情；占位/加载/失败卡保留自身操作
func windCardOpenable(_ card: WindCardUi) -> Bool {
    card.kind != .empty && !card.placeholder && !card.loading && !card.retry
}

// MARK: - 共享元素详情纯逻辑（对齐安卓 FengwujiDetail.kt）

/// 共享元素展开/缩回时长（§5.3：0.46s / 安卓 FENGWUJI_DETAIL_ANIMATION_MS=460）
let FENGWUJI_DETAIL_ANIMATION_SECONDS: Double = 0.46

/// 分享只做 UI 预览，文案与 §5.4 完全一致
let QUIZ_SHARE_PREVIEW_TOAST = "当前为 UI 预览，未实际分享"

enum FengwujiCoordinateSpace {
    static let root = "fengwuji.root"
}

struct FengwujiDetailRequest {
    let card: WindCardUi
    let node: FengwujiNodeSpec
    let origin: CGRect
}

/// 详情信息格：只使用聚合接口已下发的白名单字段
struct WindDetailInfo: Identifiable {
    let label: String
    let value: String

    var id: String { label }
}

func windDetailInfo(_ card: WindCardUi) -> [WindDetailInfo] {
    switch card.kind {
    case .stores:
        return [
            WindDetailInfo(label: "组局成功", value: "\(card.count) 次"),
            WindDetailInfo(label: "当前等级", value: card.level?.name ?? "未点亮"),
            WindDetailInfo(label: "足迹状态", value: card.count > 0 ? "已点亮" : "待点亮")
        ]
    case .knowledge:
        let teacher = fengwujiIsBlank(card.teacherName) ? "—" : (card.teacherName ?? "—")
        return [
            WindDetailInfo(label: "解锁日期", value: card.dateText ?? "—"),
            WindDetailInfo(label: "授课老师", value: teacher),
            WindDetailInfo(label: "收录状态", value: "已收录")
        ]
    case .orders:
        return [
            WindDetailInfo(label: "累计核销", value: "\(card.count) 件"),
            WindDetailInfo(label: "收藏等级", value: card.level?.name ?? "未收藏"),
            WindDetailInfo(label: "核销日期", value: card.dateText ?? "—")
        ]
    case .badges:
        return [
            WindDetailInfo(label: "已点亮", value: "\(card.wallLit)"),
            WindDetailInfo(label: "总计", value: "\(card.wallTotal)"),
            WindDetailInfo(label: "徽章", value: "\(card.badges.count) 枚")
        ]
    case .quiz:
        return [
            WindDetailInfo(label: "完成日期", value: card.dateText ?? "—"),
            WindDetailInfo(label: "可见性", value: card.quizVisible == true ? "对外可见" : "仅自己可见"),
            WindDetailInfo(label: "记录", value: "最近一次")
        ]
    case .empty:
        return []
    }
}

func windDetailTitle(_ card: WindCardUi) -> String {
    switch card.kind {
    case .quiz:
        return fengwujiIsBlank(card.subtitle) ? card.title : card.subtitle
    default:
        return card.title
    }
}

/// 取不到实测位置时的兜底 origin：全屏中心、卡片尺寸，保证动画仍从卡片区域展开
func fengwujiCenteredCardRect(screenWidth: CGFloat, screenHeight: CGFloat, nodeId: String) -> CGRect {
    let slide: CGFloat = nodeId == "medals" ? 0.90 : 0.76
    let cardWidth = screenWidth * slide
    let cardHeight = min(max(screenHeight * 0.45, 310), 390)
    let left = (screenWidth - cardWidth) / 2
    let top = (screenHeight - cardHeight) / 2
    return CGRect(x: left, y: top, width: cardWidth, height: cardHeight)
}

/// 展开矩形的纯函数：0=卡片原位，1=全屏
func detailRect(origin: CGRect, fullWidth: CGFloat, fullHeight: CGFloat, progress: CGFloat) -> CGRect {
    let p = min(max(progress, 0), 1)
    let left = origin.minX + (0 - origin.minX) * p
    let top = origin.minY + (0 - origin.minY) * p
    let right = origin.maxX + (fullWidth - origin.maxX) * p
    let bottom = origin.maxY + (fullHeight - origin.maxY) * p
    return CGRect(
        x: left,
        y: top,
        width: max(right - left, 0),
        height: max(bottom - top, 0)
    )
}

/// 详情正文晚于卡片形变出现，避免小卡片阶段文字挤成一团
func detailContentAlpha(progress: CGFloat) -> CGFloat {
    let p = min(max(progress, 0), 1)
    return min(max((p - 0.30) / 0.70, 0), 1)
}

// MARK: - 通用辅助

func fengwujiIsBlank(_ value: String?) -> Bool {
    guard let value else { return true }
    return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}

func fengwujiChunked<T>(_ items: [T], size: Int) -> [[T]] {
    guard size > 0, !items.isEmpty else { return [] }
    return stride(from: 0, to: items.count, by: size).map { start in
        Array(items[start..<min(start + size, items.count)])
    }
}
