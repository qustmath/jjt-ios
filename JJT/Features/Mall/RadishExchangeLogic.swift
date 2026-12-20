import Foundation
import Combine

// MARK: - 常量 / 排序 / 履约方式（对齐安卓 RadishExchangeLogic.kt）

enum RadishExchangeConst {
    /// 萝贝兑换商品池标识
    static let radishPool = "radish"
    /// 本期只做列表展示：点击卡片轻提示文案（R2-Q10）
    static let unavailableMessage = "暂未开放兑换"
    static let pageSize = 20
    static let debounceNanoseconds: UInt64 = 300_000_000
    /// 履约方式对应后端 DeliveryTypeEnum：
    /// 1=EXPRESS 快递发货（页面展示「邮寄」），2=PICK_UP 用户自提（页面展示「自提」）。
    static let deliveryExpress = 1
    static let deliveryPickUp = 2
}

/// 萝贝兑换页排序项 → v2 接口 sortField / sortAsc 映射（综合不传排序参数）
enum RadishExchangeSort: String, CaseIterable, Identifiable, Equatable {
    case comprehensive
    case priceAsc
    case priceDesc
    case newest

    var id: String { rawValue }

    var label: String {
        switch self {
        case .comprehensive: return "综合"
        case .priceAsc: return "萝贝由低到高"
        case .priceDesc: return "萝贝由高到低"
        case .newest: return "上新"
        }
    }

    var sortField: String? {
        switch self {
        case .comprehensive: return nil
        case .priceAsc, .priceDesc: return "price"
        case .newest: return "createTime"
        }
    }

    var sortAsc: Bool? {
        switch self {
        case .comprehensive: return nil
        case .priceAsc: return true
        case .priceDesc, .newest: return false
        }
    }
}

/// 履约方式筛选：全部 / 自提 / 邮寄（自提→deliveryType=2，邮寄→deliveryType=1）
enum RadishFulfillmentFilter: String, CaseIterable, Identifiable, Equatable {
    case all
    case pickUp
    case express

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "全部"
        case .pickUp: return "自提"
        case .express: return "邮寄"
        }
    }

    var deliveryType: Int? {
        switch self {
        case .all: return nil
        case .pickUp: return RadishExchangeConst.deliveryPickUp
        case .express: return RadishExchangeConst.deliveryExpress
        }
    }
}

/// v2 分页接口请求参数（纯数据，便于单测核对映射）
struct RadishRequestParams: Equatable {
    let pool: String
    let keyword: String?
    let minPrice: Int?
    let maxPrice: Int?
    let deliveryType: Int?
    let radishLimited: Bool?
    let inStock: Bool?
    let sortField: String?
    let sortAsc: Bool?
}

/// 萝贝兑换列表查询条件：搜索词、排序、萝贝区间输入、履约方式、限量/有货开关
struct RadishExchangeQuery: Equatable {
    var keyword: String = ""
    var sort: RadishExchangeSort = .comprehensive
    var minPriceInput: String = ""
    var maxPriceInput: String = ""
    var fulfillment: RadishFulfillmentFilter = .all
    var limitedOnly: Bool = false
    var inStockOnly: Bool = false

    var hasFilters: Bool {
        !minPriceInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !maxPriceInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            fulfillment != .all || limitedOnly || inStockOnly
    }

    var hasActiveConditions: Bool {
        !keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasFilters
    }

    /// 1 萝贝 = 1 分：输入值原样作为 minPrice/maxPrice，不做乘除换算
    var minPrice: Int? { parseRadishPriceInput(minPriceInput) }
    var maxPrice: Int? { parseRadishPriceInput(maxPriceInput) }

    /// 重置只清萝贝区间、履约方式与开关，保留搜索词与排序
    func resetFilters() -> RadishExchangeQuery {
        var next = self
        next.minPriceInput = ""
        next.maxPriceInput = ""
        next.fulfillment = .all
        next.limitedOnly = false
        next.inStockOnly = false
        return next
    }

