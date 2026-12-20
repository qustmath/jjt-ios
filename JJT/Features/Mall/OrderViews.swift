import SwiftUI
import CoreImage

// MARK: - 订单模型与 API（对齐安卓 OrderApi；价格为分）

/// 兼容字段：后端时间字段有时返回字符串、有时返回 epoch 毫秒数字（Gson 会自动转，Swift 需手动）
private func decodeFlexString<K: CodingKey>(_ container: KeyedDecodingContainer<K>, for key: K) -> String? {
    if let s = try? container.decodeIfPresent(String.self, forKey: key) { return s }
    if let n = try? container.decodeIfPresent(Int64.self, forKey: key) {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(n) / 1000))
    }
    return nil
}

struct OrderItemInfo: Decodable, Identifiable {
    let id: Int64
    let spuId: Int64?
    let spuName: String?
    // 商品简介 / 文字详情（订单详情补查，老订单也可能为空）
    let introduction: String?
    let description: String?
    let skuId: Int64?
    let properties: [SkuProperty]?
    let picUrl: String?
    let count: Int?
    let price: Int?
    let payPrice: Int?
}

struct OrderListItem: Decodable, Identifiable {
    let id: Int64
    let no: String?
    let status: Int?
    let productCount: Int?
    let createTime: String?
    let payOrderId: Int64?
    let payPrice: Int?
    // 心愿订单编号（非空=心愿订单）与受益人（发起人 A）用户编号
    let wishId: Int64?
    let beneficiaryUserId: Int64?
    let items: [OrderItemInfo]?

    private enum CodingKeys: String, CodingKey {
        case id, no, status, productCount, createTime, payOrderId, payPrice, wishId, beneficiaryUserId, items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        no = try c.decodeIfPresent(String.self, forKey: .no)
        status = try c.decodeIfPresent(Int.self, forKey: .status)
        productCount = try c.decodeIfPresent(Int.self, forKey: .productCount)
        createTime = decodeFlexString(c, for: .createTime)
        payOrderId = try c.decodeIfPresent(Int64.self, forKey: .payOrderId)
        payPrice = try c.decodeIfPresent(Int.self, forKey: .payPrice)
        wishId = try c.decodeIfPresent(Int64.self, forKey: .wishId)
        beneficiaryUserId = try c.decodeIfPresent(Int64.self, forKey: .beneficiaryUserId)
        items = try c.decodeIfPresent([OrderItemInfo].self, forKey: .items)
    }
}

struct OrderDetail: Decodable {
    let id: Int64
    let no: String?
    let status: Int?
    let createTime: String?
    let userRemark: String?
    let payStatus: Bool?
    let payOrderId: Int64?
    let payTime: String?
    let payExpireTime: String?
    let totalPrice: Int?
    let discountPrice: Int?
    let deliveryPrice: Int?
    let payPrice: Int?
    let logisticsName: String?
    let logisticsNo: String?
    let deliveryTime: String?
    // 配送方式：1=快递 / 2=自提（自提订单详情展示核销码）
    let deliveryType: Int?
    let pickUpStoreId: Int64?
    let pickUpVerifyCode: String?
    // 核销截止时间（毫秒时间戳；普通单为 nil）
    let verifyDeadline: Int64?
    let receiverName: String?
    let receiverMobile: String?
    let receiverAreaName: String?
    let receiverDetailAddress: String?
    let rabbitCoinPrice: Int?
    let radishCoinPrice: Int?
    // 组局 V2 已购券资格过滤字段（对齐安卓 OrderDetail）
    let couponPrice: Int?
    let pointPrice: Int?
    let vipPrice: Int?
    let adjustPrice: Int?
    let useRabbitCoin: Int?
    let useRadishCoin: Int?
    let refundStatus: Int?
    let groupEventLockId: Int64?
    let wishId: Int64?
    let beneficiaryUserId: Int64?
    let items: [OrderItemInfo]?

