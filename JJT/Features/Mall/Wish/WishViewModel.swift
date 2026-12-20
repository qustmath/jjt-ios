import Foundation
import Combine

/// 心软的神（公开墙 / 我的心愿 / 详情层）UI 状态
struct WishUiState {
    var currentUserId: Int64 = 0
    var view: WishViewMode = .all

    // 公开墙（每批 5 张）
    var wallWishes: [WishInfo] = []
    var wallTotal: Int64 = 0
    var wallBatch = 0
    var wallPageCount = 1
    var wallLoading = false
    var wallError: String?
    var currentIndex = 0

    // 我的心愿
    var myWishes: [WishInfo] = []
    var myTotal: Int64 = 0
    var myPageNo = 0
    var myLoading = false
    var myLoadingMore = false
    var myError: String?
    var myLoadMoreError: String?

    // 详情层
    var detail: WishInfo?
    var detailLoading = false

    // 回应支付确认层
    var payment = WishPaymentState()

    // 确认弹窗 / 提交态 / 提示
    var confirm = WishConfirmState()
    var mutating = false
    var message: String?

    var myHasMore: Bool { Int64(myWishes.count) < myTotal }
}

/// 心软的神（心愿墙 / 我的心愿 / 详情层）ViewModel。
/// 公开墙按 pageSize=5 每批请求；我的心愿按 myPageSize 分页加载；
/// 详情统一以 `GET get?id=` 最新响应为准。
@MainActor
final class WishViewModel: ObservableObject {

    @Published private(set) var state: WishUiState
    /// 回应支付成功后一次性跳转发起人私聊的 ownerUserId（对齐安卓 WishCompletionEvent；消费后清空）
    @Published private(set) var completedChatOwnerUserId: Int64?

    private var initialized = false
    private var wallTask: Task<Void, Never>?
    private var myTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?
    private var actionTask: Task<Void, Never>?
    private var paymentTask: Task<Void, Never>?
    private var paymentSubmitTask: Task<Void, Never>?
    private var wallSeq = 0
    private var mySeq = 0
    private var detailSeq = 0
    private var actionSeq = 0
    private var paymentSeq = 0
    private var paymentSubmitSeq = 0

    init(currentUserId: Int64 = TokenManager.shared.userId ?? 0) {
        self.state = WishUiState(currentUserId: currentUserId)
    }

    /// 页面进入初始化（避免重复加载）：view=all/mine，wishId>0 自动打开详情
    func start(initialView: WishViewMode, initialWishId: Int64) {
        if initialized { return }
        initialized = true
        state.view = initialView
        if initialView == .mine {
            loadMy(reset: true)
        } else {
            loadWallBatch(0)
        }
        if initialWishId > 0 {
            openDetail(initialWishId)
        }
    }

    /// 字符串 key 入口（兼容 all/mine）
    func start(initialViewKey: String?, initialWishId: Int64 = 0) {
        start(initialView: WishViewMode(key: initialViewKey), initialWishId: initialWishId)
    }

    /// 切换公开墙 / 我的心愿；切换后刷新列表
    func switchView(_ view: WishViewMode) {
        state.view = view
        if view == .mine {
            loadMy(reset: true)
        } else {
            // 切回公开墙按当前批次刷新；批次越界由 loadWallBatch 收敛
            loadWallBatch(state.wallBatch)
        }
    }

    /// 刷新当前视图列表
    func refreshCurrentView() {
        if state.view == .mine {
            loadMy(reset: true)
        } else {
            loadWallBatch(state.wallBatch)
        }
    }

    // MARK: - 公开墙（每批 5 张，循环换一批）

