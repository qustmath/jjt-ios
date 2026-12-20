import SwiftUI

extension Notification.Name {
    /// 切换主 Tab（object 为 tag Int：0 主页 1 广场 2 消息 3 我的），对齐安卓 navigateToTab
    static let jjtSwitchTab = Notification.Name("jjtSwitchTab")
    /// 全局轻提示（object 为提示文本 String）
    static let jjtToast = Notification.Name("jjtToast")
}

/// 任意页面弹轻提示（对齐安卓 Toast / ErrorBus）
func jjtShowToast(_ text: String) {
    NotificationCenter.default.post(name: .jjtToast, object: text)
}

/// 主界面：主页 / 广场 / [+] / 消息 / 我的（对齐安卓 Noir TabBar：
/// 深底 #0C0C10 + 顶部鎏金发丝线 + 中央酒红渐变发布圆钮）
struct MainTabView: View {

    @EnvironmentObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = 0
    @State private var toast: String?
    @State private var showCreatePost = false
    // 消息未读角标（activity 级单例；排除官方号，IM 推送实时刷新）
    @ObservedObject private var whisper = WhisperUnreadCenter.shared
    // 首启功能指引运行态（触发条件 / 覆盖层显隐 / Tab 锁定 / 彩蛋避让）
    @ObservedObject private var guide = GuideRuntime.shared
    // 运营弹窗 DeepLink 跳转目标
    @State private var deepLink: DeepLinkTarget?

    /// 运营弹窗/banner 的跳转目标（对齐安卓 handleDeepLink 子集）
    enum DeepLinkTarget: Identifiable {
        case wheel, activity(Int64), post(Int64), friend(Int64), group(String), pageant, article(Int64)
        case groupEvent(Int64)
        /// 心愿：带 id 打开详情，nil 打开心愿墙首页
        case wish(Int64?)
        var id: String {
            switch self {
            case .wheel: return "wheel"
            case .activity(let aid): return "activity_\(aid)"
            case .post(let pid): return "post_\(pid)"
            case .friend(let uid): return "friend_\(uid)"
            case .group(let gid): return "group_\(gid)"
            case .pageant: return "pageant"
            case .article(let aid): return "article_\(aid)"
            case .groupEvent(let eid): return "group_event_\(eid)"
            case .wish(let id): return "wish_\(id ?? 0)"
            }
        }
    }

    var body: some View {
        ZStack {
            TabView(selection: $selection) {
                HomeView().tag(0)
                SquareView().tag(1)
                ConversationListView().tag(2)
                MeView().tag(3)
            }
            // 分页容器：左右滑跟手切换主 tab（对齐安卓 HorizontalPager）
            .tabViewStyle(.page(indexDisplayMode: .never))
            // 底部留出导航条高度，内容不被遮挡
            .safeAreaInset(edge: .bottom, spacing: 0) { noirTabBar }
            // 引导期间锁 Tab 横滑与下层点击/无障碍焦点，结束后恢复
            .allowsHitTesting(!guide.active)
            .accessibilityHidden(guide.active)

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
                        .padding(.bottom, 120)
                        .transition(.opacity)
                }
                .accessibilityHidden(guide.active)
            }

            // 首启功能指引（在 TabView 之上、EggPopupHost 之下：彩蛋优先，出现时引导暂停隐藏）
            if guide.active {
                GuideTourView(
                    uid: guide.activeUid,
                    selection: $selection,
                    paused: guidePaused
                )
            }

            // 全局彩蛋弹窗（对齐安卓根部 EggPopup）
            EggPopupHost()

