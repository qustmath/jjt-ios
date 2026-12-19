import SwiftUI

/// 组局列表 — 暗夜奢华风（对齐安卓 `GroupEventListScreen.kt` 当前 V2 实现 / v239 高保真）
/// 结构：顶栏（组局 / PARTY + 发起组局）→ 鎏金线 → 双标签分段（组局大厅 · N / 组局历史 · N）
///   → 大厅：自动建群说明卡 + 未过期卡片流（我参与置顶 + 金主局置顶；过期本地即时过滤）
///   → 历史：筹备中（草稿/待审/拒审/待支付/待上架）/ 我参与过的 / 往期组局 + 分页加载
///
/// `mode`: `"all"` = 默认进入大厅；`"my"` = 我的组局（初始进入历史标签）。
/// 票 11/12/13 接入点：`onEventClick` / `onJoinClick` / `onGroupChatClick` / `onResubmitClick` /
/// `onEditDraftClick` / `onPayClick` / `onCreateClick` / `onNeedPaySettings`。未注入时走 `ListRoute` 默认映射
/// （发起/草稿/重审已接 `CreateGroupEventV2View`；详情由 V2 重写后的 `GroupEventDetailView` 承载，票 13 可注入审批/核销回调）。
struct GroupEventListView: View {

    var mode: String = "all"
    var initialTab: String? = nil
    var onBack: (() -> Void)? = nil

    // ==== 票 11/12/13 接入点（默认 nil：使用下方默认路由映射） ====
    /// 点击卡片 / 报名入局默认目标（票 12 详情页完成后可整体接管）
    var onEventClick: ((Int64) -> Void)? = nil
    /// 「报名入局」按钮（票 12 报名链路接入点；未注入时落到详情页）
    var onJoinClick: ((GroupEventInfo) -> Void)? = nil
    /// 进入小群 / 历史消息（chat/group）
    var onGroupChatClick: ((_ imGroupId: String, _ title: String) -> Void)? = nil
    /// 「去重审」（票 11/13 重审页接入点；未注入时走默认映射 CreateGroupEventV2View(resubmitId:)）
    var onResubmitClick: ((Int64) -> Void)? = nil
    /// 「继续编辑」草稿（票 11/13 V2 创建页接入点；未注入时走默认映射 CreateGroupEventV2View(draftId:)）
    var onEditDraftClick: ((Int64) -> Void)? = nil
    /// 「去支付」（票 12 支付链路接入点；未注入时按安卓列表实现：付款确认 + 密码守卫 + /v2/retry-pay）
    var onPayClick: ((GroupEventInfo) -> Void)? = nil
    /// 「发起组局」（票 11 V2 创建页接入点；未注入时落到现有创建页）
    var onCreateClick: (() -> Void)? = nil
    /// 未设置支付密码时去设置（默认弹出 `PayPasswordSettingsView`）
    var onNeedPaySettings: (() -> Void)? = nil

    @StateObject private var vm = GroupEventListViewModel()
    @StateObject private var payGuard = PayPasswordGuard()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var route: ListRoute?
    @State private var payConfirmEvent: GroupEventInfo?
    @State private var showPaySettings = false
    @State private var minuteTick = Date()

    /// 默认路由目标（票 11/12/13 落地后在 `destinationView` 替换对应分支）
    private enum ListRoute: Identifiable {
        case detail(Int64)
        case resubmitAudit(Int64)
        case editDraft(Int64)
        case create
        case groupChat(imGroupId: String, title: String)

        var id: String {
            switch self {
            case .detail(let id): return "detail-\(id)"
            case .resubmitAudit(let id): return "resubmit-\(id)"
            case .editDraft(let id): return "edit-draft-\(id)"
            case .create: return "create"
            case .groupChat(let gid, _): return "group-chat-\(gid)"
            }
        }
    }

    private struct KeyedEvent: Identifiable {
        let id: String
        let event: GroupEventInfo
    }

