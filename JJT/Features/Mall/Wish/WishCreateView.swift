import Foundation
import SwiftUI

/// 发起 / 编辑心愿页（准订单表单）：
/// 商品选择（全量上架商品分页搜索）→ SKU 规格（多规格必选）→ 履约方式（快递默认地址 / 自提门店过滤）
/// → 1-80 字说明实时计数 → 实时心愿卡预览 → 底部发布/保存。
struct WishCreateView: View {

    var editId: Int64?
    var onBack: (() -> Void)?
    var onCreated: ((Int64) -> Void)?
    var onUpdated: ((Int64) -> Void)?

    @StateObject private var vm = WishCreateViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var showAddress = false

    init(
        editId: Int64? = nil,
        onBack: (() -> Void)? = nil,
        onCreated: ((Int64) -> Void)? = nil,
        onUpdated: ((Int64) -> Void)? = nil
    ) {
        self.editId = editId
        self.onBack = onBack
        self.onCreated = onCreated
        self.onUpdated = onUpdated
    }

    private var headerTitle: String {
        if vm.state.editId != nil || ((editId ?? 0) > 0) { return "编辑心愿" }
        return "发起心愿"
    }

    private var previewNoteText: String {
        let trimmed = vm.state.form.note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "写下一句心愿说明，卡片会在这里同步显示。" : trimmed
    }

    var body: some View {
        ZStack {
            WishPageBackground()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                WishSimpleHeader(title: headerTitle, onBack: handleBack)
                contentArea
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if vm.state.loadError == nil && !vm.state.initialLoading {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    WishSubmitBar(state: vm.state, onSubmit: handleSubmit)
                }
            }

            toastOverlay
        }
        .onAppear {
            vm.start(editId: editId)
        }
        .onChange(of: vm.state.error) { _, newError in
            guard let newError, !newError.isEmpty else { return }
            showToast(newError)
            vm.clearError()
        }
        .fullScreenCover(isPresented: $showAddress, onDismiss: {
            vm.onAddressPageReturned()
        }) {
            AddressListView()
        }
    }

    // MARK: - 主区

    @ViewBuilder
    private var contentArea: some View {
        if vm.state.initialLoading {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                WishSpinner(size: 24, color: WishColors.acid)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let loadErr = vm.state.loadError {
            WishCreateLoadError(
                message: loadErr,
                onBack: handleBack,
                onRetry: { vm.retryLoadEdit() }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            formScroll
        }
    }

    private var formScroll: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                formSection
                if vm.state.form.spuId != nil {
                    previewSection
                }
                Spacer().frame(height: 24)
            }
            .padding(.bottom, 112)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var formSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            CreateSectionTitle(title: "想要什么")
            Spacer().frame(height: 13)
            ProductPickerCard(
                form: vm.state.form,
                detailLoading: vm.state.productDetailLoading,
                onTogglePicker: { vm.togglePicker() }
            )
            if vm.state.pickerOpen {
                ProductPickerPanel(
                    state: vm.state,
                    onUpdateKeyword: { vm.updateOptionsKeyword($0) },
                    onSubmitSearch: { vm.submitOptionsSearch() },
                    onClearKeyword: { vm.clearOptionsKeyword() },
                    onRetry: { vm.retryOptions() },
                    onLoadMore: { vm.loadMoreOptions() },
                    onSelectOption: { vm.selectOption($0) }
                )
                .padding(.top, 10)
            }
            if vm.state.form.spuId != nil {
                Spacer().frame(height: 18)
                SkuSection(form: vm.state.form, onSelectSku: { vm.selectSku($0) })
                Spacer().frame(height: 18)
                DeliverySection(
                    form: vm.state.form,
                    onSelectDelivery: { vm.selectDeliveryType($0) },
                    onRetryAddress: { vm.loadAddresses() },
                    onRetryStores: { vm.loadPickUpStores() },
                    onSelectStore: { vm.selectPickUpStore($0) },
                    onGoAddress: { showAddress = true }
                )
            }
            Spacer().frame(height: 24)
            NoteSection(note: vm.state.form.note, onNoteChange: { vm.updateNote($0) })
        }
        .padding(.horizontal, 18)
        .padding(.top, 24)
    }

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            CreateSectionTitle(title: "心愿预览")
            Spacer().frame(height: 13)
            WishCardView(
                productName: vm.state.form.spuName,
                picUrl: WishLogic.previewPicUrl(vm.state.form),
                priceFen: WishLogic.formPriceFen(vm.state.form),
                note: previewNoteText,
                ownerName: vm.state.currentUserName,
                ownerAvatar: vm.state.currentUserAvatar,
                ownerCity: vm.state.currentUserCity,
                status: WishConst.statusOpen,
                isCurrent: true,
                showExpandHint: false
            )
        }
        .padding(.horizontal, 18)
        .padding(.top, 24)
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let toast {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Text(toast)
                    .font(.system(size: 13))
                    .foregroundStyle(WishColors.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(WishColors.panel.opacity(0.96))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(WishColors.acid, lineWidth: 1))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 84)
                    .transition(.opacity)
            }
            .allowsHitTesting(false)
        }
    }

    // MARK: - 交互

    private func handleBack() {
        if let handler = onBack {
            handler()
        } else {
            dismiss()
        }
    }

    private func handleSubmit() {
        vm.submit(
            onCreated: { newId in
                if let handler = onCreated {
                    handler(newId)
                } else {
                    dismiss()
                }
            },
            onUpdated: { updatedId in
                if let handler = onUpdated {
                    handler(updatedId)
                } else {
                    dismiss()
                }
            }
        )
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation { toast = text }
        toastTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 2_000_000_000)
            } catch {
                return
            }
            withAnimation { toast = nil }
        }
    }
}

