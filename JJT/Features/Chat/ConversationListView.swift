import SwiftUI
import ImSDK_Plus

/// 消息首页 — 对齐安卓 ConversationScreen（v239 + 12-15 消息首页）
///
/// 结构：顶栏（已读 / 圈友）→ 4 张分类卡（系统消息 / 打招呼 / 群聊 / 组局）
///      → 「私聊消息」会话列表（全部/未读筛选、左滑删除、长按菜单）。
/// 四张卡与私聊列表共用 ConversationListViewModel 的分类结果，未读口径唯一。
struct ConversationListView: View {

    @StateObject private var vm = ConversationListViewModel()
    @State private var chatTarget: ChatTarget?
    /// 顶栏 / 四卡跳转
    @State private var showNotifications = false
    @State private var showContacts = false
    @State private var showGroupHall = false
    @State private var showGroupEvents = false
    /// 打招呼二级列表（非互关陌生人会话）
    @State private var subPage: MessageCategory?
    /// 私聊区「全部 / 未读」筛选
    @State private var onlyUnread = false
    /// 长按菜单 / 删除确认
    @State private var menuTarget: ConversationItem?
    @State private var menuDeleteTarget: ConversationItem?
    @State private var swipeDeleteTarget: ConversationItem?
    /// 功能指引第 2 步滚动请求去重（token）
    @State private var scheduledGuideScrollToken = 0

