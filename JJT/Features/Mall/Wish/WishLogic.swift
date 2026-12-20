import Foundation

// MARK: - 视图 / 动作 / 表单状态（对齐安卓 WishLogic.kt）

/// 心愿墙视图：公开墙 / 我的心愿（字符串 key 兼容 all/mine）
enum WishViewMode: String, CaseIterable, Equatable {
    case all
    case mine

    init(key: String?) {
        self = key == WishViewMode.mine.rawValue ? .mine : .all
    }

    static func fromKey(_ key: String?) -> WishViewMode {
        WishViewMode(key: key)
    }
}

/// 详情层主按钮状态
enum WishPrimaryAction: Equatable {
    case share
    case help
    case completed
    case unavailable
}

/// 确认弹窗动作：取消 / 删除
enum WishConfirmAction: Equatable {
    case cancel
    case delete
}

struct WishConfirmState {
    var action: WishConfirmAction?
    var wishId: Int64?
    var wishName: String?

    init(action: WishConfirmAction? = nil, wishId: Int64? = nil, wishName: String? = nil) {
        self.action = action
        self.wishId = wishId
        self.wishName = wishName
    }
}

/// 心愿回应支付确认层状态（纯逻辑，对齐安卓 WishPaymentState）。
/// 所需兔币以服务端 `WishInfo.requiredRabbitCoin` 为准，余额来自 `WalletAPI.getWallet("rabbit_coin")`。
struct WishPaymentState {
    var wishId: Int64?
    var productName: String?
    var picUrl: String?
    var requiredCoins: Int64 = 0
    var balanceCoins: Int64?
    var loading = false
    var submitting = false
    var error: String?

    var visible: Bool { wishId != nil }

    /// 当前余额不足时的差额（余额足够或未加载时为 0）
    var shortfall: Int64 {
        guard let balanceCoins else { return 0 }
        return max(requiredCoins - balanceCoins, 0)
    }

    var insufficient: Bool {
        guard let balanceCoins else { return false }
        return balanceCoins < requiredCoins
    }

    /// 仅在详情+余额均加载成功时展示金额行，余额获取失败不展示错误金额
    var showAmounts: Bool {
        !loading && error == nil && balanceCoins != nil
    }

    var requiredText: String {
        "\(WishLogic.formatCoinNumber(requiredCoins)) 兔币"
    }

    var balanceText: String {
        "\(WishLogic.formatCoinNumber(balanceCoins ?? 0)) 兔币"
    }

    var shortfallText: String? {
        insufficient ? "还差 \(WishLogic.formatCoinNumber(shortfall)) 兔币" : nil
    }

    var confirmLabel: String {
        if insufficient {
            return "兔币不足，去充值"
        }
        return "确认支付 \(WishLogic.formatCoinNumber(requiredCoins)) 兔币"
    }

    /// 允许提交确认支付（防重复/防并发 guard）
    var canConfirm: Bool {
        visible && !loading && !submitting && error == nil && balanceCoins != nil && !insufficient
    }

    /// 允许去充值补差：已加载、余额已取到、无错误且确实不足
    var canPrepareRecharge: Bool {
        visible && !loading && !submitting && error == nil && balanceCoins != nil && insufficient && shortfall > 0
    }
}

/// 发起 / 编辑表单的准订单状态（纯逻辑，便于审查）
struct WishFormState {
    var spuId: Int64?
    var spuName: String = ""
    var spuPicUrl: String?
    var spuPriceFen: Int = 0
    var productType: Int?
    var deliveryTypes: [Int] = []
    var pickUpStoreIds: [Int64] = []
    var skus: [SpuDetailSku] = []
    var selectedSkuId: Int64?
    var selectedDeliveryType: Int?
    var address: AddressInfo?
    var addressLoading = false
    var addressLoaded = false
    var addressError: String?
    var pickUpStores: [PickUpStore] = []
    var pickUpStoresLoading = false
    var pickUpStoresLoaded = false
    var pickUpStoresError: String?
    var selectedPickUpStoreId: Int64?
    var note: String = ""
}