    init(
        mode: String = "all",
        initialTab: String? = nil,
        onBack: (() -> Void)? = nil,
        onEventClick: ((Int64) -> Void)? = nil,
        onJoinClick: ((GroupEventInfo) -> Void)? = nil,
        onGroupChatClick: ((String, String) -> Void)? = nil,
        onResubmitClick: ((Int64) -> Void)? = nil,
        onEditDraftClick: ((Int64) -> Void)? = nil,
        onPayClick: ((GroupEventInfo) -> Void)? = nil,
        onCreateClick: (() -> Void)? = nil,
        onNeedPaySettings: (() -> Void)? = nil
    ) {
        self.mode = mode
        self.initialTab = initialTab
        self.onBack = onBack
        self.onEventClick = onEventClick
        self.onJoinClick = onJoinClick
        self.onGroupChatClick = onGroupChatClick
        self.onResubmitClick = onResubmitClick
        self.onEditDraftClick = onEditDraftClick
        self.onPayClick = onPayClick
        self.onCreateClick = onCreateClick
        self.onNeedPaySettings = onNeedPaySettings
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                Spacer().frame(height: 12)
                tabBar
                Spacer().frame(height: 10)
                if !vm.didSetup {
                    ProgressView()
                        .tint(Noir.crimson)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if vm.tab == "hall" {
                    hallContent
                } else {
                    historyContent
                }
            }

            if let event = payConfirmEvent {
                let due = Self.dueAmount(event)
                PaymentConfirmDialog(
                    lines: [
                        PaymentRowItem(
                            label: "待付金额",
                            value: "\(due) 兔币",
                            note: event.mode == 2 ? "AA 首份已在发布时支付，此处为补差" : nil
                        )
                    ],
                    total: due,
                    onDismiss: { payConfirmEvent = nil },
                    onConfirm: {
                        payConfirmEvent = nil
                        payGuard.require { pwd in
                            try await vm.retryPay(id: event.id, payPassword: pwd)
                        }
                    }
                )
            }
        }
        .onAppear {
            vm.setup(initialTab: initialTab ?? (mode == "my" ? "history" : "hall"))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, vm.didSetup {
                minuteTick = Date()
                vm.refreshSilently()
            }
        }
        // 每 60s：本地即时重算过期局（自动移出大厅）+ 服务端静默刷新兜底
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if Task.isCancelled { break }
                minuteTick = Date()
                vm.refreshSilently()
            }
        }
        .alert("提示", isPresented: Binding(
            get: { vm.showErrorDialog },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("知道了") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
        .payPasswordGuard(payGuard) {
            if let onNeedPaySettings { onNeedPaySettings() } else { showPaySettings = true }
        }
        .fullScreenCover(isPresented: $showPaySettings) {
            PayPasswordSettingsView()
        }
        .fullScreenCover(item: $route, onDismiss: {
            minuteTick = Date()
            vm.refreshSilently()
        }) { dest in
            destinationView(dest)
        }
        .jjtPageGestures()
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 0) {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                LucideIcon(name: "ic_lucide_chevron_left", size: 18, color: .white.opacity(0.7))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)

            Spacer().frame(width: 12)

            VStack(alignment: .leading, spacing: 0) {
                Text("组局")
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .tracking(3)
                    .foregroundStyle(Noir.ivory)
                Text("PARTY")
                    .font(.system(size: 8))
                    .tracking(4)
                    .foregroundStyle(.white.opacity(0.3))
            }

            Spacer(minLength: 8)

            Button {
                if let onCreateClick { onCreateClick() } else { route = .create }
            } label: {
                HStack(spacing: 4) {
                    LucideIcon(name: "ic_lucide_plus", size: 13, color: .white)
                    Text("发起组局")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    LinearGradient(
                        colors: [Noir.crimsonHot, Noir.crimsonDeep, Noir.wine],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 10)
    }

    // MARK: - 双标签分段

    private var hallFeed: GroupEventListViewModel.EventFeed {
        vm.feeds["hall"] ?? GroupEventListViewModel.EventFeed()
    }
    private var preparingFeed: GroupEventListViewModel.EventFeed {
        vm.feeds["history_preparing"] ?? GroupEventListViewModel.EventFeed()
    }
    private var mineFeed: GroupEventListViewModel.EventFeed {
        vm.feeds["history_mine"] ?? GroupEventListViewModel.EventFeed()
    }
    private var allFeed: GroupEventListViewModel.EventFeed {
        vm.feeds["history_all"] ?? GroupEventListViewModel.EventFeed()
    }

    /// 大厅本地过期过滤（eventTime 已过即时消失）+ 金主局金边置顶（稳定排序，其余保持后端顺序）
    private var hallDisplayed: [GroupEventInfo] {
        let now = minuteTick
        let filtered = hallFeed.events.filter { !GroupEventCard.isEventStarted($0.eventTime, now: now) }
        return filtered.enumerated()
            .sorted { lhs, rhs in
                let lp = lhs.element.mode == 1
                let rp = rhs.element.mode == 1
                if lp != rp { return lp }
                return lhs.offset < rhs.offset
            }
            .map { $0.element }
    }

    private var historyCount: Int64 {
        if vm.historyTotal > 0 { return vm.historyTotal }
        let scopeKey = vm.historyScope == "mine" ? "history_mine" : "history_all"
        var total = (vm.feeds[scopeKey]?.total ?? 0)
        if vm.historyScope == "preparing" {
            total += (vm.feeds["history_preparing"]?.total ?? 0)
        }
        return total
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabSegment(label: "组局大厅", count: Int(hallDisplayed.count), selected: vm.tab == "hall") {
                vm.switchTab("hall")
            }
            tabSegment(label: "组局历史", count: Int(historyCount), selected: vm.tab == "history") {
                vm.switchTab("history")
            }
        }
        .padding(3)
        .background(Noir.noir3, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
        .padding(.horizontal, 16)
    }

    private func tabSegment(label: String, count: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(label)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.4))
                Text("· \(count)")
                    .font(.system(size: 12))
                    .foregroundStyle(selected ? Color.white.opacity(0.85) : Color.white.opacity(0.3))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background {
                if selected {
                    LinearGradient(
                        colors: [Noir.crimsonHot, Noir.crimsonDeep, Noir.wine],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                } else {
                    Color.clear
                }
            }
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 大厅内容

    @ViewBuilder
    private var hallContent: some View {
        if hallFeed.isLoading && hallFeed.events.isEmpty && !hallFeed.loaded {
            ProgressView()
                .tint(Noir.crimson)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !hallFeed.loaded && !hallFeed.isLoading && !hallFeed.isRefreshing {
            errorRetryView(message: vm.error) { vm.retry(key: "hall") }
        } else {
            ScrollView {
                LazyVStack(spacing: 16) {
                    HallAutoGroupBanner()
                    if hallFeed.loaded && hallDisplayed.isEmpty {
                        hallEmptyCard
                    } else {
                        ForEach(hallDisplayed) { event in
                            GroupEventCard(
                                event: event,
                                tab: "hall",
                                onTap: { openEvent(event) },
                                onGroupChatClick: { gid, title in openGroupChat(gid, title) },
                                onCardAction: { handleCardAction($0) },
                                onJoinClick: { openJoin($0) }
                            )
                        }
                    }
                    if hallFeed.isLoadingMore {
                        ProgressView()
                            .tint(Noir.crimson)
                            .scaleEffect(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(16)
                    } else if hallFeed.loaded && hallFeed.hasMore && !hallDisplayed.isEmpty {
                        Color.clear
                            .frame(height: 1)
                            .onAppear { vm.loadMore() }
                            .id("hall-more-\(hallFeed.events.count)")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
            .refreshable { await vm.pullRefresh() }
            .overlay(alignment: .top) {
                if hallFeed.isRefreshing { refreshBar }
            }
        }
    }

    private var hallEmptyCard: some View {
        Text("暂无正在组局，过期活动已自动移入历史")
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.4))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 34)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)
            )
    }

    // MARK: - 历史内容

    private var preparingEvents: [GroupEventInfo] {
        preparingFeed.events.filter { isPreparingCard($0) }
    }
    private var preparingItems: [KeyedEvent] {
        preparingEvents.map { KeyedEvent(id: "p_\($0.id)", event: $0) }
    }
    private var mineItems: [KeyedEvent] {
        mineFeed.events.map { KeyedEvent(id: "m_\($0.id)", event: $0) }
    }
    private var allItems: [KeyedEvent] {
        allFeed.events.map { KeyedEvent(id: "a_\($0.id)", event: $0) }
    }
    private var historyFeeds: [GroupEventListViewModel.EventFeed] {
        [preparingFeed, mineFeed, allFeed]
    }
    private var historyAnyLoaded: Bool { historyFeeds.contains { $0.loaded } }
    private var historyAnyLoading: Bool { historyFeeds.contains { $0.isLoading } }
    private var historyAnyRefreshing: Bool { historyFeeds.contains { $0.isRefreshing } }
    private var historyAnyLoadingMore: Bool { historyFeeds.contains { $0.isLoadingMore } }
    private var historyHasMore: Bool { historyFeeds.contains { $0.loaded && $0.hasMore } }

    @ViewBuilder
    private var historyContent: some View {
        if !historyAnyLoaded && historyAnyLoading {
            ProgressView()
                .tint(Noir.crimson)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !historyAnyLoaded && !historyAnyLoading && !historyAnyRefreshing {
            errorRetryView(message: vm.error) { vm.retryHistory() }
        } else {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if !preparingItems.isEmpty {
                        HistorySectionHeader(title: "筹备中", count: preparingFeed.total)
                        ForEach(preparingItems) { item in
                            historyCard(item.event)
                        }
                    }
                    HistorySectionHeader(title: "我参与过的", count: mineFeed.total)
                    if mineFeed.loaded && mineFeed.events.isEmpty {
                        historyEmptyRow
                    } else {
                        ForEach(mineItems) { item in
                            historyCard(item.event)
                        }
                    }
                    HistorySectionHeader(title: "往期组局", count: allFeed.total)
                    if allFeed.loaded && allFeed.events.isEmpty {
                        historyEmptyRow
                    } else {
                        ForEach(allItems) { item in
                            historyCard(item.event)
                        }
                    }
                    if historyAnyLoadingMore {
                        ProgressView()
                            .tint(Noir.crimson)
                            .scaleEffect(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(16)
                    } else if historyHasMore {
                        Color.clear
                            .frame(height: 1)
                            .onAppear { vm.loadMoreHistory() }
                            .id("history-more-\(preparingFeed.events.count)-\(mineFeed.events.count)-\(allFeed.events.count)")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
            .refreshable { await vm.pullRefresh() }
            .overlay(alignment: .top) {
                if historyAnyRefreshing { refreshBar }
            }
        }
    }

    private var historyEmptyRow: some View {
        Text("暂无记录")
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.25))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
    }

    private func historyCard(_ event: GroupEventInfo) -> some View {
        GroupEventCard(
            event: event,
            tab: "history",
            onTap: { openEvent(event) },
            onGroupChatClick: { gid, title in openGroupChat(gid, title) },
            onCardAction: { handleCardAction($0) },
            onJoinClick: { openJoin($0) }
        )
    }

    private var refreshBar: some View {
        ProgressView()
            .progressViewStyle(.linear)
            .tint(Noir.crimson)
            .frame(maxWidth: .infinity)
    }

    private func errorRetryView(message: String?, retry: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Text(message.flatMap { $0.isEmpty ? nil : $0 } ?? "加载失败")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.45))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .padding(.horizontal, 32)
            Button(action: retry) {
                Text("重试")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Noir.goldLight)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 7)
                    .background(Noir.gold.opacity(0.12))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Noir.gold.opacity(0.4), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 动作 / 路由

    private static func dueAmount(_ event: GroupEventInfo) -> Int {
        max((event.totalAmount ?? 0) - (event.deductedAmount ?? 0) - (event.paidAmount ?? 0), 0)
    }

    private func openEvent(_ event: GroupEventInfo) {
        if let onEventClick { onEventClick(event.id); return }
        route = .detail(event.id)
    }

    private func openJoin(_ event: GroupEventInfo) {
        if let onJoinClick { onJoinClick(event); return }
        openEvent(event)
    }

    private func openGroupChat(_ imGroupId: String, _ title: String) {
        if let onGroupChatClick { onGroupChatClick(imGroupId, title); return }
        route = .groupChat(imGroupId: imGroupId, title: title)
    }

    private func openResubmit(_ id: Int64) {
        if let onResubmitClick { onResubmitClick(id); return }
        route = .resubmitAudit(id)
    }

    private func openEditDraft(_ id: Int64) {
        if let onEditDraftClick { onEditDraftClick(id); return }
        route = .editDraft(id)
    }

    private func handleCardAction(_ event: GroupEventInfo) {
        if event.auditStatus == 2 {
            openResubmit(event.id)
        } else if event.status == -1 {
            openEditDraft(event.id)
        } else if event.orderStatus == 0 && (event.paidAmount ?? 0) <= 0 {
            if let onPayClick {
                onPayClick(event)
                return
            }
            let due = Self.dueAmount(event)
            if due > 0 {
                payConfirmEvent = event
            } else {
                Task { @MainActor in
                    do {
                        try await vm.retryPay(id: event.id, payPassword: nil)
                    } catch {
                        vm.showError(error.localizedDescription)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func destinationView(_ dest: ListRoute) -> some View {
        switch dest {
        case .detail(let id):
            GroupEventDetailView(
                eventId: id,
                onGroupChatClick: onGroupChatClick,
                onResubmitClick: onResubmitClick,
                onNeedPaySettings: onNeedPaySettings
            )
        case .resubmitAudit(let id):
            CreateGroupEventV2View(
                resubmitId: id,
                onBack: { route = nil },
                onCreated: { _ in
                    route = nil
                    vm.switchTab("history")
                },
                onNeedPaySettings: onNeedPaySettings
            )
        case .editDraft(let id):
            CreateGroupEventV2View(
                draftId: id,
                onBack: { route = nil },
                onCreated: { _ in
                    route = nil
                    vm.switchTab("history")
                },
                onNeedPaySettings: onNeedPaySettings
            )
        case .create:
            CreateGroupEventV2View(
                onBack: { route = nil },
                onCreated: { _ in
                    route = nil
                    vm.switchTab("history")
                },
                onNeedPaySettings: onNeedPaySettings
            )
        case .groupChat(let imGroupId, let title):
            ChatView(peerId: imGroupId, isGroup: true, title: title)
        }
    }

    /// 历史「筹备中」段判定：草稿/待审/拒审/待支付/待上架（已付清但群未就绪）
    private func isPreparingCard(_ event: GroupEventInfo) -> Bool {
        if event.mode == nil { return event.status == -1 }
        return event.status == -1
            || event.auditStatus == 0
            || event.auditStatus == 2
            || (event.orderStatus == 0 && (event.paidAmount ?? 0) <= 0)
            || (event.auditStatus == 1 && event.orderStatus == 1 && event.hasGroup != true)
    }
}

// MARK: - 大厅自动建群说明卡

private struct HallAutoGroupBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            LucideIcon(name: "ic_lucide_flame", size: 14, color: Noir.goldLight)
                .padding(.top, 1)
            Text("组局成功将自动创建活动小群；活动结束后群自动解散，历史消息与成员主页仍可查看。")
                .font(.system(size: 11))
                .lineSpacing(4)
                .foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Noir.gold.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Noir.gold.opacity(0.25), lineWidth: 1)
        )
    }
}

// MARK: - 历史段头

private struct HistorySectionHeader: View {
    let title: String
    let count: Int64

    var body: some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .serif))
                .foregroundStyle(Noir.ivory)
            Spacer()
            Text("\(count) 场")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.25))
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - 组局卡片（对齐安卓 GroupEventCard / v239 PartyCard）