    /// 清空条件：同时清搜索词与全部筛选，排序保留
    func clearConditions() -> RadishExchangeQuery {
        var next = resetFilters()
        next.keyword = ""
        return next
    }

    func toRequestParams() -> RadishRequestParams {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        return RadishRequestParams(
            pool: RadishExchangeConst.radishPool,
            keyword: trimmed.isEmpty ? nil : trimmed,
            minPrice: minPrice,
            maxPrice: maxPrice,
            deliveryType: fulfillment.deliveryType,
            radishLimited: limitedOnly ? true : nil,
            inStock: inStockOnly ? true : nil,
            sortField: sort.sortField,
            sortAsc: sort.sortAsc
        )
    }
}

// MARK: - 萝贝区间 / 余额 / 库存 / 履约纯逻辑

private func isRadishASCIIDigit(_ ch: Character) -> Bool {
    guard let ascii = ch.asciiValue else { return false }
    return ascii >= 48 && ascii <= 57
}

/// 萝贝区间输入过滤：只保留非负整数字符，最多 9 位（不超过 Int 上限）。
/// 用于输入框绑定，避免非法字符进入查询条件。
func sanitizeRadishPriceInput(_ raw: String) -> String {
    var result = ""
    for ch in raw {
        guard isRadishASCIIDigit(ch) else { continue }
        if result.count >= 9 { break }
        result.append(ch)
    }
    return result
}

/// 萝贝区间输入解析：空串/非法输入返回 nil（不传该参数）；整数原样返回。
func parseRadishPriceInput(_ raw: String) -> Int? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.allSatisfy({ isRadishASCIIDigit($0) }) else { return nil }
    // 对齐安卓 Int（32 位）toIntOrNull：超出 Int32 上限视为非法
    guard let value = Int(trimmed), value >= 0, value <= Int(Int32.max) else { return nil }
    return value
}

/// 萝贝余额展示：千分位格式化（en_US 逗号）；加载中/失败（nil）显示「--」
func formatRadishBalance(_ balance: Int64?) -> String {
    guard let balance else { return "--" }
    let digits = String(balance.magnitude)
    var result = ""
    for (index, ch) in digits.enumerated() {
        if index > 0, (digits.count - index) % 3 == 0 {
            result.append(",")
        }
        result.append(ch)
    }
    return balance < 0 ? "-\(result)" : result
}

/// 库存 <= 0（含无库存字段）视为暂时无货
func isRadishSoldOut(stock: Int?) -> Bool {
    (stock ?? 0) <= 0
}

/// 卡片库存文案：有货「库存 N」，无货「暂时无货」
func formatRadishStock(stock: Int?) -> String {
    if isRadishSoldOut(stock: stock) { return "暂时无货" }
    return "库存 \(stock ?? 0)"
}

/// 由商品 deliveryTypes 推导履约文案：
/// 含 2（自提）→「自提」，含 1（邮寄）→「邮寄」，都有→「自提 / 邮寄」，都无→nil（不显示）。
func formatRadishDelivery(_ deliveryTypes: [Int]?) -> String? {
    guard let deliveryTypes, !deliveryTypes.isEmpty else { return nil }
    let pickUp = deliveryTypes.contains(RadishExchangeConst.deliveryPickUp)
    let express = deliveryTypes.contains(RadishExchangeConst.deliveryExpress)
    if pickUp && express { return "自提 / 邮寄" }
    if pickUp { return "自提" }
    if express { return "邮寄" }
    return nil
}

// MARK: - ViewModel

/// 萝贝兑换列表 ViewModel（对齐安卓 RadishExchangeViewModel）。
/// 调 v2 商品分页接口（pool=radish），支持搜索防抖、排序、萝贝区间、履约方式、
/// 仅看限量/仅看有货、分页与过期响应丢弃；余额独立加载失败不阻塞列表。
@MainActor
final class RadishExchangeViewModel: ObservableObject {

