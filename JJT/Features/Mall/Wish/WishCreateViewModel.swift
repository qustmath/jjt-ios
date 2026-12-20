import Foundation
import Combine

/// 发起 / 编辑心愿页 UI 状态（对齐安卓 WishCreateUiState）
struct WishCreateUiState {
    var editId: Int64?
    var initialLoading = false
    var loadError: String?
    var form = WishFormState()

    // 商品选择器
    var pickerOpen = false
    var options: [WishOptionItem] = []
    var optionsKeyword = ""
    var optionsLoading = false
    var optionsLoadingMore = false
    var optionsPageNo = 0
    var optionsTotal: Int64 = 0
    var optionsError: String?
    var optionsLoadMoreError: String?
    var productDetailLoading = false

    // 提交 / 错误 / 当前用户（预览用）
    var submitting = false
    var error: String?
    var currentUserName = "我"
    var currentUserAvatar: String?
    var currentUserCity = ""

    var isEdit: Bool { editId != nil }
    var optionsHasMore: Bool { Int64(options.count) < optionsTotal }
    var canSubmit: Bool {
        !submitting && !productDetailLoading && !initialLoading &&
            loadError == nil && WishLogic.isFormValid(form)
    }
    var invalidReason: String? { WishLogic.formInvalidReason(form) }
}

/// 发起 / 编辑心愿 ViewModel（准订单表单）。
/// 商品池走 `wish-options` 全量上架商品；选中后用 `MallAPI.spuDetail` 取 SKU / 履约 / 门店配置；
/// 快递地址服务端取默认地址（客户端仅展示/校验默认地址，不传地址 id）；自提门店按商品 pickUpStoreIds 过滤。
@MainActor
final class WishCreateViewModel: ObservableObject {

    private static let optionsDebounceNs: UInt64 = 350_000_000

    @Published private(set) var state: WishCreateUiState

    private let currentUserId: Int64
    private var started = false

    private var optionsTask: Task<Void, Never>?
    private var optionsDebounceTask: Task<Void, Never>?
    private var optionsRequestSeq = 0
    private var productTask: Task<Void, Never>?
    private var productRequestSeq = 0
    private var editTask: Task<Void, Never>?
    private var editSeq = 0
    private var addressTask: Task<Void, Never>?
    private var addressSeq = 0
    private var storesTask: Task<Void, Never>?
    private var storesSeq = 0
    private var submitTask: Task<Void, Never>?

    init(currentUserId: Int64 = TokenManager.shared.userId ?? 0) {
        self.currentUserId = currentUserId
        self.state = WishCreateUiState()
    }

    func start(editId: Int64?) {
        if started { return }
        started = true
        let normalized = editId.flatMap { $0 > 0 ? $0 : nil }
        state.editId = normalized
        loadCurrentUser()
        if let normalized {
            loadEdit(normalized)
        }
    }

    func retryLoadEdit() {
        let editId = state.editId
        if let editId {
            loadEdit(editId)
        }
    }