/// 编辑模式从原心愿回填的字段（保留原 ID；状态仅 open 允许进入编辑）
struct WishEditPrefill {
    let wishId: Int64
    let spuId: Int64?
    let skuId: Int64?
    let deliveryType: Int?
    let pickUpStoreId: Int64?
    let note: String
}

/// 心软的神纯逻辑（无 UI/网络依赖，字段与安卓 `WishLogic.kt` 逐一对应）
enum WishLogic {

    // MARK: - 文案 / 格式化

    /// 卡面状态标签：open=心愿好物，completed=心愿已完成
    static func statusTag(status: Int?) -> String {
        status == WishConst.statusCompleted ? "心愿已完成" : "心愿好物"
    }

    /// 我的心愿行状态文案：open=等待回应，completed=已完成
    static func myStatusText(status: Int?) -> String {
        status == WishConst.statusCompleted ? "已完成" : "等待回应"
    }

    /// 仅 open + completed 展示（防御性过滤 cancelled 等异常状态）
    static func isVisibleWish(_ wish: WishInfo) -> Bool {
        wish.status == WishConst.statusOpen || wish.status == WishConst.statusCompleted
    }

    /// 过滤并保持创建时间倒序（服务端已倒序，客户端兜底排序）
    static func visibleWishes(_ list: [WishInfo]) -> [WishInfo] {
        list.filter { isVisibleWish($0) }
            .sorted { lhs, rhs in
                let lTime = createTimeMillis(lhs.createTime)
                let rTime = createTimeMillis(rhs.createTime)
                if lTime != rTime { return lTime > rTime }
                return lhs.id > rhs.id
            }
    }

    /// 公开墙防御性过滤：仅 open/completed 且移除失效商品
    static func visibleWallWishes(_ list: [WishInfo]) -> [WishInfo] {
        visibleWishes(list).filter { $0.productAvailable != false }
    }