// MARK: - 通用标题

private struct CreateSectionTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(WishColors.ink)
            .lineLimit(1)
    }
}

// MARK: - 商品选择

private struct ProductPickerCard: View {
    let form: WishFormState
    let detailLoading: Bool
    let onTogglePicker: () -> Void

    private var hasProduct: Bool { form.spuId != nil }

    private var displayName: String {
        let trimmed = form.spuName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "心愿好物" : form.spuName
    }

    var body: some View {
        Button {
            if !detailLoading { onTogglePicker() }
        } label: {
            HStack(spacing: 12) {
                if hasProduct {
                    WishProductImage(
                        picUrl: WishLogic.previewPicUrl(form),
                        contentDescription: form.spuName,
                        iconSize: 22
                    )
                    .frame(width: 62, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    VStack(alignment: .leading, spacing: 0) {
                        Text(displayName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(WishColors.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer().frame(height: 6)
                        Text(WishLogic.formatWishPrice(WishLogic.formPriceFen(form)))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(WishColors.acidBright)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ZStack {
                        Circle().fill(WishColors.panelDeep)
                        LucideIcon(name: "ic_lucide_plus", size: 22, color: WishColors.acid)
                    }
                    .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 0) {
                        Text("添加商品")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(WishColors.ink)
                            .lineLimit(1)
                        Spacer().frame(height: 6)
                        Text("从商城商品中选择一件心愿好物")
                            .font(.system(size: 10))
                            .foregroundStyle(WishColors.muted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if detailLoading {
                    WishSpinner(size: 16, color: WishColors.acid)
                } else {
                    LucideIcon(name: "ic_lucide_chevron_right", size: 18, color: WishColors.acid)
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            .background(WishColors.panel)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(WishColors.line, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(detailLoading)
        .accessibilityLabel(hasProduct ? "更换心愿商品" : "添加商品")
    }
}

private struct ProductPickerPanel: View {
    let state: WishCreateUiState
    let onUpdateKeyword: (String) -> Void
    let onSubmitSearch: () -> Void
    let onClearKeyword: () -> Void
    let onRetry: () -> Void
    let onLoadMore: () -> Void
    let onSelectOption: (WishOptionItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            searchRow
            if let optionsErr = state.optionsError {
                Text(optionsErr)
                    .font(.system(size: 10.5))
                    .foregroundStyle(WishColors.danger)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 8)
            }
            Spacer().frame(height: 8)
            panelBody
        }
        .padding(10)
        .background(WishColors.panelDeep)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(WishColors.line, lineWidth: 1))
    }

    private var searchRow: some View {
        HStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_search", size: 15, color: WishColors.acidBright)
            Spacer().frame(width: 8)
            ZStack(alignment: .leading) {
                Text("搜索商品")
                    .font(.system(size: 11))
                    .foregroundStyle(WishColors.hint)
                    .lineLimit(1)
                    .opacity(state.optionsKeyword.isEmpty ? 1 : 0)
                    .allowsHitTesting(false)
                TextField("", text: Binding(
                    get: { state.optionsKeyword },
                    set: { onUpdateKeyword($0) }
                ))
                .font(.system(size: 11))
                .foregroundStyle(WishColors.ink)
                .tint(WishColors.acidBright)
                .submitLabel(.search)
                .onSubmit { onSubmitSearch() }
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if state.productDetailLoading {
                Spacer().frame(width: 6)
                WishSpinner(size: 15, color: WishColors.acid)
            }
            if !state.optionsKeyword.isEmpty {
                Spacer().frame(width: 4)
                Button(action: onClearKeyword) {
                    ZStack {
                        Color.clear
                        LucideIcon(name: "ic_lucide_x", size: 14, color: WishColors.muted)
                    }
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background(WishColors.bg)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(WishColors.line, lineWidth: 1))
    }

    @ViewBuilder
    private var panelBody: some View {
        if state.optionsLoading && state.options.isEmpty {
            WishSpinner(size: 20, color: WishColors.acid)
                .frame(maxWidth: .infinity, minHeight: 64)
        } else if state.optionsError != nil && state.options.isEmpty {
            Button(action: onRetry) {
                Text("加载失败，点击重试")
                    .font(.system(size: 11))
                    .foregroundStyle(WishColors.acidBright)
                    .lineLimit(1)
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("重试加载商品")
            .frame(maxWidth: .infinity, minHeight: 64)
        } else if state.options.isEmpty {
            Text("没有找到商品")
                .font(.system(size: 11))
                .foregroundStyle(WishColors.muted)
                .frame(maxWidth: .infinity, minHeight: 64)
        } else {
            VStack(spacing: 8) {
                ForEach(state.options) { option in
                    optionRow(option)
                }
                loadMoreRow
            }
        }
    }

    @ViewBuilder
    private var loadMoreRow: some View {
        if state.optionsHasMore || state.optionsLoadingMore || state.optionsLoadMoreError != nil {
            Button {
                if !state.optionsLoadingMore { onLoadMore() }
            } label: {
                Group {
                    if state.optionsLoadingMore {
                        WishSpinner(size: 16, color: WishColors.acid)
                    } else if state.optionsLoadMoreError != nil {
                        Text("加载失败，点击重试")
                            .font(.system(size: 11))
                            .foregroundStyle(WishColors.danger)
                            .lineLimit(1)
                    } else {
                        Text("加载更多")
                            .font(.system(size: 11))
                            .foregroundStyle(WishColors.acidBright)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(state.optionsLoadingMore)
            .accessibilityLabel("加载更多商品")
        }
    }

    private func optionRow(_ option: WishOptionItem) -> some View {
        let selected = state.form.spuId == option.id
        let rawName = option.name ?? ""
        let trimmedName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = trimmedName.isEmpty ? "商品" : rawName
        return Button {
            if !state.productDetailLoading { onSelectOption(option) }
        } label: {
            HStack(spacing: 10) {
                WishProductImage(
                    picUrl: option.picUrl,
                    contentDescription: option.name,
                    iconSize: 20
                )
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 6))

                VStack(alignment: .leading, spacing: 5) {
                    Text(displayName)
                        .font(.system(size: 11))
                        .foregroundStyle(WishColors.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(WishLogic.formatWishPrice(option.price))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(WishColors.acidBright)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if selected {
                    LucideIcon(name: "ic_lucide_check", size: 17, color: WishColors.acid)
                }
            }
            .padding(7)
            .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
            .background(selected ? WishColors.panelRaised : WishColors.optionBg)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(selected ? WishColors.acid : Color.clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(state.productDetailLoading)
        .accessibilityLabel("选择\(displayName)")
    }
}

// MARK: - SKU 规格

private struct SkuSection: View {
    let form: WishFormState
    let onSelectSku: (Int64) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("选择规格")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(WishColors.ink)
                    .lineLimit(1)
                if form.skus.count > 1 {
                    Text(form.selectedSkuId == nil ? "请选择具体规格" : "已选择规格")
                        .font(.system(size: 10))
                        .foregroundStyle(form.selectedSkuId == nil ? WishColors.danger : WishColors.muted)
                        .lineLimit(1)
                }
            }
            Spacer().frame(height: 10)
            if form.skus.isEmpty {
                Text("该商品暂无可选规格")
                    .font(.system(size: 12))
                    .foregroundStyle(WishColors.danger)
            } else {
                VStack(spacing: 8) {
                    ForEach(form.skus) { sku in
                        skuRow(sku)
                    }
                }
            }
        }
    }

    private func skuRow(_ sku: SpuDetailSku) -> some View {
        let selected = form.selectedSkuId == sku.id
        let selectable = WishLogic.skuSelectable(sku)
        let specText = WishLogic.formatSkuSpec(sku)
        let stockValue = sku.stock.map { String($0) } ?? "-"
        let stockText = "库存 \(stockValue)"
        return Button {
            if !selected && selectable { onSelectSku(sku.id) }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(specText)
                        .font(.system(size: 12, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selectable ? WishColors.ink : WishColors.dim)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if !selectable {
                        Spacer().frame(height: 3)
                        Text("已售罄")
                            .font(.system(size: 10))
                            .foregroundStyle(WishColors.danger)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(WishLogic.formatWishPrice(sku.price))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(WishColors.acidBright)
                        .lineLimit(1)
                    Text(stockText)
                        .font(.system(size: 10))
                        .foregroundStyle(WishColors.muted)
                        .lineLimit(1)
                }

                if selected {
                    LucideIcon(name: "ic_lucide_check", size: 15, color: WishColors.acid)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(selected ? WishColors.panelRaised : WishColors.panelDeep)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(selected ? WishColors.acid : WishColors.line, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(selected || !selectable)
        .accessibilityLabel("选择规格\(specText)")
    }
}

// MARK: - 履约方式

private struct DeliverySection: View {
    let form: WishFormState
    let onSelectDelivery: (Int) -> Void
    let onRetryAddress: () -> Void
    let onRetryStores: () -> Void
    let onSelectStore: (Int64) -> Void
    let onGoAddress: () -> Void

    private var allowedTypes: [Int] {
        WishLogic.availableDeliveryTypes(form.deliveryTypes, productType: form.productType)
    }

    private var optionTypes: [Int] {
        [WishConst.deliveryExpress, WishConst.deliveryPickUp].filter { allowedTypes.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("履约方式")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(WishColors.ink)
                    .lineLimit(1)
                if allowedTypes.count == 1 {
                    Text("仅支持\(WishLogic.deliveryTypeLabel(allowedTypes[0]))")
                        .font(.system(size: 10))
                        .foregroundStyle(WishColors.muted)
                        .lineLimit(1)
                }
            }
            Spacer().frame(height: 10)
            if allowedTypes.isEmpty {
                Text("该商品暂不支持快递或自提，无法发起心愿")
                    .font(.system(size: 12))
                    .foregroundStyle(WishColors.danger)
            } else {
                HStack(spacing: 8) {
                    ForEach(optionTypes, id: \.self) { type in
                        deliveryButton(type)
                    }
                }
                Spacer().frame(height: 10)
                if form.selectedDeliveryType == WishConst.deliveryExpress {
                    ExpressAddressBlock(
                        form: form,
                        onRetry: onRetryAddress,
                        onGoAddress: onGoAddress
                    )
                } else if form.selectedDeliveryType == WishConst.deliveryPickUp {
                    PickUpStoreBlock(
                        form: form,
                        onRetry: onRetryStores,
                        onSelectStore: onSelectStore
                    )
                }
            }
        }
    }

    private func deliveryButton(_ type: Int) -> some View {
        let selected = form.selectedDeliveryType == type
        let label = WishLogic.deliveryTypeLabel(type)
        return Button {
            if !selected { onSelectDelivery(type) }
        } label: {
            Text(label)
                .font(.system(size: 12, weight: selected ? .bold : .regular))
                .foregroundStyle(selected ? WishColors.bg : WishColors.ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(selected ? WishColors.acid : WishColors.panelDeep)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(selected ? WishColors.acidBright : WishColors.line, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(selected)
        .accessibilityLabel("选择\(label)")
    }
}

private struct ExpressAddressBlock: View {
    let form: WishFormState
    let onRetry: () -> Void
    let onGoAddress: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("收货地址（快递）")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(WishColors.muted)
                .lineLimit(1)
            Spacer().frame(height: 8)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WishColors.panelDeep)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(WishColors.line, lineWidth: 1))
    }

    @ViewBuilder
    private var content: some View {
        if form.addressLoading {
            loadingRow
        } else if let addrError = form.addressError {
            VStack(alignment: .leading, spacing: 10) {
                Text("默认收货地址加载失败：\(addrError)")
                    .font(.system(size: 11))
                    .foregroundStyle(WishColors.danger)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    SmallActionButton(label: "重试", filled: false, action: onRetry)
                    SmallActionButton(label: "去完善地址", filled: true, action: onGoAddress)
                }
            }
        } else if let addr = form.address {
            addressContent(addr)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("暂无默认收货地址，请先完善默认地址")
                    .font(.system(size: 12))
                    .foregroundStyle(WishColors.danger)
                    .multilineTextAlignment(.leading)
                SmallActionButton(label: "去完善地址", filled: true, action: onGoAddress)
            }
        }
    }

    private var loadingRow: some View {
        HStack(spacing: 8) {
            WishSpinner(size: 16, color: WishColors.acid)
            Text("正在加载默认收货地址…")
                .font(.system(size: 11))
                .foregroundStyle(WishColors.muted)
                .lineLimit(1)
        }
    }

    private func addressContent(_ addr: AddressInfo) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(addr.name ?? "")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(WishColors.ink)
                    .lineLimit(1)
                Text(addr.mobile ?? "")
                    .font(.system(size: 11))
                    .foregroundStyle(WishColors.body)
                    .lineLimit(1)
            }
            Spacer().frame(height: 4)
            Text(WishLogic.fullAddressText(addr).isEmpty ? "—" : WishLogic.fullAddressText(addr))
                .font(.system(size: 11))
                .foregroundStyle(WishColors.muted)
                .multilineTextAlignment(.leading)
            if !WishLogic.isAddressComplete(addr) {
                Spacer().frame(height: 6)
                Text("默认收货地址信息不完整，请先完善")
                    .font(.system(size: 11))
                    .foregroundStyle(WishColors.danger)
                    .multilineTextAlignment(.leading)
            }
            Spacer().frame(height: 10)
            HStack(alignment: .center, spacing: 8) {
                Text("发布时按默认收货地址保存快照")
                    .font(.system(size: 10))
                    .foregroundStyle(WishColors.dim)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onGoAddress) {
                    Text("去完善地址")
                        .font(.system(size: 10))
                        .foregroundStyle(WishColors.acidBright)
                        .lineLimit(1)
                        .frame(minHeight: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("去完善地址")
            }
        }
    }
}

private struct PickUpStoreBlock: View {
    let form: WishFormState
    let onRetry: () -> Void
    let onSelectStore: (Int64) -> Void

    private var selectedStore: PickUpStore? {
        guard let selectedId = form.selectedPickUpStoreId else { return nil }
        return form.pickUpStores.first { $0.id == selectedId }
    }

    private var hasValidStoreSelection: Bool { selectedStore != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("自提门店")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(WishColors.muted)
                .lineLimit(1)
            Spacer().frame(height: 8)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WishColors.panelDeep)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(WishColors.line, lineWidth: 1))
    }

    @ViewBuilder
    private var content: some View {
        if form.pickUpStoresLoading {
            loadingRow
        } else if let storeError = form.pickUpStoresError {
            VStack(alignment: .leading, spacing: 10) {
                Text("自提门店加载失败：\(storeError)")
                    .font(.system(size: 11))
                    .foregroundStyle(WishColors.danger)
                    .multilineTextAlignment(.leading)
                SmallActionButton(label: "重试", filled: false, action: onRetry)
            }
        } else if form.pickUpStoreIds.isEmpty || form.pickUpStores.isEmpty {
            Text("该商品暂无可用的自提门店，无法选择自提")
                .font(.system(size: 12))
                .foregroundStyle(WishColors.danger)
                .multilineTextAlignment(.leading)
        } else {
            storeList
        }
    }

    private var loadingRow: some View {
        HStack(spacing: 8) {
            WishSpinner(size: 16, color: WishColors.acid)
            Text("正在加载自提门店…")
                .font(.system(size: 11))
                .foregroundStyle(WishColors.muted)
                .lineLimit(1)
        }
    }

    private var storeList: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let picked = selectedStore {
                Text("已选门店：\(storeDisplayName(picked))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(WishColors.acidBright)
                    .lineLimit(1)
            }
            ForEach(form.pickUpStores) { store in
                storeRow(store)
            }
            if !hasValidStoreSelection {
                Text("请选择自提门店")
                    .font(.system(size: 11))
                    .foregroundStyle(WishColors.danger)
                    .lineLimit(1)
            }
        }
    }

    private func storeDisplayName(_ store: PickUpStore) -> String {
        let raw = store.name ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "门店" : raw
    }

    private func storeRow(_ store: PickUpStore) -> some View {
        let selected = form.selectedPickUpStoreId == store.id
        let displayName = storeDisplayName(store)
        let address = [store.areaName, store.detailAddress]
            .compactMap { $0 }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: " ")
        let hours = WishLogic.pickupStoreHours(store)
        return Button {
            onSelectStore(store.id)
        } label: {
            HStack(alignment: .top, spacing: 0) {
                ZStack {
                    Circle()
                        .fill(selected ? WishColors.acid : Color.clear)
                    Circle()
                        .stroke(selected ? WishColors.acid : WishColors.line, lineWidth: 1)
                    if selected {
                        LucideIcon(name: "ic_lucide_check", size: 10, color: WishColors.bg)
                    }
                }
                .frame(width: 16, height: 16)
                .padding(.top, 2)
                Spacer().frame(width: 10)
                VStack(alignment: .leading, spacing: 0) {
                    Text(displayName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(WishColors.ink)
                        .lineLimit(1)
                    Spacer().frame(height: 3)
                    Text(address.isEmpty ? "—" : address)
                        .font(.system(size: 11))
                        .foregroundStyle(WishColors.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let hours {
                        Spacer().frame(height: 3)
                        Text(hours)
                            .font(.system(size: 10))
                            .foregroundStyle(WishColors.dim)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(selected ? WishColors.panelRaised : WishColors.panel)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(selected ? WishColors.acid : WishColors.line, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("选择门店\(displayName)")
    }
}

private struct SmallActionButton: View {
    let label: String
    let filled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: filled ? .semibold : .regular))
                .foregroundStyle(filled ? WishColors.bg : WishColors.ink)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(filled ? WishColors.acid : WishColors.panelDeep)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(filled ? WishColors.acidBright : WishColors.line, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - 说明 / 提交

private struct NoteSection: View {
    let note: String
    let onNoteChange: (String) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("写下心愿")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(WishColors.ink)
                .lineLimit(1)
            Spacer().frame(height: 13)
            ZStack(alignment: .topLeading) {
                if note.isEmpty {
                    Text("一句话说说，为什么想要它")
                        .font(.system(size: 12))
                        .foregroundStyle(WishColors.hint)
                        .padding(.leading, 5)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(
                    get: { note },
                    set: { onNoteChange($0) }
                ))
                .font(.system(size: 12))
                .foregroundStyle(WishColors.ink)
                .tint(WishColors.acidBright)
                .scrollContentBackground(.hidden)
                .background(Color.clear)
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
                .focused($focused)
            }
            .padding(.horizontal, 9)
            .padding(.top, 6)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(WishColors.fieldBg)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(focused ? WishColors.acidBright : WishColors.line, lineWidth: 1)
            )
            .overlay(alignment: .bottomTrailing) {
                Text("\(note.count) / \(WishConst.noteMaxLength)")
                    .font(.system(size: 9))
                    .foregroundStyle(WishColors.muted)
                    .lineLimit(1)
                    .padding(.trailing, 14)
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct WishSubmitBar: View {
    let state: WishCreateUiState
    let onSubmit: () -> Void

    private var visualEnabled: Bool { state.canSubmit || state.submitting }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(WishColors.line)
                .frame(height: 1)
            Button {
                if state.canSubmit { onSubmit() }
            } label: {
                HStack(spacing: 7) {
                    if state.submitting {
                        WishSpinner(size: 17, color: WishColors.bg)
                    } else {
                        LucideIcon(
                            name: "ic_lucide_shopping_bag",
                            size: 17,
                            color: visualEnabled ? WishColors.bg : WishColors.hint
                        )
                    }
                    Text(state.isEdit ? "保存更改" : "发布心愿")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(visualEnabled ? WishColors.bg : WishColors.hint)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(visualEnabled ? WishColors.acid : WishColors.disabledBg)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(visualEnabled ? WishColors.acidBright : WishColors.disabledLine, lineWidth: 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!state.canSubmit)
            .accessibilityLabel(state.isEdit ? "保存更改" : "发布心愿")
            .padding(.horizontal, 18)
            .padding(.top, 11)
            .padding(.bottom, 18)
        }
        .background(WishColors.bg.ignoresSafeArea(edges: .bottom))
    }
}

private struct WishCreateLoadError: View {
    let message: String
    let onBack: () -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(WishColors.muted)
                .multilineTextAlignment(.center)
                .lineLimit(4)
            HStack(spacing: 10) {
                SmallActionButton(label: "返回", filled: false, action: onBack)
                SmallActionButton(label: "重试", filled: true, action: onRetry)
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
