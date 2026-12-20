import SwiftUI

/// 商城首页（v258 深色黑红定版）— 对齐安卓 MallTab：
/// 顶栏（返回 +「商城」）→ 全局搜索（输入非空时分组结果替换常规内容）
/// → 四个快捷入口 → 主推活动轮播（system_banner position=3）→ 为你推荐（v2 线上池）。
struct MallHomeView: View {

    // 对外挂点：票 23 接线线上专属/门店专属/查看全部，票 24 接线萝贝兑换（带入搜索词），票 25 接线心愿墙。
    // 全部带默认值，保持现有三处 `MallHomeView()` 调用兼容；未接线时点击不崩溃/不跳死链。
    var onOnlineClick: (() -> Void)? = nil
    var onPartyClick: (() -> Void)? = nil
    var onRadishClick: (() -> Void)? = nil
    var onWishClick: (() -> Void)? = nil
    var onViewAllClick: (() -> Void)? = nil
    var onRadishSearchClick: ((String) -> Void)? = nil

    @StateObject private var vm = MallHomeViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var detailSpuId: Int64?
    @State private var bannerDeepLink: MainTabView.DeepLinkTarget?
    @State private var catalogChannel: MallCatalogChannel?
    @State private var radishRoute: RadishRoute?
    @State private var showWish = false
    @State private var toast: String?

    init(
        onOnlineClick: (() -> Void)? = nil,
        onPartyClick: (() -> Void)? = nil,
        onRadishClick: (() -> Void)? = nil,
        onWishClick: (() -> Void)? = nil,
        onViewAllClick: (() -> Void)? = nil,
        onRadishSearchClick: ((String) -> Void)? = nil
    ) {
        self.onOnlineClick = onOnlineClick
        self.onPartyClick = onPartyClick
        self.onRadishClick = onRadishClick
        self.onWishClick = onWishClick
        self.onViewAllClick = onViewAllClick
        self.onRadishSearchClick = onRadishSearchClick
    }

