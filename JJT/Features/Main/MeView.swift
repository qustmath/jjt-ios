import SwiftUI

/// 我的 — 暗夜奢华风（对齐安卓 `ProfileScreen.kt` v239 + 12-15 入口精简）
/// 结构：顶栏（我的二维码 / 扫一扫）→ 身份区（TierFrame 头像 + 铅笔角标 / 昵称 + 统一会员牌或升级VIP / 签名 / 个人主页）→
///       今日任务进度面板（进度环 + 进度条，进任务中心）→ 常用服务（我的钱包 / 收藏 / 票夹）→
///       商城（双主卡 + 三链接）→ 账号与服务（7 行）→ 底部 96 占位
struct MeView: View {

    @StateObject private var vm = MeViewModel()
    /// 学园开关（fail-close；MainTabView 启动时拉取一次）
    @ObservedObject private var academyGate = AcademyGate.shared

    @State private var showProfile = false
    @State private var showWallet = false
    @State private var showMemberCenter = false
    @State private var showSettings = false
    @State private var showAccountSecurity = false
    @State private var showRealname = false
    @State private var showAbout = false
    @State private var showMyQrCode = false
    @State private var showInvite = false
    @State private var showTaskCenter = false
    @State private var showTicketWallet = false
    @State private var showAddress = false
    @State private var showEditProfile = false
    @State private var showMall = false
    @State private var showOrders = false
    @State private var showCouponCenter = false
    @State private var showFavorites = false
    @State private var showPostFavorites = false
    @State private var showCourseFavorites = false
    @State private var showScan = false
    /// 功能指引第 3/4 步滚动请求去重（token）
    @State private var scheduledGuideScrollToken = 0

