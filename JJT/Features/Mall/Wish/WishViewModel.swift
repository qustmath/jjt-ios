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

    private var initialized = false
    private var wallTask: Task<Void, Never>?
    private var myTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?
    private var actionTask: Task<Void, Never>?
    private var wallSeq = 0
    private var mySeq = 0
    private var detailSeq = 0
    private var actionSeq = 0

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
        state.detail = nil
        state.detailLoading = false
    }

    /// 编辑保存返回：刷新列表并重新拉取该心愿最新详情
    func onEditedWishReturned(_ id: Int64) {
        refreshCurrentView()
        openDetail(id)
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