    /// 跳转目标（fullScreenCover 用 Binding 呈现）
    struct ChatTarget {
        let peerId: String
        let isGroup: Bool
        let title: String
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            if let page = subPage {
                subListContent(page)
            } else {
                homeContent
            }
            if let conv = menuTarget {
                actionMenuOverlay(conv)
            }
        }
        .onAppear {
            vm.start()
            handleGuideScrollRequest(GuideRuntime.shared.scrollRequest)
        }
        // 功能指引第 2 步：回卡片首页 + 滚顶
        .onReceive(GuideRuntime.shared.$scrollRequest) { request in
            handleGuideScrollRequest(request)
        }
        .fullScreenCover(isPresented: Binding(
            get: { chatTarget != nil },
            set: { if !$0 { chatTarget = nil } }
        ), onDismiss: { Task { await vm.reload() } }) {
            if let t = chatTarget {
                ChatView(peerId: t.peerId, isGroup: t.isGroup, title: t.title)
            }
        }
        .fullScreenCover(isPresented: $showGroupEvents, onDismiss: { Task { await vm.reload() } }) {
            GroupEventListView(mode: "all")
        }
        .fullScreenCover(isPresented: $showGroupHall, onDismiss: { Task { await vm.reload() } }) {
            GroupHallView()
        }
        .fullScreenCover(isPresented: $showNotifications, onDismiss: { Task { await vm.reload() } }) {
            NotificationScreen()
        }
        .fullScreenCover(isPresented: $showContacts) {
            ContactsView()
        }
        // 已解散群提示
        .alert("群已解散", isPresented: Binding(
            get: { vm.dissolvedGroup != nil },
            set: { if !$0 { vm.clearDissolvedGroup() } }
        )) {
            Button("删除会话", role: .destructive) { vm.deleteDissolvedConversation() }
            Button("取消", role: .cancel) { vm.clearDissolvedGroup() }
        } message: {
            Text("「\(vm.dissolvedGroup?.showName ?? "")」已解散，无法进入")
        }
        // 已删除群提示（群在 IM 侧已不存在）
        .alert("群聊已删除", isPresented: Binding(
            get: { vm.deletedGroup != nil },
            set: { if !$0 { vm.clearDeletedGroup() } }
        )) {
            Button("删除会话", role: .destructive) { vm.deleteDeletedConversation() }
            Button("取消", role: .cancel) { vm.clearDeletedGroup() }
        } message: {
            Text("该群聊已删除，无法进入")
        }
        // 左滑删除确认（对齐安卓 SwipeToDismissBox 确认弹窗）
        .alert("删除会话", isPresented: Binding(
            get: { swipeDeleteTarget != nil },
            set: { if !$0 { swipeDeleteTarget = nil } }
        )) {
            Button("删除", role: .destructive) {
                if let target = swipeDeleteTarget { vm.deleteConversation(target) }
                swipeDeleteTarget = nil
            }
            Button("取消", role: .cancel) { swipeDeleteTarget = nil }
        } message: {
            Text("确定删除与「\(swipeDeleteTarget?.showName ?? "")」的会话吗？")
        }
        // 长按「删除该聊天」二次确认：deleteConversation 会连服务端漫游消息一起删，不可恢复
        .alert("删除「\(menuDeleteTarget?.showName ?? "")」？", isPresented: Binding(
            get: { menuDeleteTarget != nil },
            set: { if !$0 { menuDeleteTarget = nil } }
        )) {
            Button("删除", role: .destructive) {
                if let target = menuDeleteTarget {
                    vm.deleteConversation(target)
                    jjtShowToast("已删除该聊天")
                }
                menuDeleteTarget = nil
            }
            Button("取消", role: .cancel) { menuDeleteTarget = nil }
        } message: {
            Text("聊天记录将一并删除且无法恢复。只想在列表里隐藏，请选择「不显示该聊天」。")
        }
    }

    // MARK: - 卡片页

    private var homeContent: some View {
        VStack(spacing: 0) {
            topBar
            Rectangle()
                .fill(Noir.goldLine)
                .frame(height: 1)
                .opacity(0.4)
            if vm.isLoading && vm.conversations.isEmpty {
                Spacer()
                ProgressView()
                    .tint(Noir.crimson)
                    .frame(width: 30, height: 30)
                Spacer()
            } else {
                homeList
            }
        }
    }

    // 顶栏（v239：右侧 已读 / 圈友）
    private var topBar: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Button {
                vm.markAllRead()
            } label: {
                HStack(spacing: 0) {
                    LucideCheckCheckIcon(size: 14, color: Color.white.opacity(0.5))
                    Spacer().frame(width: 5)
                    Text("已读")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.035))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.09), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            Spacer().frame(width: 8)
            Button {
                showContacts = true
            } label: {
                HStack(spacing: 0) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 15))
                        .foregroundStyle(Noir.goldLight)
                    Spacer().frame(width: 5)
                    Text("圈友")
                        .font(.system(size: 12))
                        .foregroundStyle(compColor(0xFFEAD7AA))
                    if vm.friendCount > 0 {
                        Spacer().frame(width: 6)
                        // 数字角标必须正圆：走 CountBadge（固定宽高 + Circle），别用 padding 撑
                        CountBadge(
                            count: vm.friendCount,
                            background: compColor(0xFFD5B675),
                            content: compColor(0xFF251707)
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Noir.gold.opacity(0.10))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Noir.gold.opacity(0.35), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var filteredPrivateChats: [ConversationItem] {
        onlyUnread ? vm.privateChats.filter { $0.unreadCount > 0 } : vm.privateChats
    }

    private static let privateHeaderHeight: CGFloat = 64

    private func privateRowPadding(index: Int, count: Int) -> (top: CGFloat, bottom: CGFloat) {
        let top: CGFloat = index == 0 ? 0 : 3
        let bottom: CGFloat = index == count - 1 ? 12 : 3
        return (top, bottom)
    }

    private func privateRowOuterHeight(_ conv: ConversationItem, index: Int, count: Int) -> CGFloat {
        let pad = privateRowPadding(index: index, count: count)
        let rowHeight: CGFloat = conv.unreadCount > 0 ? 75 : 67
        return rowHeight + pad.top + pad.bottom
    }

    private var homeList: some View {
        let filtered = filteredPrivateChats
        let privateUnread = vm.privateChats.reduce(0) { $0 + $1.unreadCount }
        // List 按行拆分背景：用行偏移在每行内续接安卓 private 容器的 155° 渐变/双环境光，
        // 避免逐行重复渐变或纯色底色与安卓容器底光不一致。
        var offsets: [String: CGFloat] = [:]
        var cursor = Self.privateHeaderHeight
        for (index, conv) in filtered.enumerated() {
            offsets[conv.id] = cursor
            cursor += privateRowOuterHeight(conv, index: index, count: filtered.count)
        }
        let emptyHeight: CGFloat = onlyUnread ? 110 : 81
        let totalHeight: CGFloat = cursor + (filtered.isEmpty ? emptyHeight : CGFloat(0))
        return ScrollViewReader { proxy in
            List {
                categoryCardsBlock
                    .guideAnchor(GuideSteps.anchorMessagesCards)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .id(GuideSteps.anchorMessagesCards)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                // 分类卡与私聊大卡之间 12pt 间距（安卓 private 容器 padding top 12）
                Color.clear
                    .frame(height: 12)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                privateHeaderRow(privateUnread: privateUnread)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(
                        PrivateSectionBackdrop(part: .header, top: 0, totalHeight: totalHeight)
                            .padding(.horizontal, 16)
                    )

                if filtered.isEmpty {
                    privateEmptyRow
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(
                            PrivateSectionBackdrop(
                                part: .footer,
                                top: Self.privateHeaderHeight,
                                totalHeight: totalHeight
                            )
                            .padding(.horizontal, 16)
                        )
                } else {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { index, conv in
                        privateListRow(
                            conv,
                            index: index,
                            count: filtered.count,
                            top: offsets[conv.id] ?? 0,
                            totalHeight: totalHeight
                        )
                    }
                }

                Color.clear
                    .frame(height: 20)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .refreshable { await vm.reload() }
            // 功能指引第 2 步：回到卡片首页并滚到顶部锚点（不等动画）
            .onAppear {
                scrollGuideTopIfNeeded(GuideRuntime.shared.scrollRequest, proxy: proxy)
            }
            .onReceive(GuideRuntime.shared.$scrollRequest) { request in
                scrollGuideTopIfNeeded(request, proxy: proxy)
            }
        }
    }

    // MARK: - 功能指引第 2 步滚动钩子

    /// 若当前在二级列表（打招呼等）先退回卡片页
    private func handleGuideScrollRequest(_ request: GuideScrollRequest?) {
        let runtime = GuideRuntime.shared
        guard runtime.active,
              let request,
              request.target == GuideSteps.anchorMessagesCards else { return }
        guard subPage != nil else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            subPage = nil
        }
    }

    private func scrollGuideTopIfNeeded(_ request: GuideScrollRequest?, proxy: ScrollViewProxy) {
        let runtime = GuideRuntime.shared
        guard runtime.active,
              let request,
              request.target == GuideSteps.anchorMessagesCards,
              !runtime.isScrollAcknowledged(token: request.token),
              scheduledGuideScrollToken != request.token else { return }
        scheduledGuideScrollToken = request.token

        let scroll = {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                proxy.scrollTo(request.target, anchor: .top)
            }
        }
        scroll()
        GuideAnchorRefreshCenter.shared.bump()

        // List 刚入树/滚动落位需要一拍：稍后补滚一次并回执，给引导端一个稳定起点
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            guard GuideRuntime.shared.active,
                  GuideRuntime.shared.scrollRequest?.token == request.token,
                  !GuideRuntime.shared.isScrollAcknowledged(token: request.token) else { return }
            scroll()
            GuideAnchorRefreshCenter.shared.bump()
            GuideRuntime.shared.acknowledgeScroll(token: request.token)
        }
    }

    // MARK: - 4 张分类卡

    private var categoryCardsBlock: some View {
        VStack(spacing: 7) {
            categoryCard(.system, list: vm.system, icon: "headphones",
                         extraUnread: Int(vm.notificationUnread))
            categoryCard(.greeted, list: vm.greeted, icon: "hand.wave")
            categoryCard(.groups, list: vm.groups, icon: "bubble.left.and.bubble.right")
            categoryCard(.parties, list: vm.parties, icon: "party.popper")
        }
        .frame(maxWidth: .infinity)
    }

    private func categoryCard(
        _ category: MessageCategory,
        list: [ConversationItem],
        icon: String,
        extraUnread: Int = 0
    ) -> some View {
        // 免打扰会话不计入卡片聚合角标（用户 2026-11-16 明确要求）
        let unread = list.filter { !$0.isMuted }.reduce(0) { $0 + $1.unreadCount } + extraUnread
        let latest = list.max(by: { $0.lastMsgTime < $1.lastMsgTime })
        let summary: String
        if let latest {
            if latest.lastMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                summary = latest.showName
            } else {
                summary = "\(latest.showName)：\(latest.lastMessage)"
            }
        } else {
            summary = category.emptyHint
        }
        let style = noticeStyle(category)
        return Button {
            handleCardTap(category)
        } label: {
            HStack(spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(style.accent.opacity(0.18))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(style.accent.opacity(0.32), lineWidth: 1))
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(style.accent)
                }
                .frame(width: 36, height: 40)
                Spacer().frame(width: 11)
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.title)
                        .font(.system(size: 13.5, weight: .bold))
                        .tracking(0.4)
                        .foregroundStyle(compColor(0xFFFFF5E8))
                        .lineLimit(1)
                    Text(summary)
                        .font(.system(size: 10))
                        .foregroundStyle(compColor(0xFFF7F8FF).opacity(0.65))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    if unread > 0 {
                        // 数字角标一律走 CountBadge：固定宽高 + Circle，别用 padding 撑（会撑成椭圆）
                        CountBadge(count: unread, background: compColor(0xFFC92543))
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.23))
                    }
                    Spacer(minLength: 0)
                    if !list.isEmpty {
                        ZStack(alignment: .topLeading) {
                            ForEach(Array(list.prefix(2).enumerated()), id: \.offset) { index, conv in
                                AppAvatar(url: conv.faceUrl, size: 18)
                                    .frame(width: 18, height: 18)
                                    .overlay(Circle().stroke(style.accent.opacity(0.5), lineWidth: 1))
                                    .offset(x: CGFloat(index) * 11)
                            }
                        }
                        .frame(width: 18 + 11 * CGFloat(min(2, list.count) - 1),
                               height: 18, alignment: .topLeading)
                    }
                }
                .frame(height: 49, alignment: .topTrailing)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(
                LinearGradient(
                    stops: [
                        .init(color: style.bgStart, location: 0),
                        .init(color: style.bgEnd, location: 0.78),
                        .init(color: style.bgEnd, location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(style.shape)
            .overlay(style.shape.stroke(style.border, lineWidth: 1))
            .contentShape(style.shape)
        }
        .buttonStyle(.plain)
    }

    private func handleCardTap(_ category: MessageCategory) {
        switch category {
        case .system:
            // 系统消息卡：进站内通知页（官方号入口在通知页顶部）
            showNotifications = true
        case .greeted:
            subPage = category
        case .groups:
            // 群聊卡：进群聊总览（我的群聊 / 群聊大厅）
            showGroupHall = true
        case .parties:
            // 组局卡：进组局大厅
            showGroupEvents = true
        }
    }

    // MARK: - 私聊区（全部/未读 + 会话行）

    private func privateHeaderRow(privateUnread: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [compColor(0xBFE53252), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 10
                        ))
                        .frame(width: 20, height: 20)
                    Circle()
                        .fill(Noir.crimsonHot)
                        .frame(width: 6, height: 6)
                }
                .frame(width: 6, height: 6)
                Spacer().frame(width: 8)
                Text("私聊消息")
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .tracking(0.6)
                    .foregroundStyle(compColor(0xFFF0E7D9))
                if privateUnread > 0 {
                    Spacer().frame(width: 8)
                    Text("\(privateUnread) 条未读")
                        .font(.system(size: 9))
                        .foregroundStyle(compColor(0xFFFF8799))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(compColor(0x1FD01F3E))
                        .clipShape(Capsule())
                }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    filterTab("全部", selected: !onlyUnread) { onlyUnread = false }
                    filterTab("未读", selected: onlyUnread) { onlyUnread = true }
                }
                .padding(2)
                .background(Color.white.opacity(0.025))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.07), lineWidth: 1))
            }
            Text(privateUnread > 0 ? "有人正在等你的回复" : "私聊都处理好了，去看看新的同好吧")
                .font(.system(size: 10))
                .foregroundStyle(compColor(0xFFECDCC2).opacity(0.37))
                .padding(.leading, 14)
                .padding(.top, 6)
        }
        .padding(.horizontal, 30)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func filterTab(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(selected ? compColor(0xFFF4E5C5) : Color.white.opacity(0.35))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(selected ? Noir.gold.opacity(0.16) : Color.clear)
                .clipShape(Capsule())
                .overlay {
                    if selected {
                        Capsule().stroke(Noir.gold.opacity(0.18), lineWidth: 1)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var privateEmptyRow: some View {
        VStack(spacing: 0) {
            Text(onlyUnread ? "没有未读私聊" : "暂无互关私聊，去广场认识新同好吧")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.25))
            if onlyUnread {
                Spacer().frame(height: 8)
                Button {
                    onlyUnread = false
                } label: {
                    Text("查看全部消息")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 26)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
    }

    private func privateRowContent(
        _ conv: ConversationItem,
        index: Int,
        count: Int,
        top: CGFloat,
        totalHeight: CGFloat
    ) -> some View {
        let pad = privateRowPadding(index: index, count: count)
        let isLast = index == count - 1
        return ConversationRowView(
            conv: conv,
            onTap: { openChat(conv) },
            onLongPress: { menuTarget = conv }
        )
        .padding(.horizontal, 26)
        .padding(.top, pad.top)
        .padding(.bottom, pad.bottom)
        .contentShape(Rectangle())
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(
            PrivateSectionBackdrop(part: isLast ? .footer : .middle, top: top, totalHeight: totalHeight)
                .padding(.horizontal, 16)
        )
    }

    @ViewBuilder
    private func privateListRow(
        _ conv: ConversationItem,
        index: Int,
        count: Int,
        top: CGFloat,
        totalHeight: CGFloat
    ) -> some View {
        if conv.isOfficial {
            // 官方号不能删会话（不能取关，对齐安卓禁止滑动删除）
            privateRowContent(conv, index: index, count: count, top: top, totalHeight: totalHeight)
        } else {
            privateRowContent(conv, index: index, count: count, top: top, totalHeight: totalHeight)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        swipeDeleteTarget = conv
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                    .tint(Noir.crimsonDeep)
                }
        }
    }

    // MARK: - 二级列表（打招呼；结构与安卓 SubListContent 一致）

    private func subListContent(_ category: MessageCategory) -> some View {
        let list: [ConversationItem]
        switch category {
        case .system: list = vm.system
        case .greeted: list = vm.greeted
        case .groups: list = vm.groups
        case .parties: list = vm.parties
        }
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    subPage = nil
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
                }
                .buttonStyle(.plain)
                Text(category.title)
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                    .foregroundStyle(Noir.ivory)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)
            Rectangle().fill(Noir.goldLine).frame(height: 1).opacity(0.4)

            if list.isEmpty {
                VStack(spacing: 0) {
                    Text(category.emptyHint)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.28))
                    if category == .groups {
                        Spacer().frame(height: 12)
                        Button {
                            showGroupHall = true
                        } label: {
                            Text("去群聊总览逛逛 →")
                                .font(.system(size: 12))
                                .foregroundStyle(Noir.crimsonHot)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 70)
                .frame(maxWidth: .infinity)
                Spacer()
            } else if category == .greeted {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(list) { conv in
                            GreetedCardView(
                                conv: conv,
                                onTap: { openChat(conv) },
                                onLongPress: { menuTarget = conv }
                            )
                        }
                        Color.clear.frame(height: 20)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(list) { conv in
                            ConversationRowView(
                                conv: conv,
                                onTap: { openChat(conv) },
                                onLongPress: { menuTarget = conv }
                            )
                        }
                        if category == .groups {
                            Button {
                                showGroupHall = true
                            } label: {
                                Text("群聊总览 / 圈子频道 →")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Noir.crimsonHot)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        Color.clear.frame(height: 20)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
            }
        }
    }

    // MARK: - 长按动作菜单

    private func actionMenuOverlay(_ conv: ConversationItem) -> some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { menuTarget = nil }
            VStack(alignment: .leading, spacing: 0) {
                Text(conv.showName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Noir.ivory)
                    .lineLimit(1)
                    .padding(.bottom, 10)
                menuActionRow(icon: "bell", label: "标为未读", danger: false) {
                    vm.markUnread(conv)
                    menuTarget = nil
                    jjtShowToast("已标为未读")
                }
                menuActionRow(
                    icon: "pin",
                    label: conv.isPinned ? "取消置顶该聊天" : "置顶该聊天",
                    danger: false
                ) {
                    let wasPinned = conv.isPinned
                    vm.togglePin(conv)
                    menuTarget = nil
                    jjtShowToast(wasPinned ? "已取消置顶" : "已置顶该聊天")
                }
                if !conv.isOfficial {
                    menuActionRow(icon: "eye.slash", label: "不显示该聊天", danger: false) {
                        vm.hideConversation(conv)
                        menuTarget = nil
                        jjtShowToast("已不显示该聊天")
                    }
                    menuActionRow(icon: "trash", label: "删除该聊天", danger: true) {
                        menuTarget = nil
                        menuDeleteTarget = conv
                    }
                }
                Button {
                    menuTarget = nil
                } label: {
                    Text("取消")
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.textDim)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)
            .frame(maxWidth: 300)
            .background(Color(red: 0x1C / 255, green: 0x13 / 255, blue: 0x19 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 40)
        }
        .zIndex(30)
    }

    private func menuActionRow(
        icon: String,
        label: String,
        danger: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 15))
                    .foregroundStyle(danger ? Noir.crimsonHot : Noir.gold)
                    .frame(width: 18)
                Text(label)
                    .font(.system(size: 13))
                    .foregroundStyle(danger ? Noir.crimsonHot : Noir.ivory)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 打开会话

    private func openChat(_ conv: ConversationItem) {
        vm.markRead(conv.id)
        if conv.isGroup {
            vm.enterConversation(conv) {
                chatTarget = ChatTarget(peerId: conv.peerId, isGroup: true, title: conv.showName)
            }
        } else {
            chatTarget = ChatTarget(peerId: conv.peerId, isGroup: false, title: conv.showName)
        }
    }
}