    private enum CodingKeys: String, CodingKey {
        case id, no, status, createTime, userRemark, payStatus, payOrderId, payTime, payExpireTime
        case totalPrice, discountPrice, deliveryPrice, payPrice
        case logisticsName, logisticsNo, deliveryTime
        case deliveryType, pickUpStoreId, pickUpVerifyCode, verifyDeadline
        case receiverName, receiverMobile, receiverAreaName, receiverDetailAddress
        case rabbitCoinPrice, radishCoinPrice
        case couponPrice, pointPrice, vipPrice, adjustPrice
        case useRabbitCoin, useRadishCoin, refundStatus, groupEventLockId, wishId, beneficiaryUserId
        case items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        no = try c.decodeIfPresent(String.self, forKey: .no)
        status = try c.decodeIfPresent(Int.self, forKey: .status)
        createTime = decodeFlexString(c, for: .createTime)
        userRemark = try c.decodeIfPresent(String.self, forKey: .userRemark)
        payStatus = try c.decodeIfPresent(Bool.self, forKey: .payStatus)
        payOrderId = try c.decodeIfPresent(Int64.self, forKey: .payOrderId)
        payTime = decodeFlexString(c, for: .payTime)
        payExpireTime = decodeFlexString(c, for: .payExpireTime)
        totalPrice = try c.decodeIfPresent(Int.self, forKey: .totalPrice)
        discountPrice = try c.decodeIfPresent(Int.self, forKey: .discountPrice)
        deliveryPrice = try c.decodeIfPresent(Int.self, forKey: .deliveryPrice)
        payPrice = try c.decodeIfPresent(Int.self, forKey: .payPrice)
        logisticsName = try c.decodeIfPresent(String.self, forKey: .logisticsName)
        logisticsNo = try c.decodeIfPresent(String.self, forKey: .logisticsNo)
        deliveryTime = decodeFlexString(c, for: .deliveryTime)
        deliveryType = try c.decodeIfPresent(Int.self, forKey: .deliveryType)
        pickUpStoreId = try c.decodeIfPresent(Int64.self, forKey: .pickUpStoreId)
        pickUpVerifyCode = try c.decodeIfPresent(String.self, forKey: .pickUpVerifyCode)
        verifyDeadline = try c.decodeIfPresent(Int64.self, forKey: .verifyDeadline)
        receiverName = try c.decodeIfPresent(String.self, forKey: .receiverName)
        receiverMobile = try c.decodeIfPresent(String.self, forKey: .receiverMobile)
        receiverAreaName = try c.decodeIfPresent(String.self, forKey: .receiverAreaName)
        receiverDetailAddress = try c.decodeIfPresent(String.self, forKey: .receiverDetailAddress)
        rabbitCoinPrice = try c.decodeIfPresent(Int.self, forKey: .rabbitCoinPrice)
        radishCoinPrice = try c.decodeIfPresent(Int.self, forKey: .radishCoinPrice)
        couponPrice = try c.decodeIfPresent(Int.self, forKey: .couponPrice)
        pointPrice = try c.decodeIfPresent(Int.self, forKey: .pointPrice)
        vipPrice = try c.decodeIfPresent(Int.self, forKey: .vipPrice)
        adjustPrice = try c.decodeIfPresent(Int.self, forKey: .adjustPrice)
        useRabbitCoin = try c.decodeIfPresent(Int.self, forKey: .useRabbitCoin)
        useRadishCoin = try c.decodeIfPresent(Int.self, forKey: .useRadishCoin)
        refundStatus = try c.decodeIfPresent(Int.self, forKey: .refundStatus)
        groupEventLockId = try c.decodeIfPresent(Int64.self, forKey: .groupEventLockId)
        wishId = try c.decodeIfPresent(Int64.self, forKey: .wishId)
        beneficiaryUserId = try c.decodeIfPresent(Int64.self, forKey: .beneficiaryUserId)
        items = try c.decodeIfPresent([OrderItemInfo].self, forKey: .items)
    }
}

struct ExpressTrack: Decodable, Identifiable {
    let time: String?
    let content: String?
    var id: String { (time ?? "") + (content ?? "") }

    private enum CodingKeys: String, CodingKey {
        case time, content
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // time 后端 LocalDateTime 无 @JsonFormat → 毫秒时间戳数字，需宽容解码（与风物集同机理）
        time = try c.decodeLenientString(forKey: .time)
        content = try c.decodeIfPresent(String.self, forKey: .content)
    }
}

/// 订单状态文案（对齐 yudao TradeOrderStatusEnum）
func orderStatusText(_ status: Int?) -> String {
    switch status {
    case 0: return "待付款"
    case 10: return "待发货"
    case 20: return "已发货"
    case 30: return "已完成"
    case 40, 60, 61, 62, 63: return "已取消"
    default: return "售后/其他"
    }
}

// MARK: - 心愿订单角色 / 动作纯逻辑（对齐安卓 OrderListViewModel.kt）

/// 心愿订单角色：none=普通订单，beneficiary=受益人 A，payer=付款人 B（只读）
enum WishOrderRole: Equatable {
    case none
    case beneficiary
    case payer
}

