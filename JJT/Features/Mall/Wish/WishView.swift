import Foundation
import SwiftUI

/// 心软的神（心愿）主页面：公开心愿墙（每批 5 张轮播）/ 我的心愿 / 详情层 / 取消删除确认。
/// 视觉按 v258 最终紫色/酸绿主题覆盖与安卓 `WishScreen.kt` / `WishUi.kt`；不显示商品 tag 与收货隐私。
struct WishView: View {

    var initialView: WishViewMode
    var initialWishId: Int64?
    var onBack: (() -> Void)?
    var onHelpClick: ((WishInfo) -> Void)?
    var onShareClick: ((WishInfo) -> Void)?

    @StateObject private var vm = WishViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var createRoute: WishCreateRoute?
    @State private var suppressCreateDismissRefresh = false
    @State private var productRoute: WishProductRoute?
    @State private var rechargeRoute: WishRechargeRoute?
    @State private var rechargeOriginWishId: Int64?
    @State private var orderRoute: WishOrderRoute?
    @State private var shareWish: WishInfo?
    @State private var chatRoute: WishChatRoute?

    init(
        initialView: WishViewMode = .all,
        initialWishId: Int64? = nil,
        onBack: (() -> Void)? = nil,
        onHelpClick: ((WishInfo) -> Void)? = nil,
        onShareClick: ((WishInfo) -> Void)? = nil
    ) {
        self.initialView = initialView
        self.initialWishId = initialWishId
        self.onBack = onBack
        self.onHelpClick = onHelpClick
        self.onShareClick = onShareClick
    }