// MARK: - 分类枚举 / 卡片配色

private enum MessageCategory: Equatable {
    case system
    case greeted
    case groups
    case parties

    var title: String {
        switch self {
        case .system: return "系统消息"
        case .greeted: return "打招呼"
        case .groups: return "群聊"
        case .parties: return "组局"
        }
    }

    var emptyHint: String {
        switch self {
        case .system: return "系统通知 / 客服 / VIP 管家"
        case .greeted: return "还没有人向你打招呼"
        case .groups: return "加入圈子频道，和同好夜聊"
        case .parties: return "我参与的组局小群"
        }
    }
}

/// 12.14 消息页卡片规格：系统=蓝 / 打招呼=粉红 / 群聊=紫 / 组局=青绿
private struct NoticeStyle {
    let accent: Color
    let bgStart: Color
    let bgEnd: Color
    let shape: UnevenRoundedRectangle

    var border: Color { accent.opacity(0.46) }
}

private func noticeStyle(_ category: MessageCategory) -> NoticeStyle {
    switch category {
    case .system:
        return NoticeStyle(
            accent: compColor(0xFF82C9FF),
            bgStart: compColor(0x405594CA),
            bgEnd: compColor(0xFF151A23),
            shape: UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 7,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18
            )
        )
    case .greeted:
        return NoticeStyle(
            accent: compColor(0xFFFF6E91),
            bgStart: compColor(0x40BE2D5B),
            bgEnd: compColor(0xFF1D161E),
            shape: UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 18,
                bottomTrailingRadius: 18,
                topTrailingRadius: 7
            )
        )
    case .groups:
        return NoticeStyle(
            accent: compColor(0xFFB8A6FF),
            bgStart: compColor(0x456F53BE),
            bgEnd: compColor(0xFF191722),
            shape: UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 18,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18
            )
        )
    case .parties:
        return NoticeStyle(
            accent: compColor(0xFF72DBC2),
            bgStart: compColor(0x401F9179),
            bgEnd: compColor(0xFF141F20),
            shape: UnevenRoundedRectangle(
                topLeadingRadius: 7,
                bottomLeadingRadius: 18,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18
            )
        )
    }
}