    func loadWallBatch(_ batch: Int) {
        wallTask?.cancel()
        wallSeq += 1
        let seq = wallSeq
        let requestedBatch = max(batch, 0)
        let changingBatch = requestedBatch != state.wallBatch
        state.wallLoading = true
        state.wallError = nil
        if changingBatch {
            state.wallWishes = []
            state.currentIndex = 0
        }
        wallTask = Task { [weak self] in
            guard let self else { return }
            do {
                var targetBatch = requestedBatch
                var page = try await WishAPI.page(pageNo: targetBatch + 1, pageSize: WishConst.pageSize)
                var pageCount = WishLogic.batchCount(total: page.total ?? 0, pageSize: WishConst.pageSize)
                let firstList = page.list ?? []
                // 取消/删除导致当前批次越界：回退到最后一页再取一次
                if firstList.isEmpty && (page.total ?? 0) > 0 && targetBatch >= pageCount {
                    targetBatch = max(pageCount - 1, 0)
                    page = try await WishAPI.page(pageNo: targetBatch + 1, pageSize: WishConst.pageSize)
                    pageCount = WishLogic.batchCount(total: page.total ?? 0, pageSize: WishConst.pageSize)
                }
                if Task.isCancelled || seq != self.wallSeq { return }
                let total = page.total ?? 0
                if total <= 0 {
                    targetBatch = 0
                    pageCount = 1
                }
                let items = WishLogic.visibleWallWishes(page.list ?? [])
                self.state.wallWishes = items
                self.state.wallTotal = total
                self.state.wallBatch = targetBatch
                self.state.wallPageCount = pageCount
                self.state.wallLoading = false
                self.state.wallError = nil
                self.state.currentIndex = 0
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                if seq != self.wallSeq { return }
                self.state.wallLoading = false
                self.state.wallError = error.localizedDescription
            }
        }
    }

    /// 换一批：批次循环、回到第 0 张并关闭详情
    func nextBatch() {
        let target = WishLogic.nextBatch(current: state.wallBatch, pageCount: state.wallPageCount)
        detailTask?.cancel()
        detailSeq += 1
        resetPaymentState()
        state.detail = nil
        state.detailLoading = false
        state.currentIndex = WishLogic.currentIndexAfterBatch()
        loadWallBatch(target)
    }

    func onWallIndexChanged(_ index: Int) {
        let clamped = max(index, 0)
        if state.currentIndex != clamped {
            state.currentIndex = clamped
        }
    }

    // MARK: - 我的心愿（分页）