    var body: some View {
        ZStack {
            WishPageBackground()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                WishWallHeader(
                    isMineActive: vm.state.view == .mine,
                    onBack: handleBack,
                    onCreate: openCreate,
                    onMine: handleMineTap
                )
                if vm.state.view == .all {
                    WishWallContent(
                        state: vm.state,
                        onOpenDetail: { vm.openDetail($0) },
                        onIndexChanged: { vm.onWallIndexChanged($0) },
                        onNextBatch: { vm.nextBatch() },
                        onRetry: { vm.loadWallBatch(vm.state.wallBatch) },
                        onCreateClick: openCreate
                    )
                } else {
                    MyWishesContent(
                        state: vm.state,
                        onOpenDetail: { vm.openDetail($0) },
                        onEditClick: { createRoute = WishCreateRoute(editId: $0) },
                        onCancelClick: { vm.requestCancel($0) },
                        onDeleteClick: { vm.requestDelete($0) },
                        onCreateClick: openCreate,
                        onRefresh: { vm.refreshCurrentView() },
                        onLoadMore: { vm.loadMyMore() },
                        onRetryLoadMore: { vm.retryMyLoadMore() }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if vm.state.detailLoading && vm.state.detail == nil {
                detailLoadingOverlay
            }

            if let wish = vm.state.detail {
                WishDetailOverlay(
                    wish: wish,
                    currentUserId: vm.state.currentUserId,
                    onClose: { vm.closeDetail() },
                    onEdit: { createRoute = WishCreateRoute(editId: wish.id) },
                    onCancel: { vm.requestCancel(wish) },
                    onDelete: { vm.requestDelete(wish) },
                    onHelp: { handleHelp(wish) },
                    onShare: { handleShare(wish) },
                    onProduct: { openProduct(wish) },
                    onOrder: { handleOrder(wish) }
                )
            }

            if vm.state.payment.visible {
                WishPaymentOverlay(
                    state: vm.state.payment,
                    onDismiss: { vm.dismissPayment() },
                    onRetry: { vm.retryPayment() },
                    onConfirm: { vm.confirmPayment() },
                    onRecharge: handleRecharge
                )
            }

            if vm.state.confirm.action != nil {
                WishConfirmOverlay(
                    confirm: vm.state.confirm,
                    mutating: vm.state.mutating,
                    onDismiss: { vm.dismissConfirm() },
                    onConfirm: { vm.confirmAction() }
                )
            }

            if let sharingWish = shareWish {
                WishShareSheet(
                    wish: sharingWish,
                    onClose: { shareWish = nil }
                )
                .id(sharingWish.id)
            }

            toastOverlay
        }
        .onAppear {
            vm.start(initialView: initialView, initialWishId: initialWishId ?? 0)
        }
        .onDisappear {
            vm.handlePageDisappear()
        }
        .onChange(of: vm.state.message) { _, newMessage in
            guard let newMessage, !newMessage.isEmpty else { return }
            showToast(newMessage)
            vm.clearMessage()
        }
        // 回应支付成功：单次消费后跳转与发起人私聊（对齐安卓 WishScreen completedEvent → onChatClick）
        .onChange(of: vm.completedChatOwnerUserId) { _, ownerUserId in
            guard let ownerUserId, ownerUserId > 0 else { return }
            vm.consumeCompletedChatTarget()
            chatRoute = WishChatRoute(ownerUserId: ownerUserId)
        }
        .fullScreenCover(item: $createRoute, onDismiss: {
            if suppressCreateDismissRefresh {
                suppressCreateDismissRefresh = false
            } else {
                vm.refreshCurrentView()
            }
        }) { route in
            WishCreateView(
                editId: route.editId,
                onBack: { createRoute = nil },
                onCreated: { newId in
                    suppressCreateDismissRefresh = true
                    createRoute = nil
                    vm.handleCreatedWish(newId)
                },
                onUpdated: { updatedId in
                    suppressCreateDismissRefresh = true
                    createRoute = nil
                    vm.onEditedWishReturned(updatedId)
                }
            )
        }
        .fullScreenCover(item: $productRoute, onDismiss: {
            vm.refreshCurrentView()
        }) { route in
            SpuDetailView(spuId: route.spuId)
        }
        .fullScreenCover(item: $rechargeRoute, onDismiss: {
            if let wishId = rechargeOriginWishId {
                rechargeOriginWishId = nil
                vm.onReturnedFromRecharge(wishId)
            }
        }) { route in
            CoinRechargeView(
                onBack: { rechargeRoute = nil },
                prefillCoins: route.prefillCoins,
                fromWishId: route.wishId,
                onReturnToWish: { rechargeRoute = nil }
            )
        }
        .fullScreenCover(item: $orderRoute, onDismiss: {
            vm.refreshCurrentView()
            if let detailId = vm.state.detail?.id {
                vm.openDetail(detailId)
            }
        }) { route in
            OrderDetailView(orderId: route.orderId)
        }
        .fullScreenCover(item: $chatRoute) { route in
            ChatView(peerId: String(route.ownerUserId), isGroup: false, title: nil)
        }
    }

    // MARK: - 覆盖层

    private var detailLoadingOverlay: some View {
        ZStack {
            WishColors.detailLoadingDim
                .ignoresSafeArea()
            WishSpinner(size: 28, color: WishColors.acid)
        }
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
                    .padding(.bottom, 100)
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

    private func openCreate() {
        createRoute = WishCreateRoute(editId: nil)
    }

    private func handleMineTap() {
        if vm.state.view == .mine {
            vm.switchView(.all)
        } else {
            vm.switchView(.mine)
        }
    }

    private func handleHelp(_ wish: WishInfo) {
        guard WishLogic.canHelpWish(wish, currentUserId: vm.state.currentUserId) else { return }
        if let handler = onHelpClick {
            handler(wish)
        } else {
            vm.openPayment(wish)
        }
    }

    private func handleRecharge() {
        guard let target = vm.prepareRecharge() else { return }
        rechargeOriginWishId = target.wishId
        rechargeRoute = WishRechargeRoute(wishId: target.wishId, prefillCoins: target.shortfallCoins)
    }

    private func handleOrder(_ wish: WishInfo) {
        guard wish.status == WishConst.statusCompleted,
              let orderId = wish.orderId,
              orderId > 0 else { return }
        orderRoute = WishOrderRoute(orderId: orderId)
    }

    private func handleShare(_ wish: WishInfo) {
        guard WishLogic.canShareWish(wish, currentUserId: vm.state.currentUserId) else { return }
        if let handler = onShareClick {
            handler(wish)
        } else {
            shareWish = wish
        }
    }

    private func openProduct(_ wish: WishInfo) {
        if let spuId = wish.spuId, spuId > 0 {
            productRoute = WishProductRoute(spuId: spuId)
        } else {
            showToast("商品信息暂不可用")
        }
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

private struct WishCreateRoute: Identifiable {
    let id = UUID()
    let editId: Int64?
}

private struct WishProductRoute: Identifiable {
    let id = UUID()
    let spuId: Int64
}

private struct WishRechargeRoute: Identifiable {
    let id = UUID()
    let wishId: Int64
    let prefillCoins: Int
}

private struct WishOrderRoute: Identifiable {
    let id = UUID()
    let orderId: Int64
}

private struct WishChatRoute: Identifiable {
    let id = UUID()
    let ownerUserId: Int64
}

// MARK: - 公开心愿墙

private struct WishWallContent: View {
    let state: WishUiState
    let onOpenDetail: (Int64) -> Void
    let onIndexChanged: (Int) -> Void
    let onNextBatch: () -> Void
    let onRetry: () -> Void
    let onCreateClick: () -> Void

    var body: some View {
        Group {
            if state.wallLoading && state.wallWishes.isEmpty {
                WishLoading()
            } else if let wallErr = state.wallError, state.wallWishes.isEmpty {
                WishErrorState(message: wallErr, onRetry: onRetry)
            } else if state.wallWishes.isEmpty {
                WishEmptyState(
                    title: "还没有发起心愿",
                    buttonText: "发起心愿",
                    onTap: onCreateClick
                )
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        WishCarousel(
                            wishes: state.wallWishes,
                            currentIndex: state.currentIndex,
                            onOpenDetail: onOpenDetail,
                            onIndexChanged: onIndexChanged
                        )
                        .id("\(state.wallBatch)-\(state.wallWishes.first?.id ?? 0)-\(state.wallWishes.count)")
                        Spacer().frame(height: 26)
                        WishDots(
                            count: state.wallWishes.count,
                            currentIndex: state.currentIndex,
                            onSelect: onIndexChanged
                        )
                        WishRefreshButton(
                            loading: state.wallLoading,
                            onTap: onNextBatch
                        )
                        Spacer().frame(height: 30)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct WishCarousel: View {
    let wishes: [WishInfo]
    let currentIndex: Int
    let onOpenDetail: (Int64) -> Void
    let onIndexChanged: (Int) -> Void

    @State private var scrolledId: Int64?

    private var pageWidth: CGFloat {
        JJTMetrics.screenWidth * 0.86
    }

    private var sideInset: CGFloat {
        max((JJTMetrics.screenWidth - pageWidth) / 2, 0)
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: 0) {
                ForEach(wishes) { wish in
                    carouselPage(wish)
                        .frame(width: pageWidth)
                        .id(wish.id)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, sideInset, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $scrolledId)
        .frame(maxWidth: .infinity)
        .onAppear {
            if scrolledId == nil {
                scrolledId = wishes.first?.id
            }
        }
        .onChange(of: scrolledId) { _, newId in
            guard let newId,
                  let index = wishes.firstIndex(where: { $0.id == newId }) else { return }
            onIndexChanged(index)
        }
        .onChange(of: currentIndex) { _, newIndex in
            guard !wishes.isEmpty else { return }
            let safeIndex = min(max(newIndex, 0), wishes.count - 1)
            let target = wishes[safeIndex].id
            if scrolledId != target {
                withAnimation(.easeInOut(duration: 0.25)) {
                    scrolledId = target
                }
            }
        }
    }

    private func carouselPage(_ wish: WishInfo) -> some View {
        let index = wishes.firstIndex(where: { $0.id == wish.id }) ?? 0
        let isCurrent = index == currentIndex
        return WishCardView(
            productName: wish.productName ?? "",
            picUrl: wish.picUrl,
            priceFen: wish.priceFen,
            note: wish.note ?? "",
            ownerName: wish.ownerNickname ?? "",
            ownerAvatar: wish.ownerAvatar,
            ownerCity: wish.ownerCity,
            status: wish.status,
            isCurrent: isCurrent,
            showExpandHint: true
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if isCurrent {
                onOpenDetail(wish.id)
            } else {
                withAnimation(.easeInOut(duration: 0.25)) {
                    scrolledId = wish.id
                }
            }
        }
        .padding(.horizontal, 7)
        .scaleEffect(isCurrent ? 0.85 : 0.77)
        .opacity(isCurrent ? 1 : 0.38)
        .animation(.easeInOut(duration: 0.2), value: isCurrent)
    }
}

private struct WishDots: View {
    let count: Int
    let currentIndex: Int
    let onSelect: (Int) -> Void

    private var states: [Bool] {
        WishLogic.dotStates(count: count, currentIndex: currentIndex)
    }

    var body: some View {
        HStack(spacing: 7) {
            ForEach(states.indices, id: \.self) { index in
                dotButton(index: index, active: states[index])
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func dotButton(index: Int, active: Bool) -> some View {
        Button {
            onSelect(index)
        } label: {
            Capsule()
                .fill(active ? WishColors.acid : WishColors.panel)
                .frame(width: active ? 22 : 7, height: 7)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看第\(index + 1)个愿望")
    }
}

private struct WishRefreshButton: View {
    let loading: Bool
    let onTap: () -> Void

    var body: some View {
        Button {
            if !loading { onTap() }
        } label: {
            HStack(spacing: 7) {
                if loading {
                    WishSpinner(size: 16, color: WishColors.bg)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(WishColors.bg)
                        .frame(width: 16, height: 16)
                }
                Text("换一批")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(WishColors.bg)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(WishColors.acid)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(WishColors.acidBright, lineWidth: 1))
            .wishHardShadow(radius: 8, color: WishColors.panel, dx: 7, dy: 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(loading)
        .accessibilityLabel("换一批")
        .padding(.horizontal, 18)
        .padding(.top, 20)
    }
}

// MARK: - 我的心愿

private struct MyWishesContent: View {
    let state: WishUiState
    let onOpenDetail: (Int64) -> Void
    let onEditClick: (Int64) -> Void
    let onCancelClick: (WishInfo) -> Void
    let onDeleteClick: (WishInfo) -> Void
    let onCreateClick: () -> Void
    let onRefresh: () -> Void
    let onLoadMore: () -> Void
    let onRetryLoadMore: () -> Void

    var body: some View {
        Group {
            if state.myLoading && state.myWishes.isEmpty {
                WishLoading()
            } else if let myErr = state.myError, state.myWishes.isEmpty {
                WishErrorState(message: myErr, onRetry: onRefresh)
            } else if state.myWishes.isEmpty {
                WishEmptyState(
                    title: "还没有发起心愿",
                    buttonText: "发起心愿",
                    onTap: onCreateClick
                )
            } else {
                listContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var listContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 12) {
                ForEach(state.myWishes) { wish in
                    MyWishRow(
                        wish: wish,
                        currentUserId: state.currentUserId,
                        onOpen: { onOpenDetail(wish.id) },
                        onEdit: { onEditClick(wish.id) },
                        onCancel: { onCancelClick(wish) },
                        onDelete: { onDeleteClick(wish) }
                    )
                }
                if state.myHasMore {
                    Color.clear
                        .frame(height: 1)
                        .onAppear { onLoadMore() }
                }
                loadMoreFooter
            }
            .padding(.horizontal, 14)
            .padding(.top, 18)
            .padding(.bottom, 30)
        }
    }

    @ViewBuilder
    private var loadMoreFooter: some View {
        if state.myLoadingMore || state.myLoadMoreError != nil {
            Group {
                if state.myLoadingMore {
                    WishSpinner(size: 20, color: WishColors.acid)
                } else {
                    Button {
                        onRetryLoadMore()
                    } label: {
                        Text("加载失败，点击重试")
                            .font(.system(size: 11))
                            .foregroundStyle(WishColors.danger)
                            .lineLimit(1)
                            .frame(minHeight: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("重试加载更多")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
            .padding(.top, 4)
        }
    }
}

private struct MyWishRow: View {
    let wish: WishInfo
    let currentUserId: Int64
    let onOpen: () -> Void
    let onEdit: () -> Void
    let onCancel: () -> Void
    let onDelete: () -> Void

    private var isOpen: Bool { wish.status == WishConst.statusOpen }
    private var canEdit: Bool { WishLogic.canEditWish(wish, currentUserId: currentUserId) }
    private var canCancel: Bool { WishLogic.canCancelWish(wish, currentUserId: currentUserId) }
    private var canDelete: Bool { WishLogic.canDeleteWish(wish, currentUserId: currentUserId) }

    private var productNameText: String {
        let raw = wish.productName ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "心愿好物" : raw
    }

    private var statusColor: Color {
        if wish.status == WishConst.statusCompleted { return WishColors.body }
        if wish.status == WishConst.statusOpen && wish.productAvailable == false { return WishColors.danger }
        return WishColors.acidBright
    }

    var body: some View {
        VStack(spacing: 0) {
            topRow
            if isOpen {
                if canEdit || canCancel || canDelete {
                    actionDivider
                    openActions
                }
            } else if canDelete {
                actionDivider
                MyWishActionButton(
                    iconName: "ic_lucide_trash_2",
                    label: "删除",
                    color: WishColors.danger,
                    accessibility: "删除\(productNameText)",
                    action: onDelete
                )
            }
        }
        .background(WishColors.panel)
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(WishColors.line, lineWidth: 1))
        .wishHardShadow(radius: 13, color: WishColors.rowShadow, dx: 6, dy: 7)
    }

    private var topRow: some View {
        HStack(spacing: 12) {
            WishProductImage(
                picUrl: wish.picUrl,
                contentDescription: wish.productName,
                iconSize: 28
            )
            .frame(width: 84, height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 9))

            VStack(alignment: .leading, spacing: 0) {
                Text(productNameText)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(WishColors.ink)
                    .lineSpacing(3)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer().frame(height: 6)
                Text(WishLogic.quotedNote(wish.note))
                    .font(.system(size: 11))
                    .foregroundStyle(WishColors.body)
                    .lineSpacing(4)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer().frame(height: 6)
                Text(WishLogic.myRowStatusText(wish))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(statusColor)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(minHeight: 112)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("查看\(productNameText)详情")
    }

    private var actionDivider: some View {
        Rectangle()
            .fill(WishColors.infoLine)
            .frame(height: 1)
    }

    private var openActions: some View {
        HStack(spacing: 0) {
            if canEdit {
                MyWishActionButton(
                    iconName: "ic_lucide_pencil",
                    label: "编辑",
                    color: WishColors.body,
                    accessibility: "编辑\(productNameText)",
                    action: onEdit
                )
                if canCancel || canDelete {
                    actionVerticalDivider
                }
            }
            if canCancel {
                MyWishActionButton(
                    iconName: "ic_lucide_x",
                    label: "取消心愿",
                    color: WishColors.danger,
                    accessibility: "取消\(productNameText)",
                    action: onCancel
                )
                if canDelete {
                    actionVerticalDivider
                }
            }
            if canDelete {
                MyWishActionButton(
                    iconName: "ic_lucide_trash_2",
                    label: "删除",
                    color: WishColors.danger,
                    accessibility: "删除\(productNameText)",
                    action: onDelete
                )
            }
        }
    }

    private var actionVerticalDivider: some View {
        Rectangle()
            .fill(WishColors.infoLine)
            .frame(width: 1, height: 44)
    }
}

private struct MyWishActionButton: View {
    let iconName: String
    let label: String
    let color: Color
    let accessibility: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                LucideIcon(name: iconName, size: 15, color: color)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(color)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibility)
    }
}

// MARK: - 详情层

private struct WishDetailOverlay: View {
    let wish: WishInfo
    let currentUserId: Int64
    let onClose: () -> Void
    let onEdit: () -> Void
    let onCancel: () -> Void
    let onDelete: () -> Void
    let onHelp: () -> Void
    let onShare: () -> Void
    let onProduct: () -> Void
    let onOrder: () -> Void

    @State private var contentHeight: CGFloat = 0

    private var canEditWish: Bool { WishLogic.canEditWish(wish, currentUserId: currentUserId) }
    private var canCancelWish: Bool { WishLogic.canCancelWish(wish, currentUserId: currentUserId) }
    private var canDeleteWish: Bool { WishLogic.canDeleteWish(wish, currentUserId: currentUserId) }
    private var canShareCompleted: Bool {
        wish.status == WishConst.statusCompleted &&
            WishLogic.canShareWish(wish, currentUserId: currentUserId)
    }

    private var displayName: String {
        let raw = wish.productName ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "心愿好物" : raw
    }

    private var receiverText: String {
        [wish.receiverName, wish.receiverMobile]
            .compactMap { $0 }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private var addressText: String {
        [wish.receiverAreaName, wish.receiverDetailAddress]
            .compactMap { $0 }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined()
    }

    var body: some View {
        GeometryReader { geo in
            let maxCardHeight = max(geo.size.height - 92, 200)
            ZStack {
                WishColors.overlay
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)

                ScrollView(.vertical, showsIndicators: false) {
                    detailCard
                        .background(
                            GeometryReader { contentGeo in
                                Color.clear.preference(
                                    key: WishDetailContentHeightKey.self,
                                    value: contentGeo.size.height
                                )
                            }
                        )
                }
                .frame(maxWidth: 370)
                .frame(height: contentHeight > 0 ? min(contentHeight, maxCardHeight) : maxCardHeight)
                .background(WishColors.cardGradient)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .stroke(WishColors.acid, lineWidth: 2)
                )
                .wishHardShadow(
                    radius: 22,
                    color: WishColors.cardShadowCurrent,
                    dx: 9,
                    dy: 12
                )
                .padding(.horizontal, 20)
                .onPreferenceChange(WishDetailContentHeightKey.self) { newHeight in
                    contentHeight = newHeight
                }

                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        closeButton
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var detailCard: some View {
        VStack(spacing: 0) {
            WishProductHero(
                picUrl: wish.picUrl,
                productName: wish.productName,
                status: wish.status,
                iconSize: 40,
                height: 250
            )
            copySection
            WishPersonRow(ownerName: wish.ownerNickname, ownerAvatar: wish.ownerAvatar, ownerCity: wish.ownerCity)
            infoSection
            unavailableTipSection
            actionsSection
            productLink
        }
        .frame(maxWidth: .infinity)
    }

    private var copySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(displayName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(WishColors.ink)
                .lineSpacing(5)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 8)
            Text(WishLogic.formatWishPrice(wish.priceFen))
                .font(.system(size: 25, weight: .bold))
                .foregroundStyle(WishColors.acidBright)
                .lineLimit(1)
            Spacer().frame(height: 12)
            Text(WishLogic.quotedNote(wish.note))
                .font(.system(size: 12))
                .foregroundStyle(WishColors.body)
                .lineSpacing(5)
                .lineLimit(6)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
    }

    @ViewBuilder
    private var infoSection: some View {
        Rectangle()
            .fill(WishColors.infoLine)
            .frame(height: 1)
            .padding(.horizontal, 18)
        VStack(alignment: .leading, spacing: 0) {
            WishInfoRow(
                label: "规格",
                value: nonBlankText(wish.skuSpecText, fallback: "默认规格")
            )
            WishInfoRow(
                label: "履约方式",
                value: WishLogic.deliveryTypeLabel(wish.deliveryType)
            )
            if wish.deliveryType == WishConst.deliveryPickUp {
                WishInfoRow(
                    label: "自提门店",
                    value: nonBlankText(wish.pickUpStoreName, fallback: "—")
                )
            } else if WishLogic.isWishMine(wish, currentUserId: currentUserId) {
                // 收货人姓名/手机号/地址属于发起人隐私：仅本人视角展示，非本人不渲染
                if !receiverText.isEmpty {
                    WishInfoRow(label: "收货人", value: receiverText)
                }
                if !addressText.isEmpty {
                    WishInfoRow(label: "收货地址", value: addressText)
                }
            }
            WishInfoRow(
                label: "所需兔币",
                value: "\(WishLogic.requiredCoins(for: wish)) 兔币"
            )
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var unavailableTipSection: some View {
        if wish.productAvailable == false {
            Text(WishLogic.productUnavailableTip(wish, currentUserId: currentUserId))
                .font(.system(size: 11))
                .foregroundStyle(WishColors.danger)
                .lineSpacing(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.top, 8)
        }
    }

    @ViewBuilder
    private var actionsSection: some View {
        Spacer().frame(height: 6)
        DetailPrimaryButton(
            action: WishLogic.detailPrimaryAction(wish, currentUserId: currentUserId),
            onShare: onShare,
            onHelp: onHelp
        )
        // 已完成心愿（有 orderId）：A/B 均可查看订单详情
        if wish.status == WishConst.statusCompleted, (wish.orderId ?? 0) > 0 {
            DetailOrderButton(onClick: onOrder)
        }
        secondaryActionsSection
    }

    @ViewBuilder
    private var secondaryActionsSection: some View {
        if canShareCompleted {
            HStack(spacing: 8) {
                DetailSecondaryButton(
                    iconName: "ic_lucide_share_2",
                    label: "分享心愿卡",
                    color: WishColors.acidBright,
                    accessibility: "分享心愿卡",
                    action: onShare
                )
                if canDeleteWish {
                    DetailSecondaryButton(
                        iconName: "ic_lucide_trash_2",
                        label: "删除",
                        color: WishColors.danger,
                        accessibility: "删除心愿",
                        action: onDelete
                    )
                }
            }
            .padding(.horizontal, 17)
            .padding(.top, 8)
        } else if canEditWish || canCancelWish {
            HStack(spacing: 8) {
                if canEditWish {
                    DetailSecondaryButton(
                        iconName: "ic_lucide_pencil",
                        label: "编辑",
                        color: WishColors.body,
                        accessibility: "编辑心愿",
                        action: onEdit
                    )
                }
                if canCancelWish {
                    DetailSecondaryButton(
                        iconName: "ic_lucide_x",
                        label: "取消心愿",
                        color: WishColors.danger,
                        accessibility: "取消心愿",
                        action: onCancel
                    )
                }
                if canDeleteWish {
                    DetailSecondaryButton(
                        iconName: "ic_lucide_trash_2",
                        label: "删除",
                        color: WishColors.danger,
                        accessibility: "删除心愿",
                        action: onDelete
                    )
                }
            }
            .padding(.horizontal, 17)
            .padding(.top, 8)
        } else if canDeleteWish {
            DetailSecondaryButton(
                iconName: "ic_lucide_trash_2",
                label: "删除",
                color: WishColors.danger,
                accessibility: "删除心愿",
                action: onDelete
            )
            .padding(.horizontal, 17)
            .padding(.top, 8)
        }
    }

    private var productLink: some View {
        Button(action: onProduct) {
            HStack(spacing: 5) {
                LucideIcon(name: "ic_lucide_shopping_bag", size: 13, color: WishColors.body)
                Text("查看商品信息")
                    .font(.system(size: 10))
                    .foregroundStyle(WishColors.body)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看商品信息")
        .padding(.bottom, 5)
    }

    private var closeButton: some View {
        Button(action: onClose) {
            ZStack {
                Circle().fill(WishColors.acid)
                LucideIcon(name: "ic_lucide_x", size: 21, color: WishColors.bg)
            }
            .frame(width: 42, height: 42)
            .clipShape(Circle())
            .overlay(Circle().stroke(WishColors.acid, lineWidth: 1))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("关闭心愿详情")
        .padding(18)
    }

    private func nonBlankText(_ value: String?, fallback: String) -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : value ?? fallback
    }
}

private struct WishDetailContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct WishInfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(WishColors.dim)
                .lineLimit(1)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(.system(size: 11))
                .foregroundStyle(WishColors.body)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }
}

private struct DetailPrimaryButton: View {
    let action: WishPrimaryAction
    let onShare: () -> Void
    let onHelp: () -> Void

    private var isEnabled: Bool {
        action == .share || action == .help
    }

    private var background: Color {
        switch action {
        case .share, .help:
            return WishColors.acid
        case .completed, .unavailable:
            return WishColors.bg
        }
    }

    private var borderColor: Color {
        switch action {
        case .share, .help:
            return WishColors.acidBright
        case .completed:
            return WishColors.acid
        case .unavailable:
            return WishColors.line
        }
    }

    var body: some View {
        Button(action: handleTap) {
            HStack(spacing: 7) {
                content
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(borderColor, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .padding(.horizontal, 17)
    }

    @ViewBuilder
    private var content: some View {
        switch action {
        case .share:
            LucideIcon(name: "ic_lucide_share_2", size: 17, color: WishColors.bg)
            Text("分享心愿卡")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(WishColors.bg)
                .lineLimit(1)
        case .help:
            LucideIcon(name: "ic_lucide_heart_handshake", size: 17, color: WishColors.bg)
            Text("帮他完成心愿")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(WishColors.bg)
                .lineLimit(1)
        case .completed:
            LucideIcon(name: "ic_lucide_check", size: 16, color: WishColors.acidBright)
            Text("心愿已完成")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(WishColors.acidBright)
                .lineLimit(1)
        case .unavailable:
            Text("商品已失效")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(WishColors.dim)
                .lineLimit(1)
        }
    }

    private func handleTap() {
        switch action {
        case .share:
            onShare()
        case .help:
            onHelp()
        case .completed, .unavailable:
            break
        }
    }
}

private struct DetailOrderButton: View {
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 5) {
                LucideIcon(name: "ic_lucide_shopping_bag", size: 14, color: WishColors.acidBright)
                Text("查看订单")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(WishColors.acidBright)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(WishColors.panelDeep)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(WishColors.acid, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看订单")
        .padding(.horizontal, 17)
        .padding(.top, 8)
    }
}

private struct DetailSecondaryButton: View {
    let iconName: String
    let label: String
    let color: Color
    let accessibility: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                LucideIcon(name: iconName, size: 14, color: color)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(color)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(WishColors.panelDeep)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(WishColors.line, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibility)
    }
}

// MARK: - 确认弹窗

private struct WishConfirmOverlay: View {
    let confirm: WishConfirmState
    let mutating: Bool
    let onDismiss: () -> Void
    let onConfirm: () -> Void

    private var isCancel: Bool { confirm.action == .cancel }
    private var title: String { isCancel ? "取消这条心愿？" : "删除这条心愿？" }
    private var desc: String {
        isCancel
            ? "取消后会释放待实现名额，聊天活动中也不会再出现。"
            : "删除后，聊天活动中也不会再出现。"
    }
    private var confirmLabel: String { isCancel ? "确认取消" : "确认删除" }

    var body: some View {
        ZStack {
            WishColors.overlay
                .ignoresSafeArea()
                .onTapGesture {
                    if !mutating { onDismiss() }
                }

            card
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_trash_2", size: 24, color: WishColors.acidBright)
            Spacer().frame(height: 13)
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(WishColors.ink)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 10)
            Text(desc)
                .font(.system(size: 11))
                .foregroundStyle(WishColors.body)
                .lineSpacing(4)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 22)
            HStack(spacing: 10) {
                dismissButton
                confirmButton
            }
        }
        .padding(25)
        .frame(maxWidth: 330)
        .background(WishColors.panel)
        .clipShape(RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(WishColors.acid, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 17))
        .padding(.horizontal, 24)
    }

    private var dismissButton: some View {
        Button {
            if !mutating { onDismiss() }
        } label: {
            Text("取消")
                .font(.system(size: 12))
                .foregroundStyle(WishColors.ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(WishColors.panelDeep)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(WishColors.line, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(mutating)
        .accessibilityLabel("取消")
    }

    private var confirmButton: some View {
        Button {
            onConfirm()
        } label: {
            Group {
                if mutating {
                    WishSpinner(size: 16, color: WishColors.bg)
                } else {
                    Text(confirmLabel)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(WishColors.bg)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(WishColors.acid)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(WishColors.acidBright, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(mutating)
        .accessibilityLabel(confirmLabel)
    }
}

// MARK: - 通用态

private struct WishLoading: View {
    var body: some View {
        WishSpinner(size: 24, color: WishColors.acid)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 80)
    }
}

private struct WishErrorState: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(WishColors.muted)
                .multilineTextAlignment(.center)
                .lineLimit(3)
            Button(action: onRetry) {
                Text("点击重试")
                    .font(.system(size: 11))
                    .foregroundStyle(WishColors.acidBright)
                    .lineLimit(1)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(WishColors.acidBright, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("重试")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 64)
    }
}

private struct WishEmptyState: View {
    let title: String
    let buttonText: String
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_heart_handshake", size: 30, color: WishColors.acid)
            Spacer().frame(height: 16)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(WishColors.ink)
                .lineLimit(1)
            Spacer().frame(height: 20)
            Button(action: onTap) {
                HStack(spacing: 6) {
                    LucideIcon(name: "ic_lucide_plus", size: 15, color: WishColors.bg)
                    Text(buttonText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WishColors.bg)
                        .lineLimit(1)
                }
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(WishColors.acid)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(WishColors.acidBright, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(buttonText)
        }
        .frame(maxWidth: .infinity, minHeight: 340)
    }
}