    @Published var query = RadishExchangeQuery()
    @Published var items: [SpuV2ListItem] = []
    @Published var total: Int64 = 0
    @Published var pageNo = 1
    @Published var isLoading = true
    @Published var isLoadingMore = false
    @Published var isEnd = false
    @Published var error: String?
    @Published var loadMoreError: String?
    /// 萝贝钱包可用余额；nil 表示加载中或失败（页面显示「--」）
    @Published var balance: Int64?

    private var initialized = false

    /// 请求序号：每次重查第一页 ++，响应回来时不一致即丢弃
    private var requestSeq = 0
    private var debounceTask: Task<Void, Never>?
    private var firstPageTask: Task<Void, Never>?
    private var loadMoreTask: Task<Void, Never>?
    private var balanceTask: Task<Void, Never>?

    func start(initialKeyword: String = "") {
        guard !initialized else { return }
        initialized = true
        query = RadishExchangeQuery(keyword: initialKeyword)
        requestFirstPage()
    }

    /// 刷新萝贝余额（radish_coin 钱包可用余额）。
    /// 失败仅置 nil（页面显示「--」），不弹阻断错误、不影响列表加载。
    func refreshBalance() {
        balanceTask?.cancel()
        balanceTask = Task { [weak self] in
            guard let self else { return }
            do {
                let wallet = try await WalletAPI.getWallet("radish_coin")
                guard !Task.isCancelled else { return }
                self.balance = wallet.availableAmount
                self.balanceTask = nil
            } catch {
                if error is CancellationError || Task.isCancelled { return }
                self.balance = nil
                self.balanceTask = nil
            }
        }
    }

    func updateKeyword(_ value: String) {
        if query.keyword == value { return }
        var next = query
        next.keyword = value
        query = next
        scheduleReload()
    }

    /// IME 搜索键：取消防抖立即查询
    func submitKeyword() {
        cancelDebounce()
        requestFirstPage()
    }

    func clearKeyword() {
        if query.keyword.isEmpty { return }
        var next = query
        next.keyword = ""
        query = next
        cancelDebounce()
        requestFirstPage()
    }

    func selectSort(_ sort: RadishExchangeSort) {
        if query.sort == sort { return }
        var next = query
        next.sort = sort
        query = next
        cancelDebounce()
        requestFirstPage()
    }

    func updateMinPrice(_ value: String) {
        let sanitized = sanitizeRadishPriceInput(value)
        if query.minPriceInput == sanitized { return }
        var next = query
        next.minPriceInput = sanitized
        query = next
        scheduleReload()
    }

    func updateMaxPrice(_ value: String) {
        let sanitized = sanitizeRadishPriceInput(value)
        if query.maxPriceInput == sanitized { return }
        var next = query
        next.maxPriceInput = sanitized
        query = next
        scheduleReload()
    }

    func selectFulfillment(_ fulfillment: RadishFulfillmentFilter) {
        if query.fulfillment == fulfillment { return }
        var next = query
        next.fulfillment = fulfillment
        query = next
        scheduleReload()
    }

    func toggleLimitedOnly() {
        var next = query
        next.limitedOnly.toggle()
        query = next
        scheduleReload()
    }

    func toggleInStockOnly() {
        var next = query
        next.inStockOnly.toggle()
        query = next
        scheduleReload()
    }

    /// 重置只清萝贝区间、履约方式与两个开关，保留搜索词与排序
    func resetFilters() {
        query = query.resetFilters()
        cancelDebounce()
        requestFirstPage()
    }

    /// 清空条件：同时清搜索词与全部筛选，排序保留
    func clearConditions() {
        query = query.clearConditions()
        cancelDebounce()
        requestFirstPage()
    }

    func retry() {
        if isLoading { return }
        cancelDebounce()
        requestFirstPage()
    }