    private func loadMy(reset: Bool) {
        if !reset && state.myLoading { return }
        myTask?.cancel()
        mySeq += 1
        let seq = mySeq
        let pageNo = reset ? 1 : state.myPageNo + 1
        if reset {
            state.myLoading = true
            state.myLoadingMore = false
            state.myError = nil
            state.myLoadMoreError = nil
        } else {
            state.myLoadingMore = true
            state.myLoadMoreError = nil
        }
        myTask = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await WishAPI.my(pageNo: pageNo, pageSize: WishConst.myPageSize)
                if Task.isCancelled || seq != self.mySeq { return }
                let incoming = WishLogic.visibleWishes(page.list ?? [])
                let merged = reset
                    ? incoming
                    : WishLogic.mergeWishes(existing: self.state.myWishes, incoming: incoming)
                self.state.myWishes = merged
                self.state.myTotal = page.total ?? 0
                self.state.myPageNo = pageNo
                self.state.myLoading = false
                self.state.myLoadingMore = false
                self.state.myError = nil
                self.state.myLoadMoreError = nil
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                if seq != self.mySeq { return }
                if reset {
                    self.state.myLoading = false
                    self.state.myError = error.localizedDescription
                } else {
                    self.state.myLoadingMore = false
                    self.state.myLoadMoreError = error.localizedDescription
                }
            }
        }
    }

    func loadMyMore() {
        if state.view != .mine { return }
        if state.myLoading || state.myLoadingMore { return }
        if Int64(state.myWishes.count) >= state.myTotal { return }
        loadMy(reset: false)
    }

    func retryMyLoadMore() {
        state.myLoadMoreError = nil
        loadMyMore()
    }

    // MARK: - 详情层

    func openDetail(_ id: Int64) {
        if id <= 0 { return }
        detailTask?.cancel()
        detailSeq += 1
        let seq = detailSeq
        if state.detail?.id != id {
            state.detail = nil
        }
        state.detailLoading = true
        detailTask = Task { [weak self] in
            guard let self else { return }
            do {
                let wish = try await WishAPI.get(id: id)
                if Task.isCancelled || seq != self.detailSeq { return }
                self.state.detail = wish
                self.state.detailLoading = false
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                if seq != self.detailSeq { return }
                // 不存在/已取消等错误：提示并关闭详情
                self.state.detail = nil
                self.state.detailLoading = false
                self.state.message = error.localizedDescription
            }
        }
    }

    func closeDetail() {
        detailTask?.cancel()
        detailSeq += 1
        resetPaymentState()
        state.detail = nil
        state.detailLoading = false
    }

    /// 编辑保存返回：刷新列表并重新拉取该心愿最新详情
    func onEditedWishReturned(_ id: Int64) {
        refreshCurrentView()
        openDetail(id)
    }

    // MARK: - 回应支付确认层

    /// 详情层点击「帮他完成心愿」：先刷新最新详情 + 钱包余额，再打开支付确认层
    func openPayment(_ wish: WishInfo) {
        guard WishLogic.canHelpWish(wish, currentUserId: state.currentUserId),
              !state.payment.submitting else { return }
        startPaymentLoad(wishId: wish.id, restoreDetail: false)
    }

    /// 充值成功返回原心愿：重新查询余额与心愿状态；仍可回应则自动恢复支付确认层
    func onReturnedFromRecharge(_ wishId: Int64) {
        if wishId <= 0 { return }
        startPaymentLoad(wishId: wishId, restoreDetail: true)
    }

    private func startPaymentLoad(wishId: Int64, restoreDetail: Bool) {
        paymentTask?.cancel()
        paymentSeq += 1
        let seq = paymentSeq
        let cached = state.detail?.id == wishId ? state.detail : nil
        state.payment = WishPaymentState(
            wishId: wishId,
            productName: cached?.productName,
            picUrl: cached?.picUrl,
            requiredCoins: cached.map { Int64(WishLogic.requiredCoins(for: $0)) } ?? 0,
            balanceCoins: nil,
            loading: true,
            submitting: false,
            error: nil
        )
        paymentTask = Task { [weak self] in
            guard let self else { return }
            // 1. 最新心愿详情（服务端为准）
            let latest: WishInfo
            do {
                latest = try await WishAPI.get(id: wishId)
            } catch {
                if Task.isCancelled || seq != self.paymentSeq { return }
                if error is CancellationError { return }
                if self.isBusinessError(error) {
                    // 不存在/已删除等业务错误：提示并关闭详情与支付层
                    self.state.payment = WishPaymentState()
                    if self.state.detail?.id == wishId {
                        self.state.detail = nil
                        self.state.detailLoading = false
                    }
                    self.state.message = error.localizedDescription
                    if restoreDetail { self.refreshCurrentView() }
                } else {
                    self.state.payment.loading = false
                    self.state.payment.error = error.localizedDescription
                }
                return
            }
            if Task.isCancelled || seq != self.paymentSeq { return }
            let currentUserId = self.state.currentUserId
            if !WishLogic.canHelpWish(latest, currentUserId: currentUserId) {
                let reason = WishLogic.helpUnavailableReason(latest, currentUserId: currentUserId)
                let shouldUpdateDetail = restoreDetail || self.state.detail == nil || self.state.detail?.id == wishId
                if shouldUpdateDetail { self.state.detail = latest }
                self.state.payment = WishPaymentState()
                if let reason { self.state.message = reason }
                if restoreDetail { self.refreshCurrentView() }
                return
            }
            // 2. 兔币可用余额（失败不展示错误金额，可重试）
            let balance: Int64
            do {
                let wallet = try await WalletAPI.getWallet("rabbit_coin")
                balance = wallet.availableAmount ?? 0
            } catch {
                if Task.isCancelled || seq != self.paymentSeq { return }
                if error is CancellationError { return }
                let shouldUpdateDetail = restoreDetail || self.state.detail == nil || self.state.detail?.id == wishId
                if shouldUpdateDetail { self.state.detail = latest }
                self.state.payment.productName = latest.productName
                self.state.payment.picUrl = latest.picUrl
                self.state.payment.requiredCoins = Int64(WishLogic.requiredCoins(for: latest))
                self.state.payment.loading = false
                self.state.payment.error = error.localizedDescription
                return
            }
            if Task.isCancelled || seq != self.paymentSeq { return }
            let shouldUpdateDetail = restoreDetail || self.state.detail == nil || self.state.detail?.id == wishId
            if shouldUpdateDetail { self.state.detail = latest }
            self.state.payment = WishPaymentState(
                wishId: wishId,
                productName: latest.productName,
                picUrl: latest.picUrl,
                requiredCoins: Int64(WishLogic.requiredCoins(for: latest)),
                balanceCoins: balance,
                loading: false,
                submitting: false,
                error: nil
            )
        }
    }

    /// 支付确认层加载失败重试
    func retryPayment() {
        guard let wishId = state.payment.wishId else { return }
        if state.payment.submitting { return }
        startPaymentLoad(wishId: wishId, restoreDetail: false)
    }

    /// 关闭支付确认层（提交中禁止关闭；加载中关闭即取消本地请求，不产生副作用）
    func dismissPayment() {
        guard state.payment.wishId != nil, !state.payment.submitting else { return }
        resetPaymentState()
    }

    /// 页面关闭：取消支付相关任务并清 payment 状态（详情保留）
    func handlePageDisappear() {
        resetPaymentState()
    }

    /// 点击「去充值」：余额不足时关闭本地支付层并返回 (wishId, 差额兔币数)；
    /// 普通状态返回 nil（不触发跳转）。
    func prepareRecharge() -> (wishId: Int64, shortfallCoins: Int)? {
        let payment = state.payment
        guard let wishId = payment.wishId else { return nil }
        guard payment.canPrepareRecharge else { return nil }
        let shortfallCoins = Int(min(payment.shortfall, Int64(Int.max)))
        resetPaymentState()
        return (wishId: wishId, shortfallCoins: shortfallCoins)
    }

    /// 确认支付：「完成心愿」只发一次请求，成功刷新详情/列表；失败刷新最新状态且绝不本地伪造完成
    func confirmPayment() {
        let payment = state.payment
        guard let wishId = payment.wishId else { return }
        guard payment.canConfirm else { return }
        paymentSubmitTask?.cancel()
        paymentSubmitSeq += 1
        let seq = paymentSubmitSeq
        state.payment.submitting = true
        state.payment.error = nil
        paymentSubmitTask = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await WishAPI.complete(id: wishId)
                if Task.isCancelled || seq != self.paymentSubmitSeq { return }
                // 刷新详情：服务端最新详情为准；查询失败用完成接口已确认的结果兜底（非本地伪造）
                let latest: WishInfo?
                do {
                    latest = try await WishAPI.get(id: wishId)
                } catch {
                    if Task.isCancelled || seq != self.paymentSubmitSeq { return }
                    if error is CancellationError { return }
                    if let previous = self.state.detail, previous.id == wishId {
                        latest = WishLogic.confirmedCompletedWish(previous: previous, response: response)
                    } else {
                        latest = nil
                    }
                }
                if Task.isCancelled || seq != self.paymentSubmitSeq { return }
                let previousDetail = self.state.detail
                self.state.payment = WishPaymentState()
                if let confirmedDetail = latest {
                    self.state.detail = confirmedDetail
                }
                // 成功后设置一次性跳转事件（仅 ownerUserId > 0 跳发起人私聊，对齐安卓；失败/取消不设置）
                if let target = response.ownerUserId ?? latest?.ownerUserId ?? previousDetail?.ownerUserId,
                   target > 0 {
                    self.completedChatOwnerUserId = target
                }
                self.refreshAfterPaymentStateChanged()
            } catch {
                if Task.isCancelled || seq != self.paymentSubmitSeq { return }
                if error is CancellationError { return }
                self.state.payment.submitting = false
                self.state.message = error.localizedDescription
                await self.refreshAfterCompleteFailure(wishId: wishId, seq: seq)
            }
        }
    }

    /// 支付失败后刷新最新详情与余额：被抢先完成则更新为已完成并关闭支付层；余额变化则展示新差额
    private func refreshAfterCompleteFailure(wishId: Int64, seq: Int) async {
        let latest: WishInfo
        do {
            latest = try await WishAPI.get(id: wishId)
        } catch {
            if Task.isCancelled || seq != self.paymentSubmitSeq { return }
            if error is CancellationError { return }
            if isBusinessError(error) {
                state.payment = WishPaymentState()
                if state.detail?.id == wishId {
                    state.detail = nil
                    state.detailLoading = false
                }
                refreshAfterPaymentStateChanged()
            } else {
                state.payment.submitting = false
            }
            return
        }
        if Task.isCancelled || seq != self.paymentSubmitSeq { return }
        if !WishLogic.canHelpWish(latest, currentUserId: state.currentUserId) {
            if state.detail?.id == wishId || state.detail == nil {
                state.detail = latest
            }
            state.payment = WishPaymentState()
            refreshAfterPaymentStateChanged()
            return
        }
        let balance: Int64?
        do {
            let wallet = try await WalletAPI.getWallet("rabbit_coin")
            if Task.isCancelled || seq != self.paymentSubmitSeq { return }
            balance = wallet.availableAmount ?? 0
        } catch {
            if Task.isCancelled || seq != self.paymentSubmitSeq { return }
            if error is CancellationError { return }
            balance = state.payment.balanceCoins
        }
        if Task.isCancelled || seq != self.paymentSubmitSeq { return }
        if state.detail == nil || state.detail?.id == wishId {
            state.detail = latest
        }
        state.payment.productName = latest.productName
        state.payment.picUrl = latest.picUrl
        state.payment.requiredCoins = Int64(WishLogic.requiredCoins(for: latest))
        state.payment.balanceCoins = balance
        state.payment.loading = false
        state.payment.submitting = false
        state.payment.error = nil
    }

    private func refreshAfterPaymentStateChanged() {
        refreshCurrentView()
        if state.view != .mine && state.myPageNo > 0 {
            loadMy(reset: true)
        }
    }

    /// 单次消费支付成功后的私聊跳转事件（避免重复跳转）
    func consumeCompletedChatTarget() {
        completedChatOwnerUserId = nil
    }

    private func resetPaymentState() {
        paymentTask?.cancel()
        paymentSeq += 1
        paymentSubmitTask?.cancel()
        paymentSubmitSeq += 1
        state.payment = WishPaymentState()
    }

    private func isBusinessError(_ error: Error) -> Bool {
        guard let apiError = error as? APIError else { return false }
        if case .business(_, _) = apiError { return true }
        return false
    }

    /// 发起成功：进入「我的心愿」并打开新心愿详情
    func handleCreatedWish(_ newId: Int64) {
        state.view = .mine
        loadMy(reset: true)
        if newId > 0 {
            openDetail(newId)
        }
    }

    // MARK: - 确认 / 取消 / 删除

    func requestCancel(_ wish: WishInfo) {
        if !WishLogic.canCancelWish(wish, currentUserId: state.currentUserId) { return }
        state.confirm = WishConfirmState(action: .cancel, wishId: wish.id, wishName: wish.productName)
    }

    func requestDelete(_ wish: WishInfo) {
        if !WishLogic.canDeleteWish(wish, currentUserId: state.currentUserId) { return }
        state.confirm = WishConfirmState(action: .delete, wishId: wish.id, wishName: wish.productName)
    }

    func dismissConfirm() {
        if state.mutating { return }
        state.confirm = WishConfirmState()
    }

    /// 确认弹窗点击确认：调用取消/删除，成功后关闭详情并刷新当前列表
    func confirmAction() {
        guard let action = state.confirm.action, let wishId = state.confirm.wishId else { return }
        if state.mutating { return }
        state.mutating = true
        actionTask?.cancel()
        actionSeq += 1
        let seq = actionSeq
        actionTask = Task { [weak self] in
            guard let self else { return }
            do {
                switch action {
                case .cancel:
                    _ = try await WishAPI.cancel(id: wishId)
                case .delete:
                    _ = try await WishAPI.delete(id: wishId)
                }
                if Task.isCancelled || seq != self.actionSeq { return }
                let toastMessage = action == .cancel ? "已取消心愿" : "已删除心愿"
                self.state.mutating = false
                self.state.confirm = WishConfirmState()
                if self.state.detail?.id == wishId {
                    self.state.detail = nil
                    self.state.detailLoading = false
                    self.resetPaymentState()
                }
                self.state.message = toastMessage
                self.refreshCurrentView()
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                if seq != self.actionSeq { return }
                self.state.mutating = false
                self.state.confirm = WishConfirmState()
                self.state.message = error.localizedDescription
            }
        }
    }

    func clearMessage() {
        state.message = nil
    }
}