// MARK: - 私聊区容器背景（酒红渐隐大卡 + 顶部高光）

private enum PrivateSectionPart: Equatable {
    case header, middle, footer
}

private struct PrivateSectionBackdrop: View {
    let part: PrivateSectionPart
    /// 本行在整段私聊容器内的起始 y（List 按行拆背景，用来续接整段渐变/环境光）
    var top: CGFloat = 0
    /// 整段私聊容器总高
    var totalHeight: CGFloat = 0

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: part == .header ? 27 : 0,
            bottomLeadingRadius: part == .footer ? 27 : 0,
            bottomTrailingRadius: part == .footer ? 27 : 0,
            topTrailingRadius: part == .header ? 27 : 0
        )
    }

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = max(geo.size.height, 1)
            let total = max(totalHeight, h)
            ZStack {
                // 底色：155° 深灰紫线性渐变（.msg-private-section 0xE01F171C → 0xE6111014）
                LinearGradient(
                    colors: [compColor(0xE01F171C), compColor(0xE6111014)],
                    startPoint: UnitPoint(x: 0, y: -top / h),
                    endPoint: UnitPoint(x: 0.47, y: (total - top) / h)
                )
                // 左上酒红环境光 18%（原型 at 3% 0，transparent 38%）
                RadialGradient(
                    colors: [compColor(0x2E8D1F35), .clear],
                    center: UnitPoint(x: 0.03, y: -top / h),
                    startRadius: 0,
                    endRadius: w * 0.38
                )
                // 右侧鎏金环境光 7.5%（原型 at 100% 20%，transparent 35%）
                RadialGradient(
                    colors: [compColor(0x13C9A45C), .clear],
                    center: UnitPoint(x: 1, y: (total * 0.2 - top) / h),
                    startRadius: 0,
                    endRadius: w * 0.35
                )
                if part == .header {
                    // 顶部 1px 高光：左右各内缩 24
                    VStack(spacing: 0) {
                        LinearGradient(
                            colors: [.clear, compColor(0x80EAD7AA), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(height: 1)
                        .padding(.horizontal, 24)
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipShape(shape)
    }
}

// MARK: - 会话行（v239：深色圆角卡 + 头像框 + 段位 + 待回复）

private struct ConversationRowView: View {

    let conv: ConversationItem
    let onTap: () -> Void
    let onLongPress: () -> Void

    private var unread: Bool { conv.unreadCount > 0 }

    private var displayMessage: String {
        let trimmed = conv.lastMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "暂无消息" : conv.lastMessage
    }

    private var messageColor: Color {
        unread ? compColor(0xFFE8DEDE).opacity(0.76) : compColor(0xFFEFE6DA).opacity(0.43)
    }

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                if conv.isGroup {
                    WebImage(url: webImageURL(conv.faceUrl), contentMode: .fill) {
                        ZStack {
                            Noir.noir3
                            Image(systemName: "person.2.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(Noir.gold.opacity(0.5))
                        }
                    }
                    .frame(width: 51, height: 51)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Noir.gold.opacity(0.25), lineWidth: 1))
                } else {
                    AppAvatar(
                        url: conv.faceUrl,
                        size: 51,
                        frameURL: conv.avatarFrame,
                        frameScale: CGFloat(conv.avatarFrameScale)
                    )
                    .overlay {
                        if unread && !conv.isMuted {
                            Circle().stroke(compColor(0xFFD4B578), lineWidth: 2)
                        }
                    }
                }
                if unread {
                    if conv.isMuted {
                        // 免打扰会话不显示红色数字角标，用静音图标代替（用户明确要求）
                        ZStack {
                            Circle().fill(Noir.noir2)
                            Image(systemName: "bell.slash.fill")
                                .font(.system(size: 8))
                                .foregroundStyle(Color.white.opacity(0.5))
                        }
                        .frame(width: 18, height: 18)
                        .offset(x: 3, y: -3)
                    } else {
                        // 数字角标一律走 CountBadge：固定宽高 + Circle，别用 padding 撑（会撑成椭圆）
                        CountBadge(count: conv.unreadCount, background: Noir.crimson)
                            .offset(x: 3, y: -3)
                    }
                }
            }
            .frame(width: 51, height: 51)
            Spacer().frame(width: 12)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    if conv.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(Noir.gold)
                        Spacer().frame(width: 4)
                    }
                    Text(conv.showName)
                        .font(.system(size: unread ? 15.5 : 15, weight: .semibold))
                        .foregroundStyle(unread ? compColor(0xFFFFF3E5) : compColor(0xFFEEE5D8))
                        .lineLimit(1)
                    if conv.isOfficial {
                        Spacer().frame(width: 6)
                        Text("官方")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(compColor(0xFF2A1C06))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                LinearGradient(
                                    colors: [Noir.goldPale, Noir.gold],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .fixedSize()
                    }
                    if let levelName = conv.levelName,
                       !levelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Spacer().frame(width: 6)
                        NotificationVipChip(name: levelName, levelInTier: conv.levelNum, colorHex: nil)
                    }
                    if conv.isMuted {
                        Spacer().frame(width: 5)
                        Image(systemName: "bell.slash.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.35))
                    }
                    Spacer(minLength: 0)
                }
                Spacer().frame(height: 6)
                Text(displayMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(messageColor)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text(messageHomeFormatTime(conv.lastMsgTime))
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.26))
                Spacer().frame(height: 3)
                if unread {
                    Text("待回复")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(compColor(0xFFEE6D83))
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.25))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, unread ? 11 : 8)
        .frame(maxWidth: .infinity, minHeight: unread ? 75 : 67, alignment: .leading)
        .background(rowBackground)
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        .onTapGesture { onTap() }
        .onLongPressGesture(minimumDuration: 0.4) { onLongPress() }
    }

    @ViewBuilder
    private var rowBackground: some View {
        if conv.isPinned {
            LinearGradient(
                colors: [compColor(0x1FC9A45C), compColor(0x0FFFFFFF)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else if unread {
            // 未读：100° 酒红渐变（154,29,56,.3）→ 暗紫灰（68,32,45,.25）→ 白 3.5%
            LinearGradient(
                stops: [
                    .init(color: compColor(0x4D9A1D38), location: 0),
                    .init(color: compColor(0x4044202D), location: 0.6),
                    .init(color: compColor(0x09FFFFFF), location: 1)
                ],
                startPoint: UnitPoint(x: 0, y: 0),
                endPoint: UnitPoint(x: 1, y: 0.18)
            )
        } else {
            // 已读：白 2.5%
            compColor(0x06FFFFFF)
        }
    }
}

// MARK: - 打招呼卡（v239：大头像 + 段位 + 来源 + 引用气泡）

private struct GreetedCardView: View {

    let conv: ConversationItem
    let onTap: () -> Void
    let onLongPress: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                AppAvatar(
                    url: conv.faceUrl,
                    size: 74,
                    frameURL: conv.avatarFrame,
                    frameScale: CGFloat(conv.avatarFrameScale)
                )
                Spacer().frame(width: 12)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(conv.showName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Noir.ivory)
                            .lineLimit(1)
                        if conv.unreadCount > 0 {
                            Text("新招呼")
                                .font(.system(size: 9))
                                .foregroundStyle(compColor(0xFFFFC2D0))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(compColor(0x33C41230))
                                .clipShape(Capsule())
                                .fixedSize()
                        }
                        Spacer(minLength: 0)
                    }
                    if let levelName = conv.levelName,
                       !levelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Spacer().frame(height: 5)
                        NotificationVipChip(name: levelName, levelInTier: conv.levelNum, colorHex: nil)
                    }
                    Spacer().frame(height: 6)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(compColor(0xFF34D399))
                            .frame(width: 5, height: 5)
                        Text("从广场动态找到你 · \(messageHomeFormatTime(conv.lastMsgTime))")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.35))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer().frame(height: 10)
            HStack(spacing: 0) {
                Text("“\(conv.lastMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "想认识你" : conv.lastMessage)”")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.75))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.25))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.06), lineWidth: 1))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [compColor(0x1FC41230), compColor(0x0AFFFFFF)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(compColor(0x40C41230), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture { onTap() }
        .onLongPressGesture(minimumDuration: 0.4) { onLongPress() }
    }
}

