import SwiftUI

/// 暗夜选美主页（对齐安卓 PageantHomeScreen）：
/// 顶栏（今日可投） → 舞台 Hero（倒计时） → 参赛要求 → 我要参选 →
/// 投票人荣耀榜（前三领奖台 + 4-20 荣耀席） →
/// 参赛榜 TOP 50（一排 3 张左右滑） → 全部参赛者 → 投票播报 → 我的资产
struct PageantHomeView: View {

    @StateObject private var vm = PageantHomeViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var showEntrySheet = false
    @State private var openEntryId: Int64?
    @State private var profileUserId: Int64?
    @State private var showVoterPrivacySheet = false
    @State private var localToast: String?
    /// 每分钟刷新倒计时
    @State private var nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            if vm.isLoading, vm.activity == nil {
                ProgressView().tint(Noir.crimson).scaleEffect(1.3)
            } else if vm.notStarted {
                Text("选美活动筹备中，敬请期待")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.4))
            } else if let activity = vm.activity {
                content(activity)
            }

            // 我的投票信息（隐藏/恢复本人详细投票信息）
            if showVoterPrivacySheet {
                PageantVoterPrivacyOverlay(
                    hidden: vm.voterHidden,
                    busy: vm.voterHiddenBusy,
                    onDismiss: { showVoterPrivacySheet = false },
                    onConfirm: { confirmVoterHidden() }
                )
                .zIndex(100)
            }

            // 本页内可见的轻提示（MainTabView 全局 toast 会被 fullScreenCover 遮挡）
            if let localToast {
                VStack {
                    Text(localToast)
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.ivory)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Noir.noir3.opacity(0.95), in: Capsule())
                        .padding(.top, 20)
                    Spacer()
                }
                .allowsHitTesting(false)
                .zIndex(110)
            }
        }
        .task { vm.load() }
        // 5 秒轮询：榜单票数/播报实时更新（静默刷新不闪加载态）；每 3 次刷新一次荣耀榜（15 秒）
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                vm.refresh()
            }
        }
        // 每分钟走一次倒计时
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            }
        }
        // 参选/编辑半屏
        .sheet(isPresented: $showEntrySheet, onDismiss: { vm.refresh() }) {
            PageantEntrySheet()
                .presentationDetents([.large])
                .presentationBackground(Noir.noir)
        }
        // 参赛者详情（左右滑切选手）
        .fullScreenCover(isPresented: Binding(
            get: { openEntryId != nil },
            set: { if !$0 { openEntryId = nil } }
        )) {
            if let id = openEntryId {
                PageantEntryView(entryId: id)
            }
        }
        // 荣耀榜点击他人 → 对方主页
        .fullScreenCover(isPresented: Binding(
            get: { profileUserId != nil },
            set: { if !$0 { profileUserId = nil } }
        )) {
            if let id = profileUserId {
                UserProfileView(userId: id)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .jjtToast)) { note in
            if let text = note.object as? String {
                showLocalToast(text)
            }
        }
        .jjtPageGestures()
    }

    // MARK: - 主体

    private func content(_ activity: PageantActivity) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                topBar(activity)
                heroStage(activity)
                rulesCard(activity)
                enterButton(activity)
                if voterBoardVisible(activity) {
                    PageantVoterHonourBoard(
                        voters: vm.voterRank,
                        onOpenPrivacy: { showVoterPrivacySheet = true },
                        onUserClick: { profileUserId = $0 }
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, 32)
                }
                rankingCarousel
                allEntriesHeader
                entriesGrid
                liveFeed
                Text("我的萝贝 \(activity.carrotBalance ?? 0) · 兔币 \(activity.rabbitBalance ?? 0)")
                    .font(.system(size: 10))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.25))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                    .padding(.bottom, 32)
            }
        }
    }

    /// 今日可投 = 萝贝剩余 + 兔币剩余 + 免费票剩余 + 分享机会余量（分享渠道关闭 cap=0 时机会不可用，不计）
    private func todayLeft(_ a: PageantActivity) -> Int {
        let carrotLeft = (a.carrotDaily ?? 0) - (a.myCarrotUsed ?? 0)
        let rabbitLeft = (a.rabbitDaily ?? 0) - (a.myRabbitUsed ?? 0)
        let freeLeft = (a.freeDaily ?? 0) - (a.myFreeUsed ?? 0)
        let shareChances = (a.shareDailyCap ?? 0) > 0 ? (a.myShareEarned ?? 0) - (a.myShareUsed ?? 0) : 0
        return max(carrotLeft + rabbitLeft + freeLeft + shareChances, 0)
    }

    // MARK: - 顶栏

    private func topBar(_ activity: PageantActivity) -> some View {
        HStack {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("暗夜选美")
                        .font(.system(size: 17, weight: .bold, design: .serif))
                        .foregroundStyle(Noir.ivory)
                    Text("NOIR PAGEANT")
                        .font(.system(size: 9, design: .serif).italic())
                        .tracking(2.5)
                        .foregroundStyle(.white.opacity(0.25))
                }
            }
            Spacer()
            HStack(spacing: 5) {
                Image(systemName: "ticket")
                    .font(.system(size: 11))
                    .foregroundStyle(Noir.goldLight)
                // 预热期（start_time 未到）投票未开放，顶栏不显示可用票数
                Text((activity.startTime ?? 0) > nowMs ? "投票未开启" : "今日可投 \(todayLeft(activity))")
                    .font(.system(size: 10))
                    .foregroundStyle(Noir.goldLight)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Noir.gold.opacity(0.08))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Noir.gold.opacity(0.45), lineWidth: 1))
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }

    // MARK: - 舞台 Hero

    private func heroStage(_ activity: PageantActivity) -> some View {
        let notStarted = (activity.startTime ?? 0) > nowMs
        let targetMs = notStarted ? activity.startTime : activity.endTime
        let remainMs = max((targetMs ?? 0) - nowMs, 0)
        let days = remainMs / 86_400_000
        let hours = (remainMs / 3_600_000) % 24

        return ZStack(alignment: .topLeading) {
            // 舞台背景：后台配置优先
            if let cover = activity.cover, !cover.isEmpty {
                AsyncImage(url: webImageURL(cover)) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Noir.noir2 }
                }
            } else {
                Noir.noir2
            }
            // 压暗渐变
            LinearGradient(stops: [
                .init(color: Noir.noir.opacity(0.35), location: 0),
                .init(color: .clear, location: 0.35),
                .init(color: Noir.noir.opacity(0.94), location: 1),
            ], startPoint: .top, endPoint: .bottom)

            // 届次徽章
            Text(activity.seasonTag ?? "首届 · 荆棘之夜")
                .font(.system(size: 9, weight: .semibold))
                .tracking(2.5)
                .foregroundStyle(Color(red: 0x2A/255, green: 0x1C/255, blue: 0x06/255))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Capsule().fill(LinearGradient(colors: [Noir.goldPale, Noir.gold], startPoint: .topLeading, endPoint: .bottomTrailing)))
                .padding(16)

            // 底部文案
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Text(activity.nameEn ?? "WHO WEARS THE CROWN")
                    .font(.system(size: 10, design: .serif).italic())
                    .tracking(3)
                    .foregroundStyle(Noir.goldLight.opacity(0.85))
                Text(activity.name ?? "荆棘王座之选")
                    .font(.system(size: 30, weight: .black, design: .serif))
                    .foregroundStyle(Noir.goldText)
                    .padding(.top, 6)
                HStack(spacing: 0) {
                    if targetMs != nil {
                        Text("\(days)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Noir.crimsonHot)
                        Text(" 天 ")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.5))
                        Text("\(hours)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Noir.crimsonHot)
                        Text(notStarted ? " 小时后开启" : " 小时后落幕")
                            .font(.system(size: 10))
                            .tracking(1)
                            .foregroundStyle(.white.opacity(0.5))
                        Text("  |  ")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.25))
                    }
                    Text(activity.rewardText ?? "")
                        .font(.system(size: 10))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.5))
                }
                .padding(.top, 10)
            }
            .padding(20)
        }
        .frame(height: 250)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Noir.gold.opacity(0.35), lineWidth: 1))
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    // MARK: - 参赛要求

    @ViewBuilder
    private func rulesCard(_ activity: PageantActivity) -> some View {
        let lines = (activity.rules ?? "")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: 10) {
                    Text("参赛要求")
                        .font(.system(size: 15, weight: .bold, design: .serif))
                        .foregroundStyle(Noir.ivory)
                    Text("RULES")
                        .font(.system(size: 9, design: .serif).italic())
                        .tracking(2.5)
                        .foregroundStyle(.white.opacity(0.25))
                }
                .padding(.bottom, 12)
                ForEach(lines, id: \.self) { line in
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(Noir.gold).frame(width: 4, height: 4).padding(.top, 6)
                        Text(line)
                            .font(.system(size: 11))
                            .lineSpacing(5)
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .padding(.vertical, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Noir.hairlineGold, lineWidth: 1))
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
    }

    // MARK: - 我要参选

    private func enterButton(_ activity: PageantActivity) -> some View {
        // 预热期报名/编辑全程开放（与安卓一致：投票未开启不影响报名）
        Button { showEntrySheet = true } label: {
            Text(activity.myEntryId != nil ? "编辑我的参赛作品" : "我要参选 · 上传我的暗夜之姿")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(LinearGradient(
                    colors: [Color(red: 0xD9/255, green: 0x04/255, blue: 0x29/255), Noir.crimsonDeep, Noir.wine],
                    startPoint: .leading, endPoint: .trailing)))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    // MARK: - 参赛榜 TOP 50（一排 3 张，左右滑动；对齐安卓 V121b / v252 UI-SPEC 4）

    @ViewBuilder
    private var rankingCarousel: some View {
        let ranked = vm.entries.filter { $0.auditStatus == 1 }
            .sorted { ($0.votes ?? 0) > ($1.votes ?? 0) }
            .prefix(50)
        if !ranked.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("参赛榜 TOP 50")
                        .font(.system(size: 16, weight: .bold, design: .serif))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                    Text("RANKING")
                        .font(.system(size: 10, weight: .regular, design: .serif).italic())
                        .tracking(2)
                        .foregroundStyle(Noir.ivory.opacity(0.48))
                        .lineLimit(1)
                        .padding(.leading, 8)
                    Spacer(minLength: 8)
                    Text("左右滑动查看")
                        .font(.system(size: 10, weight: .regular))
                        .tracking(0)
                        .foregroundStyle(Noir.ivory.opacity(0.56))
                        .lineLimit(1)
                }
                .frame(height: 24)
                .padding(.horizontal, 20)

                let cardWidth = (UIScreen.main.bounds.width - 60) / 3
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(Array(ranked.enumerated()), id: \.element.id) { i, entry in
                            rankingCard(entry, rank: i + 1, width: cardWidth)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.top, 28)
        }
    }

    private func rankingCard(_ entry: PageantEntry, rank: Int, width: CGFloat) -> some View {
        let champion = rank == 1
        return ZStack(alignment: .topLeading) {
            entryCover(entry)
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.25), location: 0),
                    .init(color: .clear, location: 0.35),
                    .init(color: .black.opacity(0.95), location: 1),
                ],
                startPoint: .top, endPoint: .bottom)
            Text("N°\(rank)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.leading, 8)
                .padding(.top, 7)
            VStack(alignment: .leading, spacing: 3) {
                Spacer()
                Text(entry.nickname ?? "用户\(entry.userId)")
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .foregroundStyle(Noir.ivory)
                    .lineLimit(1)
                Text("\((entry.votes ?? 0).formatted()) 票")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 9)
        }
        .frame(width: width, height: width * 1.6)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(
            champion ? Noir.goldPale.opacity(0.85) : Noir.gold.opacity(0.3),
            lineWidth: champion ? 1.2 : 0.8))
        .contentShape(Rectangle())
        .onTapGesture { openEntryId = entry.id }
    }

    /// 作品封面：视频显示封面图，否则第一张图
    private func entryCover(_ entry: PageantEntry) -> some View {
        let url = (entry.video?.isEmpty == false) ? entry.videoCover : entry.images?.first
        return WebImage(url: webImageURL(url)) { Noir.noir3 }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 全部参赛者

    private var allEntriesHeader: some View {
        HStack(alignment: .bottom, spacing: 10) {
            Text("全部参赛者")
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundStyle(Noir.ivory)
            Text("ALL ENTRIES")
                .font(.system(size: 9, design: .serif).italic())
                .tracking(2.5)
                .foregroundStyle(.white.opacity(0.25))
            Spacer()
            Text("\(vm.entries.count) 人登台")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.3))
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 12)
    }

    private var entriesGrid: some View {
        // 双列网格（后端已按报名时间倒序返回）
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(vm.entries) { entry in
                entryCard(entry)
            }
        }
        .padding(.horizontal, 20)
    }

    private func entryCard(_ entry: PageantEntry) -> some View {
        let mine = entry.mine == true
        let pending = entry.auditStatus == 0 // 审核中（仅本人可见）
        return ZStack(alignment: .topTrailing) {
            entryCover(entry)
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black.opacity(0.3), location: 0.4),
                .init(color: .black.opacity(0.95), location: 1),
            ], startPoint: .top, endPoint: .bottom)

            // 审核中遮罩（机审未通过待人工复核，仅本人可见）
            if pending {
                Color.black.opacity(0.55)
                VStack(spacing: 4) {
                    Text("审核中")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Noir.goldLight)
                    Text("人工复核通过后公开展示")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }

            // 参赛号（右上角，中性小字）
            if let no = entry.entryNo {
                Text(String(format: "%03d号", no))
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.3)))
                    .padding(8)
            }
            if mine {
                VStack {
                    HStack {
                        Text("我的作品")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Noir.crimsonHot))
                            .padding(8)
                        Spacer()
                    }
                    Spacer()
                }
            }

            // 底部：票数 → 签名 → 头像昵称
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Text("\(entry.votes ?? 0) 票")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Noir.crimsonHot)
                if let line = entry.line, !line.isEmpty {
                    Text("“\(line)”")
                        .font(.system(size: 9.5).italic())
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                        .padding(.top, 4)
                }
                HStack(spacing: 6) {
                    AppAvatar(url: entry.avatar, size: 18,
                              frameURL: entry.avatarFrame, frameScale: CGFloat(entry.avatarFrameScale ?? 1.15))
                        .frame(width: 22, height: 22)
                    Text(entry.nickname ?? "用户\(entry.userId)")
                        .font(.system(size: 13.5, weight: .bold, design: .serif))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                    ActivityVipChip(
                        vipLevel: entry.vipLevel,
                        vipLevelColor: entry.vipLevelColor,
                        levelInTier: entry.levelInTier,
                        fontSize: 7.5,
                        showLevel: false
                    )
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(
            mine ? Noir.crimsonHot.opacity(0.55) : Noir.gold.opacity(0.25),
            lineWidth: mine ? 1.5 : 1))
        .contentShape(Rectangle())
        .onTapGesture { if !pending { openEntryId = entry.id } }
    }

    // MARK: - 投票播报

    @ViewBuilder
    private var liveFeed: some View {
        if !vm.feed.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: 10) {
                    Text("投票播报")
                        .font(.system(size: 16, weight: .bold, design: .serif))
                        .foregroundStyle(Noir.ivory)
                    Text("LIVE FEED")
                        .font(.system(size: 9, design: .serif).italic())
                        .tracking(2.5)
                        .foregroundStyle(.white.opacity(0.25))
                }
                .padding(.bottom, 12)
                VStack(spacing: 0) {
                    ForEach(Array(vm.feed.prefix(6).enumerated()), id: \.offset) { i, item in
                        HStack(spacing: 8) {
                            Circle().fill(Noir.gold).frame(width: 4, height: 4)
                            Text("\(item.voterNickname ?? "神秘人") 给 \(item.ownerNickname ?? "神秘选手") 投了 \(item.votes ?? 1) 票")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.5))
                                .lineLimit(1)
                            Spacer()
                            Text(item.timeText ?? "")
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.25))
                        }
                        .padding(.vertical, 10)
                        if i < min(vm.feed.count, 6) - 1 {
                            Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .background(Noir.noir2)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Noir.hairlineGold, lineWidth: 1))
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
        }
    }

    // MARK: - 荣耀榜显隐与隐私弹层操作

    /// 荣耀榜：投票已开启（start_time 为空或已到）且榜单非空才展示
    private func voterBoardVisible(_ activity: PageantActivity) -> Bool {
        let notStarted = (activity.startTime ?? 0) > nowMs
        return !notStarted && !vm.voterRank.isEmpty
    }

    /// 确认隐藏/恢复：进行中禁用重复提交；失败弹层不关，由统一提示告知错误
    private func confirmVoterHidden() {
        let target = !vm.voterHidden
        Task { @MainActor in
            if await vm.setVoterHidden(target) {
                showVoterPrivacySheet = false
            }
        }
    }

    private func showLocalToast(_ text: String) {
        withAnimation { localToast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                if localToast == text {
                    withAnimation { localToast = nil }
                }
            }
        }
    }
}