/// 心愿订单角色判定：wishId 非空即心愿订单；
/// beneficiaryUserId 等于当前登录人 → A（受益人）；否则为 B（付款人，只读）。
/// currentUserId 为 nil 时按非受益人处理（付款人只读兜底）。
func wishOrderRole(
    wishId: Int64?,
    beneficiaryUserId: Int64?,
    currentUserId: Int64?
) -> WishOrderRole {
    guard wishId != nil else { return .none }
    if let beneficiaryUserId, let currentUserId, beneficiaryUserId == currentUserId {
        return .beneficiary
    }
    return .payer
}

/// 订单详情底部动作（iOS 订单详情支持取消 / 去支付 / 确认收货）
enum OrderDetailAction: Equatable, Hashable {
    case cancel
    case pay
    case receive
}

/// 订单详情动作：普通订单保持原状态机；心愿订单不允许退款/取消/删除/售后/评价，
/// B（付款人）只读不展示任何写操作；A（受益人）仅待收货（status=20）时确认收货。
func orderDetailActions(
    status: Int?,
    wishId: Int64?,
    beneficiaryUserId: Int64?,
    currentUserId: Int64?
) -> [OrderDetailAction] {
    let role = wishOrderRole(wishId: wishId, beneficiaryUserId: beneficiaryUserId, currentUserId: currentUserId)
    if role == .none {
        switch status {
        case 0:
            return [.cancel, .pay]
        case 20:
            return [.receive]
        default:
            return []
        }
    }
    switch status {
    case 20:
        return role == .beneficiary ? [.receive] : []
    default:
        return []
    }
}

/// 自提核销码区仅在有核销码时展示（心愿订单 B 后端返回 nil/空 → 不渲染空块；A 正常展示）
func shouldShowPickUpVerifyCode(deliveryType: Int?, pickUpVerifyCode: String?) -> Bool {
    guard deliveryType == 2 else { return false }
    let code = (pickUpVerifyCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return !code.isEmpty
}

/// 订单列表/详情的心愿订单标识（wishId 非空时展示，对齐安卓 WishOrderTag）
private struct WishOrderTag: View {
    var body: some View {
        Text("心愿订单")
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(Noir.goldLight)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Noir.gold.opacity(Double(0x33) / 255))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Noir.gold.opacity(Double(0x99) / 255), lineWidth: 1)
            )
    }
}

// MARK: - 订单商品详情 HTML → 纯文本

private let blockHtmlTags: Set<String> = [
    "p", "div", "li", "ul", "ol", "h1", "h2", "h3", "h4", "h5", "h6",
    "blockquote", "pre", "tr", "table", "thead", "tbody", "tfoot",
    "section", "article", "header", "footer", "aside", "nav",
    "figure", "figcaption", "hr", "dt", "dd", "center"
]

private let htmlNamedEntities: [String: String] = [
    "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
    "copy": "©", "reg": "®", "trade": "™", "hellip": "…", "mdash": "—", "ndash": "–",
    "ldquo": "“", "rdquo": "”", "lsquo": "‘", "rsquo": "’", "middot": "·",
    "times": "×", "divide": "÷", "yen": "¥", "euro": "€", "pound": "£",
    "deg": "°", "plusmn": "±", "laquo": "«", "raquo": "»", "bull": "•",
    "sect": "§", "para": "¶", "micro": "µ", "sup2": "²", "sup3": "³",
    "frac12": "½", "frac14": "¼", "frac34": "¾", "ensp": " ", "emsp": " "
]