// MARK: - 会话项 + ViewModel

struct ConversationItem: Identifiable {
    let id: String           // conversationID（无 SDK 会话时兜底 c2c_/group_）
    let peerId: String       // userID / groupID
    var isGroup: Bool
    var showName: String
    var faceUrl: String?
    var lastMessage: String
    /// 最后消息时间（毫秒）：排序 / 时间显示 / 隐藏覆盖比较
    var lastMsgTime: Int64
    var unreadCount: Int
    var isPinned: Bool
    var isOfficial: Bool
    var isMuted: Bool
    // 头像框 + 段位（后端 /member/user/list 批量补全，C2C 会话）
    var avatarFrame: String?
    var avatarFrameScale: Double = 1.0
    var levelName: String?
    var levelNum: Int?
}

/// 官方号判定（数字 ID：1001 荆棘兔 / 1002 客服 / 1003 VIP客服，对齐安卓）。
/// 官方号只能聊天：没有个人中心入口、不能加好友、不能送礼。
func jjtIsOfficialUserId(_ id: Int64?) -> Bool {
    guard let id else { return false }
    return ConversationVisibility.isOfficial(peerId: String(id))
}

@MainActor
final class ConversationListViewModel: ObservableObject {

    @Published var conversations: [ConversationItem] = []
    @Published var system: [ConversationItem] = []
    @Published var greeted: [ConversationItem] = []
    @Published var privateChats: [ConversationItem] = []
    @Published var groups: [ConversationItem] = []
    @Published var parties: [ConversationItem] = []
    /// 站内通知未读（系统消息卡 = 官方号私信未读 + 本值）
    @Published var notificationUnread: Int64 = 0
    /// 圈友总数（v239 顶栏圈友角标）
    @Published var friendCount: Int = 0
    @Published var isLoading = false
    /// 点击进入时发现群已解散 / 群在 IM 侧已删除（提示后可删除会话）
    @Published var dissolvedGroup: ConversationItem?
    @Published var deletedGroup: ConversationItem?

    private var started = false
    private var observers: [NSObjectProtocol] = []

    // ===== 本地覆盖态（对齐安卓 ConversationViewModel）=====
    /// convId -> 手动未读数（重进 App 仍保留，直到打开该会话）
    private var manualUnreadMap: [String: Int] = [:]
    /// 已「不显示」的会话：convId -> 隐藏时的最后消息时间（来新消息自动恢复）
    private var hiddenConvAtMap: [String: Int64] = [:]
    /// 本地删除过的会话 id（convId / peerId）
    private var deletedConvIds: Set<String> = []

    /// SDK 原始会话列表（未套本地覆盖）。本地覆盖只在渲染时叠加，不能回写进这份数据
    private var rawConversations: [ConversationItem] = []
    /// 群资料（imGroupId -> GroupInfo）：IM 会话里的群 faceUrl 常为空，列表群头像要回后台取
    private var groupDisplayMap: [String: GroupInfo] = [:]
    /// 我的互关好友 id 集合。
    /// nil = 尚未成功加载 → 一律按「私聊」显示：宁可打招呼卡空着，也绝不把私聊错归到打招呼。
    private var mutualFriendIds: Set<Int64>?
    /// 组局小群 imGroupId（来自我参与的组局，决定 组局 / 群聊）
    private var partyGroupIds: Set<String> = []
    private var inputsLoadedAt: TimeInterval = 0
    private var inputsLoading = false
    private var loadSeq = 0

    /// 官方号（数字 ID：1001 荆棘兔 / 1002 客服 / 1003 VIP客服），注册即自动关注，会话始终显示
    private static let officialAccounts: [(id: String, name: String)] = [
        ("1001", "荆棘兔"), ("1002", "客服"), ("1003", "VIP客服")
    ]

    init() {
        reloadLocalOverrides()
        deletedConvIds = MessageHomeStore.deletedConvIds()
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: - 启动 / 监听

    /// 进入消息 tab：注册监听并加载会话
    func start() {
        if !started {
            started = true
            reloadLocalOverrides()
            registerObservers()
        }
        Task { await loadNotificationUnread() }
        loadFriendCount()
        Task { await ensureLoginAndLoad() }
    }

    private func registerObservers() {
        let events: [Notification.Name] = [
            .jjtIMDataRefresh,
            .jjtIMConversationLocalChanged,
            .jjtIMNewMessage,
            .jjtIMUnreadChanged,
            .jjtMessageHomeChanged,
            .jjtNotificationUnreadChanged
        ]
        for event in events {
            let token = NotificationCenter.default.addObserver(
                forName: event, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in await self?.handleEvent(event) }
            }
            observers.append(token)
        }
    }

    private func handleEvent(_ event: Notification.Name) async {
        if event == .jjtMessageHomeChanged {
            reloadLocalOverrides()
            applyRawVisible()
        } else if event == .jjtNotificationUnreadChanged {
            await loadNotificationUnread()
        } else if event == .jjtIMDataRefresh {
            Task { await loadNotificationUnread() }
            loadFriendCount()
            if ImManager.shared.isLoggedIn {
                await load()
            }
        } else if (event == .jjtIMNewMessage || event == .jjtIMConversationLocalChanged || event == .jjtIMUnreadChanged) {
            if ImManager.shared.isLoggedIn {
                await load()
            }
        }
    }