// MARK: - ViewModel（5 秒轮询静默刷新；每 15 秒刷新荣耀榜）

@MainActor
final class PageantHomeViewModel: ObservableObject {
    @Published var activity: PageantActivity?
    @Published var entries: [PageantEntry] = []
    @Published var feed: [PageantFeedItem] = []
    @Published var voterRank: [PageantEntryDetail.Voter] = []
    @Published var voterHidden = false
    @Published var voterHiddenBusy = false
    @Published var isLoading = false
    @Published var notStarted = false

    /// 页面 5 秒轮询计数：每 3 次刷新一次荣耀榜（15 秒）
    private var refreshTick = 0

    func load() {
        guard !isLoading, activity == nil else { return }
        refreshTick = 0
        isLoading = true
        Task {
            async let a = PageantAPI.activity()
            async let e = PageantAPI.entries()
            async let f = PageantAPI.feed()
            async let r = PageantAPI.voterRank()
            let loadedActivity = try? await a
            activity = loadedActivity
            entries = (try? await e) ?? []
            feed = (try? await f) ?? []
            if let rank = try? await r { voterRank = rank }
            if let hidden = loadedActivity?.voterHidden { voterHidden = hidden }
            // 无在办活动（后端约定 404/空）→ 筹备中
            notStarted = loadedActivity == nil
            isLoading = false
        }
    }