/// 把商品文字详情 HTML 转为纯文本（对齐安卓 Html.fromHtml(FROM_HTML_MODE_LEGACY).toString().trim()）：
/// 解码 HTML 实体、块级标签与 <br> 转成换行、保留原有换行并清理空白。
func htmlToPlainText(_ html: String) -> String {
    var output = ""
    var idx = html.startIndex
    let end = html.endIndex

    func appendBlockBreak() {
        while let last = output.last, last == " " || last == "\t" {
            output.removeLast()
        }
        if !output.isEmpty, output.last != "\n" {
            output.append("\n")
        }
    }

    while idx < end {
        let ch = html[idx]
        if ch == "<" {
            if html[idx...].hasPrefix("<!--") {
                let contentStart = html.index(idx, offsetBy: 4)
                if let close = html.range(of: "-->", range: contentStart..<end) {
                    idx = close.upperBound
                } else {
                    idx = end
                }
                continue
            }
            var scan = html.index(after: idx)
            var quote: Character?
            var tagEnd: String.Index?
            while scan < end {
                let c = html[scan]
                if let q = quote {
                    if c == q { quote = nil }
                } else if c == "\"" || c == "'" {
                    quote = c
                } else if c == ">" {
                    tagEnd = scan
                    break
                }
                scan = html.index(after: scan)
            }
            guard let closeIdx = tagEnd else {
                output.append("<")
                idx = html.index(after: idx)
                continue
            }
            let inner = html[html.index(after: idx)..<closeIdx]
            let afterOpen = inner.drop(while: { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" })
            if afterOpen.first == "!" || afterOpen.first == "?" {
                idx = html.index(after: closeIdx)
                continue
            }
            var isClosing = false
            var body = afterOpen
            if body.first == "/" {
                isClosing = true
                body = body.dropFirst().drop(while: { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" })
            }
            guard let first = body.first, isAsciiLetter(first) else {
                // 不是合法标签（如正文里的 "1 < 2 > 0"），原样保留
                output.append(contentsOf: html[idx...closeIdx])
                idx = html.index(after: closeIdx)
                continue
            }
            let name = String(body.prefix(while: { isAsciiTagNameChar($0) })).lowercased()
            if name == "script" || name == "style" {
                if !isClosing {
                    let searchStart = html.index(after: closeIdx)
                    if let closeRange = html.range(of: "</\(name)", options: .caseInsensitive, range: searchStart..<end),
                       let gt = html[closeRange.upperBound...].firstIndex(of: ">") {
                        idx = html.index(after: gt)
                        continue
                    }
                    idx = end
                    continue
                }
                idx = html.index(after: closeIdx)
                continue
            }
            if name == "br" {
                output.append("\n")
            } else if blockHtmlTags.contains(name) {
                appendBlockBreak()
            }
            idx = html.index(after: closeIdx)
            continue
        }
        if ch == "&" {
            var scan = html.index(after: idx)
            var semi: String.Index?
            var steps = 0
            while scan < end, steps < 12 {
                let c = html[scan]
                if c == ";" { semi = scan; break }
                if c == " " || c == "\n" || c == "\r" || c == "\t" || c == "<" || c == "&" { break }
                scan = html.index(after: scan)
                steps += 1
            }
            if let semi {
                let entity = String(html[html.index(after: idx)..<semi])
                if let decoded = decodeHtmlEntity(entity) {
                    output += decoded
                    idx = html.index(after: semi)
                    continue
                }
            }
            output.append("&")
            idx = html.index(after: idx)
            continue
        }
        output.append(ch)
        idx = html.index(after: idx)
    }

    var text = output
        .replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
        .components(separatedBy: "\n")
        .map { cleanHtmlLine($0) }
        .joined(separator: "\n")
    while text.contains("\n\n\n") {
        text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n")
    }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func cleanHtmlLine(_ line: String) -> String {
    var result = ""
    var pendingSpace = false
    for ch in line {
        if ch == " " || ch == "\t" || ch == "\u{00A0}" {
            if !result.isEmpty { pendingSpace = true }
        } else {
            if pendingSpace {
                result.append(" ")
                pendingSpace = false
            }
            result.append(ch)
        }
    }
    return result
}

private func decodeHtmlEntity(_ entity: String) -> String? {
    guard !entity.isEmpty else { return nil }
    if entity.hasPrefix("#") {
        var digits = String(entity.dropFirst())
        var radix = 10
        if digits.hasPrefix("x") || digits.hasPrefix("X") {
            digits = String(digits.dropFirst())
            radix = 16
        }
        guard let value = UInt32(digits, radix: radix), let scalar = Unicode.Scalar(value) else { return nil }
        return String(scalar)
    }
    return htmlNamedEntities[entity.lowercased()]
}

private func isAsciiLetter(_ ch: Character) -> Bool {
    guard let scalar = String(ch).unicodeScalars.first else { return false }
    let v = scalar.value
    return (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
}

private func isAsciiTagNameChar(_ ch: Character) -> Bool {
    guard let scalar = String(ch).unicodeScalars.first else { return false }
    let v = scalar.value
    return (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || (v >= 48 && v <= 57)
}

enum OrderAPI {
    static func page(pageNo: Int, status: Int? = nil) async throws -> PageResult<OrderListItem> {
        var query = ["pageNo": "\(pageNo)", "pageSize": "10"]
        if let status { query["status"] = "\(status)" }
        return try await APIClient.shared.get("app-api/trade/order/page", query: query)
    }

    /// 订单分页（自定义页大小；组局选券已购券候选列表用，对齐安卓 orderPage）
    static func orderPage(pageNo: Int = 1, pageSize: Int = 20, status: Int? = nil) async throws -> PageResult<OrderListItem> {
        var query = ["pageNo": "\(pageNo)", "pageSize": "\(pageSize)"]
        if let status { query["status"] = "\(status)" }
        return try await APIClient.shared.get("app-api/trade/order/page", query: query)
    }

    /// 各状态订单数（对齐安卓 orderCount：unpaidCount 待付款 / undeliveredCount 待发货 /
    /// deliveredCount 待收货；「我的」页待付款角标用）
    static func counts() async throws -> [String: Int64] {
        try await APIClient.shared.get("app-api/trade/order/get-count")
    }

    /// 自提门店详情（自提订单核销码卡展示门店信息，对齐安卓 pickUpStoreGet）
    static func pickUpStore(id: Int64) async throws -> PickUpStore {
        try await APIClient.shared.get("app-api/trade/delivery/pick-up-store/get", query: ["id": "\(id)"])
    }

    static func detail(id: Int64) async throws -> OrderDetail {
        try await APIClient.shared.get("app-api/trade/order/get-detail", query: ["id": "\(id)"])
    }

    static func receive(id: Int64) async throws -> Bool {
        try await APIClient.shared.put("app-api/trade/order/receive", query: ["id": "\(id)"])
    }

    static func cancel(id: Int64) async throws -> Bool {
        try await APIClient.shared.delete("app-api/trade/order/cancel", query: ["id": "\(id)"])
    }

    static func expressTracks(id: Int64) async throws -> [ExpressTrack] {
        try await APIClient.shared.get("app-api/trade/order/get-express-track-list", query: ["id": "\(id)"])
    }
}

// MARK: - 订单列表

struct OrderListView: View {

    @StateObject private var vm = OrderListViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var detailId: Int64?

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Noir.goldLight)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.05))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
                    }
                    Spacer()
                    Text("我的订单")
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .tracking(4)
                        .foregroundStyle(Noir.goldText)
                    Spacer()
                    Color.clear.frame(width: 36, height: 36)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

                if vm.isLoading && vm.orders.isEmpty {
                    Spacer()
                    ProgressView().tint(Noir.crimson)
                    Spacer()
                } else if vm.orders.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "bag")
                            .font(.system(size: 44))
                            .foregroundStyle(.white.opacity(0.15))
                        Text("暂无订单")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.35))
                    }
                    Spacer()
                } else {
                    List {
                        ForEach(vm.orders) { order in
                            OrderRow(order: order) { detailId = order.id }
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        }
                        if !vm.isEnd {
                            Color.clear
                                .frame(height: 1)
                                .listRowBackground(Color.clear)
                                .onAppear { vm.loadMore() }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .refreshable { vm.load() }
                }
            }
        }
        .onAppear { vm.load() }
        .onReceive(NotificationCenter.default.publisher(for: .jjtOrderChanged)) { _ in vm.load() }
        .fullScreenCover(isPresented: Binding(
            get: { detailId != nil },
            set: { if !$0 { detailId = nil } }
        ), onDismiss: {
            vm.load()
        }) {
            if let id = detailId {
                OrderDetailView(orderId: id)
            }
        }
        .jjtPageGestures()
    }
}

