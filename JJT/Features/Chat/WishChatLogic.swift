import Foundation

// MARK: - 心愿卡自定义消息解析结果（纯逻辑，对齐安卓 WishChatLogic.kt）

enum WishCustomParseResult: Equatable {
    /// 非 wish 类型或 JSON 非法：按既有未知/普通消息处理
    case notWish
    /// type=wish 但 wishId 缺失/非法：按不可用占位，不渲染正常心愿卡、不请求详情
    case invalidWish
    /// 合法心愿卡消息
    case wishCard(Int64)
}

/// 聊天心愿卡可点性与状态文案
enum WishCardAction: Equatable {
    case openRespond
    case viewCompleted
    case unavailable
}

/// 心愿卡展示数据（纯逻辑计算，UI 按此渲染，不伪造字段）
struct WishCardDisplay {
    let moduleLabel: String
    let productName: String
    let metaText: String
    let actionText: String
    let action: WishCardAction
    let clickable: Bool
}

/// 单条心愿卡详情加载状态
struct WishCardLoadState {
    let wishId: Int64
    var loading: Bool = false
    var wish: WishInfo?
    var error: String?
    var retryable: Bool = false
}

/// 「＋→心愿」选择器状态
struct WishPickerState {
    var loading: Bool = false
    var loaded: Bool = false
    var items: [WishInfo] = []
    var error: String?
    var sendingWishId: Int64?
    var sendError: String?

    var sending: Bool { sendingWishId != nil }
    var empty: Bool { loaded && error == nil && items.isEmpty }
}

/// 心软的神聊天心愿卡纯逻辑：
/// - 解析/构造腾讯 IM 自定义消息协议 `{"type":"wish","wishId":<数字>}`
/// - 卡片状态映射（open/completed/不可用）与文案
/// - 选择器只保留本人 open 且商品可用心愿
/// - 点击路由（`wish?wishId={id}`）
enum WishChatLogic {

    // MARK: - 常量（文案统一「心软的神」）

    static let customType = "wish"
    static let moduleName = "心软的神"
    static let completedModule = "已完成的心愿"
    static let openActionText = "打开心愿卡并回应"
    static let completedActionText = "查看心愿卡"
    static let unavailableText = "心愿已失效或不存在"
    static let loadingText = "加载中…"
    static let loadingMetaText = "正在获取心愿详情"
    static let unavailableProductName = "心愿已失效"
    static let unavailableMetaText = "该心愿卡不可用"
    static let fallbackProductName = "心愿好物"
    static let pickerTitle = "发送我的心愿"
    static let pickerEmptyText = "还没有未完成的心愿"
    static let pickerEmptyAction = "去发起心愿"
    static let pickerRetryText = "重试"
    static let pickerLoadFailed = "加载失败，请重试"
    static let cardRetryText = "加载失败，点击重试"
    static let sendFailedFallback = "发送失败，请重试"
    static let sendInvalidParams = "心愿参数无效"

    // MARK: - 自定义消息协议

    /// 构造心愿卡自定义消息 JSON。
    /// 协议精确为 `{"type":"wish","wishId":12}`（wishId 为数字）；非法 id 返回 nil。
    static func buildWishMessageJson(wishId: Int64) -> String? {
        guard wishId > 0 else { return nil }
        return "{\"type\":\"\(customType)\",\"wishId\":\(wishId)}"
    }