    private func loadCurrentUser() {
        Task { [weak self] in
            guard let self else { return }
            do {
                let user = try await UserAPI.getUserInfo()
                let nick = (user.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let realName = (user.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let displayName = !nick.isEmpty ? nick : (!realName.isEmpty ? realName : "我")
                self.state.currentUserName = displayName
                self.state.currentUserAvatar = user.avatar
                self.state.currentUserCity = (user.areaName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                // 预览信息取不到降级为默认「我」，不阻塞表单
            }
        }
    }

    private func loadEdit(_ editId: Int64) {
        editTask?.cancel()
        editSeq += 1
        let seq = editSeq
        state.initialLoading = true
        state.loadError = nil
        editTask = Task { [weak self] in
            guard let self else { return }
            do {
                let wish = try await WishAPI.get(id: editId)
                if Task.isCancelled || seq != self.editSeq { return }
                if let eligibility = WishLogic.editEligibilityError(wish, currentUserId: self.currentUserId) {
                    self.state.initialLoading = false
                    self.state.loadError = eligibility
                    return
                }
                guard let spuId = wish.spuId, spuId > 0 else {
                    self.state.initialLoading = false
                    self.state.loadError = "商品已失效，无法编辑该心愿"
                    return
                }
                let detail = try await MallAPI.spuDetail(id: spuId)
                if Task.isCancelled || seq != self.editSeq { return }
                let prefill = WishLogic.editPrefillFrom(wish: wish)
                self.state.form = WishLogic.applyEditPrefillAfterDetail(
                    form: self.state.form,
                    detail: detail,
                    prefill: prefill
                )
                self.state.initialLoading = false
                self.state.loadError = nil
                self.ensureDeliveryDataLoaded()
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                if seq != self.editSeq { return }
                self.state.initialLoading = false
                self.state.loadError = error.localizedDescription
            }
        }
    }

    // MARK: - 商品选择器

    func togglePicker() {
        let open = !state.pickerOpen
        state.pickerOpen = open
        state.optionsError = nil
        if open && state.options.isEmpty && !state.optionsLoading {
            loadOptions(reset: true)
        }
    }

    func closePicker() {
        state.pickerOpen = false
    }

    func updateOptionsKeyword(_ value: String) {
        if state.optionsKeyword == value { return }
        state.optionsKeyword = value
        optionsDebounceTask?.cancel()
        optionsDebounceTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: WishCreateViewModel.optionsDebounceNs)
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.optionsDebounceTask = nil
            self.loadOptions(reset: true)
        }
    }

    func submitOptionsSearch() {
        optionsDebounceTask?.cancel()
        loadOptions(reset: true)
    }

    func clearOptionsKeyword() {
        if state.optionsKeyword.isEmpty { return }
        optionsDebounceTask?.cancel()
        state.optionsKeyword = ""
        loadOptions(reset: true)
    }

    func retryOptions() {
        loadOptions(reset: true)
    }

    func loadMoreOptions() {
        loadOptions(reset: false)
    }

    private func loadOptions(reset: Bool) {
        let trimmed = state.optionsKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyword: String? = trimmed.isEmpty ? nil : trimmed
        if reset {
            optionsDebounceTask?.cancel()
            optionsTask?.cancel()
            optionsRequestSeq += 1
            let seq = optionsRequestSeq
            state.optionsLoading = true
            state.optionsLoadingMore = false
            state.optionsError = nil
            state.optionsLoadMoreError = nil
            optionsTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let page = try await WishAPI.wishOptions(
                        keyword: keyword,
                        pageNo: 1,
                        pageSize: WishConst.optionPageSize
                    )
                    if Task.isCancelled || seq != self.optionsRequestSeq { return }
                    let incoming = (page.list ?? []).filter {
                        $0.id > 0 && $0.productAvailable != false
                    }
                    self.state.options = WishLogic.mergeOptions(existing: [], incoming: incoming)
                    self.state.optionsTotal = page.total ?? 0
                    self.state.optionsPageNo = 1
                    self.state.optionsLoading = false
                    self.state.optionsError = nil
                } catch {
                    if Task.isCancelled || error is CancellationError { return }
                    if seq != self.optionsRequestSeq { return }
                    self.state.optionsLoading = false
                    self.state.optionsError = error.localizedDescription
                }
            }
        } else {
            if state.optionsLoading || state.optionsLoadingMore { return }
            if state.options.isEmpty || Int64(state.options.count) >= state.optionsTotal { return }
            let seq = optionsRequestSeq
            let nextPage = state.optionsPageNo + 1
            state.optionsLoadingMore = true
            state.optionsLoadMoreError = nil
            optionsTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let page = try await WishAPI.wishOptions(
                        keyword: keyword,
                        pageNo: nextPage,
                        pageSize: WishConst.optionPageSize
                    )
                    if Task.isCancelled || seq != self.optionsRequestSeq { return }
                    let incoming = (page.list ?? []).filter {
                        $0.id > 0 && $0.productAvailable != false
                    }
                    self.state.options = WishLogic.mergeOptions(existing: self.state.options, incoming: incoming)
                    self.state.optionsTotal = page.total ?? self.state.optionsTotal
                    self.state.optionsPageNo = nextPage
                    self.state.optionsLoadingMore = false
                    self.state.optionsLoadMoreError = nil
                } catch {
                    if Task.isCancelled || error is CancellationError { return }
                    if seq != self.optionsRequestSeq { return }
                    self.state.optionsLoadingMore = false
                    self.state.optionsLoadMoreError = error.localizedDescription
                }
            }
        }
    }

    /// 选中商品：立即拉商品详情；切换商品清空已选 SKU / 履约 / 门店并重新校验
    func selectOption(_ option: WishOptionItem) {
        if state.productDetailLoading { return }
        if state.form.spuId == option.id && !state.form.skus.isEmpty {
            state.pickerOpen = false
            state.optionsError = nil
            return
        }
        productTask?.cancel()
        productRequestSeq += 1
        let requestId = productRequestSeq
        state.productDetailLoading = true
        state.optionsError = nil
        productTask = Task { [weak self] in
            guard let self else { return }
            do {
                let detail = try await MallAPI.spuDetail(id: option.id)
                if Task.isCancelled || requestId != self.productRequestSeq { return }
                self.storesTask?.cancel()
                self.storesSeq += 1
                self.state.form = WishLogic.applyProductDetail(
                    form: self.state.form,
                    detail: detail,
                    fallbackPriceFen: option.price
                )
                self.state.pickerOpen = false
                self.state.productDetailLoading = false
                self.state.optionsError = nil
                self.ensureDeliveryDataLoaded()
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                if requestId != self.productRequestSeq { return }
                self.state.productDetailLoading = false
                self.state.optionsError = error.localizedDescription
            }
        }
    }

    // MARK: - SKU / 履约 / 地址 / 门店

    func selectSku(_ skuId: Int64) {
        guard let sku = state.form.skus.first(where: { $0.id == skuId }) else { return }
        if !WishLogic.skuSelectable(sku) { return }
        if state.form.selectedSkuId == skuId { return }
        state.form.selectedSkuId = skuId
    }

    func selectDeliveryType(_ type: Int) {
        let form = state.form
        let allowed = WishLogic.availableDeliveryTypes(form.deliveryTypes, productType: form.productType)
        if !allowed.contains(type) { return }
        // 仅一种可用履约方式时直接选中并锁定
        if allowed.count <= 1 {
            if state.form.selectedDeliveryType != type {
                state.form.selectedDeliveryType = type
                ensureDeliveryDataLoaded()
            }
            return
        }
        if form.selectedDeliveryType == type { return }
        state.form.selectedDeliveryType = type
        switch type {
        case WishConst.deliveryExpress:
            if !state.form.addressLoaded || state.form.addressError != nil {
                loadAddresses()
            }
        case WishConst.deliveryPickUp:
            if !state.form.pickUpStoresLoaded || state.form.pickUpStoresError != nil {
                loadPickUpStores()
            }
        default:
            break
        }
    }

    private func ensureDeliveryDataLoaded() {
        switch state.form.selectedDeliveryType {
        case WishConst.deliveryExpress:
            if !state.form.addressLoaded {
                loadAddresses()
            }
        case WishConst.deliveryPickUp:
            if !state.form.pickUpStoresLoaded {
                loadPickUpStores()
            }
        default:
            break
        }
    }

    func loadAddresses() {
        if state.form.addressLoading { return }
        addressTask?.cancel()
        addressSeq += 1
        let seq = addressSeq
        state.form.addressLoading = true
        state.form.addressError = nil
        addressTask = Task { [weak self] in
            guard let self else { return }
            do {
                let list = try await AddressAPI.list()
                if Task.isCancelled || seq != self.addressSeq { return }
                let picked = WishLogic.pickDefaultAddress(list)
                self.state.form.address = picked
                self.state.form.addressLoading = false
                self.state.form.addressLoaded = true
                self.state.form.addressError = nil
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                if seq != self.addressSeq { return }
                self.state.form.addressLoading = false
                self.state.form.addressLoaded = true
                self.state.form.addressError = error.localizedDescription
            }
        }
    }

    /// 从地址管理页返回时刷新默认地址
    func onAddressPageReturned() {
        if state.form.selectedDeliveryType == WishConst.deliveryExpress {
            loadAddresses()
        }
    }

    func loadPickUpStores() {
        if state.form.pickUpStoresLoading { return }
        storesTask?.cancel()
        storesSeq += 1
        let seq = storesSeq
        state.form.pickUpStoresLoading = true
        state.form.pickUpStoresError = nil
        storesTask = Task { [weak self] in
            guard let self else { return }
            do {
                let all = try await WishAPI.pickUpStoreList()
                if Task.isCancelled || seq != self.storesSeq { return }
                let allowedIds = self.state.form.pickUpStoreIds
                let filtered = WishLogic.filterPickUpStores(all: all, allowedIds: allowedIds)
                self.state.form.pickUpStores = filtered
                self.state.form.pickUpStoresLoading = false
                self.state.form.pickUpStoresLoaded = true
                self.state.form.pickUpStoresError = nil
                if let selected = self.state.form.selectedPickUpStoreId,
                   !filtered.contains(where: { $0.id == selected }) {
                    self.state.form.selectedPickUpStoreId = nil
                }
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                if seq != self.storesSeq { return }
                self.state.form.pickUpStoresLoading = false
                self.state.form.pickUpStoresLoaded = true
                self.state.form.pickUpStoresError = error.localizedDescription
            }
        }
    }

    func selectPickUpStore(_ storeId: Int64) {
        if !state.form.pickUpStores.contains(where: { $0.id == storeId }) { return }
        state.form.selectedPickUpStoreId = storeId
    }

    // MARK: - 说明 / 提交

    func updateNote(_ value: String) {
        let clipped = String(value.prefix(WishConst.noteMaxLength))
        if state.form.note == clipped { return }
        state.form.note = clipped
    }

    func submit(
        onCreated: @escaping (Int64) -> Void,
        onUpdated: @escaping (Int64) -> Void
    ) {
        if state.submitting || state.productDetailLoading || state.initialLoading { return }
        if let invalid = WishLogic.formInvalidReason(state.form) {
            state.error = invalid
            return
        }
        guard let spuId = state.form.spuId,
              let skuId = state.form.selectedSkuId,
              let deliveryType = state.form.selectedDeliveryType else { return }
        let pickUpStoreId: Int64? = deliveryType == WishConst.deliveryPickUp
            ? state.form.selectedPickUpStoreId
            : nil
        let note = state.form.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let editId = state.editId
        state.submitting = true
        state.error = nil
        submitTask?.cancel()
        submitTask = Task { [weak self] in
            guard let self else { return }
            do {
                if let targetEditId = editId {
                    let req = WishUpdateReq(
                        id: targetEditId,
                        spuId: spuId,
                        skuId: skuId,
                        deliveryType: deliveryType,
                        pickUpStoreId: pickUpStoreId,
                        note: note
                    )
                    _ = try await WishAPI.update(req)
                    if Task.isCancelled { return }
                    self.state.submitting = false
                    onUpdated(targetEditId)
                } else {
                    let req = WishCreateReq(
                        spuId: spuId,
                        skuId: skuId,
                        deliveryType: deliveryType,
                        pickUpStoreId: pickUpStoreId,
                        note: note
                    )
                    let newId = try await WishAPI.create(req)
                    if Task.isCancelled { return }
                    self.state.submitting = false
                    onCreated(newId)
                }
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                // 审核拒绝/校验失败：统一错误提示，不清空用户输入，可修改重试
                self.state.submitting = false
                self.state.error = error.localizedDescription
            }
        }
    }

    func clearError() {
        state.error = nil
    }
}
