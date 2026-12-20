import SwiftUI

/// 线上专属 / 门店专属共用渠道列表页（v258 深色黑红定版）— 对齐安卓 MallCatalogScreen：
/// 顶栏（返回 + 渠道标题 + 购物车角标）→ 常驻工具区（搜索 / 排序 / 操作行 / 筛选面板 / 条件提示）
/// → 网格 / 列表商品流（v2 分页 pool=online|party）。
struct MallCatalogView: View {

    let channel: MallCatalogChannel
    var initialKeyword: String = ""
    var onBack: (() -> Void)? = nil

    @StateObject private var vm = MallCatalogViewModel()
    @Environment(\.dismiss) private var dismiss

    @State private var viewMode: MallCatalogViewMode = .grid
    @State private var filterOpen = false
    @State private var cartCount = 0
    @State private var detailSpuId: Int64?
    @State private var showCart = false
    @State private var showCouponCenter = false

    private static let topAnchorId = "mallCatalogTop"

    init(
        channel: MallCatalogChannel,
        initialKeyword: String = "",
        onBack: (() -> Void)? = nil
    ) {
        self.channel = channel
        self.initialKeyword = initialKeyword
        self.onBack = onBack
    }

    var body: some View {
        ZStack {
            MallBg.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                toolsSection
                listArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .jjtPageGestures()
        .onAppear {
            vm.start(channel: channel, initialKeyword: initialKeyword)
            refreshCartCount()
        }
        .onReceive(NotificationCenter.default.publisher(for: .jjtCartChanged)) { _ in
            refreshCartCount()
        }
        .fullScreenCover(isPresented: Binding(
            get: { detailSpuId != nil },
            set: { if !$0 { detailSpuId = nil } }
        ), onDismiss: {
            refreshCartCount()
        }) {
            if let id = detailSpuId {
                SpuDetailView(spuId: id)
            }
        }
        .fullScreenCover(isPresented: $showCart, onDismiss: {
            refreshCartCount()
        }) {
            CartView()
        }
        .fullScreenCover(isPresented: $showCouponCenter, onDismiss: {
            refreshCartCount()
        }) {
            CouponCenterView()
        }
    }

    // MARK: - 顶栏（高 78 含底边 1pt MallRed 细线；三列 44/自适应/44）

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { handleBack() } label: {
                ZStack {
                    Circle().fill(MallRed)
                    LucideIcon(name: "ic_lucide_chevron_left", size: 20, color: MallBg)
                }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")

            Text(channel.title)
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .tracking(2.5)
                .foregroundStyle(CatalogHeaderTitle)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)

            cartButton
        }
        .padding(.horizontal, 14)
        .frame(height: 78)
        .frame(maxWidth: .infinity)
        .background(MallBg)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(MallRed)
                .frame(height: 1)
        }
    }

    private var cartButton: some View {
        ZStack(alignment: .topTrailing) {
            Button { showCart = true } label: {
                ZStack {
                    Circle().fill(MallRed)
                    LucideIcon(name: "ic_lucide_shopping_cart", size: 18, color: MallBg)
                }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("购物车")

            if cartCount > 0 {
                CountBadge(count: cartCount, background: MallRed, content: .white)
                    .offset(x: 3, y: -3)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: 44, height: 44)
    }

    // MARK: - 常驻工具区（固定于列表上方）

    private var toolsSection: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                searchField
                    .padding(.horizontal, 12)
                    .padding(.top, 11)
                Spacer().frame(height: 8)
                sortRow
                actionRow
                if filterOpen {
                    filterPanel
                }
            }
            .frame(maxWidth: .infinity)
            .background(MallBg)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(CatalogDivider)
                    .frame(height: 1)
            }
            if vm.query.hasActiveConditions {
                conditionCaption
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 9) {
            LucideIcon(name: "ic_lucide_search", size: 17, color: MallRedBright)

            ZStack(alignment: .leading) {
                // 占位文案保持稳定存在（用透明度切换），避免 TextField 结构身份变化导致失焦
                Text(channel.searchPlaceholder)
                    .font(.system(size: 11))
                    .foregroundStyle(CatalogPlaceholder)
                    .lineLimit(1)
                    .opacity(vm.query.keyword.isEmpty ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                TextField("", text: Binding(
                    get: { vm.query.keyword },
                    set: { vm.updateKeyword($0) }
                ))
                .font(.system(size: 11))
                .foregroundStyle(MallInk)
                .tint(MallRedBright)
                .submitLabel(.search)
                .onSubmit { vm.submitKeyword() }
                .frame(height: 42)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(channel.searchPlaceholder)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !vm.query.keyword.isEmpty {
                Button { vm.clearKeyword() } label: {
                    ZStack {
                        Color.clear
                        LucideIcon(name: "ic_lucide_x", size: 15, color: CatalogSortIdle)
                    }
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(MallPanel)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(CatalogSearchBorder, lineWidth: 1)
        )
    }

    private var sortRow: some View {
        GeometryReader { geo in
            let itemWidth = max((geo.size.width - 32) / 5, 56)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    ForEach(MallCatalogSort.allCases) { sort in
                        sortItem(sort, width: itemWidth)
                    }
                }
                .padding(.horizontal, 10)
            }
        }
        .frame(height: 40)
    }

    private func sortItem(_ sort: MallCatalogSort, width: CGFloat) -> some View {
        let active = vm.query.sort == sort
        let contentColor = active ? CatalogActiveText : CatalogSortIdle
        return Button {
            vm.selectSort(sort)
        } label: {
            ZStack(alignment: .bottom) {
                HStack(spacing: 4) {
                    if sort == .comprehensive {
                        LucideIcon(name: "ic_lucide_arrow_down_up", size: 12, color: contentColor)
                    }
                    Text(sort.label)
                        .font(.system(size: 10, weight: active ? .semibold : .regular))
                        .foregroundStyle(contentColor)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

                if active {
                    Rectangle()
                        .fill(MallRedBright)
                        .frame(width: 18, height: 2)
                        .padding(.bottom, 1)
                }
            }
            .frame(width: width)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sort.label)
    }

    private var actionRow: some View {
        HStack(spacing: 0) {
            filterButton
            Spacer(minLength: 0)
            couponLinkButton
            Spacer().frame(width: 10)
            viewSwitch
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 45)
        .background(alignment: .top) {
            Rectangle()
                .fill(CatalogActionDivider)
                .frame(height: 1)
                .padding(.horizontal, 12)
        }
    }

    private var filterButton: some View {
        let active = filterOpen || vm.query.hasFilters
        let contentColor = active ? CatalogActiveText : MallMuted
        return Button {
            filterOpen.toggle()
        } label: {
            HStack(spacing: 6) {
                LucideIcon(name: "ic_lucide_sliders_horizontal", size: 15, color: contentColor)
                Text("筛选")
                    .font(.system(size: 10))
                    .foregroundStyle(contentColor)
                    .lineLimit(1)
            }
            .padding(.horizontal, 5)
            .frame(minHeight: 38)
            .overlay(alignment: .topTrailing) {
                if vm.query.hasFilters {
                    Circle()
                        .fill(MallRedBright)
                        .frame(width: 5, height: 5)
                        .padding(.top, 6)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("筛选")
    }

    private var couponLinkButton: some View {
        Button {
            showCouponCenter = true
        } label: {
            HStack(spacing: 6) {
                LucideIcon(name: "ic_lucide_ticket", size: 14, color: CatalogCouponLink)
                Text("领券中心")
                    .font(.system(size: 10))
                    .foregroundStyle(CatalogCouponLink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 5)
            .frame(minHeight: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("领券中心")
    }

    private var viewSwitch: some View {
        HStack(spacing: 3) {
            viewSwitchButton(
                mode: .grid,
                icon: "ic_lucide_grid2x2",
                iconSize: 16,
                label: "网格卡片视图"
            )
            viewSwitchButton(
                mode: .list,
                icon: "ic_lucide_list",
                iconSize: 17,
                label: "列表视图"
            )
        }
        .padding(3)
        .background(MallPanel)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func viewSwitchButton(
        mode: MallCatalogViewMode,
        icon: String,
        iconSize: CGFloat,
        label: String
    ) -> some View {
        let selected = viewMode == mode
        return Button {
            viewMode = mode
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(selected ? MallRed : Color.clear)
                LucideIcon(name: icon, size: iconSize, color: selected ? .white : CatalogViewIdle)
            }
            .frame(width: 32, height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - 筛选面板（内嵌展开于操作行下方）

    private var filterPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("价格区间")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(MallMuted)
            Spacer().frame(height: 8)
            HStack(spacing: 7) {
                CatalogPriceField(
                    placeholder: "最低价",
                    text: Binding(
                        get: { vm.query.minPriceInput },
                        set: { vm.updateMinPrice($0) }
                    )
                )
                Text("至")
                    .font(.system(size: 10))
                    .foregroundStyle(CatalogSortIdle)
                    .multilineTextAlignment(.center)
                    .frame(width: 22, alignment: .center)
                CatalogPriceField(
                    placeholder: "最高价",
                    text: Binding(
                        get: { vm.query.maxPriceInput },
                        set: { vm.updateMaxPrice($0) }
                    )
                )
            }
            Spacer().frame(height: 13)
            HStack(spacing: 12) {
                CatalogCheckboxToggle(label: "有券", checked: vm.query.couponOnly) {
                    vm.toggleCouponOnly()
                }
                CatalogCheckboxToggle(label: "萝贝抵扣", checked: vm.query.radishOnly) {
                    vm.toggleRadishOnly()
                }
                CatalogCheckboxToggle(label: "仅看有货", checked: vm.query.inStockOnly) {
                    vm.toggleInStockOnly()
                }
                Spacer(minLength: 0)
                Button { vm.resetFilters() } label: {
                    Text("重置")
                        .font(.system(size: 10))
                        .foregroundStyle(MallRedBright)
                        .lineLimit(1)
                        .frame(minHeight: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("重置筛选")
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 12)
        .padding(.top, 13)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CatalogFilterBg)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(CatalogFilterDivider)
                .frame(height: 1)
        }
    }

    private var conditionCaption: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Button { vm.clearConditions() } label: {
                Text("清空条件")
                    .font(.system(size: 9))
                    .foregroundStyle(MallRedBright)
                    .lineLimit(1)
                    .frame(minHeight: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("清空条件")
        }
        .padding(.leading, 14)
        .padding(.trailing, 14)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, minHeight: 39)
    }

    // MARK: - 列表内容区

    @ViewBuilder
    private var listArea: some View {
        if vm.isLoading && vm.items.isEmpty {
            loadingView
        } else if let error = vm.error, vm.items.isEmpty {
            errorView(error)
        } else if vm.items.isEmpty {
            emptyView
        } else {
            contentView
        }
    }

    private var loadingView: some View {
        VStack(spacing: 0) {
            CatalogSpinner(size: 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 10) {
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(MallMuted)
                .multilineTextAlignment(.center)
                .lineLimit(3)
            Button { vm.retry() } label: {
                Text("点击重试")
                    .font(.system(size: 11))
                    .foregroundStyle(MallRedBright)
                    .lineLimit(1)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("重试")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 48)
    }

    private var emptyView: some View {
        VStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_package", size: 28, color: MallRedBright)
            Spacer().frame(height: 13)
            Text("没有找到匹配的商品")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MallInk)
                .lineLimit(1)
            Spacer().frame(height: 14)
            Button { vm.clearConditions() } label: {
                Text("清空条件")
                    .font(.system(size: 10))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 38)
                    .background(MallRed)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(MallRed, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("清空条件")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 35)
        .frame(maxWidth: .infinity, minHeight: 260)
    }

    private var contentView: some View {
        GeometryReader { geo in
            let cardWidth = max((geo.size.width - 24 - 11) / 2, 0)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        if viewMode == .grid {
                            LazyVGrid(
                                columns: [
                                    GridItem(.fixed(cardWidth), spacing: 11),
                                    GridItem(.fixed(cardWidth), spacing: 11)
                                ],
                                alignment: .leading,
                                spacing: 11
                            ) {
                                ForEach(vm.items) { item in
                                    CatalogGridCard(item: item, width: cardWidth) {
                                        detailSpuId = item.id
                                    }
                                    .onAppear {
                                        if item.id == vm.items.last?.id {
                                            vm.loadMore()
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.top, 12)
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(vm.items) { item in
                                    CatalogListCard(item: item) {
                                        detailSpuId = item.id
                                    }
                                    .onAppear {
                                        if item.id == vm.items.last?.id {
                                            vm.loadMore()
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.top, 12)
                        }
                        if vm.isLoadingMore || vm.loadMoreError != nil {
                            loadMoreFooter
                        }
                        Color.clear.frame(height: 24)
                    }
                    .frame(maxWidth: .infinity)
                    .id(Self.topAnchorId)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: vm.query) { _, _ in
                    proxy.scrollTo(Self.topAnchorId, anchor: .top)
                }
            }
        }
    }

    @ViewBuilder
    private var loadMoreFooter: some View {
        if vm.isLoadingMore {
            CatalogSpinner(size: 20)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        } else if let error = vm.loadMoreError {
            VStack(spacing: 4) {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(MallMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Button { vm.retryLoadMore() } label: {
                    Text("点击重试")
                        .font(.system(size: 11))
                        .foregroundStyle(MallRedBright)
                        .lineLimit(1)
                        .frame(minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("重试加载更多")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    // MARK: - 交互

    private func handleBack() {
        if let onBack {
            onBack()
        } else {
            dismiss()
        }
    }

    private func refreshCartCount() {
        Task { @MainActor in
            cartCount = (try? await MallAPI.cartCount()) ?? 0
        }
    }
}

// MARK: - 价格输入 / 复选开关

private struct CatalogPriceField: View {
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool

    init(placeholder: String, text: Binding<String>) {
        self.placeholder = placeholder
        self._text = text
        _focused = FocusState<Bool>()
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Text(placeholder)
                .font(.system(size: 11))
                .foregroundStyle(CatalogPlaceholder)
                .lineLimit(1)
                .opacity(text.isEmpty ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            TextField("", text: $text)
                .font(.system(size: 11))
                .foregroundStyle(MallInk)
                .tint(MallRedBright)
                .keyboardType(.decimalPad)
                .focused($focused)
                .frame(height: 40)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(placeholder)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .background(MallPanel)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(focused ? MallRedBright : CatalogInputBorder, lineWidth: 1)
        )
    }
}

private struct CatalogCheckboxToggle: View {
    let label: String
    let checked: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(checked ? MallRed : Color.clear)
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(checked ? MallRed : CatalogCheckboxIdle, lineWidth: 1)
                    if checked {
                        LucideIcon(name: "ic_lucide_check", size: 12, color: .white)
                    }
                }
                .frame(width: 17, height: 17)
                Text(label)
                    .font(.system(size: 10))
                    .foregroundStyle(checked ? CatalogActiveText : MallMuted)
                    .lineLimit(1)
            }
            .frame(minHeight: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(Text(checked ? "已选中" : "未选中"))
    }
}

// MARK: - 商品卡片（网格 / 列表）

private let catalogEmptyIconColor = Color(
    red: Double(0x4A) / 255.0,
    green: Double(0x41) / 255.0,
    blue: Double(0x44) / 255.0
)

private func catalogIsSoldOut(_ item: SpuV2ListItem) -> Bool {
    (item.stock ?? 0) <= 0
}

private struct CatalogGridCard: View {
    let item: SpuV2ListItem
    let width: CGFloat
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            CatalogProductImageView(item: item)
                .frame(width: width, height: width)
                .clipped()

            VStack(alignment: .leading, spacing: 0) {
                Text(item.name ?? "")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MallInk)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .topLeading)
                Spacer().frame(height: 7)
                CatalogBenefitTags(item: item)
                Spacer().frame(height: 7)
                CatalogPriceRow(item: item)
                Spacer().frame(height: 7)
                CatalogSalesStockRow(item: item, showCartButton: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: width)
        .background(MallPanel)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(CatalogCardBorder, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture(perform: onTap)
    }
}

private struct CatalogListCard: View {
    let item: SpuV2ListItem
    let onTap: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            CatalogProductImageView(item: item)
                .frame(width: 126)
                .frame(minHeight: 202, maxHeight: .infinity)
                .clipped()

            VStack(alignment: .leading, spacing: 0) {
                Text(item.name ?? "")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MallInk)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let intro = item.introduction,
                   !intro.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Spacer().frame(height: 6)
                    Text(intro)
                        .font(.system(size: 9))
                        .foregroundStyle(CatalogDescText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer().frame(height: 7)
                CatalogBenefitTags(item: item)
                Spacer(minLength: 0)
                CatalogPriceRow(item: item)
                    .padding(.top, 9)
                Spacer().frame(height: 7)
                CatalogSalesStockRow(item: item, showCartButton: false)
                HStack(spacing: 3) {
                    Spacer(minLength: 0)
                    Text("查看详情")
                        .font(.system(size: 8))
                        .foregroundStyle(CatalogDetailText)
                        .lineLimit(1)
                    LucideIcon(name: "ic_lucide_chevron_right", size: 13, color: CatalogDetailText)
                }
                .padding(.top, 5)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, minHeight: 202, alignment: .topLeading)
        .background(MallPanel)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(CatalogCardBorder, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture(perform: onTap)
    }
}

private struct CatalogProductImageView: View {
    let item: SpuV2ListItem

    var body: some View {
        ZStack {
            MallCardBg
            if let pic = item.picUrl, !pic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                WebImage(url: webImageURL(pic), contentMode: .fill) { MallCardBg }
            } else {
                LucideIcon(name: "ic_lucide_shopping_bag", size: 32, color: catalogEmptyIconColor)
            }
            if catalogIsSoldOut(item) {
                Text("暂时无货")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(CatalogSoldOutBg)
            }
        }
    }
}

private struct CatalogBenefitTags: View {
    let item: SpuV2ListItem

    var body: some View {
        HStack(spacing: 4) {
            if item.hasCoupon == true {
                benefitTag("有券")
            }
            if (item.radishCoinDeductMaxRate ?? 0) > 0 {
                benefitTag("萝贝抵扣")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 19, alignment: .leading)
    }

    private func benefitTag(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 7))
            .foregroundStyle(CatalogTagText)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(CatalogTagBorder, lineWidth: 1)
            )
    }
}

private struct CatalogPriceRow: View {
    let item: SpuV2ListItem

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
            Text("¥\(fenToYuan(item.price))")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(MallPrice)
                .lineLimit(1)
            if (item.marketPrice ?? 0) > (item.price ?? 0) {
                Text("¥\(fenToYuan(item.marketPrice))")
                    .font(.system(size: 8))
                    .foregroundStyle(CatalogOriginalPrice)
                    .strikethrough()
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CatalogSalesStockRow: View {
    let item: SpuV2ListItem
    let showCartButton: Bool

    var body: some View {
        HStack(spacing: 0) {
            Text(salesText)
                .font(.system(size: 8))
                .foregroundStyle(CatalogPlaceholder)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if showCartButton {
                Spacer().frame(width: 5)
                ZStack {
                    Circle().fill(MallRed)
                    LucideIcon(name: "ic_lucide_shopping_cart", size: 12, color: .white)
                }
                .frame(width: 26, height: 26)
            }
        }
    }

    private var salesText: String {
        let stock = item.stock ?? 0
        return "已售 \(item.salesCount ?? 0) · \(stock > 0 ? "库存 \(stock)" : "补货中")"
    }
}

private struct CatalogSpinner: View {
    var size: CGFloat = 24

    var body: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(MallRed)
            .scaleEffect(size / 20)
            .frame(width: size, height: size)
    }
}