    private func reloadLocalOverrides() {
        manualUnreadMap = MessageHomeStore.manualUnread()
        hiddenConvAtMap = MessageHomeStore.hiddenConvs()
    }

    private func saveHomePrefs() {
        MessageHomeStore.saveManualUnread(manualUnreadMap)
        MessageHomeStore.saveHiddenConvs(hiddenConvAtMap)
        // 底部角标 / 其他页面读到的是同一份 UserDefaults，写入后广播重算
        MessageHomeStore.notifyChanged()
    }

    private func saveDeletedIds() {
        MessageHomeStore.saveDeletedIds(deletedConvIds)
        MessageHomeStore.notifyChanged()
    }

    // MARK: - 登录 / 加载

    private func ensureLoginAndLoad() async {
        if !ImManager.shared.isLoggedIn {
            if conversations.isEmpty { isLoading = true }
            do {
                let sig = try await ImAPI.userSig(userId: TokenManager.shared.userId ?? 0)
                try await ImManager.shared.initAndLogin(userSig: sig)
            } catch {
                isLoading = false
                jjtShowToast(error.localizedDescription)
                return
            }
        }
        await load()
    }

    /// 刷新会话列表（下拉刷新 / 前台恢复）
    func reload() async {
        Task { await loadNotificationUnread() }
        loadFriendCount()
        guard ImManager.shared.isLoggedIn else { return }
        await load()
    }

    func load() async {
        loadSeq += 1
        let seq = loadSeq
        if conversations.isEmpty { isLoading = true }
        defer { if seq == loadSeq { isLoading = false } }
        do {
            let convList = try await ImManager.shared.conversationList()
            guard seq == loadSeq else { return }
            let joined = await ImManager.shared.joinedGroupIds()
            guard seq == loadSeq else { return }
            let voiceRoomGroup = VoiceRoomSession.shared.detail?.imGroupIdStr
            let mapped = convList.compactMap { mapConversation($0) }.filter { item in
                ConversationVisibility.shouldCount(
                    peerId: item.peerId,
                    isGroup: item.isGroup,
                    joinedGroupIds: joined,
                    voiceRoomGroupId: voiceRoomGroup,
                    deletedIds: []
                )
            }
            // 群资料（列表群头像/群名）+ 无会话已加入群补占位
            var groups: [GroupInfo] = []
            if !joined.isEmpty || mapped.contains(where: { $0.isGroup }) {
                if let list = try? await GroupAPI.list() {
                    guard seq == loadSeq else { return }
                    groups = list
                    var map: [String: GroupInfo] = [:]
                    for g in list {
                        if let gid = g.imGroupId, !gid.isEmpty { map[gid] = g }
                    }
                    groupDisplayMap = map
                }
            }
            var items = mapped
            let existingGroupIds = Set(items.filter(\.isGroup).map(\.peerId))
            for g in groups {
                guard let gid = g.imGroupId, !gid.isEmpty,
                      joined.contains(gid), gid != voiceRoomGroup,
                      !existingGroupIds.contains(gid) else { continue }
                if let status = g.status, status != 0 { continue }
                let cover = g.coverImage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let face = cover.isEmpty ? g.avatar : g.coverImage
                items.append(ConversationItem(
                    id: "group_\(gid)",
                    peerId: gid,
                    isGroup: true,
                    showName: g.name ?? gid,
                    faceUrl: face,
                    lastMessage: "",
                    lastMsgTime: 0,
                    unreadCount: 0,
                    isPinned: false,
                    isOfficial: false,
                    isMuted: false,
                    avatarFrame: nil,
                    avatarFrameScale: 1.0,
                    levelName: nil,
                    levelNum: nil
                ))
            }
            updateConversations(items)
        } catch {
            guard seq == loadSeq else { return }
            if let apiError = error as? APIError,
               case let .business(code, message) = apiError,
               code == 6013 || message.localizedCaseInsensitiveContains("not init") {
                return
            }
            jjtShowToast(error.localizedDescription)
        }
    }

    private func mapConversation(_ conv: V2TIMConversation) -> ConversationItem? {
        let isGroup = conv.type == .GROUP
        let groupId = conv.groupID ?? ""
        let userId = conv.userID ?? ""
        let peerId = isGroup ? groupId : userId
        guard !peerId.isEmpty else { return nil }
        let convId = conv.conversationID ?? (isGroup ? "group_\(groupId)" : "c2c_\(userId)")
        let lastDate = conv.lastMessage?.timestamp
        let lastMs = Int64((lastDate?.timeIntervalSince1970 ?? 0) * 1000)
        let official = !isGroup && ConversationVisibility.isOfficial(peerId: peerId)
        var showName = conv.showName ?? ""
        if showName.isEmpty { showName = peerId }
        if official, let account = Self.officialAccounts.first(where: { $0.id == peerId }),
           showName == peerId {
            showName = account.name
        }
        return ConversationItem(
            id: convId,
            peerId: peerId,
            isGroup: isGroup,
            showName: showName,
            faceUrl: conv.faceUrl,
            lastMessage: Self.lastMessageText(conv.lastMessage),
            lastMsgTime: lastMs,
            unreadCount: Int(conv.unreadCount),
            isPinned: conv.isPinned,
            isOfficial: official,
            isMuted: conv.recvOpt.rawValue == 2,
            avatarFrame: nil,
            avatarFrameScale: 1.0,
            levelName: nil,
            levelNum: nil
        )
    }

    private func updateConversations(_ conversations: [ConversationItem]) {
        // 1) 本地删除过滤：来新消息（lastMessage 非空）自动恢复
        var filtered: [ConversationItem] = []
        filtered.reserveCapacity(conversations.count + 3)
        var deletedChanged = false
        for conv in conversations {
            let blocked = deletedConvIds.contains(conv.id) || deletedConvIds.contains(conv.peerId)
            if blocked && !conv.lastMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                deletedConvIds.remove(conv.id)
                deletedConvIds.remove(conv.peerId)
                deletedChanged = true
                filtered.append(conv)
            } else if !blocked {
                filtered.append(conv)
            }
        }
        if deletedChanged { saveDeletedIds() }

        // 2) 确保官方号会话始终显示（数字 ID：1001 荆棘兔 / 1002 客服 / 1003 VIP客服）
        for account in Self.officialAccounts {
            if filtered.contains(where: { !$0.isGroup && $0.peerId == account.id }) { continue }
            filtered.append(ConversationItem(
                id: "c2c_\(account.id)",
                peerId: account.id,
                isGroup: false,
                showName: account.name,
                faceUrl: nil,
                lastMessage: "",
                lastMsgTime: 0,
                unreadCount: 0,
                isPinned: false,
                isOfficial: true,
                isMuted: false,
                avatarFrame: nil,
                avatarFrameScale: 1.0,
                levelName: nil,
                levelNum: nil
            ))
        }

        // 3) 套用「不显示该聊天」：来新消息（lastMsgTime 比隐藏时更新）自动恢复显示
        var staged: [ConversationItem] = []
        staged.reserveCapacity(filtered.count)
        var hiddenChanged = false
        for conv in filtered {
            if let hiddenAt = hiddenConvAtMap[conv.id] {
                let hasNewMessage = conv.lastMsgTime > hiddenAt &&
                    !conv.lastMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if hasNewMessage {
                    hiddenConvAtMap.removeValue(forKey: conv.id)
                    hiddenChanged = true
                    staged.append(conv)
                }
            } else {
                staged.append(conv)
            }
        }
        if hiddenChanged { saveHomePrefs() }