private struct OrderRow: View {
    let order: OrderListItem
    let onTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if order.wishId != nil {
                    WishOrderTag()
                }
                Text(order.createTime ?? "")
                    .font(.system(size: 11))
                    .foregroundStyle(Noir.textFaint)
                Spacer()
                Text(orderStatusText(order.status))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(order.status == 0 ? Noir.crimsonHot : Noir.gold)
            }
            ForEach(order.items ?? []) { item in
                HStack(spacing: 10) {
                    AsyncImage(url: webImageURL(item.picUrl.flatMap { $0.isEmpty ? nil : $0 })) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Noir.noir3
                        }
                    }
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.spuName ?? "")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Noir.ivory)
                            .lineLimit(1)
                        if let props = item.properties, !props.isEmpty {
                            Text(props.compactMap(\.valueName).joined(separator: " / "))
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.4))
                        }
                    }
                    Spacer()
                    Text("×\(item.count ?? 1)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            HStack {
                Spacer()
                Text("共\(order.productCount ?? 0)件 实付 ")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                Text("¥\(fenToYuan(order.payPrice))")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Noir.crimsonHot)
            }
        }
        .padding(14)
        .background(Color(red: 0x14/255, green: 0x14/255, blue: 0x19/255))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.05), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

@MainActor
final class OrderListViewModel: ObservableObject {
    @Published var orders: [OrderListItem] = []
    @Published var isLoading = false
    @Published var isEnd = false
    private var pageNo = 1

    func load() {
        pageNo = 1
        isLoading = true
        Task {
            defer { isLoading = false }
            if let resp = try? await OrderAPI.page(pageNo: 1) {
                orders = resp.list ?? []
                isEnd = (resp.list?.count ?? 0) < 10
            }
        }
    }

    func loadMore() {
        guard !isLoading, !isEnd else { return }
        let next = pageNo + 1
        Task {
            guard let resp = try? await OrderAPI.page(pageNo: next) else { return }
            let list = resp.list ?? []
            let existing = Set(orders.map(\.id))
            orders += list.filter { !existing.contains($0.id) }
            pageNo = next
            isEnd = list.count < 10
        }
    }
}