    /// 下拉刷新：同时刷新余额并重新请求第一页（余额失败不阻塞列表）
    func refresh() async {
        refreshBalance()
        cancelDebounce()
        requestFirstPage()
        if let task = firstPageTask {
            await task.value
        }
    }

    func loadMore() {
        guard !isLoading, !isLoadingMore, !isEnd, loadMoreError == nil else { return }
        let seq = requestSeq
        let nextPage = pageNo + 1
        let params = query.toRequestParams()
        isLoadingMore = true
        loadMoreError = nil
        loadMoreTask?.cancel()
        loadMoreTask = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await self.fetchPage(params: params, pageNo: nextPage)
                guard !Task.isCancelled, seq == self.requestSeq else { return }
                let list = page.list ?? []
                let merged = MallHomeViewModel.mergeRecommendPage(existing: self.items, incoming: list)
                let total = page.total ?? 0
                self.items = merged
                self.total = total
                self.pageNo = nextPage
                self.isEnd = catalogPageEnd(
                    mergedSize: merged.count,
                    total: total,
                    lastPageSize: list.count,
                    pageSize: RadishExchangeConst.pageSize
                )
                self.isLoadingMore = false
                self.loadMoreError = nil
                self.loadMoreTask = nil
            } catch {
                guard seq == self.requestSeq else { return }
                self.isLoadingMore = false
                self.loadMoreTask = nil
                if error is CancellationError || Task.isCancelled { return }
                self.loadMoreError = error.localizedDescription
            }
        }
    }

    func retryLoadMore() {
        guard !isLoading, !isLoadingMore, !isEnd, loadMoreError != nil else { return }
        loadMoreError = nil
        loadMore()
    }

    private func scheduleReload() {
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: RadishExchangeConst.debounceNanoseconds)
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.debounceTask = nil
            self.requestFirstPage()
        }
    }

    private func cancelDebounce() {
        debounceTask?.cancel()
        debounceTask = nil
    }

    private func requestFirstPage() {
        requestSeq += 1
        let seq = requestSeq
        let params = query.toRequestParams()
        firstPageTask?.cancel()
        loadMoreTask?.cancel()
        loadMoreTask = nil
        items = []
        total = 0
        pageNo = 1
        isLoading = true
        isLoadingMore = false
        isEnd = false
        error = nil
        loadMoreError = nil
        firstPageTask = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await self.fetchPage(params: params, pageNo: 1)
                guard !Task.isCancelled, seq == self.requestSeq else { return }
                let list = page.list ?? []
                let merged = MallHomeViewModel.mergeRecommendPage(existing: [], incoming: list)
                let total = page.total ?? 0
                self.items = merged
                self.total = total
                self.pageNo = 1
                self.isEnd = catalogPageEnd(
                    mergedSize: merged.count,
                    total: total,
                    lastPageSize: list.count,
                    pageSize: RadishExchangeConst.pageSize
                )
                self.isLoading = false
                self.error = nil
                self.firstPageTask = nil
            } catch {
                guard seq == self.requestSeq else { return }
                self.isLoading = false
                self.firstPageTask = nil
                if error is CancellationError || Task.isCancelled { return }
                self.items = []
                self.total = 0
                self.pageNo = 1
                self.isEnd = false
                self.error = error.localizedDescription
            }
        }
    }

    private func fetchPage(params: RadishRequestParams, pageNo: Int) async throws -> PageResult<SpuV2ListItem> {
        try await MallAPI.spuPageV2(
            pool: params.pool,
            pageNo: pageNo,
            pageSize: RadishExchangeConst.pageSize,
            keyword: params.keyword,
            minPrice: params.minPrice,
            maxPrice: params.maxPrice,
            inStock: params.inStock,
            radishLimited: params.radishLimited,
            deliveryType: params.deliveryType,
            sortField: params.sortField,
            sortAsc: params.sortAsc
        )
    }
}