    /// 轮询静默刷新（不动 isLoading，不闪加载态）；荣耀榜每 15 秒刷新一次，失败保留旧数据
    func refresh() {
        refreshTick += 1
        let shouldRefreshRank = refreshTick % 3 == 0
        Task {
            if let a = try? await PageantAPI.activity() { activity = a }
            if let e = try? await PageantAPI.entries() { entries = e }
            if let f = try? await PageantAPI.feed() { feed = f }
            if shouldRefreshRank, let rank = try? await PageantAPI.voterRank() {
                voterRank = rank
            }
        }
    }

    /// 隐藏/恢复我的投票信息；成功刷新荣耀榜与活动并返回 true（静默成功），
    /// 失败弹统一提示并返回 false（进行中重复调用被忽略）
    func setVoterHidden(_ hidden: Bool) async -> Bool {
        guard !voterHiddenBusy else { return false }
        voterHiddenBusy = true
        defer { voterHiddenBusy = false }
        do {
            _ = try await PageantAPI.setVoterHidden(hidden)
            voterHidden = hidden
            if let rank = try? await PageantAPI.voterRank() { voterRank = rank }
            if let a = try? await PageantAPI.activity() { activity = a }
            return true
        } catch let error as APIError {
            if case .business(_, let message) = error {
                let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
                jjtShowToast(trimmed.isEmpty ? "操作失败" : message)
            } else {
                jjtShowToast("网络异常")
            }
            return false
        } catch {
            jjtShowToast("网络异常")
            return false
        }
    }
}
