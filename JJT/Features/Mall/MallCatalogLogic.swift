import Foundation
import Combine

// MARK: - 渠道 / 排序 / 视图模式（对齐安卓 MallCatalogLogic.kt）

/// 商品列表渠道：线上专属 / 门店专属，映射到 v2 接口 pool
enum MallCatalogChannel: String, CaseIterable, Identifiable {
    case online
    case party

    var id: String { key }
    var key: String { rawValue }

    var title: String {
        switch self {
        case .online: return "线上专属"
        case .party: return "门店专属"
        }
    }

    var searchPlaceholder: String {
        switch self {
        case .online: return "搜索线上商品名称或特点"
        case .party: return "搜索组局套餐券"
        }
    }

    /// 路由参数缺省或非法时回退线上专属
    static func fromKey(_ raw: String?) -> MallCatalogChannel {
        guard let raw else { return .online }
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return MallCatalogChannel(rawValue: normalized) ?? .online
    }
}

/// 排序项 → v2 接口 sortField / sortAsc 映射（综合不传排序参数）
enum MallCatalogSort: String, CaseIterable, Identifiable, Equatable {
    case comprehensive
    case priceAsc
    case priceDesc
    case newest
    case sales

    var id: String { rawValue }

    var label: String {
        switch self {
        case .comprehensive: return "综合"
        case .priceAsc: return "价格升序"
        case .priceDesc: return "价格降序"
        case .newest: return "上新时间"
        case .sales: return "销量"
        }
    }

    var sortField: String? {
        switch self {
        case .comprehensive: return nil
        case .priceAsc, .priceDesc: return "price"
        case .newest: return "createTime"
        case .sales: return "salesCount"
        }
    }

    var sortAsc: Bool? {
        switch self {
        case .comprehensive: return nil
        case .priceAsc: return true
        case .priceDesc, .newest, .sales: return false
        }
    }
}

enum MallCatalogViewMode: String, Equatable {
    case grid
    case list
}

enum MallCatalogConst {
    static let pageSize = 20
    static let debounceNanoseconds: UInt64 = 300_000_000
}

/// v2 分页接口请求参数（纯数据，便于单测核对映射）
struct MallCatalogRequestParams: Equatable {
    let pool: String
    let keyword: String?
    let minPrice: Int?
    let maxPrice: Int?
    let hasCoupon: Bool?
    let radishDeduct: Bool?
    let inStock: Bool?
    let sortField: String?
    let sortAsc: Bool?
}

/// 列表页查询条件：搜索词、排序、价格输入（元）、筛选开关
struct MallCatalogQuery: Equatable {
    var keyword: String = ""
    var sort: MallCatalogSort = .comprehensive
    var minPriceInput: String = ""
    var maxPriceInput: String = ""
    var couponOnly: Bool = false
    var radishOnly: Bool = false
    var inStockOnly: Bool = false

    var hasFilters: Bool {
        !minPriceInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !maxPriceInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            couponOnly || radishOnly || inStockOnly
    }

    var hasActiveConditions: Bool {
        !keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasFilters
    }

    var minPriceFen: Int? { parsePriceYuanToFen(minPriceInput) }
    var maxPriceFen: Int? { parsePriceYuanToFen(maxPriceInput) }

    /// 重置只清价格区间与三个开关，保留搜索词与排序
    func resetFilters() -> MallCatalogQuery {
        var next = self
        next.minPriceInput = ""
        next.maxPriceInput = ""
        next.couponOnly = false
        next.radishOnly = false
        next.inStockOnly = false
        return next
    }

    /// 清空条件：同时清搜索词与筛选，排序保留（与 v258 原型一致）
    func clearConditions() -> MallCatalogQuery {
        var next = resetFilters()
        next.keyword = ""
        return next
    }

    func toRequestParams(channel: MallCatalogChannel) -> MallCatalogRequestParams {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        return MallCatalogRequestParams(
            pool: channel.key,
            keyword: trimmed.isEmpty ? nil : trimmed,
            minPrice: minPriceFen,
            maxPrice: maxPriceFen,
            hasCoupon: couponOnly ? true : nil,
            radishDeduct: radishOnly ? true : nil,
            inStock: inStockOnly ? true : nil,
            sortField: sort.sortField,
            sortAsc: sort.sortAsc
        )
    }
}

// MARK: - 价格纯逻辑

private func isASCIIDigit(_ ch: Character) -> Bool {
    guard let ascii = ch.asciiValue else { return false }
    return ascii >= 48 && ascii <= 57
}

/// 价格输入过滤：只保留数字与一个小数点、最多两位小数，前导小数点补 0。
/// 用于输入框绑定，避免非法字符进入查询条件。
func sanitizePriceInput(_ raw: String) -> String {
    var filtered = ""
    var hasDot = false
    var fractionDigits = 0
    for ch in raw {
        if isASCIIDigit(ch) {
            if !hasDot {
                filtered.append(ch)
            } else if fractionDigits < 2 {
                filtered.append(ch)
                fractionDigits += 1
            }
        } else if ch == "." && !hasDot {
            hasDot = true
            filtered.append(ch)
        }
    }
    return filtered.hasPrefix(".") ? "0" + filtered : filtered
}