    var body: some View {
        ZStack {
            pageBackground

            if vm.isLoading && vm.user == nil {
                ProgressView()
                    .tint(Noir.crimson)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            headerBar
                            identitySection
                            taskPanel
                            servicesSection
                            mallSection
                            accountSection
                            Spacer().frame(height: 96)
                        }
                    }
                    .refreshable { vm.load() }
                    // 功能指引第 3/4 步：滚到钱包 / 商城
                    .onAppear {
                        handleGuideScrollRequest(GuideRuntime.shared.scrollRequest, proxy: proxy)
                    }
                    .onReceive(GuideRuntime.shared.$scrollRequest) { request in
                        handleGuideScrollRequest(request, proxy: proxy)
                    }
                }
            }
        }
        .onAppear { vm.load() }
        // 入口角标轮询（15s，对齐安卓）：TabView 页常驻 onAppear 不再触发，停留本页也能跟上票/单/券变化
        .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { _ in
            vm.loadBadges()
        }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("知道了") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
        .fullScreenCover(isPresented: $showProfile, onDismiss: { vm.load() }) {
            UserProfileView(userId: TokenManager.shared.userId ?? 0)
        }
        .fullScreenCover(isPresented: $showWallet, onDismiss: { vm.load() }) {
            WalletHomeView()
        }
        .fullScreenCover(isPresented: $showMemberCenter, onDismiss: { vm.load() }) {
            MemberCenterView()
        }
        .fullScreenCover(isPresented: $showMyQrCode) {
            MyQrCodeView()
        }
        .fullScreenCover(isPresented: $showScan) {
            ScanView()
        }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView()
        }
        .fullScreenCover(isPresented: $showAccountSecurity, onDismiss: { vm.load() }) {
            AccountSecurityView()
        }
        .fullScreenCover(isPresented: $showRealname) {
            RealnameVerifyView()
        }
        .fullScreenCover(isPresented: $showAbout) {
            AboutView()
        }
        .fullScreenCover(isPresented: $showInvite) {
            InviteView()
        }
        .fullScreenCover(isPresented: $showTaskCenter, onDismiss: { vm.load() }) {
            TaskCenterView()
        }
        .fullScreenCover(isPresented: $showTicketWallet) {
            TicketWalletView()
        }
        .fullScreenCover(isPresented: $showAddress) {
            AddressListView()
        }
        .fullScreenCover(isPresented: $showEditProfile, onDismiss: { vm.load() }) {
            ProfileEditView(
                onDone: { showEditProfile = false },
                onBack: { showEditProfile = false }
            )
        }
        .fullScreenCover(isPresented: $showMall) {
            MallHomeView()
        }
        .fullScreenCover(isPresented: $showOrders) {
            OrderListView()
        }
        .fullScreenCover(isPresented: $showCouponCenter) {
            CouponCenterView()
        }
        .fullScreenCover(isPresented: $showFavorites) {
            FavoriteView()
        }
        .fullScreenCover(isPresented: $showPostFavorites) {
            PostInteractionListView(kind: .favorite)
        }
        .fullScreenCover(isPresented: $showCourseFavorites) {
            CourseFavoritesView()
        }
    }

    // MARK: - 背景（竖渐变 + 右上琥珀 / 左侧酒红氛围光晕）

    private var pageBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0x16 / 255, green: 0x0F / 255, blue: 0x0D / 255),
                    Color(red: 0x0D / 255, green: 0x0A / 255, blue: 0x0A / 255),
                    Color(red: 0x09 / 255, green: 0x09 / 255, blue: 0x0B / 255)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // 右上琥珀
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0xEB / 255, green: 0xA1 / 255, blue: 0x53 / 255).opacity(Double(0x75) / 255.0),
                            Color(red: 0x8D / 255, green: 0x41 / 255, blue: 0x1E / 255).opacity(0.2),
                            .clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 160
                    )
                )
                .frame(width: 320, height: 320)
                .offset(x: 96, y: -64)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

            // 左侧酒红
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0x7D / 255, green: 0x16 / 255, blue: 0x28 / 255).opacity(Double(0x47) / 255.0),
                            .clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 150
                    )
                )
                .frame(width: 300, height: 300)
                .offset(x: -140, y: 180)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: - 顶栏（我的二维码 / 扫一扫）

    private var headerBar: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            headerButton(icon: "ic_lucide_qr_code", label: "我的二维码") { showMyQrCode = true }
            headerButton(icon: "ic_lucide_scan_line", label: "扫一扫") { showScan = true }
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
    }

    private func headerButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            LucideIcon(
                name: icon,
                size: 16,
                color: Color(red: 0xFA / 255, green: 0xEA / 255, blue: 0xD9 / 255).opacity(Double(0xB3) / 255.0)
            )
            .frame(width: 38, height: 38)
            .background(
                Circle().fill(
                    Color(red: 0xFF / 255, green: 0xEF / 255, blue: 0xDC / 255).opacity(Double(0x0B) / 255.0)
                )
            )
            .overlay(
                Circle().stroke(
                    Color(red: 0xFF / 255, green: 0xE8 / 255, blue: 0xCE / 255).opacity(Double(0x1A) / 255.0),
                    lineWidth: 1
                )
            )
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - 身份区

    private var identitySection: some View {
        HStack(alignment: .center, spacing: 17) {
            avatarGroup
            VStack(alignment: .leading, spacing: 0) {
                nicknameRow
                Spacer().frame(height: 8)
                signatureText
                Spacer().frame(height: 10)
                profileLink
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 22)
        .padding(.top, 24)
        .padding(.bottom, 20)
    }

    private var avatarGroup: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                Circle()
                    .fill(Noir.bg)
                    .frame(width: 92, height: 92)
                avatarView
            }
            .frame(width: 92, height: 92)

            // 编辑 / 进入个人主页（v239 铅笔角标）
            Button { showProfile = true } label: {
                LucideIcon(name: "ic_lucide_pencil", size: 12, color: Noir.goldLight)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color(red: 0x2A / 255, green: 0x1B / 255, blue: 0x16 / 255)))
                    .overlay(Circle().stroke(Noir.gold.opacity(0.45), lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("编辑资料")
            .offset(x: 2, y: 2)
        }
        .padding(6)
    }

    private var hasCustomAvatarFrame: Bool {
        guard let frame = vm.user?.avatarFrame else { return false }
        return !frame.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private var avatarView: some View {
        if hasCustomAvatarFrame {
            AppAvatar(
                url: vm.user?.avatar,
                size: 92,
                frameURL: vm.user?.avatarFrame,
                frameScale: CGFloat(vm.user?.avatarFrameScale ?? 1)
            )
        } else if vm.user?.level?.tier != nil {
            AppAvatar(
                url: vm.user?.avatar,
                size: 92,
                frameURL: nil,
                frameScale: 1,
                tier: vm.user?.level?.tier
            )
        } else {
            AppAvatar(
                url: vm.user?.avatar,
                size: 92,
                frameURL: nil,
                frameScale: 1
            )
        }
    }

    private var nicknameRow: some View {
        HStack(spacing: 9) {
            Text(vm.user?.nickname ?? "未设置")
                .font(.system(size: 24, weight: .semibold, design: .serif))
                .foregroundStyle(Color(red: 0xFF / 255, green: 0xF9 / 255, blue: 0xF1 / 255))
                .lineLimit(1)
                .truncationMode(.tail)
            if let level = vm.user?.level {
                MemberVipBadge(
                    tier: level.tier,
                    name: level.name,
                    levelInTier: level.levelInTier,
                    colorHex: level.color,
                    small: false,
                    onTap: { showMemberCenter = true }
                )
                .fixedSize(horizontal: true, vertical: false)
            } else {
                upgradeVIPBadge
            }
        }
    }

    private var upgradeVIPBadge: some View {
        Button { showMemberCenter = true } label: {
            HStack(spacing: 4) {
                LucideIcon(name: "ic_lucide_crown", size: 10, color: .white)
                Text("升级VIP")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(
                LinearGradient(
                    colors: [Noir.crimson, Noir.crimsonHot],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var signatureMark: String {
        let mark = vm.user?.mark ?? ""
        return mark.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "这个人很神秘，什么都没留下"
            : mark
    }

    private var signatureText: some View {
        Text("“\(signatureMark)”")
            .font(.system(size: 11))
            .italic()
            .foregroundStyle(Color(red: 0xF2 / 255, green: 0xDD / 255, blue: 0xCB / 255).opacity(0.43))
            .lineLimit(1)
            .truncationMode(.tail)
    }

    private var profileLinkColor: Color {
        Color(red: 0xE7 / 255, green: 0xBF / 255, blue: 0x92 / 255).opacity(0.66)
    }

    private var profileLink: some View {
        Button { showProfile = true } label: {
            HStack(spacing: 0) {
                Text("个人主页")
                    .font(.system(size: 10))
                    .tracking(0.4)
                    .foregroundStyle(profileLinkColor)
                LucideIcon(name: "ic_lucide_chevron_right", size: 13, color: profileLinkColor)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 今日任务进度面板

    private var taskProgress: Double {
        vm.taskDailyTotal > 0 ? Double(vm.taskDailyDone) / Double(vm.taskDailyTotal) : 0
    }

    private var clampedTaskProgress: CGFloat {
        min(max(CGFloat(taskProgress), 0), 1)
    }

    private var taskPanel: some View {
        Button { showTaskCenter = true } label: {
            HStack(spacing: 0) {
                taskRing
                Spacer().frame(width: 12)
                taskInfo
                Spacer().frame(width: 8)
                taskTrailing
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0x97 / 255, green: 0x5C / 255, blue: 0x34 / 255).opacity(Double(0x45) / 255.0),
                        Color(red: 0x44 / 255, green: 0x22 / 255, blue: 0x1D / 255).opacity(Double(0x61) / 255.0),
                        Color(red: 0x1F / 255, green: 0x13 / 255, blue: 0x13 / 255).opacity(Double(0x85) / 255.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(
                        Color(red: 0xF6 / 255, green: 0xD2 / 255, blue: 0xA9 / 255).opacity(Double(0x33) / 255.0),
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 22)
        .padding(.top, 26)
    }

    private var taskRing: some View {
        ZStack {
            Canvas { context, size in
                let stroke: CGFloat = 3
                let radius = max((min(size.width, size.height) - stroke) / 2, 0)
                let center = CGPoint(x: size.width / 2, y: size.height / 2)

                var track = Path()
                track.addArc(
                    center: center,
                    radius: radius,
                    startAngle: .degrees(-210),
                    endAngle: .degrees(150),
                    clockwise: false
                )
                context.stroke(
                    track,
                    with: .color(
                        Color(red: 0xFF / 255, green: 0xED / 255, blue: 0xD9 / 255).opacity(Double(0x1A) / 255.0)
                    ),
                    style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round)
                )

                let progress = clampedTaskProgress
                if progress > 0 {
                    var ring = Path()
                    ring.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(-210),
                        endAngle: .degrees(-210 + 360 * Double(progress)),
                        clockwise: false
                    )
                    context.stroke(
                        ring,
                        with: .linearGradient(
                            Gradient(colors: [
                                Color(red: 0xF2 / 255, green: 0xC1 / 255, blue: 0x8B / 255),
                                Color(red: 0xF0 / 255, green: 0xC2 / 255, blue: 0x8E / 255)
                            ]),
                            startPoint: CGPoint(x: 0, y: 0),
                            endPoint: CGPoint(x: size.width, y: size.height)
                        ),
                        style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round)
                    )
                }
            }
            .frame(width: 70, height: 70)

            VStack(spacing: 0) {
                LucideIcon(
                    name: "ic_lucide_target",
                    size: 15,
                    color: Color(red: 0xED / 255, green: 0xC1 / 255, blue: 0x8F / 255)
                )
                Text("\(vm.taskDailyDone)/\(vm.taskDailyTotal)")
                    .font(.system(size: 17, design: .serif))
                    .foregroundStyle(Color(red: 0xFF / 255, green: 0xF4 / 255, blue: 0xE6 / 255))
            }
        }
        .frame(width: 70, height: 70)
    }

    private var taskInfo: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Text("今日任务")
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(Color(red: 0xFF / 255, green: 0xF5 / 255, blue: 0xE9 / 255))
                    .lineLimit(1)
                if vm.taskClaimable > 0 {
                    Text("\(vm.taskClaimable) 项可领取")
                        .font(.system(size: 8))
                        .foregroundStyle(Color(red: 0xFF / 255, green: 0xF1 / 255, blue: 0xE4 / 255))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(
                                Color(red: 0xB3 / 255, green: 0x2E / 255, blue: 0x39 / 255).opacity(Double(0xBF) / 255.0)
                            )
                        )
                        .fixedSize()
                }
            }
            Spacer().frame(height: 6)
            Text("赢取萝币，点亮你的专属勋章")
                .font(.system(size: 9))
                .foregroundStyle(Color(red: 0xF7 / 255, green: 0xE1 / 255, blue: 0xCC / 255).opacity(0.43))
                .lineLimit(1)
            Spacer().frame(height: 10)
            taskProgressBar
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var taskProgressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color(red: 0xFF / 255, green: 0xEE / 255, blue: 0xDA / 255).opacity(Double(0x17) / 255.0))
                    .frame(width: geo.size.width, height: 2)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0xAE / 255, green: 0x67 / 255, blue: 0x41 / 255),
                                Color(red: 0xF0 / 255, green: 0xC2 / 255, blue: 0x8E / 255)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: geo.size.width * clampedTaskProgress, height: 2)
            }
        }
        .frame(height: 2)
    }

    private var taskTrailingColor: Color {
        Color(red: 0xEF / 255, green: 0xC4 / 255, blue: 0x93 / 255)
    }

    private var taskTrailing: some View {
        HStack(spacing: 0) {
            Text(vm.taskClaimable > 0 ? "领取" : "去看看")
                .font(.system(size: 11))
                .foregroundStyle(taskTrailingColor)
            LucideIcon(name: "ic_lucide_chevron_right", size: 14, color: taskTrailingColor)
        }
    }

    // MARK: - 常用服务

    private struct MeServiceItem {
        let name: String
        let icon: String
        let gold: Bool
        let badge: Int?
        let action: () -> Void
        let anchorKey: String?
    }

    private var serviceItems: [MeServiceItem] {
        var items: [MeServiceItem] = [
            MeServiceItem(
                name: "我的钱包", icon: "ic_lucide_wallet", gold: true, badge: nil,
                action: { showWallet = true },
                anchorKey: GuideSteps.anchorMeWallet
            ),
            MeServiceItem(
                name: "收藏", icon: "ic_lucide_star", gold: false, badge: nil,
                action: { showPostFavorites = true },
                anchorKey: nil
            ),
            MeServiceItem(
                name: "票夹", icon: "ic_lucide_ticket", gold: true, badge: vm.ticketUsable,
                action: { showTicketWallet = true },
                anchorKey: nil
            )
        ]
        if academyGate.enabled {
            items.append(
                MeServiceItem(
                    name: "课程收藏", icon: "ic_lucide_star", gold: false, badge: nil,
                    action: { showCourseFavorites = true },
                    anchorKey: nil
                )
            )
        }
        return items
    }

    private var servicesSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("常用服务")
            serviceGrid
        }
    }

    private var serviceGrid: some View {
        let services = serviceItems
        return VStack(spacing: 0) {
            ForEach(Array(stride(from: 0, to: services.count, by: 4)), id: \.self) { start in
                HStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { column in
                        let index = start + column
                        if index < services.count {
                            serviceCell(services[index])
                        } else {
                            Spacer().frame(maxWidth: .infinity)
                        }
                    }
                }
                Spacer().frame(height: 12)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
    }

    private func serviceCell(_ item: MeServiceItem) -> some View {
        Button(action: item.action) {
            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    serviceIcon(icon: item.icon, gold: item.gold)
                    if let badge = item.badge, badge > 0 {
                        CountBadge(count: badge)
                            .offset(x: 6, y: -2)
                    }
                }
                Spacer().frame(height: 10)
                Text(item.name)
                    .font(.system(size: 11))
                    .foregroundStyle(Color(red: 0xF9 / 255, green: 0xEB / 255, blue: 0xDD / 255).opacity(0.7))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .guideAnchorIfPresent(item.anchorKey)
        .id(item.anchorKey ?? item.name)
    }

    // MARK: - 功能指引第 3/4 步滚动钩子

    private func handleGuideScrollRequest(_ request: GuideScrollRequest?, proxy: ScrollViewProxy) {
        let runtime = GuideRuntime.shared
        guard runtime.active,
              let request,
              request.target == GuideSteps.anchorMeWallet || request.target == GuideSteps.anchorMeMall,
              !runtime.isScrollAcknowledged(token: request.token),
              scheduledGuideScrollToken != request.token else { return }
        scheduledGuideScrollToken = request.token

        let scroll = {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                proxy.scrollTo(request.target, anchor: .center)
            }
        }
        scroll()
        GuideAnchorRefreshCenter.shared.bump()

        // 下一拍补滚一次（等滚动落稳），再回执引导端
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            guard GuideRuntime.shared.active,
                  GuideRuntime.shared.scrollRequest?.token == request.token,
                  !GuideRuntime.shared.isScrollAcknowledged(token: request.token) else { return }
            scroll()
            GuideAnchorRefreshCenter.shared.bump()
            GuideRuntime.shared.acknowledgeScroll(token: request.token)
        }
    }

    private func serviceIcon(icon: String, gold: Bool) -> some View {
        let radialColors: [Color] = gold
            ? [
                Color(red: 0x3D / 255, green: 0x2B / 255, blue: 0x0E / 255),
                Color(red: 0x14 / 255, green: 0x0D / 255, blue: 0x04 / 255)
            ]
            : [
                Color(red: 0x2E / 255, green: 0x0A / 255, blue: 0x14 / 255),
                Color(red: 0x10 / 255, green: 0x06 / 255, blue: 0x0A / 255)
            ]
        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: radialColors,
                        center: .center,
                        startRadius: 0,
                        endRadius: 23
                    )
                )
            LucideIcon(name: icon, size: 19, color: Noir.goldLight)
        }
        .frame(width: 46, height: 46)
        .overlay(
            Circle().stroke(gold ? Noir.goldLight.opacity(0.6) : Noir.gold.opacity(0.32), lineWidth: 1)
        )
        .overlay(alignment: .top) {
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.25), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 22, height: 1)
            .padding(.top, 4)
        }
    }

    // MARK: - 商城

    private var mallSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("商城")
            mallCardsRow
            mallLinksRow
        }
    }

    private var mallCardsRow: some View {
        GeometryReader { geo in
            let total = max(geo.size.width - 10, 0)
            HStack(spacing: 10) {
                commerceCard(title: "商城", icon: "ic_lucide_store", badge: nil) { showMall = true }
                    .frame(width: total * 1.08 / 2.08)
                    .guideAnchor(GuideSteps.anchorMeMall)
                    .id(GuideSteps.anchorMeMall)
                commerceCard(
                    title: "我的订单",
                    icon: "ic_lucide_shopping_bag",
                    badge: vm.orderUnpaid
                ) { showOrders = true }
                .frame(width: total / 2.08)
            }
        }
        .frame(height: 124)
        .padding(.horizontal, 22)
        .padding(.top, 16)
    }

    private func commerceCard(
        title: String,
        icon: String,
        badge: Int?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                Color(red: 0xFF / 255, green: 0xE9 / 255, blue: 0xCE / 255)
                                    .opacity(Double(0x0B) / 255.0)
                            )
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(
                                Color(red: 0xF2 / 255, green: 0xCE / 255, blue: 0xA5 / 255)
                                    .opacity(Double(0x26) / 255.0),
                                lineWidth: 1
                            )
                        LucideIcon(
                            name: icon,
                            size: 22,
                            color: Color(red: 0xED / 255, green: 0xC6 / 255, blue: 0x99 / 255)
                        )
                    }
                    .frame(width: 39, height: 39)
                    Spacer().frame(height: 13)
                    Text(title)
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .foregroundStyle(Color(red: 0xF7 / 255, green: 0xEB / 255, blue: 0xDF / 255))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                LucideIcon(
                    name: "ic_lucide_chevron_right",
                    size: 16,
                    color: Color(red: 0xED / 255, green: 0xC4 / 255, blue: 0x99 / 255)
                        .opacity(Double(0x7A) / 255.0)
                )

                if let badge = badge {
                    CountBadge(count: badge)
                        .offset(x: 18, y: -18)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .frame(height: 124)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0x9B / 255, green: 0x67 / 255, blue: 0x43 / 255).opacity(Double(0x49) / 255.0),
                        Color(red: 0x35 / 255, green: 0x20 / 255, blue: 0x1C / 255).opacity(Double(0x47) / 255.0),
                        Color(red: 0x16 / 255, green: 0x12 / 255, blue: 0x12 / 255).opacity(Double(0x5C) / 255.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .stroke(
                        Color(red: 0xF1 / 255, green: 0xD3 / 255, blue: 0xB5 / 255).opacity(Double(0x1F) / 255.0),
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 23))
        }
        .buttonStyle(.plain)
    }

    private var mallLinksRow: some View {
        HStack(alignment: .center, spacing: 0) {
            mallLink(title: "收货地址", icon: "ic_lucide_map_pin", badge: nil) { showAddress = true }
            mallDivider
            mallLink(title: "优惠券", icon: "ic_lucide_ticket", badge: vm.couponUsable) { showCouponCenter = true }
            mallDivider
            mallLink(title: "商品收藏", icon: "ic_lucide_heart", badge: nil) { showFavorites = true }
        }
        .padding(.horizontal, 22)
        .padding(.top, 16)
    }

    private func mallLink(
        title: String,
        icon: String,
        badge: Int?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                HStack(spacing: 6) {
                    LucideIcon(
                        name: icon,
                        size: 15,
                        color: Color(red: 0xDE / 255, green: 0xAE / 255, blue: 0x7E / 255)
                            .opacity(Double(0x8C) / 255.0)
                    )
                    Text(title)
                        .font(.system(size: 10))
                        .foregroundStyle(Color(red: 0xED / 255, green: 0xD7 / 255, blue: 0xC2 / 255).opacity(0.5))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .contentShape(Rectangle())

                if let badge = badge {
                    CountBadge(count: badge)
                        .offset(x: -10, y: 2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var mallDivider: some View {
        Rectangle()
            .fill(
                Color(red: 0xFF / 255, green: 0xEA / 255, blue: 0xD3 / 255).opacity(Double(0x11) / 255.0)
            )
            .frame(width: 1, height: 18)
    }

    // MARK: - 账号与服务

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("账号与服务", top: 30)
            VStack(spacing: 0) {
                moreRow("实名认证", icon: "ic_lucide_shield_check") { showRealname = true }
                moreRow("我的二维码", icon: "ic_lucide_qr_code") { showMyQrCode = true }
                moreRow("账号安全", icon: "ic_lucide_lock") { showAccountSecurity = true }
                moreRow("设置", icon: "ic_lucide_settings") { showSettings = true }
                moreRow("编辑资料", icon: "ic_lucide_pencil") { showEditProfile = true }
                moreRow("邀请好友", icon: "ic_lucide_user_plus") { showInvite = true }
                moreRow("关于我们", icon: "ic_lucide_info", showDivider: false) { showAbout = true }
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
        }
    }

    private func moreRow(
        _ title: String,
        icon: String,
        showDivider: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 14) {
                    LucideIcon(name: icon, size: 17, color: Noir.gold.opacity(0.7))
                    Text(title)
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    LucideIcon(name: "ic_lucide_chevron_right", size: 15, color: Color.white.opacity(0.25))
                }
                .padding(.vertical, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showDivider {
                Rectangle()
                    .fill(Color.white.opacity(0.05))
                    .frame(height: 1)
            }
        }
    }

    // MARK: - 通用件

    private func sectionTitle(_ title: String, top: CGFloat = 33) -> some View {
        Text(title)
            .font(.system(size: 17, weight: .semibold, design: .serif))
            .tracking(1.2)
            .foregroundStyle(Color(red: 0xF5 / 255, green: 0xEC / 255, blue: 0xE3 / 255))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, top)
    }
}

#Preview {
    MeView().environmentObject(AppState())
}