// MARK: - 订单详情

struct OrderDetailView: View {

    let orderId: Int64

    @StateObject private var vm = OrderDetailViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var payOrder: (id: Int64, price: Int)?
    @State private var toast: String?

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Noir.goldLight)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.05))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
                    }
                    Spacer()
                    Text("订单详情")
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .tracking(4)
                        .foregroundStyle(Noir.goldText)
                    Spacer()
                    Color.clear.frame(width: 36, height: 36)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

                if let o = vm.order {
                    let productDetails: [(item: OrderItemInfo, text: String)] = (o.items ?? []).compactMap { item -> (item: OrderItemInfo, text: String)? in
                        guard let desc = item.description, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                        let text = htmlToPlainText(desc)
                        guard !text.isEmpty else { return nil }
                        return (item: item, text: text)
                    }
                    ScrollView {
                        VStack(spacing: 14) {
                            // 状态
                            HStack(spacing: 8) {
                                Text(orderStatusText(o.status))
                                    .font(.system(size: 18, weight: .bold, design: .serif))
                                    .foregroundStyle(Noir.goldText)
                                if o.wishId != nil {
                                    WishOrderTag()
                                }
                                Spacer()
                            }

                            // 收货信息（快递单；自提单显示下方核销码卡，对齐安卓 deliveryType==1 条件）
                            if o.deliveryType == 1, o.receiverName != nil {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 8) {
                                        Text(o.receiverName ?? "")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(Noir.ivory)
                                        Text(o.receiverMobile ?? "")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.white.opacity(0.45))
                                    }
                                    Text("\(o.receiverAreaName ?? "") \(o.receiverDetailAddress ?? "")")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .cardStyle()
                            }

                            // 自提核销码（到店出示；deliveryType==2 且服务端已发码；B 无码不渲染空块）
                            if shouldShowPickUpVerifyCode(deliveryType: o.deliveryType, pickUpVerifyCode: o.pickUpVerifyCode),
                               let code = o.pickUpVerifyCode, !code.isEmpty {
                                PickUpVerifyCodeCard(code: code, store: vm.pickUpStore, verifyDeadline: o.verifyDeadline)
                            }

                            // 商品
                            VStack(spacing: 12) {
                                ForEach(o.items ?? []) { item in
                                    HStack(spacing: 10) {
                                        AsyncImage(url: webImageURL(item.picUrl.flatMap { $0.isEmpty ? nil : $0 })) { phase in
                                            if let image = phase.image {
                                                image.resizable().scaledToFill()
                                            } else {
                                                Noir.noir3
                                            }
                                        }
                                        .frame(width: 48, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.spuName ?? "")
                                                .font(.system(size: 12.5))
                                                .foregroundStyle(Noir.ivory)
                                                .lineLimit(1)
                                            if let props = item.properties, !props.isEmpty {
                                                Text(props.compactMap(\.valueName).joined(separator: " / "))
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(.white.opacity(0.4))
                                            }
                                            if let intro = item.introduction, !intro.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                                Text("简介：\(intro)")
                                                    .font(.system(size: 11.5))
                                                    .lineSpacing(2)
                                                    .foregroundStyle(.white.opacity(0.55))
                                            }
                                        }
                                        Spacer()
                                        VStack(alignment: .trailing, spacing: 2) {
                                            Text("¥\(fenToYuan(item.price))")
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(Noir.ivory)
                                            Text("×\(item.count ?? 1)")
                                                .font(.system(size: 11))
                                                .foregroundStyle(.white.opacity(0.5))
                                        }
                                    }
                                }
                            }
                            .cardStyle()

                            // 商品详情（文字，空则不显示；多商品时带商品名小标题）
                            if !productDetails.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("商品详情")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Noir.ivory)
                                    ForEach(productDetails.indices, id: \.self) { idx in
                                        let detail = productDetails[idx]
                                        VStack(alignment: .leading, spacing: 4) {
                                            if productDetails.count > 1 {
                                                Text(detail.item.spuName ?? "商品")
                                                    .font(.system(size: 12, weight: .medium))
                                                    .foregroundStyle(Noir.ivory)
                                            }
                                            Text(detail.text)
                                                .font(.system(size: 12.5))
                                                .lineSpacing(4)
                                                .foregroundStyle(.white.opacity(0.72))
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .cardStyle()
                            }

                            // 物流
                            if let no = o.logisticsNo, !no.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Image(systemName: "shippingbox")
                                            .foregroundStyle(Noir.gold)
                                        Text("\(o.logisticsName ?? "快递") \(no)")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(Noir.ivory)
                                    }
                                    ForEach(vm.tracks.prefix(3)) { t in
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(t.content ?? "")
                                                .font(.system(size: 11))
                                                .foregroundStyle(.white.opacity(0.6))
                                            Text(t.time ?? "")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Noir.textFaint)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .cardStyle()
                            }

                            // 金额
                            VStack(spacing: 8) {
                                line("商品金额", fen: o.totalPrice)
                                line("运费", fen: o.deliveryPrice)
                                if (o.discountPrice ?? 0) > 0 { line("优惠", fen: -(o.discountPrice ?? 0)) }
                                if o.wishId != nil, (o.rabbitCoinPrice ?? 0) > 0 {
                                    HStack {
                                        Text("兔币抵扣")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.white.opacity(0.5))
                                        Spacer()
                                        Text("-¥\(fenToYuan(o.rabbitCoinPrice))（\(o.useRabbitCoin ?? 0) 兔币）")
                                            .font(.system(size: 12))
                                            .foregroundStyle(Noir.ivory)
                                    }
                                }
                                HStack {
                                    Spacer()
                                    Text("实付 ")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.6))
                                    Text("¥\(fenToYuan(o.payPrice))")
                                        .font(.system(size: 17, weight: .bold))
                                        .foregroundStyle(Noir.crimsonHot)
                                }
                            }
                            .cardStyle()

                            // 订单信息
                            VStack(alignment: .leading, spacing: 6) {
                                info("订单编号", o.no ?? "-")
                                info("创建时间", o.createTime ?? "-")
                                if let payTime = o.payTime { info("支付时间", payTime) }
                                if let remark = o.userRemark, !remark.isEmpty { info("备注", remark) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .cardStyle()
                        }
                        .padding(16)
                    }

                    // 底部操作：普通订单保持原状态机；心愿订单按角色限制（B 只读，A 仅待收货可确认收货）
                    let detailActions = orderDetailActions(
                        status: o.status,
                        wishId: o.wishId,
                        beneficiaryUserId: o.beneficiaryUserId,
                        currentUserId: TokenManager.shared.userId
                    )
                    if !detailActions.isEmpty {
                        HStack(spacing: 12) {
                            ForEach(detailActions, id: \.self) { action in
                                detailActionButton(action, order: o)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color(red: 0x0C/255, green: 0x0C/255, blue: 0x10/255).opacity(0.95))
                    }
                } else {
                    Spacer()
                    ProgressView().tint(Noir.crimson)
                    Spacer()
                }
            }

            if let toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.ivory)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Noir.noir3.opacity(0.95))
                        .clipShape(Capsule())
                        .padding(.bottom, 100)
                }
            }
        }
        .onAppear { vm.load(id: orderId) }
        .onChange(of: vm.message) { _, msg in
            if let msg { showToast(msg); vm.message = nil }
        }
        .fullScreenCover(isPresented: Binding(
            get: { payOrder != nil },
            set: { if !$0 { payOrder = nil } }
        )) {
            if let p = payOrder, let o = vm.order {
                PayView(payOrderId: p.id, priceFen: p.price,
                        totalFen: o.totalPrice,
                        rabbitCoinFen: o.rabbitCoinPrice,
                        radishCoinFen: o.radishCoinPrice) {
                    payOrder = nil
                    NotificationCenter.default.post(name: .jjtOrderChanged, object: nil)
                    vm.load(id: orderId)
                }
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            await MainActor.run { withAnimation { toast = nil } }
        }
    }

    @ViewBuilder
    private func detailActionButton(_ action: OrderDetailAction, order o: OrderDetail) -> some View {
        switch action {
        case .cancel:
            Button { vm.cancel(id: o.id) } label: {
                Text("取消订单")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .overlay(Capsule().stroke(Color.white.opacity(0.2), lineWidth: 1))
            }
        case .pay:
            if let payId = o.payOrderId {
                Button { payOrder = (payId, o.payPrice ?? 0) } label: {
                    Text("去支付")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(LinearGradient(colors: [Color(red: 0xD9/255, green: 0x04/255, blue: 0x29/255), Noir.crimsonDeep, Noir.wine], startPoint: .leading, endPoint: .trailing)))
                }
            }
        case .receive:
            Button { vm.receive(id: o.id) } label: {
                Text("确认收货")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(LinearGradient(colors: [Color(red: 0xD9/255, green: 0x04/255, blue: 0x29/255), Noir.crimsonDeep, Noir.wine], startPoint: .leading, endPoint: .trailing)))
            }
        }
    }

    private func line(_ label: String, fen: Int?) -> some View {
        HStack {
            Text(label).font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            Spacer()
            Text("¥\(fenToYuan(fen))").font(.system(size: 12)).foregroundStyle(Noir.ivory)
        }
    }

    private func info(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).font(.system(size: 11)).foregroundStyle(Noir.textFaint)
            Spacer()
            Text(value).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
        }
    }
}