        rawConversations = enrichGroups(staged)
        applyClassified(rawConversations)
        // 批量查 C2C 用户的昵称/头像/头像框/段位
        resolveC2CNicknames(raw: rawConversations)
        // 互关判定 + 组局小群（决定 打招呼/私聊、群聊/组局 分流），完成后自动重分类
        ensureClassificationInputs()
    }

    /// 按分类写入 state（消息首页 4 张卡 + 私聊列表的唯一数据源）。
    /// 入口统一套用「标为未读」本地覆盖：markUnread / hideConversation 都只改 map 后调本函数。
    private func applyClassified(_ raw: [ConversationItem]) {
        let list = raw.map { conv -> ConversationItem in
            // 免打扰：SDK recvOpt 或本地覆盖任一为真都算
            var base = conv
            let muted = base.isMuted || ChatMuteStore.isMuted(base.id)
            if muted && !base.isMuted { base.isMuted = true }
            let manual = manualUnreadMap[base.id] ?? 0
            if manual > base.unreadCount { base.unreadCount = manual }
            return base
        }
        // 排序统一口径：置顶优先 → 有未读优先 → 最后消息时间倒序
        let homeOrder: (ConversationItem, ConversationItem) -> Bool = { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            if (a.unreadCount > 0) != (b.unreadCount > 0) { return a.unreadCount > 0 }
            return a.lastMsgTime > b.lastMsgTime
        }
        let system = list.filter(\.isOfficial).sorted(by: homeOrder)
        let direct = list.filter { !$0.isGroup && !$0.isOfficial }
        let greeted = direct.filter { isGreeted($0.peerId) }.sorted(by: homeOrder)
        let privateChats = direct.filter { !isGreeted($0.peerId) }.sorted(by: homeOrder)
        let groupsAll = list.filter(\.isGroup)
        let parties = groupsAll.filter { partyGroupIds.contains($0.peerId) }.sorted(by: homeOrder)
        let groups = groupsAll.filter { !partyGroupIds.contains($0.peerId) }.sorted(by: homeOrder)
        self.conversations = list
        self.system = system
        self.greeted = greeted
        self.privateChats = privateChats
        self.groups = groups
        self.parties = parties
    }

    /// 是否属于「打招呼」（确证非互关）。好友集合未知时返回 false → 按私聊显示
    private func isGreeted(_ peerId: String) -> Bool {
        guard let friends = mutualFriendIds, let id = Int64(peerId) else { return false }
        return !friends.contains(id)
    }

    /// 按当前「不显示」覆盖过滤原始列表后渲染
    private func applyRawVisible() {
        let visible = rawConversations.filter { hiddenConvAtMap[$0.id] == nil }
        applyClassified(visible)
    }

    // MARK: - 分类外部输入（好友集合 / 我参与的组局）

    private func ensureClassificationInputs() {
        if inputsLoading { return }
        let now = Date().timeIntervalSince1970
        if now - inputsLoadedAt < 5 * 60 { return }
        inputsLoading = true
        Task { [weak self] in
            guard let self else { return }
            var bothLoaded = true
            if let page = try? await FollowAPI.friends(), let list = page.list {
                self.mutualFriendIds = Set(list.map(\.userId))
            } else {
                bothLoaded = false
            }
            if let page = try? await GroupEventAPI.v2List(pageSize: 50, tab: "mine_joined"),
               let list = page.list {
                self.partyGroupIds = Set(list.compactMap { $0.imGroupIdStr }.filter { !$0.isEmpty })
            } else {
                bothLoaded = false
            }
            // 两个输入都拿到才算加载完成；任一失败不置位 → 下次会话变化（或 5 分钟后）自动重试
            if bothLoaded {
                self.inputsLoadedAt = Date().timeIntervalSince1970
            }
            self.inputsLoading = false
            self.applyRawVisible()
        }
    }

    // MARK: - C2C 昵称 / 头像框 / 段位（缓存优先 + 网络刷新）

    private func resolveC2CNicknames(raw: [ConversationItem]) {
        let c2cIds = raw.filter { !$0.isGroup && !$0.isOfficial }
            .compactMap { Int64($0.peerId) }
        let uniqueIds = Array(Set(c2cIds))
        guard !uniqueIds.isEmpty else { return }
        // 缓存立即填充：头像框/段位即时显示，不等 1 秒网络往返
        applyDisplays(UserDisplayCache.getMap(uniqueIds))
        Task { [weak self] in
            guard let self else { return }
            guard let users = try? await UserAPI.getUserInfoList(ids: uniqueIds) else { return }
            let displays = users.map { $0.toCachedDisplay() }
            UserDisplayCache.putAll(displays)
            var map: [Int64: CachedDisplay] = [:]
            for d in displays { map[d.id] = d }
            self.applyDisplays(map)
        }
    }

    private func applyDisplays(_ displays: [Int64: CachedDisplay]) {
        guard !displays.isEmpty else { return }
        rawConversations = rawConversations.map { conv in
            guard !conv.isGroup, !conv.isOfficial,
                  let uid = Int64(conv.peerId), let user = displays[uid] else { return conv }
            var c = conv
            if c.showName.isEmpty || c.showName == c.peerId {
                c.showName = user.nickname ?? "用户\(user.id)"
            }
            c.faceUrl = user.avatar ?? c.faceUrl
            // 网络响应偶发缺字段时保留旧值，不能用 null 把缓存里已有的头像框擦掉
            c.avatarFrame = user.avatarFrame ?? c.avatarFrame
            if user.avatarFrame != nil {
                c.avatarFrameScale = user.avatarFrameScale
            }
            c.levelName = user.levelName ?? c.levelName
            c.levelNum = user.levelNum ?? c.levelNum
            return c
        }
        applyRawVisible()
    }

    /// 群会话补群名/群头像：IM 会话的 faceUrl 对群经常为空，后台 im_group 才有封面
    private func enrichGroups(_ list: [ConversationItem]) -> [ConversationItem] {
        if groupDisplayMap.isEmpty { return list }
        return list.map { conv in
            guard conv.isGroup, let g = groupDisplayMap[conv.peerId] else { return conv }
            var c = conv
            if let name = g.name, !name.isEmpty { c.showName = name }
            let cover = g.coverImage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let face = cover.isEmpty ? g.avatar : g.coverImage
            if let face, !face.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                c.faceUrl = face
            }
            return c
        }
    }

    // MARK: - 站内通知未读 / 圈友总数

    /// 站内通知未读（系统消息卡用；失败静默，不影响消息列表）
    private func loadNotificationUnread() async {
        guard let unread = try? await NotificationAPI.unreadCount() else { return }
        notificationUnread = unread.total ?? 0
    }

    private func loadFriendCount() {
        Task { [weak self] in
            guard let self else { return }
            guard let page = try? await FollowAPI.friends(), let list = page.list else { return }
            self.friendCount = list.count
        }
    }

    // MARK: - 本地覆盖操作（标为未读 / 置顶 / 不显示 / 删除 / 已读）

    /// 标记已读：同时清掉本地「标为未读」覆盖；列表立即归零，不等 SDK 回调
    func markRead(_ convId: String) {
        ImManager.shared.markRead(conversationID: convId)
        manualUnreadMap.removeValue(forKey: convId)
        saveHomePrefs()
        rawConversations = rawConversations.map { conv in
            guard conv.id == convId else { return conv }
            var c = conv
            c.unreadCount = 0
            return c
        }
        applyRawVisible()
    }

    /// 标为未读：IM SDK 不支持把已读态改回未读，用本地覆盖（1 条起）
    func markUnread(_ conv: ConversationItem) {
        manualUnreadMap[conv.id] = max(1, conv.unreadCount)
        saveHomePrefs()
        applyRawVisible()
    }

    /// 置顶 / 取消置顶（立即生效，随后以 SDK 回调结果收敛）
    func togglePin(_ conv: ConversationItem) {
        let target = !conv.isPinned
        if let idx = rawConversations.firstIndex(where: { $0.id == conv.id }) {
            rawConversations[idx].isPinned = target
            applyRawVisible()
        }
        Task {
            try? await ImManager.shared.pinConversation(conv.id, pinned: target)
            await load()
        }
    }

    /// 不显示该聊天：本地隐藏，来新消息自动恢复
    func hideConversation(_ conv: ConversationItem) {
        hiddenConvAtMap[conv.id] = conv.lastMsgTime
        saveHomePrefs()
        applyRawVisible()
    }

    /// 删除会话（清本地覆盖 + 更新本地列表 + SDK 删除）
    func deleteConversation(_ conv: ConversationItem) {
        deletedConvIds.insert(conv.id)
        deletedConvIds.insert(conv.peerId)
        saveDeletedIds()
        // 删掉会话后旧「标为未读 / 不显示」覆盖必须一起清，否则重建会话时假未读复活
        manualUnreadMap.removeValue(forKey: conv.id)
        hiddenConvAtMap.removeValue(forKey: conv.id)
        saveHomePrefs()
        rawConversations.removeAll { $0.id == conv.id }
        applyRawVisible()
        Task { [weak self] in
            guard let self else { return }
            do {
                try await ImManager.shared.deleteConversation(conv.id)
                // 只移除 convId，保留 peerId 作为兜底：SDK 列表延迟一拍时不让会话立刻复活
                self.deletedConvIds.remove(conv.id)
                self.saveDeletedIds()
                await self.load()
            } catch {
                self.deletedConvIds.remove(conv.id)
                self.saveDeletedIds()
            }
        }
    }

    /// v239 消息首页「已读」：全部会话 + 站内通知一次清空
    func markAllRead() {
        for conv in conversations where conv.unreadCount > 0 {
            ImManager.shared.markRead(conversationID: conv.id)
        }
        manualUnreadMap.removeAll()
        saveHomePrefs()
        rawConversations = rawConversations.map { conv in
            var c = conv
            c.unreadCount = 0
            return c
        }
        applyRawVisible()
        Task {
            _ = try? await NotificationAPI.markAllRead(category: nil)
            await loadNotificationUnread()
        }
    }

    // MARK: - 群校验 / 已解散群提示

    func clearDeletedGroup() { deletedGroup = nil }
    func clearDissolvedGroup() { dissolvedGroup = nil }

    func deleteDeletedConversation() {
        guard let conv = deletedGroup else { return }
        deletedGroup = nil
        deleteConversation(conv)
    }

    func deleteDissolvedConversation() {
        guard let conv = dissolvedGroup else { return }
        dissolvedGroup = nil
        deleteConversation(conv)
    }

    /// 点击群会话进入前校验（对齐安卓 checkGroupBeforeEnter）：
    /// 只有「服务端明确返回成功且群状态异常」才判为解散；HTTP/业务非 404 异常一律放行。
    /// 后台没有 im_group 记录时再看 IM：IM 群已不存在才提示「群聊已删除」。
    func enterConversation(_ conv: ConversationItem, onEnter: @escaping () -> Void) {
        guard conv.isGroup else { onEnter(); return }
        Task {
            do {
                let group = try await GroupAPI.get(imGroupId: conv.peerId)
                if let status = group.status, status != 0 {
                    dissolvedGroup = conv
                } else {
                    onEnter()
                }
            } catch {
                if Self.isGroupNotFound(error) {
                    let result = await ImManager.shared.checkGroupExists(groupId: conv.peerId)
                    if !result.exists && (result.errorCode == nil || result.errorCode == 10010) {
                        deletedGroup = conv
                    } else {
                        onEnter()
                    }
                } else {
                    onEnter()
                }
            }
        }
    }

    private static func isGroupNotFound(_ error: Error) -> Bool {
        guard let apiError = error as? APIError,
              case let .business(code, message) = apiError else { return false }
        return code == 404 || (code == -1 && message == "数据为空")
    }

    // MARK: - 消息摘要

    /// 会话最后一条消息摘要（对齐安卓 ConversationViewModel.toBrief / customBrief）
    private static func lastMessageText(_ msg: V2TIMMessage?) -> String {
        guard let msg else { return "" }
        if msg.status == .MSG_STATUS_LOCAL_REVOKED { return "[消息已撤回]" }
        switch msg.elemType {
        case .ELEM_TYPE_TEXT:
            return msg.textElem?.text ?? ""
        case .ELEM_TYPE_IMAGE:
            return "[图片]"
        case .ELEM_TYPE_SOUND:
            let sec = Int(msg.soundElem?.duration ?? 0)
            return sec > 0 ? "[语音] \(sec)″" : "[语音]"
        case .ELEM_TYPE_VIDEO:
            return "[视频]"
        case .ELEM_TYPE_CUSTOM:
            guard let data = msg.customElem?.data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = obj["type"] as? String else { return "[消息]" }
            switch type {
            case "red_packet":
                let rawGreeting = (obj["greeting"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let greeting = rawGreeting.isEmpty ? "恭喜发财，大吉大利" : rawGreeting
                let to = (obj["to"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return (to.isEmpty ? "[红包] " : "[专属红包] ") + greeting
            case "gift":
                return "[礼物] " + (obj["name"] as? String ?? "")
            case "sticker":
                return "[表情]"
            case "post_share":
                let title = (obj["title"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return title.isEmpty ? "[帖子]" : "[帖子] \(title)"
            case "activity":
                let title = (obj["title"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return title.isEmpty ? "[活动]" : "[活动] \(title)"
            case "wish":
                return "[心愿]"
            case "image":
                return "[图片]"
            default:
                return "[消息]"
            }
        default:
            return "[消息]"
        }
    }
}

// MARK: - 颜色 / 时间格式工具

/// Compose `Color(0xAARRGGBB)` → SwiftUI Color（直通 alpha，和安卓取值一一对应）
private func compColor(_ argb: UInt32) -> Color {
    let a = Double((argb >> 24) & 0xFF) / 255.0
    let r = Double((argb >> 16) & 0xFF) / 255.0
    let g = Double((argb >> 8) & 0xFF) / 255.0
    let b = Double(argb & 0xFF) / 255.0
    return Color(red: r, green: g, blue: b).opacity(a)
}

/// 时间格式化（对齐安卓 ConversationScreen.formatTime）：
/// 今天 HH:mm；昨天「昨天」；同年更早 MM-dd；跨年 yyyy-MM-dd
private func messageHomeFormatTime(_ milliseconds: Int64) -> String {
    guard milliseconds > 0 else { return "" }
    let date = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
    let now = Date()
    let calendar = Calendar.current
    let nowYear = calendar.component(.year, from: now)
    let msgYear = calendar.component(.year, from: date)
    guard nowYear == msgYear else {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
    if calendar.isDate(date, inSameDayAs: now) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
    let nowDay = calendar.ordinality(of: .day, in: .year, for: now) ?? 0
    let msgDay = calendar.ordinality(of: .day, in: .year, for: date) ?? 0
    if nowDay - msgDay == 1 { return "昨天" }
    let f = DateFormatter()
    f.dateFormat = "MM-dd"
    return f.string(from: date)
}