            // 运营启动弹窗：产品决定关闭（2026-08，StartupPopupHost 保留文件备后续开启）
        }
        .coordinateSpace(name: GuideCoordinateSpace.root)
        // 每日活跃上报（每日首次生效，对齐安卓启动调用）+ 消息未读角标启动
        .task {
            AcademyGate.shared.loadIfNeeded()
            _ = try? await TaskAPI.dailyActive()
            whisper.start()
        }
        // 首启功能指引触发：条件满足后延迟约 600ms 二次确认，再启动（从 GuideStore 断点恢复）
        .task(id: guideTriggerKey) {
            let uid = guideTriggerKey.uid
            await runGuideTrigger(uid: uid)
        }
        // 外部深链暂存消费：冷启动/登录完成进入主界面时消费（onAppear），热启动由 AppState 变更触发
        .onAppear {
            consumePendingWishDeepLink()
        }
        .onChange(of: appState.pendingWishDeepLink) { _, newValue in
            if let pending = newValue {
                consumePendingWishDeepLink(pending)
            }
        }
        // 运营弹窗/banner DeepLink 统一跳转
        .onReceive(NotificationCenter.default.publisher(for: .jjtDeepLink)) { note in
            guard let obj = note.object as? [String: Any], let t = obj["t"] as? String else { return }
            switch t {
            case "wheel":
                deepLink = .wheel
            case "activity":
                if let aid = (obj["aid"] as? NSNumber)?.int64Value { deepLink = .activity(aid) }
            case "post":
                if let pid = (obj["pid"] as? NSNumber)?.int64Value { deepLink = .post(pid) }
            case "friend":
                if let uid = (obj["uid"] as? NSNumber)?.int64Value { deepLink = .friend(uid) }
            case "group":
                if let gid = obj["gid"] as? String { deepLink = .group(gid) }
            case "pageant":
                deepLink = .pageant
            case "article":
                if let aid = (obj["articleId"] as? NSNumber)?.int64Value { deepLink = .article(aid) }
            case "group_event":
                if let eid = (obj["id"] as? NSNumber)?.int64Value, eid > 0 {
                    deepLink = .groupEvent(eid)
                } else {
                    showToast("组局链接无效")
                }
            case "wish":
                switch WishShareLogic.resolvePayload(obj) {
                case .home:
                    deepLink = .wish(nil)
                case .detail(let id):
                    deepLink = .wish(id)
                case .invalid:
                    showToast(WishShareLogic.INVALID_LINK_NOTICE)
                }
            default:
                showToast("敬请期待")
            }
        }
        .fullScreenCover(item: $deepLink) { target in
            switch target {
            case .wheel: WheelView()
            case .activity(let aid): ActivityView(activityId: aid)
            case .post(let pid): PostDetailView(postId: pid)
            case .friend(let uid): UserProfileView(userId: uid)
            case .group(let gid): ChatView(peerId: gid, isGroup: true, title: nil)
            case .pageant: PageantHomeView()
            case .article(let aid): ArticleView(articleId: aid)
            case .groupEvent(let eid): GroupEventDetailView(eventId: eid)
            case .wish(let id): WishView(initialView: .all, initialWishId: id)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .jjtSwitchTab)) { note in
            // 引导期间由引导驱动切 Tab，外部切换忽略以免打断当前步骤
            guard !guide.active else { return }
            if let tag = note.object as? Int {
                withAnimation { selection = tag }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .jjtToast)) { note in
            if let text = note.object as? String {
                showToast(text)
            }
        }
        .fullScreenCover(isPresented: $showCreatePost) { CreatePostView() }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run { withAnimation { toast = nil } }
        }
    }

    /// 消费 AppState 暂存的外部心愿深链：清 pending 并打开对应心愿详情
    private func consumePendingWishDeepLink(_ pending: PendingWishDeepLink? = nil) {
        guard let target = pending ?? appState.pendingWishDeepLink else { return }
        appState.pendingWishDeepLink = nil
        deepLink = .wish(target.wishId)
    }

    // MARK: - 自定义导航条

    private var noirTabBar: some View {
        VStack(spacing: 0) {
            // 顶部鎏金发丝线
            Rectangle()
                .fill(Noir.goldLine)
                .frame(height: 1)

            HStack(spacing: 0) {
                tabButton(index: 0, label: "主页", icon: "house")
                tabButton(index: 1, label: "广场", icon: "flame")
                publishButton
                tabButton(index: 2, label: "消息", icon: "message", badge: whisper.count)
                tabButton(index: 3, label: "我的", icon: "person")
            }
            .frame(height: 64)
        }
        .background(
            Color(red: 0x0C/255, green: 0x0C/255, blue: 0x10/255)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func tabButton(index: Int, label: String, icon: String, badge: Int = 0) -> some View {
        let selected = selection == index
        let color: Color = selected ? Noir.crimsonHot : Color.white.opacity(0.35)
        return Button { selection = index } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: 21))
                        .foregroundStyle(color)
                    // 消息未读角标（排除官方号，实时刷新）
                    if badge > 0 {
                        CountBadge(count: badge)
                            .offset(x: 10, y: -4)
                    }
                }
                Text(label)
                    .font(.system(size: 10, weight: selected ? .medium : .regular))
                    .foregroundStyle(color)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 底部「广场」Tab 锚点（功能指引第 1 步）
        .guideAnchorIfPresent(index == 1 ? GuideSteps.anchorTabSquare : nil)
    }

    // MARK: - 首启功能指引触发

    private var guideUid: Int64 {
        TokenManager.shared.userId ?? 0
    }

    private var guidePaused: Bool {
        scenePhase != .active
            || !appState.isLoggedIn
            || guide.eggVisible
            || guide.startupPopupVisible
            || deepLink != nil
            || showCreatePost
            || appState.pendingWishDeepLink != nil
    }

    private var guideTriggerKey: GuideTriggerKey {
        GuideTriggerKey(
            uid: guideUid,
            isLoggedIn: appState.isLoggedIn,
            selection: selection,
            active: guide.active,
            eggVisible: guide.eggVisible,
            startupPopupVisible: guide.startupPopupVisible,
            hasDeepLink: deepLink != nil,
            showCreatePost: showCreatePost,
            hasPendingWishDeepLink: appState.pendingWishDeepLink != nil,
            sceneActive: scenePhase == .active
        )
    }

    /// 触发判据只写一份：延迟前后各判一次，避免条件漂移。
    private func canStartGuide(uid: Int64) -> Bool {
        guard uid > 0, appState.isLoggedIn else { return false }
        guard TokenManager.shared.userId == uid else { return false }
        guard !guide.active, !GuideStore.isSeen(uid: uid) else { return false }
        guard selection == 0 else { return false }
        guard scenePhase == .active else { return false }
        guard !guide.eggVisible, !guide.startupPopupVisible else { return false }
        guard deepLink == nil, !showCreatePost, appState.pendingWishDeepLink == nil else { return false }
        return true
    }

    @MainActor
    private func runGuideTrigger(uid: Int64) async {
        guard canStartGuide(uid: uid) else { return }
        // 等首页布局与弹窗队列稳定
        guard await GuideTiming.sleep(GuideTiming.startDelayNanoseconds) else { return }
        var waitedForModal = false
        while !Task.isCancelled {
            guard canStartGuide(uid: uid) else { return }
            if !GuideScreenMetrics.isCoverPresented { break }
            waitedForModal = true
            guard await GuideTiming.sleep(GuideTiming.modalRetryNanoseconds) else { return }
        }
        if waitedForModal {
            // 子页面 fullScreenCover 刚关闭：再给布局一拍稳定时间
            guard await GuideTiming.sleep(GuideTiming.modalRetryNanoseconds) else { return }
        }
        guard !Task.isCancelled, canStartGuide(uid: uid) else { return }
        guide.start(uid: uid)
    }

    /// 中央发布按钮（酒红渐变圆钮）
    private var publishButton: some View {
        Button { showCreatePost = true } label: {
            ZStack {
                Circle()
                    .fill(LinearGradient(stops: [
                        .init(color: Color(red: 0xD9/255, green: 0x04/255, blue: 0x29/255), location: 0.0),
                        .init(color: Noir.crimsonDeep, location: 0.6),
                        .init(color: Noir.wine, location: 1.0),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 52, height: 52)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 功能指引触发输入快照（任一变化取消等待并重新判定）
private struct GuideTriggerKey: Equatable {
    let uid: Int64
    let isLoggedIn: Bool
    let selection: Int
    let active: Bool
    let eggVisible: Bool
    let startupPopupVisible: Bool
    let hasDeepLink: Bool
    let showCreatePost: Bool
    let hasPendingWishDeepLink: Bool
    let sceneActive: Bool
}

/// 占位页（逐页迁移安卓功能时替换）
struct PlaceholderPage: View {
    let title: String
    let en: String
    let icon: String

    var body: some View {
        ZStack {
            Noir.background.ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 40))
                    .foregroundStyle(Noir.gold.opacity(0.6))
                Text(title)
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(Noir.goldText)
                Text("\(en) · 建设中")
                    .font(.system(size: 11))
                    .tracking(3)
                    .foregroundStyle(Noir.textTertiary)
            }
        }
    }
}