private extension View {
    func cardStyle() -> some View {
        padding(14)
            .background(Color(red: 0x14/255, green: 0x14/255, blue: 0x19/255))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.05), lineWidth: 1))
    }
}

// MARK: - 自提核销码（对齐安卓 PickUpVerifyCodeSection：门店信息 + 大字号数字 + 二维码）

private struct PickUpVerifyCodeCard: View {

    let code: String
    let store: PickUpStore?
    let verifyDeadline: Int64?

    /// 核销码数字按 4 位分组展示：40964096 → 4096 4096
    private var formattedCode: String {
        var groups: [String] = []
        var idx = code.startIndex
        while idx < code.endIndex {
            let end = code.index(idx, offsetBy: 4, limitedBy: code.endIndex) ?? code.endIndex
            groups.append(String(code[idx..<end]))
            idx = end
        }
        return groups.joined(separator: " ")
    }

    /// CoreImage 生成二维码（对齐安卓 ZXing；失败返回 nil 显示占位文案）
    private var qr: Image? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(code.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let side = output.extent.width
        guard side > 0 else { return nil }
        let scale = 480 / side
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return Image(decorative: cg, scale: 1, orientation: .up)
    }

    var body: some View {
        VStack(spacing: 10) {
            Text("自提核销码")
                .font(.system(size: 11))
                .tracking(3)
                .foregroundStyle(Noir.goldLight.opacity(0.7))
            Text(formattedCode)
                .font(.system(size: 32, weight: .bold, design: .serif))
                .tracking(3)
                .foregroundStyle(Noir.goldText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let qr {
                qr.resizable().interpolation(.none).scaledToFit()
                    .frame(width: 160, height: 160)
                    .padding(10)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Text("二维码生成失败")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.4))
                    .frame(width: 160, height: 160)
            }
            VStack(spacing: 4) {
                Text("到店出示此码核销")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.4))
                if let verifyDeadline {
                    Text("有效期：\(formatDeadlineDate(verifyDeadline))之前使用有效")
                        .font(.system(size: 12))
                        .lineSpacing(3)
                        .foregroundStyle(Noir.goldLight)
                }
            }

            if let store {
                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1).padding(.vertical, 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text("核销门店")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                    Text(store.name ?? "门店")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Noir.ivory)
                    let address = [store.areaName, store.detailAddress]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
                    if !address.isEmpty {
                        Text(address)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    if let phone = store.phone, !phone.isEmpty {
                        Text("电话：\(phone)")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    if let open = store.openingTime, !open.isEmpty,
                       let close = store.closingTime, !close.isEmpty {
                        // 结束早于开始 = 跨天营业（如 18:00 - 次日04:00）
                        Text("营业时间：\(open) - \(close < open ? "次日 " : "")\(close)")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(Color(red: 0x14/255, green: 0x14/255, blue: 0x19/255))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Noir.gold.opacity(0.3), lineWidth: 1))
    }
}