/// 元金额 → 分；空串或非法输入返回 nil（不传该参数）。
/// 使用整数解析精确换算，避免浮点误差（规则对齐安卓 PRICE_YUAN_PATTERN 与 BigDecimal 换算；
/// 支持 ".5" 这类前导小数点输入 → 50 分）。
func parsePriceYuanToFen(_ raw: String) -> Int? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return nil }
    let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
    if parts.count > 2 { return nil }
    let wholePart = String(parts[0])
    let fractionPart = parts.count == 2 ? String(parts[1]) : ""
    if parts.count == 2 {
        // 有小数点时小数位必须为 1~2 位数字（"12." / "12.345" 非法）
        guard (1...2).contains(fractionPart.count),
              fractionPart.allSatisfy(isASCIIDigit) else { return nil }
    }
    if wholePart.isEmpty {
        // 仅允许 ".5" 这类带小数部分的输入；单独的 "." 非法
        guard parts.count == 2 else { return nil }
    } else {
        guard wholePart.allSatisfy(isASCIIDigit) else { return nil }
    }
    guard let whole = Int64(wholePart.isEmpty ? "0" : wholePart) else { return nil }
    let (wholeFen, multiplyOverflow) = whole.multipliedReportingOverflow(by: 100)
    if multiplyOverflow { return nil }
    var fractionFen: Int64 = 0
    if !fractionPart.isEmpty {
        guard let parsedFraction = Int64(fractionPart) else { return nil }
        fractionFen = fractionPart.count == 1 ? parsedFraction * 10 : parsedFraction
    }
    let (totalFen, addOverflow) = wholeFen.addingReportingOverflow(fractionFen)
    if addOverflow || totalFen < 0 || totalFen > Int64(Int32.max) { return nil }
    return Int(totalFen)
}

/// 分页是否已到末尾（空页 / 不足一页 / 去重后数量达到 total）
func catalogPageEnd(
    mergedSize: Int,
    total: Int64,
    lastPageSize: Int,
    pageSize: Int = MallCatalogConst.pageSize
) -> Bool {
    lastPageSize <= 0 || lastPageSize < pageSize || Int64(mergedSize) >= total
}

// MARK: - ViewModel

/// 线上专属 / 门店专属共用列表 ViewModel。
/// 调 v2 商品分页接口，支持搜索防抖、排序、价格区间、筛选、分页与过期响应丢弃。
@MainActor
final class MallCatalogViewModel: ObservableObject {

    @Published var query = MallCatalogQuery()
    @Published var items: [SpuV2ListItem] = []
    @Published var total: Int64 = 0
    @Published var pageNo = 1
    @Published var isLoading = true
    @Published var isLoadingMore = false
    @Published var isEnd = false
    @Published var error: String?
    @Published var loadMoreError: String?

    private var channel: MallCatalogChannel = .online
    private var initialized = false

    /// 请求序号：每次重查第一页 ++，响应回来时不一致即丢弃
    private var requestSeq = 0
    private var debounceTask: Task<Void, Never>?
    private var firstPageTask: Task<Void, Never>?
    private var loadMoreTask: Task<Void, Never>?

    func start(channel: MallCatalogChannel, initialKeyword: String = "") {
        guard !initialized else { return }
        initialized = true
        self.channel = channel
        query = MallCatalogQuery(keyword: initialKeyword)
        requestFirstPage()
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

    func selectSort(_ sort: MallCatalogSort) {
        if query.sort == sort { return }
        var next = query
        next.sort = sort
        query = next
        cancelDebounce()
        requestFirstPage()
    }

    func updateMinPrice(_ value: String) {
        let sanitized = sanitizePriceInput(value)
        if query.minPriceInput == sanitized { return }
        var next = query
        next.minPriceInput = sanitized
        query = next
        scheduleReload()
    }

    func updateMaxPrice(_ value: String) {
        let sanitized = sanitizePriceInput(value)
        if query.maxPriceInput == sanitized { return }
        var next = query
        next.maxPriceInput = sanitized
        query = next
        scheduleReload()
    }

    func toggleCouponOnly() {
        var next = query
        next.couponOnly.toggle()
        query = next
        scheduleReload()
    }

    func toggleRadishOnly() {
        var next = query
        next.radishOnly.toggle()
        query = next
        scheduleReload()
    }

    func toggleInStockOnly() {
        var next = query
        next.inStockOnly.toggle()
        query = next
        scheduleReload()
    }

    /// 重置只清价格区间与三个筛选开关，保留搜索词与排序
    func resetFilters() {
        query = query.resetFilters()
        cancelDebounce()
        requestFirstPage()
    }

    /// 清空条件：同时清搜索词与筛选，排序保留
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

    func loadMore() {
        guard !isLoading, !isLoadingMore, !isEnd, loadMoreError == nil else { return }
        let seq = requestSeq
        let nextPage = pageNo + 1
        let params = query.toRequestParams(channel: channel)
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
                    pageSize: MallCatalogConst.pageSize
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
                try await Task.sleep(nanoseconds: MallCatalogConst.debounceNanoseconds)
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
        let params = query.toRequestParams(channel: channel)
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
                    pageSize: MallCatalogConst.pageSize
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

    private func fetchPage(params: MallCatalogRequestParams, pageNo: Int) async throws -> PageResult<SpuV2ListItem> {
        try await MallAPI.spuPageV2(
            pool: params.pool,
            pageNo: pageNo,
            pageSize: MallCatalogConst.pageSize,
            keyword: params.keyword,
            minPrice: params.minPrice,
            maxPrice: params.maxPrice,
            hasCoupon: params.hasCoupon,
            radishDeduct: params.radishDeduct,
            inStock: params.inStock,
            sortField: params.sortField,
            sortAsc: params.sortAsc
        )
    }
}