    /// 解析心愿卡自定义消息。
    /// - 仅 `type == "wish"` 且 `wishId` 为合法正整数时返回 `.wishCard`
    /// - wishId 支持 JSON 数字与数字字符串（对齐 Android parseWishIdPrimitive），
    ///   null/缺失/<=0/小数/非数字/布尔返回 `.invalidWish`
    /// - 非法 JSON、非对象、非 wish 类型返回 `.notWish`，不崩溃、不误判其他类型
    static func parseWishCustomMessage(json: String?) -> WishCustomParseResult {
        guard let json else { return .notWish }
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return .notWish }
        guard let envelope = try? JSONDecoder().decode(WishCustomEnvelope.self, from: data) else {
            return .notWish
        }
        guard envelope.type == customType else { return .notWish }
        guard let rawId = envelope.wishId,
              let parsedId = parseWishIdValue(rawId),
              parsedId > 0 else {
            return .invalidWish
        }
        return .wishCard(parsedId)
    }

    private static func parseWishIdValue(_ value: WishIdPrimitive) -> Int64? {
        switch value {
        case .string(let raw):
            return parseWishIdString(raw)
        case .integer(let id):
            return id
        case .double(let number):
            return parseWishIdDouble(number)
        case .other:
            return nil
        }
    }

    private static func parseWishIdString(_ raw: String) -> Int64? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let id = Int64(trimmed) { return id }
        // 对齐 Android BigDecimal.toBigIntegerExact：兼容 "12.0" 精确整数，拒绝 "12.5"
        guard let number = Double(trimmed) else { return nil }
        return parseWishIdDouble(number)
    }

    private static func parseWishIdDouble(_ number: Double) -> Int64? {
        guard number.isFinite, number.rounded(.towardZero) == number else { return nil }
        guard number >= -9223372036854775808.0, number < 9223372036854775808.0 else { return nil }
        return Int64(number)
    }

    // MARK: - 卡片状态 / 文案

    /// 状态映射：
    /// - completed → 已完成可查看（遵循票 25 detailPrimaryAction：completed 优先于商品失效）
    /// - open 且 productAvailable != false → 可打开回应
    /// - cancelled / open 且商品失效 / 空数据 → 失效不可点
    static func cardAction(wish: WishInfo?) -> WishCardAction {
        guard let wish else { return .unavailable }
        if wish.status == WishConst.statusCompleted { return .viewCompleted }
        if wish.status == WishConst.statusOpen && wish.productAvailable != false { return .openRespond }
        return .unavailable
    }

    static func moduleLabel(action: WishCardAction) -> String {
        action == .viewCompleted ? completedModule : moduleName
    }

    static func actionText(action: WishCardAction) -> String {
        switch action {
        case .openRespond: return openActionText
        case .viewCompleted: return completedActionText
        case .unavailable: return unavailableText
        }
    }

    static func canOpenCard(action: WishCardAction) -> Bool {
        action != .unavailable
    }

    /// 心愿卡展示数据：加载失败/已删除（wish=null）时不伪造商品与发起人信息
    static func cardDisplay(wish: WishInfo?) -> WishCardDisplay {
        let action = cardAction(wish: wish)
        guard let wish else {
            return WishCardDisplay(
                moduleLabel: moduleName,
                productName: unavailableProductName,
                metaText: unavailableMetaText,
                actionText: unavailableText,
                action: .unavailable,
                clickable: false
            )
        }
        let trimmedProduct = (wish.productName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let productName = trimmedProduct.isEmpty ? fallbackProductName : trimmedProduct
        let owner = WishLogic.ownerDisplayName(wish.ownerNickname)
        let note = (wish.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let metaText = note.isEmpty ? owner : "\(owner) · \(note)"
        return WishCardDisplay(
            moduleLabel: moduleLabel(action: action),
            productName: productName,
            metaText: metaText,
            actionText: actionText(action: action),
            action: action,
            clickable: canOpenCard(action: action)
        )
    }

    /// 点击卡片跳转路由；非法 id 不生成路由
    static func wishRoute(wishId: Int64) -> String? {
        wishId > 0 ? "wish?wishId=\(wishId)" : nil
    }

    // MARK: - 选择器过滤

    /// 选择器可发送口径：本人 open 且商品可用（后端已过滤，客户端按当前用户 id 再兜底）
    static func isPickerWish(_ wish: WishInfo, currentUserId: Int64) -> Bool {
        currentUserId > 0 &&
            wish.id > 0 &&
            wish.ownerUserId == currentUserId &&
            wish.status == WishConst.statusOpen &&
            wish.productAvailable != false
    }

    static func filterPickerWishes(list: [WishInfo], currentUserId: Int64) -> [WishInfo] {
        var seen = Set<Int64>()
        return list.filter { wish in
            isPickerWish(wish, currentUserId: currentUserId) && seen.insert(wish.id).inserted
        }
    }
}

// MARK: - JSON 宽容解析（只识别 JSON 对象，非对象/坏 JSON → notWish）

/// 顶层信封：仅读取 type 与 wishId；字段类型不符时不抛错，交给业务判定
fileprivate struct WishCustomEnvelope: Decodable {
    let type: String?
    let wishId: WishIdPrimitive?

    private enum CodingKeys: String, CodingKey {
        case type, wishId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var parsedWishId: WishIdPrimitive?
        if container.contains(.wishId) {
            let isNull = (try? container.decodeNil(forKey: .wishId)) ?? false
            if !isNull {
                parsedWishId = try? container.decode(WishIdPrimitive.self, forKey: .wishId)
            }
        }
        type = try? container.decode(String.self, forKey: .type)
        wishId = parsedWishId
    }
}

fileprivate enum WishIdPrimitive: Decodable {
    case string(String)
    case integer(Int64)
    case double(Double)
    case other

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        // JSON 布尔单独识别并拒绝（避免被当成数字）
        if (try? container.decode(Bool.self)) != nil {
            self = .other
            return
        }
        if let value = try? container.decode(String.self) {
            self = .string(value)
            return
        }
        if let value = try? container.decode(Int64.self) {
            self = .integer(value)
            return
        }
        if let value = try? container.decode(Double.self) {
            self = .double(value)
            return
        }
        self = .other
    }
}