/// 核销截止日期文案：yyyy年M月d日（本地时区；每次新建 formatter，保证线程/主线程安全）
func formatDeadlineDate(_ timeMs: Int64) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = TimeZone.current
    formatter.dateFormat = "yyyy年M月d日"
    return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timeMs) / 1000))
}

@MainActor
final class OrderDetailViewModel: ObservableObject {
    @Published var order: OrderDetail?
    @Published var tracks: [ExpressTrack] = []
    @Published var pickUpStore: PickUpStore?
    @Published var message: String?

    func load(id: Int64) {
        Task {
            order = try? await OrderAPI.detail(id: id)
            if let o = order {
                // 自提单：拉核销门店信息（对齐安卓 OrderDetailViewModel）
                if o.deliveryType == 2, let sid = o.pickUpStoreId {
                    pickUpStore = try? await OrderAPI.pickUpStore(id: sid)
                }
                if o.logisticsNo != nil {
                    tracks = (try? await OrderAPI.expressTracks(id: id)) ?? []
                }
            }
        }
    }

    func cancel(id: Int64) {
        Task {
            do {
                _ = try await OrderAPI.cancel(id: id)
                message = "订单已取消"
                load(id: id)
            } catch {
                message = error.localizedDescription
            }
        }
    }

    func receive(id: Int64) {
        Task {
            do {
                _ = try await OrderAPI.receive(id: id)
                message = "已确认收货"
                load(id: id)
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