    var body: some View {
        ZStack {
            MallBg.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                GeometryReader { geo in
                    let contentWidth = max(geo.size.width - 24, 0)
                    let cardWidth = max((contentWidth - 9) / 2, 0)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            searchField
                            if vm.isSearchActive {
                                searchResultContent
                            } else {
                                gatewaySection(contentWidth: contentWidth)
                                if !vm.banners.isEmpty {
                                    campaignSection
                                }
                                recommendHeading
                                if vm.recommendContentState == .loading {
                                    recommendLoadingView
                                } else if vm.recommendContentState == .error {
                                    recommendErrorView
                                } else if vm.recommendContentState == .empty {
                                    recommendEmptyView
                                } else {
                                    ForEach(recommendRows) { row in
                                        MallRecommendRow(
                                            first: row.first,
                                            second: row.second,
                                            cardWidth: cardWidth,
                                            isFirstRow: row.index == 0,
                                            onTap: { id in detailSpuId = id }
                                        )
                                    }
                                    if !vm.recommendEnd {
                                        Color.clear
                                            .frame(height: 1)
                                            .onAppear { vm.loadRecommendMore() }
                                    }
                                    if vm.recommendLoadingMore || vm.recommendLoadMoreError != nil {
                                        recommendFooterView
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 11)
                        .padding(.bottom, 24)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .refreshable { await vm.refresh() }
                }
            }

            if let toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.ivory)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Noir.noir3.opacity(0.95))
                        .clipShape(Capsule())
                        .padding(.bottom, 100)
                        .transition(.opacity)
                }
            }
        }
        .jjtPageGestures()
        .onAppear { vm.loadInitialIfNeeded() }
        .fullScreenCover(isPresented: Binding(
            get: { detailSpuId != nil },
            set: { if !$0 { detailSpuId = nil } }
        )) {
            if let id = detailSpuId {
                SpuDetailView(spuId: id)
            }
        }
        // fullScreenCover 叠层：由本页承接 banner 深链目标页，返回后回到商城首页
        .fullScreenCover(item: $bannerDeepLink) { target in
            bannerDestination(target)
        }
        // 线上专属 / 门店专属列表页（票 23：未注入外部 closure 时走本地全屏页）
        .fullScreenCover(item: $catalogChannel) { channel in
            MallCatalogView(channel: channel)
        }
        // 萝贝兑换列表页（票 24：未注入外部 closure 时走本地全屏页，可带入搜索词）
        .fullScreenCover(item: $radishRoute) { route in
            RadishExchangeView(initialKeyword: route.keyword)
        }
        // 心软的神心愿墙（票 25：未注入外部 closure 时走本地全屏页）
        .fullScreenCover(isPresented: $showWish) {
            WishView()
        }
    }

    // MARK: - 顶栏（高 78 含底边 1pt MallRed 细线；三列 44/自适应/44；无购物车）

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                ZStack {
                    Circle().fill(MallRed)
                    LucideIcon(name: "ic_lucide_chevron_left", size: 20, color: MallBg)
                }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")

            Text("商城")
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .tracking(2.5)
                .foregroundStyle(MallInk)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)

            Color.clear.frame(width: 44, height: 44)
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

    // MARK: - 全局搜索框（始终在条件分支之外，避免输入首字符失焦）

    private var searchField: some View {
        HStack(spacing: 10) {
            LucideIcon(name: "ic_lucide_search", size: 19, color: MallRed)

            ZStack(alignment: .leading) {
                // 占位文案保持稳定存在（用透明度切换），避免 TextField 结构身份变化导致失焦
                Text("搜索商品、门店套餐券、萝贝好物")
                    .font(.system(size: 11))
                    .foregroundStyle(MallDim)
                    .lineLimit(1)
                    .opacity(vm.searchQuery.isEmpty ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                TextField("", text: Binding(
                    get: { vm.searchQuery },
                    set: { vm.updateSearchQuery($0) }
                ))
                .font(.system(size: 11))
                .foregroundStyle(MallInk)
                .tint(MallRedBright)
                .submitLabel(.search)
                .onSubmit { vm.submitSearch() }
                .frame(height: 41)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("搜索商品、门店套餐券、萝贝好物")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !vm.searchQuery.isEmpty {
                Button { vm.clearSearchQuery() } label: {
                    ZStack {
                        Circle().fill(MallSearchClearBg)
                        LucideIcon(name: "ic_lucide_x", size: 16, color: MallMuted)
                    }
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 43)
        .background(
            RoundedRectangle(cornerRadius: 11)
                .fill(MallPanel)
                .shadow(color: Color.black.opacity(0.18), radius: 8, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(MallSearchBorder, lineWidth: 1)
        )
    }

    // MARK: - 搜索状态结果区

    private var searchResultContent: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 18)
            switch vm.searchContentState {
            case .idle:
                EmptyView()
            case .loading:
                MallSpinner(size: 24)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            case .error:
                VStack(spacing: 10) {
                    Text(vm.searchError ?? "")
                        .font(.system(size: 11))
                        .foregroundStyle(MallMuted)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Button { vm.retrySearch() } label: {
                        Text("点击重试")
                            .font(.system(size: 11))
                            .foregroundStyle(MallRedBright)
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            case .empty:
                VStack(spacing: 15) {
                    LucideIcon(name: "ic_lucide_search", size: 28, color: MallRedBright)
                    Text("没有找到“\(vm.searchTrimmedKeyword)”")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(MallInk)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 70)
            case .content:
                searchSectionsContent
            }
        }
    }

    @ViewBuilder
    private var searchSectionsContent: some View {
        VStack(spacing: 22) {
            ForEach(vm.searchSections) { section in
                VStack(alignment: .leading, spacing: 0) {
                    Text(section.group.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(MallInk)
                        .lineLimit(1)
                        .padding(.horizontal, 2)
                        .padding(.bottom, 9)
                    Rectangle()
                        .fill(MallGroupLine)
                        .frame(height: 1)
                    ForEach(section.rows) { row in
                        MallSearchResultRow(row: row) {
                            handleSearchRowTap(row)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 四个快捷入口（每项宽 =（可用宽 − 24）/ 4，按实际宽度计算）

    private func gatewaySection(contentWidth: CGFloat) -> some View {
        let itemWidth = max((contentWidth - 24) / 4, 0)
        let rowHeight = itemWidth * 755.0 / 575.0
        return HStack(spacing: 8) {
            ForEach(MallGatewayKind.allCases, id: \.self) { entry in
                Button { handleGatewayTap(entry) } label: {
                    Image(entry.imageName)
                        .resizable()
                        .aspectRatio(575.0 / 755.0, contentMode: .fit)
                        .frame(width: itemWidth)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.title)
            }
        }
        .frame(height: rowHeight)
        .padding(.top, 11)
        .padding(.bottom, 3)
    }

    // MARK: - 主推活动轮播（无数据时整个 section 隐藏）

    private var campaignSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("主推活动")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(MallInk)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 2)
                .padding(.bottom, 7)
            MallCampaignCarousel(banners: vm.banners) { banner in
                handleBannerTap(banner)
            }
            .id(bannerCarouselIdentity)
        }
        .padding(.top, 13)
    }

    private var bannerCarouselIdentity: String {
        vm.banners.map { "\($0.id ?? 0)|\($0.imageUrl ?? "")|\($0.title ?? "")|\($0.linkTarget ?? "")" }
            .joined(separator: "#")
    }

    // MARK: - 为你推荐标题

    private var recommendHeading: some View {
        HStack(alignment: .center, spacing: 0) {
            Text("为你推荐")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(MallInk)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button { handleViewAllTap() } label: {
                HStack(spacing: 4) {
                    Text("查看全部")
                        .font(.system(size: 9))
                        .foregroundStyle(MallMuted)
                        .lineLimit(1)
                    LucideIcon(name: "ic_lucide_arrow_right", size: 14, color: MallMuted)
                }
                .frame(minHeight: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看全部")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 2)
        .padding(.bottom, 7)
        .padding(.top, 13)
    }

    // MARK: - 推荐状态

    private var recommendLoadingView: some View {
        MallSpinner(size: 24)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 32)
    }

    private var recommendErrorView: some View {
        VStack(spacing: 10) {
            Text(vm.recommendError ?? "")
                .font(.system(size: 11))
                .foregroundStyle(MallMuted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Button { vm.retryRecommend() } label: {
                Text("点击重试")
                    .font(.system(size: 11))
                    .foregroundStyle(MallRedBright)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    private var recommendEmptyView: some View {
        Text("暂无推荐商品")
            .font(.system(size: 11))
            .foregroundStyle(MallDim)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
    }

    @ViewBuilder
    private var recommendFooterView: some View {
        if vm.recommendLoadingMore {
            MallSpinner(size: 20)
                .frame(maxWidth: .infinity)
                .padding(.top, 9)
                .padding(.bottom, 4)
        } else if let error = vm.recommendLoadMoreError {
            VStack(spacing: 4) {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(MallMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Button { vm.retryRecommendMore() } label: {
                    Text("点击重试")
                        .font(.system(size: 11))
                        .foregroundStyle(MallRedBright)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 9)
        }
    }

    private var recommendRows: [MallRecommendRowModel] {
        let items = vm.recommendItems
        guard !items.isEmpty else { return [] }
        var rows: [MallRecommendRowModel] = []
        var index = 0
        while index < items.count {
            let second = index + 1 < items.count ? items[index + 1] : nil
            rows.append(MallRecommendRowModel(index: index, first: items[index], second: second))
            index += 2
        }
        return rows
    }

    // MARK: - 交互

    private func handleGatewayTap(_ kind: MallGatewayKind) {
        switch kind {
        case .online:
            if let onOnlineClick {
                onOnlineClick()
            } else {
                catalogChannel = .online
            }
        case .party:
            if let onPartyClick {
                onPartyClick()
            } else {
                catalogChannel = .party
            }
        case .radish:
            if let onRadishClick {
                onRadishClick()
            } else {
                radishRoute = RadishRoute(keyword: "")
            }
        case .wish:
            if let onWishClick {
                onWishClick()
            } else {
                showWish = true
            }
        }
    }

    private func handleViewAllTap() {
        if let onViewAllClick {
            onViewAllClick()
        } else {
            catalogChannel = .online
        }
    }

    private func handleSearchRowTap(_ row: MallSearchRow) {
        switch row.group {
        case .online, .party:
            detailSpuId = row.item.id
        case .radish:
            if let onRadishSearchClick {
                onRadishSearchClick(row.item.name ?? "")
            } else {
                radishRoute = RadishRoute(keyword: row.item.name ?? "")
            }
        }
    }

    private func handleBannerTap(_ banner: BannerInfo) {
        guard let raw = banner.linkTarget?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data),
              let obj = json as? [String: Any],
              let type = obj["t"] as? String,
              !type.isEmpty else { return }
        switch type {
        case "wheel":
            bannerDeepLink = .wheel
        case "pageant":
            bannerDeepLink = .pageant
        case "activity":
            if let aid = deepLinkInt64(obj["aid"]) {
                bannerDeepLink = .activity(aid)
            }
        case "post":
            if let pid = deepLinkInt64(obj["pid"]) {
                bannerDeepLink = .post(pid)
            }
        case "friend":
            if let uid = deepLinkInt64(obj["uid"]) {
                bannerDeepLink = .friend(uid)
            }
        case "article":
            if let aid = deepLinkInt64(obj["articleId"]) {
                bannerDeepLink = .article(aid)
            }
        case "group":
            if let gid = obj["gid"] as? String, !gid.isEmpty {
                bannerDeepLink = .group(gid)
            }
        case "group_event":
            if let eid = deepLinkInt64(obj["id"]), eid > 0 {
                bannerDeepLink = .groupEvent(eid)
            } else {
                showToast("组局链接无效")
            }
        case "wish":
            switch WishShareLogic.resolvePayload(obj) {
            case .home:
                bannerDeepLink = .wish(nil)
            case .detail(let id):
                bannerDeepLink = .wish(id)
            case .invalid:
                showToast(WishShareLogic.INVALID_LINK_NOTICE)
            }
        default:
            showToast("敬请期待")
        }
    }

    private func deepLinkInt64(_ value: Any?) -> Int64? {
        if let n = value as? NSNumber { return n.int64Value }
        if let s = value as? String { return Int64(s) }
        return nil
    }

    @ViewBuilder
    private func bannerDestination(_ target: MainTabView.DeepLinkTarget) -> some View {
        switch target {
        case .wheel:
            WheelView()
        case .activity(let aid):
            ActivityView(activityId: aid)
        case .post(let pid):
            PostDetailView(postId: pid)
        case .friend(let uid):
            UserProfileView(userId: uid)
        case .group(let gid):
            ChatView(peerId: gid, isGroup: true, title: nil)
        case .pageant:
            PageantHomeView()
        case .article(let aid):
            ArticleView(articleId: aid)
        case .groupEvent(let eid):
            GroupEventDetailView(eventId: eid)
        case .wish(let id):
            WishView(initialView: .all, initialWishId: id)
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run { withAnimation { toast = nil } }
        }
    }
}

// MARK: - 萝贝兑换路由

private struct RadishRoute: Identifiable {
    let id = UUID()
    let keyword: String
}

// MARK: - 快捷入口枚举

private enum MallGatewayKind: String, CaseIterable, Hashable {
    case online, party, radish, wish

    var title: String {
        switch self {
        case .online: return "线上专属"
        case .party: return "门店专属"
        case .radish: return "萝贝兑换"
        case .wish: return "心软的神"
        }
    }

    var imageName: String {
        switch self {
        case .online: return "mall_gateway_online"
        case .party: return "mall_gateway_party"
        case .radish: return "mall_gateway_radish"
        case .wish: return "mall_gateway_wishes"
        }
    }
}

// MARK: - 搜索结果行

private let mallEmptyIconColor = Color(
    red: Double(0x4A) / 255.0,
    green: Double(0x41) / 255.0,
    blue: Double(0x44) / 255.0
)

private struct MallSearchResultRow: View {
    let row: MallSearchRow
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                MallCardBg
                if let pic = row.item.picUrl, !pic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    WebImage(url: webImageURL(pic), contentMode: .fill) { MallCardBg }
                } else {
                    LucideIcon(name: "ic_lucide_shopping_bag", size: 24, color: mallEmptyIconColor)
                }
            }
            .frame(width: 58, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: 9))

            VStack(alignment: .leading, spacing: 5) {
                Text(row.title)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(MallInk)
                    .lineLimit(1)
                Text(row.subtitle)
                    .font(.system(size: 9))
                    .foregroundStyle(MallSearchResultDim)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            LucideIcon(name: "ic_lucide_arrow_up_right", size: 16, color: MallRedBright)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 10)
        .frame(minHeight: 80)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(MallRowLine)
                .frame(height: 1)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

// MARK: - 推荐卡片 / 行

private struct MallRecommendCard: View {
    let item: SpuV2ListItem
    let width: CGFloat
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                MallCardBg
                if let pic = item.picUrl, !pic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    WebImage(url: webImageURL(pic), contentMode: .fill) { MallCardBg }
                } else {
                    LucideIcon(name: "ic_lucide_shopping_bag", size: 32, color: mallEmptyIconColor)
                }
            }
            .frame(width: width, height: width / 1.08)
            .clipped()

            Text(item.name ?? "")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(MallInk)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
                .padding(.horizontal, 9)
                .padding(.top, 8)

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("¥\(fenToYuan(item.price))")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(MallPrice)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("已售 \(item.salesCount ?? 0)")
                    .font(.system(size: 7))
                    .foregroundStyle(MallDim)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.top, 4)
            .padding(.bottom, 9)
        }
        .frame(width: width)
        .background(MallPanel)
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(MallCardBorder, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

private struct MallRecommendRowModel: Identifiable {
    let index: Int
    let first: SpuV2ListItem
    let second: SpuV2ListItem?

    var id: Int64 { first.id }
}

private struct MallRecommendRow: View {
    let first: SpuV2ListItem
    let second: SpuV2ListItem?
    let cardWidth: CGFloat
    let isFirstRow: Bool
    let onTap: (Int64) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            MallRecommendCard(item: first, width: cardWidth) { onTap(first.id) }
            if let second {
                MallRecommendCard(item: second, width: cardWidth) { onTap(second.id) }
            } else {
                Color.clear.frame(width: cardWidth, height: 0)
            }
        }
        .padding(.top, isFirstRow ? 0 : 9)
    }
}

// MARK: - 活动轮播（无限循环下标 + 自动 4.5s + 减少动态效果停播）

private struct MallCampaignCarousel: View {
    let banners: [BannerInfo]
    let onTap: (BannerInfo) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedPage: Int

    init(banners: [BannerInfo], onTap: @escaping (BannerInfo) -> Void) {
        self.banners = banners
        self.onTap = onTap
        _selectedPage = State(initialValue: Self.initialBannerPage(banners.count))
    }

    private var bannerHeight: CGFloat {
        JJTMetrics.screenWidth < 370 ? 140 : 148
    }

    private var pageCount: Int {
        banners.count <= 1 ? 1 : banners.count * 3
    }

    private var currentIndex: Int {
        Self.loopIndex(selectedPage, count: banners.count)
    }

    private var autoPlayKey: String {
        "\(banners.count)|\(reduceMotion)|\(scenePhase == .active)"
    }

    var body: some View {
        if banners.isEmpty {
            EmptyView()
        } else {
            carouselContent
        }
    }

    private var carouselContent: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                TabView(selection: $selectedPage) {
                    ForEach(0..<pageCount, id: \.self) { page in
                        bannerPage(page: page, width: width)
                            .tag(page)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(width: width, height: bannerHeight)
                .background(MallBannerBg)
                .clipShape(RoundedRectangle(cornerRadius: 13))
                .overlay(
                    RoundedRectangle(cornerRadius: 13)
                        .stroke(MallBannerBorder, lineWidth: 1)
                )
            }
            .frame(height: bannerHeight)

            HStack(spacing: 5) {
                ForEach(banners.indices, id: \.self) { index in
                    dotButton(index: index)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 16)
        }
        .task(id: autoPlayKey) {
            await runAutoPlay()
        }
        .task(id: selectedPage) {
            await recenterIfNeeded()
        }
    }

    @ViewBuilder
    private func bannerPage(page: Int, width: CGFloat) -> some View {
        let index = Self.loopIndex(page, count: banners.count)
        if banners.indices.contains(index) {
            let banner = banners[index]
            WebImage(
                url: webImageURL(banner.imageUrl),
                contentMode: .fill,
                fillAnchor: UnitPoint(x: 0.5, y: 0.37)
            ) {
                MallBannerBg
            }
            .frame(width: width, height: bannerHeight)
            .contentShape(Rectangle())
            .onTapGesture { onTap(banner) }
            .accessibilityLabel(banner.title ?? "活动 \(index + 1)")
        }
    }

    private func dotButton(index: Int) -> some View {
        let active = index == currentIndex
        return Button {
            guard index != currentIndex else { return }
            let target = bannerTargetPage(targetIndex: index)
            withAnimation(.easeInOut(duration: 0.25)) {
                selectedPage = target
            }
        } label: {
            Capsule()
                .fill(active ? MallRedBright : MallDotIdle)
                .frame(width: active ? 17 : 5, height: 5)
                .frame(width: active ? 17 : 5, height: 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看活动：\(banners[index].title ?? "\(index + 1)")")
    }

    @MainActor
    private func runAutoPlay() async {
        guard banners.count > 1, !reduceMotion, scenePhase == .active else { return }
        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: 4_500_000_000)
            } catch {
                break
            }
            guard !Task.isCancelled, !reduceMotion, scenePhase == .active else { break }
            guard banners.count > 1 else { break }
            let target = nextBannerPage(from: selectedPage)
            withAnimation(.easeInOut(duration: 0.35)) {
                selectedPage = target
            }
        }
    }

    @MainActor
    private func recenterIfNeeded() async {
        let count = banners.count
        guard count > 1 else { return }
        let page = selectedPage
        guard page < count || page >= count * 2 else { return }
        do {
            try await Task.sleep(nanoseconds: 450_000_000)
        } catch {
            return
        }
        guard !Task.isCancelled, selectedPage == page else { return }
        let display = Self.loopIndex(page, count: count)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            selectedPage = count + display
        }
    }

    private func nextBannerPage(from page: Int) -> Int {
        guard banners.count > 1 else { return 0 }
        let total = banners.count * 3
        if page < 0 || page + 1 >= total {
            return banners.count
        }
        return page + 1
    }

    private func bannerTargetPage(targetIndex: Int) -> Int {
        let count = banners.count
        guard count > 1 else { return 0 }
        let clamped = min(max(targetIndex, 0), count - 1)
        let currentIdx = Self.loopIndex(selectedPage, count: count)
        let base = selectedPage - currentIdx
        return min(max(base + clamped, 0), count * 3 - 1)
    }

    private static func loopIndex(_ page: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((page % count) + count) % count
    }

    private static func initialBannerPage(_ count: Int) -> Int {
        count <= 1 ? 0 : count
    }
}

private struct MallSpinner: View {
    var size: CGFloat = 24

    var body: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(MallRed)
            .scaleEffect(size / 20)
            .frame(width: size, height: size)
    }
}

// MARK: - 搜索派生模型与状态

enum MallSearchContentState: Equatable {
    case idle, loading, error, empty, content
}

enum MallSearchGroup: String, CaseIterable, Hashable {
    case online, party, radish

    var title: String {
        switch self {
        case .online: return "线上商品"
        case .party: return "门店套餐券"
        case .radish: return "萝贝商品"
        }
    }
}

struct MallSearchResult {
    let online: [SpuV2ListItem]
    let party: [SpuV2ListItem]
    let radish: [SpuV2ListItem]

    init(online: [SpuV2ListItem] = [], party: [SpuV2ListItem] = [], radish: [SpuV2ListItem] = []) {
        self.online = online
        self.party = party
        self.radish = radish
    }

    init(resp: MallSearchResp) {
        self.init(online: resp.online ?? [], party: resp.party ?? [], radish: resp.radish ?? [])
    }

    var totalCount: Int { online.count + party.count + radish.count }
    var isEmpty: Bool { totalCount == 0 }
}

struct MallSearchRow: Identifiable {
    let group: MallSearchGroup
    let item: SpuV2ListItem
    let title: String
    let subtitle: String

    var id: String { "\(group.rawValue)-\(item.id)" }
}

struct MallSearchGroupSection: Identifiable {
    let group: MallSearchGroup
    let rows: [MallSearchRow]

    var id: String { group.rawValue }
}

enum MallRecommendContentState: Equatable {
    case loading, error, empty, content
}

// MARK: - ViewModel

@MainActor
final class MallHomeViewModel: ObservableObject {

    static let onlinePool = "online"
    static let recommendPageSize = 20
    private static let searchDebounceNs: UInt64 = 300_000_000

    // 主推活动
    @Published var banners: [BannerInfo] = []

    // 为你推荐
    @Published var recommendItems: [SpuV2ListItem] = []
    @Published var recommendPageNo = 1
    @Published var recommendTotal: Int64 = 0
    @Published var recommendLoading = true
    @Published var recommendLoadingMore = false
    @Published var recommendError: String?
    @Published var recommendLoadMoreError: String?
    @Published var recommendEnd = false

    // 全局搜索
    @Published var searchQuery = ""
    @Published var searchLoading = false
    @Published var searchError: String?
    @Published var searchResult: MallSearchResult?

    private var hasLoaded = false
    private var refreshInFlight = false

    private var bannersTask: Task<Void, Never>?
    private var recommendFirstTask: Task<Void, Never>?
    private var recommendMoreTask: Task<Void, Never>?
    private var recommendGeneration = 0

    private var searchSeq = 0
    private var searchDebounceTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?

    // MARK: - 派生状态

    var isSearchActive: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var searchTrimmedKeyword: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var searchContentState: MallSearchContentState {
        if !isSearchActive { return .idle }
        if searchLoading { return .loading }
        if let searchError, !searchError.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .error
        }
        guard let searchResult, !searchResult.isEmpty else { return .empty }
        return .content
    }

    var searchSections: [MallSearchGroupSection] {
        guard let result = searchResult else { return [] }
        var sections: [MallSearchGroupSection] = []
        if !result.online.isEmpty {
            sections.append(makeSearchSection(group: .online, items: result.online))
        }
        if !result.party.isEmpty {
            sections.append(makeSearchSection(group: .party, items: result.party))
        }
        if !result.radish.isEmpty {
            sections.append(makeSearchSection(group: .radish, items: result.radish))
        }
        return sections
    }

    var recommendContentState: MallRecommendContentState {
        if recommendLoading { return .loading }
        if let recommendError,
           !recommendError.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .error
        }
        return recommendItems.isEmpty ? .empty : .content
    }

    private func makeSearchSection(group: MallSearchGroup, items: [SpuV2ListItem]) -> MallSearchGroupSection {
        let rows = items.map { item in
            MallSearchRow(
                group: group,
                item: item,
                title: item.name ?? "",
                subtitle: Self.searchRowSubtitle(group: group, item: item)
            )
        }
        return MallSearchGroupSection(group: group, rows: rows)
    }

    /// 结果行副标题：线上/门店 `¥fenToYuan(price)`；萝贝 `{分类} · {价格} 萝贝`（分类空只显示价格）
    static func searchRowSubtitle(group: MallSearchGroup, item: SpuV2ListItem) -> String {
        switch group {
        case .online, .party:
            return "¥\(fenToYuan(item.price))"
        case .radish:
            let priceText = "\(formatRadishPrice(item.price)) 萝贝"
            let category = (item.categoryName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return category.isEmpty ? priceText : "\(category) · \(priceText)"
        }
    }

    // MARK: - 首屏加载 / 下拉刷新

    func loadInitialIfNeeded() {
        guard !hasLoaded else { return }
        hasLoaded = true
        loadBanners()
        loadRecommend()
    }

    func refresh() async {
        guard !refreshInFlight else { return }
        refreshInFlight = true
        defer { refreshInFlight = false }
        if let task = bannersTask {
            await task.value
        }
        await fetchBanners()
        if let task = recommendFirstTask {
            await task.value
        }
        await fetchRecommendFirstPage()
    }

    func loadBanners() {
        guard bannersTask == nil else { return }
        bannersTask = Task { [weak self] in
            await self?.fetchBanners()
            self?.bannersTask = nil
        }
    }

    private func fetchBanners() async {
        // 轮播失败静默降级：隐藏整个区块，不阻塞搜索/入口/推荐
        let list = (try? await HomeAPI.banners(position: 3)) ?? []
        banners = list
    }

    // MARK: - 为你推荐

    func loadRecommend() {
        guard recommendFirstTask == nil else { return }
        recommendFirstTask = Task { [weak self] in
            await self?.fetchRecommendFirstPage()
            self?.recommendFirstTask = nil
        }
    }

    /// 首次加载失败后的重试
    func retryRecommend() {
        guard !recommendLoading, recommendFirstTask == nil else { return }
        loadRecommend()
    }

    private func fetchRecommendFirstPage() async {
        recommendGeneration += 1
        let generation = recommendGeneration
        recommendMoreTask?.cancel()
        recommendMoreTask = nil
        recommendLoading = true
        recommendLoadingMore = false
        recommendError = nil
        recommendLoadMoreError = nil
        do {
            let page = try await MallAPI.spuPageV2(
                pool: Self.onlinePool,
                pageNo: 1,
                pageSize: Self.recommendPageSize
            )
            guard generation == recommendGeneration else { return }
            let list = page.list ?? []
            let merged = Self.mergeRecommendPage(existing: [], incoming: list)
            let total = page.total ?? 0
            recommendItems = merged
            recommendTotal = total
            recommendPageNo = 1
            recommendEnd = Self.isRecommendEnd(
                mergedSize: merged.count,
                total: total,
                lastPageSize: list.count,
                pageSize: Self.recommendPageSize
            )
            recommendLoading = false
        } catch {
            guard generation == recommendGeneration else { return }
            recommendLoading = false
            if error is CancellationError || Task.isCancelled { return }
            recommendError = error.localizedDescription
        }
    }

    /// 触底自动加载更多；加载中/已结束/待重试错误/搜索态不重复触发
    func loadRecommendMore() {
        guard !isSearchActive,
              !recommendLoading,
              !recommendLoadingMore,
              !recommendEnd,
              recommendLoadMoreError == nil,
              recommendMoreTask == nil else { return }
        loadRecommendNextPage()
    }

    /// 加载更多失败后的手动重试
    func retryRecommendMore() {
        guard !recommendLoading,
              !recommendLoadingMore,
              !recommendEnd,
              recommendMoreTask == nil else { return }
        recommendLoadMoreError = nil
        loadRecommendNextPage()
    }

    private func loadRecommendNextPage() {
        let nextPage = recommendPageNo + 1
        let generation = recommendGeneration
        recommendLoadingMore = true
        recommendLoadMoreError = nil
        recommendMoreTask = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await MallAPI.spuPageV2(
                    pool: Self.onlinePool,
                    pageNo: nextPage,
                    pageSize: Self.recommendPageSize
                )
                guard !Task.isCancelled, generation == self.recommendGeneration else { return }
                let list = page.list ?? []
                let merged = Self.mergeRecommendPage(existing: self.recommendItems, incoming: list)
                let total = page.total ?? 0
                self.recommendItems = merged
                self.recommendTotal = total
                self.recommendPageNo = nextPage
                self.recommendEnd = Self.isRecommendEnd(
                    mergedSize: merged.count,
                    total: total,
                    lastPageSize: list.count,
                    pageSize: Self.recommendPageSize
                )
                self.recommendLoadingMore = false
                self.recommendLoadMoreError = nil
                self.recommendMoreTask = nil
            } catch {
                guard generation == self.recommendGeneration else { return }
                self.recommendLoadingMore = false
                self.recommendMoreTask = nil
                if Task.isCancelled || error is CancellationError { return }
                self.recommendLoadMoreError = error.localizedDescription
            }
        }
    }

    static func mergeRecommendPage(existing: [SpuV2ListItem], incoming: [SpuV2ListItem]) -> [SpuV2ListItem] {
        guard !incoming.isEmpty else { return existing }
        var seen = Set(existing.map(\.id))
        var merged = existing
        for item in incoming {
            if seen.insert(item.id).inserted {
                merged.append(item)
            }
        }
        return merged
    }

    /// 对齐安卓 `isRecommendEnd`：空页 / 不足一页 / 去重后数量达到 total
    static func isRecommendEnd(mergedSize: Int, total: Int64, lastPageSize: Int, pageSize: Int = 20) -> Bool {
        lastPageSize <= 0 || lastPageSize < pageSize || Int64(mergedSize) >= total
    }

    // MARK: - 全局搜索（300ms 防抖 + 序号/关键词丢弃过期响应）

    func updateSearchQuery(_ value: String) {
        if searchQuery == value { return }
        cancelPendingSearch()
        let keyword = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if keyword.isEmpty {
            searchQuery = value
            searchLoading = false
            searchError = nil
            searchResult = nil
            return
        }
        let seq = searchSeq
        searchQuery = value
        searchLoading = true
        searchError = nil
        searchResult = nil
        searchDebounceTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: Self.searchDebounceNs)
            } catch {
                return
            }
            guard let self, !Task.isCancelled, seq == self.searchSeq else { return }
            self.searchDebounceTask = nil
            self.performSearch(keyword)
        }
    }

    /// 键盘搜索键：取消防抖立即查询（空白关键词不发请求）
    func submitSearch() {
        let keyword = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        cancelPendingSearch()
        if keyword.isEmpty {
            searchLoading = false
            searchError = nil
            searchResult = nil
            return
        }
        performSearch(keyword)
    }

    /// 清空：取消在途请求并立即恢复常规内容（不动 banners / 推荐数据）
    func clearSearchQuery() {
        cancelPendingSearch()
        searchQuery = ""
        searchLoading = false
        searchError = nil
        searchResult = nil
    }

    /// 搜索失败后重试当前关键词
    func retrySearch() {
        let keyword = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        performSearch(keyword)
    }

    private func cancelPendingSearch() {
        searchDebounceTask?.cancel()
        searchDebounceTask = nil
        searchTask?.cancel()
        searchTask = nil
        searchSeq += 1
    }

    private func performSearch(_ keyword: String) {
        searchDebounceTask?.cancel()
        searchDebounceTask = nil
        searchTask?.cancel()
        searchTask = nil
        searchSeq += 1
        let seq = searchSeq
        searchLoading = true
        searchError = nil
        searchResult = nil
        searchTask = Task { [weak self] in
            do {
                let resp = try await MallAPI.mallSearch(keyword: keyword)
                guard let self, !Task.isCancelled else { return }
                guard self.isFreshSearchResponse(seq: seq, keyword: keyword) else { return }
                self.searchLoading = false
                self.searchError = nil
                self.searchResult = MallSearchResult(resp: resp)
            } catch {
                guard let self, !Task.isCancelled else { return }
                if error is CancellationError { return }
                guard self.isFreshSearchResponse(seq: seq, keyword: keyword) else { return }
                self.searchLoading = false
                self.searchError = error.localizedDescription
                self.searchResult = nil
            }
        }
    }

    /// 响应是否仍对应当前查询（请求序号一致且关键词未变），否则丢弃过期响应
    private func isFreshSearchResponse(seq: Int, keyword: String) -> Bool {
        seq == searchSeq &&
            searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) == keyword
    }
}
