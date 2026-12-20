import Foundation
import Combine

/// 聊天心愿卡 + 选择器 UI 状态（对齐安卓 WishChatUiState）
struct WishChatUiState {
    /// 按 wishId 缓存心愿卡详情（同一 wishId 只请求一次，不同 wishId 独立）
    var cards: [Int64: WishCardLoadState] = [:]
    /// 「＋→心愿」选择器状态
    var picker: WishPickerState = WishPickerState()
}

/// 聊天心愿卡详情 + 选择器 ViewModel（对齐安卓 WishChatViewModel.kt）。
/// - 心愿卡按 wishId 拉 `GET app-api/trade/wish/get?id=` 并缓存/去重；错误可显式重试
/// - 选择器每次打开刷新 `GET app-api/trade/wish/open-list`，按当前用户 id + open + 商品可用兜底过滤
/// - 发送状态仅记录选择器防重复点击/失败提示，真实 IM 发送由 ChatViewModel 走腾讯自定义消息通道
@MainActor
final class WishChatViewModel: ObservableObject {

    @Published private(set) var state: WishChatUiState = WishChatUiState()

    private let currentUserId: Int64
    private var detailTasks: [Int64: Task<Void, Never>] = [:]
    private var detailSeq: [Int64: Int] = [:]
    private var pickerTask: Task<Void, Never>?
    private var pickerSeq = 0

    init(currentUserId: Int64 = TokenManager.shared.userId ?? 0) {
        self.currentUserId = currentUserId
    }

    // MARK: - 心愿卡详情

    /// 消息列表首次看到某 wishId：已加载/加载中/错误态均不重复请求；错误态需走 `retryWish` 显式重试
    func loadWish(wishId: Int64) {
        guard wishId > 0 else { return }
        guard state.cards[wishId] == nil else { return }
        fetchWish(wishId)
    }

    /// 心愿卡加载失败重试：强制重新拉取该 wishId
    func retryWish(wishId: Int64) {
        guard wishId > 0 else { return }
        fetchWish(wishId)
    }

    private func fetchWish(_ wishId: Int64) {
        detailTasks[wishId]?.cancel()
        let nextSeq = (detailSeq[wishId] ?? 0) + 1
        detailSeq[wishId] = nextSeq
        state.cards[wishId] = WishCardLoadState(wishId: wishId, loading: true)
        detailTasks[wishId] = Task { [weak self] in
            guard let self else { return }
            var next: WishCardLoadState
            do {
                let wish = try await WishAPI.get(id: wishId)
                next = WishCardLoadState(wishId: wishId, wish: wish)
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                next = Self.cardErrorState(wishId: wishId, error: error)
            }
            guard !Task.isCancelled, self.detailSeq[wishId] == nextSeq else { return }
            self.state.cards[wishId] = next
        }
    }

    private static func cardErrorState(wishId: Int64, error: Error) -> WishCardLoadState {
        if let apiError = error as? APIError,
           case let .business(_, message) = apiError {
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            return WishCardLoadState(
                wishId: wishId,
                error: trimmed.isEmpty ? WishChatLogic.unavailableText : trimmed,
                retryable: false
            )
        }
        return WishCardLoadState(
            wishId: wishId,
            error: error.localizedDescription,
            retryable: true
        )
    }

    // MARK: - 「＋→心愿」选择器

    /// 每次打开选择器调用：清空旧列表并刷新本人 open 且商品可用心愿
    func openPicker() {
        pickerTask?.cancel()
        pickerSeq += 1
        let seq = pickerSeq
        state.picker = WishPickerState(
            loading: true,
            loaded: false,
            items: [],
            error: nil,
            sendingWishId: nil,
            sendError: nil
        )
        pickerTask = Task { [weak self] in
            guard let self else { return }
            var next: WishPickerState
            do {
                let list = try await WishAPI.openList()
                next = WishPickerState(
                    loading: false,
                    loaded: true,
                    items: WishChatLogic.filterPickerWishes(list: list, currentUserId: self.currentUserId),
                    error: nil
                )
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                next = WishPickerState(
                    loading: false,
                    loaded: false,
                    items: [],
                    error: Self.pickerErrorText(error)
                )
            }
            guard !Task.isCancelled, seq == self.pickerSeq else { return }
            self.state.picker = next
        }
    }

    func retryPicker() {
        openPicker()
    }

    private static func pickerErrorText(_ error: Error) -> String {
        if let apiError = error as? APIError,
           case let .business(_, message) = apiError {
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? WishChatLogic.pickerLoadFailed : trimmed
        }
        let text = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? WishChatLogic.pickerLoadFailed : text
    }

    // MARK: - 选择器发送状态

    /// 点击某心愿发送前调用；发送中再次调用返回 false（防重复点击）
    func beginSend(wishId: Int64) -> Bool {
        guard wishId > 0 else { return false }
        guard state.picker.sendingWishId == nil else { return false }
        state.picker.sendingWishId = wishId
        state.picker.sendError = nil
        return true
    }

    func onSendSuccess() {
        state.picker.sendingWishId = nil
        state.picker.sendError = nil
    }

    func onSendFailed(_ message: String?) {
        let trimmed = (message ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        state.picker.sendingWishId = nil
        state.picker.sendError = trimmed.isEmpty ? WishChatLogic.sendFailedFallback : trimmed
    }
}