    private static func createTimeMillis(_ raw: String?) -> Int64 {
        guard let raw else { return 0 }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return 0 }
        if let millis = Int64(trimmed) { return millis }
        let patterns = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm:ss"]
        for pattern in patterns {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone.current
            formatter.dateFormat = pattern
            formatter.isLenient = false
            if let date = formatter.date(from: trimmed) {
                return Int64(date.timeIntervalSince1970 * 1000)
            }
        }
        return 0
    }

    static func formatWishPrice(_ priceFen: Int?) -> String {
        "¥\(fenToYuan(priceFen))"
    }

    /// 所需兔币：固定 1 元 = 10 兔币，分 → ceil(priceFen / 10)
    static func requiredRabbitCoin(priceFen: Int?) -> Int {
        let p = priceFen ?? 0
        if p <= 0 { return 0 }
        return (p + 9) / 10
    }

    /// 准订单所需兔币：以服务端 requiredRabbitCoin 为准，缺失时才按 priceFen 兜底计算展示
    static func requiredCoins(for wish: WishInfo) -> Int {
        wish.requiredRabbitCoin ?? requiredRabbitCoin(priceFen: wish.priceFen)
    }

    /// 兔币整数千分位展示：0 → "0"，680 → "680"，1280 → "1,280"
    static func formatCoinNumber(_ value: Int64) -> String {
        let negative = value < 0
        let digits = String(value.magnitude)
        var result = ""
        for (index, ch) in digits.enumerated() {
            if index > 0, (digits.count - index) % 3 == 0 {
                result.append(",")
            }
            result.append(ch)
        }
        return negative ? "-\(result)" : result
    }

    /// 发起人城市降级：ownerCity 空时仅展示「愿望发起人」
    static func formatOwnerMeta(city: String?) -> String {
        let c = (city ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return c.isEmpty ? "愿望发起人" : "\(c) · 愿望发起人"
    }

    static func ownerDisplayName(_ nickname: String?) -> String {
        let name = (nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "心愿发起人" : name
    }

    static func quotedNote(_ note: String?) -> String {
        "“\(note ?? "")”"
    }

    // MARK: - 批次 / 圆点

    /// 总批次数（每批 pageSize 张，最少 1）
    static func batchCount(total: Int64, pageSize: Int = WishConst.pageSize) -> Int {
        if total <= 0 || pageSize <= 0 { return 1 }
        let pages = (total + Int64(pageSize) - 1) / Int64(pageSize)
        return max(Int(pages), 1)
    }

    /// 下一批：批次循环（0 → 1 → ... → pageCount-1 → 0）
    static func nextBatch(current: Int, pageCount: Int) -> Int {
        if pageCount <= 1 { return 0 }
        let safe = max(current, 0) % pageCount
        return (safe + 1) % pageCount
    }

    /// 批次下标收敛到合法范围
    static func clampBatch(_ batch: Int, pageCount: Int) -> Int {
        let upper = max(pageCount, 1) - 1
        return min(max(batch, 0), upper)
    }

    /// 换一批后的轮播状态：回到第 0 张
    static func currentIndexAfterBatch() -> Int {
        0
    }

    /// 圆点选中态（当前页唯一选中）
    static func dotStates(count: Int, currentIndex: Int) -> [Bool] {
        guard count > 0 else { return [] }
        let safe = min(max(currentIndex, 0), count - 1)
        return (0..<count).map { $0 == safe }
    }

    // MARK: - 履约 / 规格

    /// 商品可用履约方式：
    /// - 仅保留 1 快递 / 2 自提 且商品支持的；
    /// - 虚拟商品（productType=1）强制只保留自提；
    /// - 商品未配置可用履约方式时返回空，页面阻断提交。
    static func availableDeliveryTypes(_ deliveryTypes: [Int]?, productType: Int?) -> [Int] {
        let raw = (deliveryTypes ?? []).filter {
            ($0 == WishConst.deliveryExpress || $0 == WishConst.deliveryPickUp)
        }
        var unique: [Int] = []
        for value in raw where !unique.contains(value) {
            unique.append(value)
        }
        if productType == WishConst.productTypeVirtual {
            return unique.filter { $0 == WishConst.deliveryPickUp }
        }
        return unique
    }

    static func autoDeliveryType(_ deliveryTypes: [Int]?, productType: Int?) -> Int? {
        let allowed = availableDeliveryTypes(deliveryTypes, productType: productType)
        return allowed.count == 1 ? allowed[0] : nil
    }

    static func deliveryTypeLabel(_ type: Int?) -> String {
        type == WishConst.deliveryPickUp ? "自提" : "快递"
    }

    /// 单 SKU 自动选中；多 SKU 必须由用户选择（返回 nil）
    static func autoSkuId(_ skus: [SpuDetailSku]) -> Int64? {
        skus.count == 1 ? skus[0].id : nil
    }

    /// 有库存（stock 为 nil 表示未知，按可选处理；明确 <=0 视为售罄）
    static func skuSelectable(_ sku: SpuDetailSku?) -> Bool {
        guard let sku else { return false }
        guard let stock = sku.stock else { return true }
        return stock > 0
    }

    static func selectedSku(in form: WishFormState) -> SpuDetailSku? {
        guard let selectedId = form.selectedSkuId else { return nil }
        return form.skus.first { $0.id == selectedId }
    }

    /// 展示/校验用价格：已选 SKU 价格优先，否则商品起价
    static func formPriceFen(_ form: WishFormState) -> Int {
        selectedSku(in: form)?.price ?? form.spuPriceFen
    }

    static func previewPicUrl(_ form: WishFormState) -> String? {
        if let skuPic = selectedSku(in: form)?.picUrl,
           !skuPic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return skuPic
        }
        return form.spuPicUrl
    }

    /// SKU properties 拼成可读规格文案，如「尺码: M / 颜色: 红」
    static func formatSkuSpec(_ sku: SpuDetailSku?) -> String {
        var parts: [String] = []
        for prop in sku?.properties ?? [] {
            let name = (prop.propertyName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let value = (prop.valueName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty && !value.isEmpty {
                parts.append("\(name): \(value)")
            } else if !value.isEmpty {
                parts.append(value)
            } else if !name.isEmpty {
                parts.append(name)
            }
        }
        return parts.isEmpty ? "默认规格" : parts.joined(separator: " / ")
    }

    // MARK: - 地址 / 门店

    static func pickDefaultAddress(_ list: [AddressInfo]) -> AddressInfo? {
        list.first(where: { $0.defaultStatus == true })
    }

    /// 默认收货地址是否完整（与后端快照校验一致：姓名/手机/地区/详细地址）
    static func isAddressComplete(_ address: AddressInfo?) -> Bool {
        guard let address else { return false }
        let name = (address.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let mobile = (address.mobile ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let detail = (address.detailAddress ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && !mobile.isEmpty && address.areaId != nil && !detail.isEmpty
    }

    static func fullAddressText(_ address: AddressInfo?) -> String {
        guard let address else { return "" }
        return [address.areaName, address.detailAddress]
            .compactMap { $0 }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined()
    }

    /// 按商品 pickUpStoreIds 过滤门店；商品未配置门店时返回空（不可选自提）
    static func filterPickUpStores(all: [PickUpStore], allowedIds: [Int64]) -> [PickUpStore] {
        if allowedIds.isEmpty { return [] }
        let allowed = Set(allowedIds)
        return all.filter { allowed.contains($0.id) }
    }

    /// 门店营业时间文案；跨天（结束早于开始）标「次日」
    static func pickupStoreHours(_ store: PickUpStore) -> String? {
        let open = (store.openingTime ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let close = (store.closingTime ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if open.isEmpty || close.isEmpty { return nil }
        let nextDay = close < open ? "次日" : ""
        return "营业 \(open)-\(nextDay)\(close)"
    }

    // MARK: - 商品切换 / 编辑回填

    /// 选中商品并拿到商品详情后应用表单：
    /// 清空已选 SKU / 履约方式 / 自提门店与门店缓存；单 SKU 自动选中；单一履约方式自动选中。
    /// 保留用户已填写的说明与已加载的默认地址。
    static func applyProductDetail(
        form: WishFormState,
        detail: SpuDetail,
        fallbackPriceFen: Int? = nil
    ) -> WishFormState {
        let skus = detail.skus ?? []
        let delivery = autoDeliveryType(detail.deliveryTypes, productType: detail.productType)
        var next = form
        next.spuId = detail.id
        next.spuName = detail.name ?? ""
        next.spuPicUrl = detail.picUrl
        next.spuPriceFen = detail.price ?? fallbackPriceFen ?? 0
        next.productType = detail.productType
        next.deliveryTypes = detail.deliveryTypes ?? []
        next.pickUpStoreIds = detail.pickUpStoreIds ?? []
        next.skus = skus
        next.selectedSkuId = autoSkuId(skus)
        next.selectedDeliveryType = delivery
        next.pickUpStores = []
        next.pickUpStoresLoading = false
        next.pickUpStoresLoaded = false
        next.pickUpStoresError = nil
        next.selectedPickUpStoreId = nil
        return next
    }

    static func editPrefillFrom(wish: WishInfo) -> WishEditPrefill {
        WishEditPrefill(
            wishId: wish.id,
            spuId: wish.spuId,
            skuId: wish.skuId,
            deliveryType: wish.deliveryType,
            pickUpStoreId: wish.pickUpStoreId,
            note: wish.note ?? ""
        )
    }

    /// 编辑模式：拉回商品详情后回填原 SKU / 履约方式 / 自提门店 / 说明。
    /// 原 SKU 不存在或履约方式不再受支持时回退到自动选择规则，交给用户重新选择。
    static func applyEditPrefillAfterDetail(
        form: WishFormState,
        detail: SpuDetail,
        prefill: WishEditPrefill
    ) -> WishFormState {
        var withNote = form
        withNote.note = prefill.note
        var base = applyProductDetail(form: withNote, detail: detail, fallbackPriceFen: nil)

        var skuId = base.selectedSkuId
        if let wantedSku = prefill.skuId, base.skus.contains(where: { $0.id == wantedSku }) {
            skuId = wantedSku
        }
        let allowed = availableDeliveryTypes(base.deliveryTypes, productType: base.productType)
        var delivery = base.selectedDeliveryType
        if let wantedDelivery = prefill.deliveryType, allowed.contains(wantedDelivery) {
            delivery = wantedDelivery
        }
        var storeId: Int64?
        if delivery == WishConst.deliveryPickUp {
            storeId = prefill.pickUpStoreId
        }
        base.note = prefill.note
        base.selectedSkuId = skuId
        base.selectedDeliveryType = delivery
        base.selectedPickUpStoreId = storeId
        return base
    }

    // MARK: - 表单校验

    /// 准订单表单是否有效（商品 + 具体 SKU + 履约方式 + 地址/门店 + 说明 trim 1-80）
    static func isFormValid(_ form: WishFormState) -> Bool {
        formInvalidReason(form) == nil
    }

    /// 表单无效原因（nil 表示有效）；用于提交兜底提示
    static func formInvalidReason(_ form: WishFormState) -> String? {
        if form.spuId == nil { return "请先选择心愿商品" }
        if form.skus.isEmpty { return "该商品暂无可选规格" }
        guard let sku = selectedSku(in: form) else { return "请选择商品规格" }
        if !skuSelectable(sku) { return "所选规格已售罄" }
        if (sku.price ?? 0) <= 0 { return "所选规格价格异常" }
        let note = form.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if note.isEmpty { return "请填写心愿说明" }
        if note.count > WishConst.noteMaxLength { return "心愿说明不能超过80字" }
        let allowed = availableDeliveryTypes(form.deliveryTypes, productType: form.productType)
        if allowed.isEmpty { return "该商品暂无可用的履约方式" }
        guard let delivery = form.selectedDeliveryType else { return "请选择履约方式" }
        if !allowed.contains(delivery) { return "该商品不支持所选履约方式" }
        switch delivery {
        case WishConst.deliveryExpress:
            guard let address = form.address else { return "暂无默认收货地址，请先完善默认地址" }
            if !isAddressComplete(address) { return "默认收货地址信息不完整，请先完善" }
            return nil
        case WishConst.deliveryPickUp:
            if form.pickUpStoreIds.isEmpty || form.pickUpStores.isEmpty {
                return "该商品暂无可用的自提门店"
            }
            guard let selectedStoreId = form.selectedPickUpStoreId else { return "请选择自提门店" }
            if !form.pickUpStoreIds.contains(selectedStoreId) {
                return "所选自提门店不在商品支持范围"
            }
            if !form.pickUpStores.contains(where: { $0.id == selectedStoreId }) {
                return "请选择自提门店"
            }
            return nil
        default:
            return "请选择履约方式"
        }
    }

    // MARK: - 编辑 / 详情权限

    static func isWishMine(_ wish: WishInfo, currentUserId: Int64) -> Bool {
        wish.ownerUserId == currentUserId
    }

    /// 仅本人 open 且商品仍可用可编辑（商品失效后服务端更新会失败，隐藏入口）
    static func canEditWish(_ wish: WishInfo, currentUserId: Int64) -> Bool {
        isWishMine(wish, currentUserId: currentUserId) &&
            wish.status == WishConst.statusOpen &&
            wish.productAvailable != false
    }

    /// 取消/删除不受商品失效影响：本人 open 失效心愿仍需可取消释放「一人一个 open」名额
    static func canCancelWish(_ wish: WishInfo, currentUserId: Int64) -> Bool {
        isWishMine(wish, currentUserId: currentUserId) && wish.status == WishConst.statusOpen
    }

    static func canDeleteWish(_ wish: WishInfo, currentUserId: Int64) -> Bool {
        isWishMine(wish, currentUserId: currentUserId)
    }

    /// 仅本人 open/completed 且商品可用心愿可分享；他人/失效心愿不可分享
    static func canShareWish(_ wish: WishInfo, currentUserId: Int64) -> Bool {
        isWishMine(wish, currentUserId: currentUserId) &&
            wish.id > 0 &&
            (wish.status == WishConst.statusOpen || wish.status == WishConst.statusCompleted) &&
            wish.productAvailable != false
    }

    static func canHelpWish(_ wish: WishInfo, currentUserId: Int64) -> Bool {
        !isWishMine(wish, currentUserId: currentUserId) &&
            wish.status == WishConst.statusOpen &&
            wish.productAvailable != false
    }

    /// 最新详情不可回应时的提示原因（支付层打开/恢复时使用）
    static func helpUnavailableReason(_ wish: WishInfo, currentUserId: Int64) -> String? {
        if canHelpWish(wish, currentUserId: currentUserId) { return nil }
        if wish.status == WishConst.statusCompleted { return "该心愿已完成" }
        if wish.status == WishConst.statusCancelled { return "该心愿已取消" }
        if isWishMine(wish, currentUserId: currentUserId) { return "不能回应自己的心愿" }
        if wish.productAvailable == false { return "商品已失效，暂时无法回应此心愿" }
        return nil
    }

    /// 完成接口成功但详情查询失败时的服务端确认兜底（不本地伪造完成）
    static func confirmedCompletedWish(previous: WishInfo, response: WishCompleteResp) -> WishInfo {
        previous.applyingServerConfirmedCompletion(response)
    }

    static func detailPrimaryAction(_ wish: WishInfo, currentUserId: Int64) -> WishPrimaryAction {
        if wish.status == WishConst.statusCompleted { return .completed }
        if wish.status != WishConst.statusOpen { return .unavailable }
        if wish.productAvailable == false { return .unavailable }
        if isWishMine(wish, currentUserId: currentUserId) { return .share }
        return .help
    }

    /// 商品失效提示文案：本人 open 引导取消后重新发起；他人/通用失效按无法回应提示
    static func productUnavailableTip(_ wish: WishInfo, currentUserId: Int64) -> String {
        if isWishMine(wish, currentUserId: currentUserId) && wish.status == WishConst.statusOpen {
            return "商品已失效，请取消后重新发起"
        }
        return "商品已失效，暂时无法回应此心愿"
    }

    /// 我的心愿行状态文案：失效 open 提示取消后重新发起，其余沿用等待回应/已完成
    static func myRowStatusText(_ wish: WishInfo) -> String {
        if wish.status == WishConst.statusOpen && wish.productAvailable == false {
            return "商品已失效，请取消后重新发起"
        }
        return myStatusText(status: wish.status)
    }

    /// 编辑路由进入校验：仅本人 open 且商品可用可编辑
    static func editEligibilityError(_ wish: WishInfo, currentUserId: Int64) -> String? {
        if !isWishMine(wish, currentUserId: currentUserId) { return "无权编辑该心愿" }
        if wish.status != WishConst.statusOpen { return "该心愿已不是待实现状态，无法编辑" }
        if wish.productAvailable == false { return "商品已失效，无法编辑该心愿" }
        return nil
    }

    // MARK: - 列表合并

    /// 合并分页列表并按 id 去重（保持原顺序）
    static func mergeWishes(existing: [WishInfo], incoming: [WishInfo]) -> [WishInfo] {
        if incoming.isEmpty { return existing }
        var seen = Set(existing.map(\.id))
        var merged = existing
        for item in incoming {
            if seen.insert(item.id).inserted {
                merged.append(item)
            }
        }
        return merged
    }

    static func mergeOptions(existing: [WishOptionItem], incoming: [WishOptionItem]) -> [WishOptionItem] {
        if incoming.isEmpty { return existing }
        var seen = Set(existing.map(\.id))
        var merged = existing
        for item in incoming {
            if seen.insert(item.id).inserted {
                merged.append(item)
            }
        }
        return merged
    }
}