struct GroupEventCard: View {

    let event: GroupEventInfo
    var tab: String = "hall"
    let onTap: () -> Void
    var onGroupChatClick: (String, String) -> Void = { _, _ in }
    var onCardAction: (GroupEventInfo) -> Void = { _ in }
    var onJoinClick: ((GroupEventInfo) -> Void)? = nil

    private struct EventBadge {
        let text: String
        let fg: Color
        let bg: Color
        let border: Color
    }

    private var isV2: Bool { event.mode != nil }
    private var isPatronCard: Bool { isV2 && event.mode == 1 }
    private var joined: Bool { event.joined == true }
    private var imGroupId: String {
        (event.imGroupIdStr ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var imGroupTitle: String {
        if let name = event.imGroupName,
           !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        if let title = event.title,
           !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title
        }
        return "组局群"
    }

    var body: some View {
        let radius: CGFloat = isPatronCard ? 24 : 22
        VStack(spacing: 0) {
            cover
            footer
        }
        .background {
            if isPatronCard {
                LinearGradient(
                    colors: [
                        Noir.gold.opacity(0.12),
                        Color(red: 0x1E/255, green: 0x12/255, blue: 0x14/255).opacity(0.98)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                Color.white.opacity(0.03)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(
                    isPatronCard
                        ? Color(red: 0xE8/255, green: 0xCF/255, blue: 0x9A/255).opacity(0.76)
                        : Color.white.opacity(0.09),
                    lineWidth: 1
                )
        )
        .modifier(PatronCardModifier(cornerRadius: radius, enabled: isPatronCard))
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onTapGesture(perform: onTap)
    }

    // MARK: 封面

    private var cover: some View {
        ZStack(alignment: .topLeading) {
            Group {
                if let url = webImageURL(event.coverImage) {
                    WebImage(url: url, contentMode: .fill) {
                        coverFallback
                    }
                } else {
                    coverFallback
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 112)
            .clipped()

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .black.opacity(0.1), location: 0.45),
                    .init(color: .black.opacity(0.85), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: 112)

            if isPatronCard {
                patronCorner
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, 7)
                    .padding(.trailing, 8)
            }

            badgesRow
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(12)

            titleRow
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
        }
        .frame(height: 112)
        .clipped()
    }

    private var coverFallback: some View {
        LinearGradient(
            colors: [Noir.wine, Noir.bg],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var patronCorner: some View {
        VStack(spacing: 2) {
            PatronBadgeView()
            HStack(spacing: 0) {
                Text("\(event.currentCount ?? 0)/\(event.participantLimit ?? 0)")
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .foregroundStyle(Color(red: 1, green: 0xE4/255, blue: 0xA8/255))
                Text(" 人")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private var badgesRow: some View {
        let started = Self.isEventStarted(event.eventTime)
        let badge = statusBadge(started: started)
        return HStack(spacing: 6) {
            Text(badge.text)
                .font(.system(size: 10, weight: .heavy))
                .tracking(0.3)
                .foregroundStyle(badge.fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(badge.bg, in: Capsule())
                .overlay(Capsule().stroke(badge.border, lineWidth: 1))

            if isV2 {
                if event.mode == 2 {
                    aaBadge
                }
            } else if (event.rabbitCoinPrice ?? 0) > 0 {
                legacyPriceBadge
            }

            if joined && event.isOrganizer != true {
                Text("我参与的")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        LinearGradient(
                            colors: [Noir.crimson, Noir.crimsonHot],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: Capsule()
                    )
            }
        }
    }

    private var aaBadge: some View {
        let total = event.totalAmount ?? 0
        let limit = max(event.participantLimit ?? 1, 1)
        let per = Int(ceil(Double(max(total - (event.deductedAmount ?? 0), 0)) / Double(limit)))
        return HStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_shield_check", size: 12, color: Noir.goldPale)
            Spacer().frame(width: 4)
            Text("AA众筹")
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(Color(red: 0xF2/255, green: 0xD7/255, blue: 0xA6/255))
            if per > 0 {
                Spacer().frame(width: 3)
                Text("\(per)")
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .foregroundStyle(Color(red: 1, green: 0xE4/255, blue: 0xA8/255))
                Spacer().frame(width: 2)
                Text("兔币/人")
                    .font(.system(size: 8))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            Color(red: 0x0E/255, green: 0x08/255, blue: 0x0D/255).opacity(0.88),
            in: Capsule()
        )
        .overlay(Capsule().stroke(Noir.goldLight.opacity(0.48), lineWidth: 1))
    }

    private var legacyPriceBadge: some View {
        Text("\(event.rabbitCoinPrice ?? 0) 兔币/人")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Noir.goldPale)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Noir.noir.opacity(0.88), in: Capsule())
            .overlay(Capsule().stroke(Noir.goldLight.opacity(0.48), lineWidth: 1))
    }

    private func statusBadge(started: Bool) -> EventBadge {
        let ended = event.status == 3 || event.status == 2 || started
        let formed = event.status == 1
        if isV2 && event.status == -1 {
            return EventBadge(text: "草稿", fg: .white, bg: Noir.noir3, border: .white.opacity(0.5))
        }
        if isV2 && event.auditStatus == 0 {
            return EventBadge(text: "待审核", fg: Noir.noir, bg: Noir.goldLight, border: Noir.goldPale)
        }
        if isV2 && event.auditStatus == 2 {
            return EventBadge(text: "审核拒绝", fg: .white, bg: Noir.crimson, border: Noir.crimsonHot.opacity(0.85))
        }
        if isV2 && event.orderStatus == 0 && (event.paidAmount ?? 0) <= 0 {
            return EventBadge(text: "待支付", fg: .white, bg: Noir.crimson, border: Noir.crimsonHot.opacity(0.85))
        }
        if isV2 && event.auditStatus == 1 && event.orderStatus == 1 && event.hasGroup != true {
            return EventBadge(text: "待上架 · 建群中", fg: Noir.noir, bg: Noir.goldLight, border: Noir.goldPale)
        }
        if event.status == 2 {
            return EventBadge(text: "已取消", fg: .white, bg: Noir.noir3, border: .white.opacity(0.5))
        }
        if ended {
            return EventBadge(
                text: event.hasGroup == true ? "已完结 · 群已解散" : "已完结",
                fg: .white,
                bg: Noir.noir3,
                border: .white.opacity(0.5)
            )
        }
        if formed {
            return EventBadge(
                text: event.hasGroup == true ? "已成局 · 小群已建" : "已成局",
                fg: Noir.noir,
                bg: Noir.goldLight,
                border: Noir.goldPale
            )
        }
        return EventBadge(text: "● 组局中", fg: .white, bg: Noir.crimson, border: Noir.crimsonHot.opacity(0.85))
    }

    private var titleRow: some View {
        HStack(alignment: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title ?? "未命名活动")
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(Self.formatCardDate(event.eventTime))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !isPatronCard {
                Spacer().frame(width: 8)
                Text("\(event.currentCount ?? 0)/\(event.participantLimit ?? 0) 人")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Noir.goldLight)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.55), in: Capsule())
            }
        }
    }

    // MARK: 底部：地点 + 成员头像 + 小群/历史消息/报名/筹备动作

    private var footer: some View {
        let started = Self.isEventStarted(event.eventTime)
        let ended = event.status == 3 || event.status == 2 || started
        let formed = event.status == 1
        let avatars = Array(
            (event.memberAvatars ?? [])
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .prefix(5)
        )
        let locationText = [event.storeName, event.location]
            .compactMap { value -> String? in
                guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                return value
            }
            .joined(separator: " · ")

        return HStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_map_pin", size: 11, color: .white.opacity(0.35))
            Spacer().frame(width: 4)
            Text(locationText)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !avatars.isEmpty {
                Spacer().frame(width: 8)
                ZStack(alignment: .leading) {
                    ForEach(avatars.indices, id: \.self) { idx in
                        AppAvatar(url: avatars[idx], size: 24)
                            .overlay(Circle().strokeBorder(Noir.noir, lineWidth: 1.5))
                            .offset(x: CGFloat(16 * idx))
                    }
                }
                .frame(width: CGFloat(24 + 16 * (avatars.count - 1)), height: 24, alignment: .leading)
            }

            if tab == "hall", formed, joined, event.hasGroup == true, !imGroupId.isEmpty {
                Spacer().frame(width: 8)
                pillButton(
                    text: "小群",
                    icon: "ic_lucide_messages_square",
                    gradient: LinearGradient(
                        colors: [Noir.crimsonDeep, Noir.crimson],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                ) {
                    onGroupChatClick(imGroupId, imGroupTitle)
                }
            } else if tab == "hall", showsJoinButton(joined: joined, started: started) {
                Spacer().frame(width: 8)
                pillButton(
                    text: "报名入局",
                    icon: nil,
                    gradient: LinearGradient(
                        colors: [Noir.crimsonHot, Noir.crimsonDeep, Noir.wine],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                ) {
                    if let onJoinClick { onJoinClick(event) } else { onTap() }
                }
            }

            if tab == "history" {
                if let actionText = historyActionText {
                    Spacer().frame(width: 8)
                    Button {
                        onCardAction(event)
                    } label: {
                        Text(actionText)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Noir.goldLight)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Noir.gold.opacity(0.2), in: Capsule())
                            .overlay(Capsule().stroke(Noir.gold.opacity(0.5), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                if ended && event.status != 2 && event.hasGroup == true && !imGroupId.isEmpty {
                    Spacer().frame(width: 8)
                    Button {
                        onGroupChatClick(imGroupId, imGroupTitle)
                    } label: {
                        HStack(spacing: 0) {
                            LucideIcon(name: "ic_lucide_history", size: 10, color: .white.opacity(0.35))
                            Spacer().frame(width: 2)
                            Text("历史消息")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.35))
                            LucideIcon(name: "ic_lucide_chevron_right", size: 11, color: .white.opacity(0.35))
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var historyActionText: String? {
        if event.auditStatus == 2 { return "去重审" }
        if event.status == -1 { return "继续编辑" }
        if event.orderStatus == 0 && (event.paidAmount ?? 0) <= 0 { return "去支付" }
        return nil
    }

    private func showsJoinButton(joined: Bool, started: Bool) -> Bool {
        guard !joined, !started, event.status == 0, event.isOrganizer != true else { return false }
        let count = event.currentCount ?? 0
        let limit = event.participantLimit ?? Int.max
        return count < limit
    }

    private func pillButton(
        text: String,
        icon: String?,
        gradient: LinearGradient,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 0) {
                if let icon {
                    LucideIcon(name: icon, size: 10, color: .white)
                    Spacer().frame(width: 3)
                }
                Text(text)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(gradient, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 日期 / 过期判断（对齐安卓 formatCardDate / isEventStarted）

    /// "2026-12-25 20:08:00" → "12.25 周五 20:08"
    static func formatCardDate(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "" }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        for pattern in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"] {
            parser.dateFormat = pattern
            let text = String(raw.prefix(pattern.count))
            guard text.count == pattern.count else { continue }
            if let date = parser.date(from: text) {
                let mmddFmt = DateFormatter()
                mmddFmt.locale = Locale(identifier: "en_US_POSIX")
                mmddFmt.dateFormat = "MM.dd"
                let weekFmt = DateFormatter()
                weekFmt.locale = Locale(identifier: "zh_CN")
                weekFmt.dateFormat = "EEE"
                let hmFmt = DateFormatter()
                hmFmt.locale = Locale(identifier: "en_US_POSIX")
                hmFmt.dateFormat = "HH:mm"
                return "\(mmddFmt.string(from: date)) \(weekFmt.string(from: date)) \(hmFmt.string(from: date))"
            }
        }
        return raw
    }

    /// 组局是否已开始（eventTime 早于当前时间）；解析失败回退 false（不隐藏报名按钮）
    static func isEventStarted(_ eventTime: String?, now: Date = Date()) -> Bool {
        guard let eventTime, !eventTime.isEmpty else { return false }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        for pattern in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"] {
            parser.dateFormat = pattern
            let text = String(eventTime.prefix(pattern.count))
            guard text.count == pattern.count else { continue }
            if let date = parser.date(from: text) {
                return date.timeIntervalSince1970 <= now.timeIntervalSince1970
            }
        }
        return false
    }
}

// MARK: - ViewModel（对齐安卓 GroupEventListViewModel：大厅 / 历史三分区独立分页）

@MainActor
final class GroupEventListViewModel: ObservableObject {

    struct EventFeed {
        var events: [GroupEventInfo] = []
        var isLoading = false
        var isRefreshing = false
        var isLoadingMore = false
        var hasMore = true
        var page = 1
        var total: Int64 = 0
        var loaded = false
    }

    /// 历史堆叠三段：筹备中（草稿，仅非空时展示）/ 我参与过的 / 往期组局
    static let historyKeys = ["history_preparing", "history_mine", "history_all"]

    /// 各列表页大小（与后端端点口径一致）
    private static let pageSizes: [String: Int] = [
        "hall": 50,
        "history_mine": 20,
        "history_all": 20,
        "history_preparing": 20
    ]

    @Published private(set) var tab = "hall"
    @Published private(set) var historyScope = "mine"
    @Published var feeds: [String: EventFeed] = [:]
    @Published private(set) var historyTotal: Int64 = 0
    @Published var error: String?
    @Published var showErrorDialog = false
    @Published private(set) var didSetup = false

    private static func pageSize(_ key: String) -> Int {
        pageSizes[key] ?? 20
    }

    func setup(initialTab: String) {
        guard !didSetup else { return }
        didSetup = true
        tab = initialTab == "history" ? "history" : "hall"
        historyScope = "mine"
        refreshAll()
        if tab == "history" {
            ensureHistoryLoaded()
        } else {
            ensureLoaded("hall")
        }
    }

    func switchTab(_ newTab: String) {
        let normalized = newTab == "history" ? "history" : "hall"
        guard normalized != tab else { return }
        tab = normalized
        if normalized == "history" {
            ensureHistoryLoaded()
            // 切到历史时静默刷新已加载且未翻页的分区，保证刚过期的大厅局即时可见
            refreshLoadedHistorySilently()
        } else {
            ensureLoaded("hall")
        }
    }

    private func ensureHistoryLoaded() {
        Self.historyKeys.forEach { ensureLoaded($0) }
    }

    private func refreshLoadedHistorySilently() {
        for key in Self.historyKeys {
            guard let feed = feeds[key], feed.loaded, !feed.isLoading else { continue }
            if feed.events.count <= Self.pageSize(key) {
                load(key, refresh: true, silent: true)
            }
        }
        probeHistoryTotal()
    }

    private func currentFeedKey() -> String {
        guard tab == "history" else { return "hall" }
        switch historyScope {
        case "mine": return "history_mine"
        case "preparing": return "history_preparing"
        default: return "history_all"
        }
    }

    /// 首次进入才拉取（来回切换不重复请求）
    private func ensureLoaded(_ key: String) {
        if let feed = feeds[key], feed.loaded || feed.isLoading { return }
        load(key, refresh: true)
    }

    /// 静默刷新（回前台 / 60s 自动静默）：大厅重拉 + 历史总数探针；
    /// 历史子分区仅未翻页时重拉（翻过页的重拉会把列表缩回第 1 页）
    func refreshSilently() {
        load("hall", refresh: true, silent: true)
        if tab == "history" {
            for key in Self.historyKeys {
                let feed = feeds[key]
                if feed == nil || (feed?.events.count ?? 0) <= Self.pageSize(key) {
                    load(key, refresh: true, silent: true)
                }
            }
        }
        probeHistoryTotal()
    }

    /// 首次进入 / 手动下拉语义：大厅带 loading 态 + 历史总数探针
    private func refreshAll() {
        load("hall", refresh: true)
        probeHistoryTotal()
    }

    /// 下拉刷新（等待当前标签对应的数据请求结束后收起刷新指示器）
    func pullRefresh() async {
        if tab == "history" {
            for key in Self.historyKeys {
                await performLoad(key, refresh: true, silent: false)
            }
        } else {
            await performLoad("hall", refresh: true, silent: false)
        }
        await probeHistoryTotalNow()
    }

    func retry(key: String) {
        load(key, refresh: true)
    }

    func retryHistory() {
        ensureHistoryLoaded()
    }

    func loadMore() {
        let key = currentFeedKey()
        guard let feed = feeds[key],
              !feed.isLoadingMore, !feed.isRefreshing, feed.hasMore else { return }
        load(key, refresh: false)
    }

    /// 历史堆叠页触底：按 筹备中 → 我参与过的 → 往期组局 顺序补页
    func loadMoreHistory() {
        guard tab == "history" else { return }
        guard let key = Self.historyKeys.first(where: { k in
            guard let feed = feeds[k] else { return false }
            return feed.loaded && feed.hasMore && !feed.isLoadingMore && !feed.isRefreshing
        }) else { return }
        load(key, refresh: false)
    }

    /// 历史卡「去支付」：同键同金额重试（密码由 PayPasswordGuard 传入）
    func retryPay(id: Int64, payPassword: String?) async throws {
        _ = try await GroupEventAPI.v2RetryPay(id: id, payPassword: payPassword)
        refreshSilently()
    }

    func showError(_ message: String) {
        error = message
        showErrorDialog = true
    }

    func clearError() {
        error = nil
        showErrorDialog = false
    }

    private func probeHistoryTotal() {
        Task { await probeHistoryTotalNow() }
    }

    private func probeHistoryTotalNow() async {
        do {
            let result = try await GroupEventAPI.v2History(scope: "all", pageNo: 1, pageSize: 1)
            if let total = result.total {
                historyTotal = total
            }
        } catch {
            // 探针失败不打扰
        }
    }

    private func updateFeed(_ key: String, _ transform: (inout EventFeed) -> Void) {
        var feed = feeds[key] ?? EventFeed()
        transform(&feed)
        feeds[key] = feed
    }

    /// 同步写入 loading 态（保证 ensureLoaded 判重生效），请求在后台 Task 执行
    private func prepareLoad(_ key: String, refresh: Bool, silent: Bool) -> Int {
        let page = refresh ? 1 : ((feeds[key]?.page ?? 1) + 1)
        if !silent {
            updateFeed(key) { feed in
                feed.isLoading = refresh && feed.events.isEmpty
                feed.isRefreshing = refresh
                feed.isLoadingMore = !refresh
                feed.page = page
            }
        }
        return page
    }

    private func load(_ key: String, refresh: Bool, silent: Bool = false) {
        let page = prepareLoad(key, refresh: refresh, silent: silent)
        let pageSize = Self.pageSize(key)
        Task {
            await request(key, refresh: refresh, page: page, pageSize: pageSize, silent: silent)
        }
    }

    private func performLoad(_ key: String, refresh: Bool, silent: Bool) async {
        let page = prepareLoad(key, refresh: refresh, silent: silent)
        await request(key, refresh: refresh, page: page, pageSize: Self.pageSize(key), silent: silent)
    }

    private func request(_ key: String, refresh: Bool, page: Int, pageSize: Int, silent: Bool) async {
        do {
            let result: PageResult<GroupEventInfo>
            switch key {
            case "hall":
                result = try await GroupEventAPI.v2Hall(pageNo: page, pageSize: pageSize)
            case "history_preparing":
                result = try await GroupEventAPI.v2List(pageNo: page, pageSize: pageSize, tab: "mine_created")
            case "history_mine":
                result = try await GroupEventAPI.v2History(scope: "mine", pageNo: page, pageSize: pageSize)
            default:
                result = try await GroupEventAPI.v2History(scope: "all", pageNo: page, pageSize: pageSize)
            }
            let list = result.list ?? []
            updateFeed(key) { feed in
                let combined = refresh ? list : feed.events + list
                feed.events = Self.distinctById(combined)
                feed.hasMore = list.count >= pageSize
                feed.total = result.total ?? 0
                feed.page = page
                feed.isLoading = false
                feed.isRefreshing = false
                feed.isLoadingMore = false
                feed.loaded = true
            }
        } catch {
            if !silent {
                updateFeed(key) { feed in
                    feed.isLoading = false
                    feed.isRefreshing = false
                    feed.isLoadingMore = false
                }
                let message = error.localizedDescription
                self.error = message.isEmpty ? "加载失败" : message
                self.showErrorDialog = true
            }
        }
    }

    private static func distinctById(_ list: [GroupEventInfo]) -> [GroupEventInfo] {
        var seen = Set<Int64>()
        var out: [GroupEventInfo] = []
        out.reserveCapacity(list.count)
        for item in list where seen.insert(item.id).inserted {
            out.append(item)
        }
        return out
    }
}
