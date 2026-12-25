import SwiftUI
import PhotosUI

/// 聊天页 — 单聊/群聊（对齐安卓 ChatScreen）
/// 支持：文本 / 语音 / 图片(双指缩放预览) / 礼物 / 表情包 / 红包 / 帖子分享卡片 / 活动卡片 / 心愿卡片 / 引用 / 历史翻页
struct ChatView: View {

    let peerId: String
    let isGroup: Bool
    var title: String? = nil
    var onBack: (() -> Unit)? = nil

    @StateObject private var vm = ChatViewModel()
    @StateObject private var prank = PrankState()
    @StateObject private var wishChatVM = WishChatViewModel()
    @ObservedObject private var bgStore = ChatBackgroundStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var input = ""
    @State private var quote: ChatMessage?
    @State private var panel: ComposerPanel?
    @State private var photoItem: PhotosPickerItem?
    @State private var previewImageUrl: String?
    @State private var showGiftPanel = false
    @State private var showRedPacketSend = false
    @State private var openPacketId: Int64?
    @State private var detailPostId: Int64?
    @State private var peerProfileId: Int64?
    /// 聊天信息页（单聊/群聊）
    @State private var showChatInfo = false
    /// 从聊天信息页退出/解散群聊后，等信息页关闭再关闭聊天页
    @State private var pendingExitAfterInfo = false
    /// 查找聊天内容点击结果后待定位的消息 IM msgId
    @State private var pendingLocateMsgId: String?
    /// 要滚动到的消息 localId（由 messageList 内 ScrollViewReader 消费）
    @State private var scrollTargetId: String?
    /// 定位后短暂高亮的消息 localId
    @State private var highlightedMsgId: String?
    /// @ 成员选择器（群聊输入 @ 触发）
    @State private var showAtPicker = false
    /// 群公告全文弹窗
    @State private var showNoticeAlert = false
    /// 已滚到的最新消息 id（区分首次瞬时定位 vs 后续动画滚动）
    @State private var lastScrolledMsg: String?
    /// 输入框焦点（键盘与功能面板互斥：点 + 收键盘展开面板，点输入框收面板弹键盘）
    @FocusState private var inputFocused: Bool

    // 语音输入（按住说话 60s、上滑取消、自动发送；发送走票 06 ChatViewModel.sendVoice）
    @State private var voiceMode = false
    @State private var recorder = LobbyVoiceRecorder()
    @State private var recording = false
    @State private var recordSeconds = 0
    @State private var pressStarted = false
    /// 上滑取消已激活（松手时不发送）
    @State private var cancelArmed = false
    /// 满 60 秒自动发送标记：松手分支据此跳过二次 stop，避免重复发送/误报太短
    @State private var autoSent = false
    @State private var recordStartedAt: Date?
    @State private var recordTimer: Task<Void, Never>?
    @State private var recordToken = 0

    // 加号六项：相册 / 拍照 / 红包 / 礼物 / 活动 / 心愿
    @State private var showActivityPicker = false
    @State private var showWishPicker = false
    @State private var wishDetailId: Int64?
    @State private var showWishCreate = false
    @State private var showCamera = false
    @State private var showCameraDenied = false
    @State private var activityOpenTarget: ActivityOpenTarget?
    @State private var stickerPack = "white"

    private enum ComposerPanel { case actions, emoji, stickers }

    private enum ActivityOpenTarget: Identifiable {
        case pageant
        case groupEvent(Int64)

        var id: String {
            switch self {
            case .pageant: return "pageant"
            case .groupEvent(let id): return "group_event_\(id)"
            }
        }
    }

    /// 当前会话背景（按会话独立保存，空串=纯暗夜底）
    private var chatBgPath: String { bgStore.get(peerId) }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                // 聊天背景铺在消息流（含群公告横幅）底下（空=纯暗夜）
                ZStack {
                    if !chatBgPath.isEmpty {
                        ChatBackgroundFill(path: chatBgPath)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    VStack(spacing: 0) {
                        noticeBanner
                        if vm.isLoading {
                            VStack(spacing: 0) {
                                Spacer()
                                ProgressView()
                                    .tint(Noir.crimson)
                                    .frame(width: 32, height: 32)
                                Spacer()
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            messageList
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                // 点消息流空白处：收起键盘与所有输入面板（对齐安卓）
                .simultaneousGesture(TapGesture().onEnded { collapseInputState() })
                composerArea
            }
            // 整蛊：特效选择窗 + 购买确认（对齐安卓 PrankOverlay）
            PrankOverlayHost(prank: prank)
            // 加号「心愿」选择器（自定义底部弹层，避免与其它 sheet/cover 冲突）
            if showWishPicker {
                WishSharePickerSheet(
                    vm: wishChatVM,
                    onClose: { showWishPicker = false },
                    onRetry: { wishChatVM.openPicker() },
                    onSend: { wish in handleWishPickerSend(wish) },
                    onGoCreate: {
                        showWishPicker = false
                        showWishCreate = true
                    }
                )
                .zIndex(20)
            }
        }
        .jjtPageGestures()
        .onAppear {
            vm.initIm(peerId: peerId, isGroup: isGroup)
            prank.loadEffects()
        }
        // 离开聊天页 / 退后台：录音器与播放器是全局单例，不释放会一直占着麦克风/音频资源
        .onDisappear { cleanupVoice() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { cleanupVoice() }
        }
        .alert(vm.groupDeleted ? "群聊已删除" : "提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.clearError() } }
        )) {
            if vm.groupDeleted {
                Button("返回") {
                    vm.clearError()
                    closeChat()
                }
            } else {
                Button("知道了") { vm.clearError() }
            }
        } message: {
            Text(vm.error ?? "")
        }
        // 图片预览（双指缩放，复用广场原生组件）
        .fullScreenCover(isPresented: Binding(
            get: { previewImageUrl != nil },
            set: { if !$0 { previewImageUrl = nil } }
        )) {
            if let url = previewImageUrl {
                ImagePreviewViewer(images: [url], initialIndex: 0)
            }
        }
        // 送礼面板（加号「礼物」与收到单聊礼物卡点击回赠共用；群聊带收礼人选择行，单聊固定收礼人；
        // 对齐安卓 ChatScreen onGiftClick → showGiftPanel）
        .sheet(isPresented: $showGiftPanel) {
            Group {
                if isGroup {
                    GiftPanelSheet(
                        receiverId: 0,
                        toName: "",
                        onClose: { showGiftPanel = false },
                        receivers: vm.giftReceivers,
                        onSentTo: { gift, r in vm.sendGiftMessage(gift: gift, toName: r.name) }
                    )
                } else {
                    GiftPanelSheet(
                        receiverId: Int64(peerId) ?? 0,
                        toName: vm.peerName ?? "TA",
                        onClose: { showGiftPanel = false },
                        onSent: { gift in vm.sendGiftMessage(gift: gift) },
                        scene: "chat"
                    )
                }
            }
            .presentationDetents([.medium])
            .presentationBackground(Color(red: 0x14/255, green: 0x14/255, blue: 0x1A/255))
        }
        // @ 成员选择器（群聊输入 @ 触发）
        .sheet(isPresented: $showAtPicker) {
            AtMemberPicker(
                members: vm.groupMembers,
                isAdmin: vm.myGroupRole == 1 || vm.myGroupRole == 2,
                onSelect: { member in
                    insertAtName(member.nickname ?? "用户\(member.userId)")
                    vm.addAtMention(userId: member.userId)
                    showAtPicker = false
                },
                onSelectAll: {
                    insertAtName("所有人")
                    vm.addAtAll()
                    showAtPicker = false
                }
            )
            .presentationDetents([.medium])
            .presentationBackground(Color(red: 0x14/255, green: 0x14/255, blue: 0x1A/255))
        }
        // 发红包
        .sheet(isPresented: $showRedPacketSend) {
            RedPacketSendView(scene: isGroup ? 2 : 1, targetId: peerId) { packetId, greeting, walletType, exclusiveToName in
                showRedPacketSend = false
                vm.sendRedPacketMessage(packetId: packetId, greeting: greeting, walletType: walletType, toName: exclusiveToName)
            }
            .presentationDetents([.large])
            .presentationBackground(Color(red: 0x14/255, green: 0x14/255, blue: 0x1A/255))
        }
        // 加号「活动」面板（我参与的活动：进行中选美 + 进行中组局）
        .sheet(isPresented: $showActivityPicker) {
            ChatActivityPickerSheet(
                onClose: { showActivityPicker = false },
                onPick: { type, id, title, cover in
                    showActivityPicker = false
                    vm.sendActivityMessage(activityType: type, activityId: id, title: title, cover: cover)
                }
            )
            .presentationDetents([.fraction(0.6)])
            .presentationDragIndicator(.hidden)
            .presentationBackground(Noir.noir2)
        }
        // 拍照（系统相机；权限拒绝引导去设置）
        .fullScreenCover(isPresented: $showCamera) {
            ChatCameraPicker(
                onImage: { image in
                    showCamera = false
                    sendImage(uiImage: image)
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
        .alert("需要相机权限才能拍照", isPresented: $showCameraDenied) {
            Button("去设置") { ChatCameraAccess.openSettings() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("请在系统设置中允许「荆棘兔」使用相机")
        }
        // 活动卡片点击：选美 → 选美主页；组局 → 组局详情（对齐安卓 openChatActivity）
        .fullScreenCover(item: $activityOpenTarget) { target in
            switch target {
            case .pageant:
                PageantHomeView()
            case .groupEvent(let id):
                GroupEventDetailView(eventId: id)
            }
        }
        // 心愿卡片点击：打开指定心愿详情（票 25 WishView 支持 initialWishId 自动打开详情）
        .fullScreenCover(isPresented: Binding(
            get: { wishDetailId != nil },
            set: { if !$0 { wishDetailId = nil } }
        )) {
            if let id = wishDetailId {
                WishView(initialView: .all, initialWishId: id)
            }
        }
        // 选择器空态「去发起心愿」：发起页关闭/成功后回到聊天并重新刷新选择器
        .fullScreenCover(isPresented: $showWishCreate, onDismiss: {
            wishChatVM.openPicker()
            showWishPicker = true
        }) {
            WishCreateView(
                editId: nil,
                onBack: { showWishCreate = false },
                onCreated: { _ in showWishCreate = false }
            )
        }
        // 开红包（居中弹窗，对齐安卓 Dialog；不用底部半屏）
        .overlay {
            if let pid = openPacketId {
                RedPacketOpenDialog(packetId: pid) { openPacketId = nil }
                    .transition(.opacity)
            }
        }
        // 帖子详情
        .fullScreenCover(isPresented: Binding(
            get: { detailPostId != nil },
            set: { if !$0 { detailPostId = nil } }
        )) {
            if let id = detailPostId {
                PostDetailView(postId: id)
            }
        }
        // 用户主页
        .fullScreenCover(isPresented: Binding(
            get: { peerProfileId != nil },
            set: { if !$0 { peerProfileId = nil } }
        )) {
            if let id = peerProfileId {
                UserProfileView(userId: id)
            }
        }
        // 聊天信息（单聊：资料/发起群聊/开关/查找/背景；群聊：成员网格/分享/群资料/管理/开关/查找/背景/退出）
        .fullScreenCover(isPresented: $showChatInfo, onDismiss: {
            if pendingExitAfterInfo {
                pendingExitAfterInfo = false
                closeChat()
                return
            }
            locatePendingMessage()
            vm.refreshConversationFlags()
            if isGroup { vm.refreshGroupMeta() }
        }) {
            ChatInfoView(
                peerId: peerId,
                title: displayTitle,
                isGroup: isGroup,
                onLocateMessage: { msgId in pendingLocateMsgId = msgId },
                onQuitGroup: { pendingExitAfterInfo = true }
            )
        }
        .onChange(of: photoItem) { _, item in sendPickedImage(item) }
        // 群聊输入 @ 唤起成员选择器（对齐安卓）
        .onChange(of: input) { _, new in
            if isGroup, new.hasSuffix("@") { showAtPicker = true }
        }
        .photosPicker(isPresented: $showSystemPicker, selection: $photoItem, matching: .images)
    }

    /// 选中 @ 目标：把末尾的 @ 替换为 @昵称 占位文本（对齐安卓 inputText 处理）
    private func insertAtName(_ name: String) {
        if let idx = input.lastIndex(of: "@") {
            input = String(input[..<idx]) + "@\(name) "
        } else {
            input += "@\(name) "
        }
    }

    /// 官方号（1001 荆棘兔/1002 客服/1003 VIP客服）只能聊天：无个人中心入口、不能加好友、不能送礼
    private var isOfficialPeer: Bool { !isGroup && jjtIsOfficialUserId(Int64(peerId)) }

    private var displayTitle: String {
        if !isGroup {
            switch peerId {
            case "1001": return "荆棘兔"
            case "1002": return "客服"
            case "1003": return "VIP客服"
            default: break
            }
        }
        if let n = vm.peerName?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty { return n }
        if let t = title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t }
        return isGroup ? "群聊" : peerId
    }

    private func closeChat() {
        if let onBack { onBack() } else { dismiss() }
    }

    /// 查找聊天内容选中结果返回后：必要时补拉更早历史，滚动定位并短暂高亮
    private func locatePendingMessage() {
        guard let msgId = pendingLocateMsgId else { return }
        pendingLocateMsgId = nil
        Task {
            if let localId = await vm.ensureMessageLoaded(msgId: msgId) {
                scrollTargetId = localId
                highlightedMsgId = localId
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    if highlightedMsgId == localId { highlightedMsgId = nil }
                }
            } else {
                jjtShowToast("未找到该消息")
            }
        }
    }

    // MARK: - 顶栏

    private var headerStatusText: String {
        if isGroup { return "暗夜群聊" }
        let hour = Calendar.current.component(.hour, from: Date())
        return (hour >= 20 || hour < 6) ? "· 深夜在线" : "· 在线"
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button {
                    closeChat()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                Spacer().frame(width: 12)
                // 金边头像 / 群标识（对齐安卓 ChatHeader：外 40 金圈 1.5 + 内 36）
                ZStack {
                    if isGroup {
                        groupHeaderAvatar
                    } else {
                        AppAvatar(url: vm.peerAvatar, size: 36,
                                  frameURL: vm.peerAvatarFrame,
                                  frameScale: vm.peerAvatarFrameScale)
                            .frame(width: 36, height: 36)
                    }
                }
                .frame(width: 36, height: 36)
                .padding(2)
                .overlay(Circle().stroke(Noir.gold.opacity(0.6), lineWidth: 1.5))
                .contentShape(Circle())
                .onTapGesture {
                    // 官方号只能聊天：头像不可点进个人中心
                    if !isGroup, !isOfficialPeer, let uid = Int64(peerId) { peerProfileId = uid }
                }
                Spacer().frame(width: 10)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 0) {
                        Text(displayTitle)
                            .font(.system(size: 15, weight: .semibold, design: .serif))
                            .foregroundStyle(Noir.ivory)
                            .lineLimit(1)
                        if vm.isPinned {
                            Spacer().frame(width: 5)
                            Text("置顶")
                                .font(.system(size: 9))
                                .foregroundStyle(Noir.gold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Noir.gold.opacity(0.12))
                                .clipShape(Capsule())
                                .fixedSize()
                        }
                        if !isGroup, let levelName = vm.peerLevelName,
                           !levelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Spacer().frame(width: 6)
                            NotificationVipChip(
                                name: levelName,
                                levelInTier: vm.peerLevelNum,
                                colorHex: vm.peerLevelColor
                            )
                        }
                    }
                    if isGroup {
                        if !vm.groupTags.isEmpty {
                            // 群标签：与群聊总览同源，最多展示 3 个，超出用 +N
                            HStack(spacing: 4) {
                                ForEach(Array(vm.groupTags.prefix(3).enumerated()), id: \.offset) { _, tag in
                                    Text("#\(tag)")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Noir.gold.opacity(0.85))
                                        .lineLimit(1)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(Noir.gold.opacity(0.10))
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(Noir.gold.opacity(0.25), lineWidth: 1))
                                }
                                if vm.groupTags.count > 3 {
                                    Text("+\(vm.groupTags.count - 3)")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.white.opacity(0.4))
                                }
                            }
                        } else {
                            Text(headerStatusText)
                                .font(.system(size: 10))
                                .foregroundStyle(Noir.crimsonHot)
                        }
                    } else {
                        Text(headerStatusText)
                            .font(.system(size: 10))
                            .foregroundStyle(Noir.crimsonHot)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    if !isGroup, !isOfficialPeer, let uid = Int64(peerId) { peerProfileId = uid }
                }
                // 聊天信息入口（单聊/群聊均为横排省略号，对齐安卓 ChatHeader MoreHoriz）
                Button { showChatInfo = true } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isGroup ? "群聊信息" : "聊天信息")
                // 单聊：加好友入口（非好友场景，对齐安卓 ChatScreen 顶栏；官方号不提供）
                if !isGroup, !isOfficialPeer {
                    Spacer().frame(width: 8)
                    FriendApplyButton(targetUserId: Int64(peerId))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            Rectangle().fill(Noir.goldLine).frame(height: 1).opacity(0.5)
        }
    }

    /// 群聊头部群头像（封面优先、其次群头像；无图落「群」字占位，对齐安卓 ChatHeader）
    private var groupHeaderAvatar: some View {
        ZStack {
            if let avatar = vm.peerAvatar?.trimmingCharacters(in: .whitespacesAndNewlines), !avatar.isEmpty {
                AppAvatar(url: avatar, size: 36)
            } else {
                Circle().fill(Noir.wine)
                Text("群")
                    .font(.system(size: 14, weight: .bold, design: .serif))
                    .foregroundStyle(Noir.gold)
            }
        }
        .frame(width: 36, height: 36)
    }

    // MARK: - 群公告横幅（有公告时展示，点击看全文；对齐安卓 ChatScreen 公告横幅）

    @ViewBuilder
    private var noticeBanner: some View {
        if isGroup, let notice = vm.groupNotice {
            HStack(spacing: 8) {
                Text("📢")
                    .font(.system(size: 13))
                Text(notice)
                    .font(.system(size: 12))
                    .foregroundStyle(Noir.gold)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(Noir.wine.opacity(0.3))
            .contentShape(Rectangle())
            .onTapGesture { showNoticeAlert = true }
            .alert("群公告", isPresented: $showNoticeAlert) {
                Button("知道了") {}
            } message: {
                Text(notice)
            }
        }
    }

    // MARK: - 消息列表

    /// 列表展示项：时间分隔标签 + 消息（对齐安卓 buildChatDisplayItems，间隔 >300s 插时间标签）
    private enum ChatDisplayItem: Identifiable {
        case time(text: String, id: String)
        case message(ChatMessage)

        var id: String {
            switch self {
            case .time(_, let key): return "time_\(key)"
            case .message(let m): return m.localId
            }
        }
    }

    private func buildDisplayItems(_ msgs: [ChatMessage]) -> [ChatDisplayItem] {
        guard !msgs.isEmpty else { return [] }
        var items: [ChatDisplayItem] = []
        for (i, msg) in msgs.enumerated() {
            if i == 0 || (msg.timestamp - msgs[i - 1].timestamp) > 300 {
                items.append(.time(text: Self.formatChatTime(msg.timestamp), id: "\(msg.timestamp)_\(i)"))
            }
            items.append(.message(msg))
        }
        return items
    }

    /// 对齐安卓 formatChatTime：今天 HH:mm / 昨天 HH:mm / 更早 M月d日 HH:mm
    private static func formatChatTime(_ ts: Int64) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(ts))
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        if Calendar.current.isDateInToday(date) { return f.string(from: date) }
        if Calendar.current.isDateInYesterday(date) { return "昨天 \(f.string(from: date))" }
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: date)
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if vm.isLoadingMore {
                        Text("加载更早的消息…")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.3))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    } else if vm.hasMoreHistory {
                        // 滚到顶部附近自动加载更早历史（视觉上不常驻提示，对齐安卓 reachTop）
                        Color.clear
                            .frame(height: 1)
                            .onAppear { vm.loadMoreHistory() }
                    }
                    // 私语开场（仅单聊，对齐安卓 ChatScreen）
                    if !isGroup {
                        Text("—— 你们的暗夜私语已开始 ——")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.25))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    ForEach(buildDisplayItems(vm.messages)) { item in
                        switch item {
                        case .time(let text, _):
                            Text(text)
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.25))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        case .message(let msg):
                            if msg.isSystem {
                                systemNoticeRow(msg)
                                    .id(msg.localId)
                            } else {
                                messageRow(msg)
                                    .id(msg.localId)
                            }
                        }
                    }
                    Color.clear.frame(height: 4).id("chat_bottom")
                }
                .padding(.horizontal, 14)
            }
            .onChange(of: scrollTargetId) { _, target in
                guard let target else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    withAnimation { proxy.scrollTo(target, anchor: .center) }
                    scrollTargetId = nil
                }
            }
            // initial: true：messageList 在 isLoading 结束后才首次入树，此时历史消息已是初始值；
            // 必须对初始值触发一次，才能在 lastScrolledMsg == nil 时执行首次定位到底。
            .onChange(of: vm.messages.last?.localId, initial: true) { _, last in
                // 新消息（尾部追加）才滚到底；加载更早历史（头部前插）last 不变，不打扰阅读位置
                guard let last else { return }
                let first = lastScrolledMsg == nil
                lastScrolledMsg = last
                if first {
                    // 首次进会话瞬时定位到底：fullScreenCover 转场 + 图片异步加载会改变布局，
                    // 分几个时点补滚，确保最终停在最底（对齐安卓 firstScroll 瞬时定位）
                    for delay in [0.05, 0.4, 1.0] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                            proxy.scrollTo("chat_bottom", anchor: .bottom)
                        }
                    }
                } else {
                    DispatchQueue.main.async {
                        withAnimation { proxy.scrollTo("chat_bottom", anchor: .bottom) }
                    }
                }
            }
        }
    }

    private func messageRow(_ msg: ChatMessage) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if msg.isMine {
                Spacer(minLength: 0)
            } else {
                senderAvatarView(msg)
                Spacer().frame(width: 8)
            }
            messageColumn(msg)
                .frame(maxWidth: 260, alignment: msg.isMine ? .trailing : .leading)
            if msg.isMine {
                Spacer().frame(width: 8)
                senderAvatarView(msg)
            } else {
                Spacer(minLength: 0)
            }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: msg.isMine ? .trailing : .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(highlightedMsgId == msg.localId ? Noir.gold.opacity(0.12) : Color.clear)
        )
        .contentShape(Rectangle())
        .onLongPressGesture { quote = msg }
    }

    /// 群系统提示：居中灰色小字，无头像/气泡/昵称/引用，不可点击/长按引用
    private func systemNoticeRow(_ msg: ChatMessage) -> some View {
        Text(msg.text)
            .font(.system(size: 11))
            .foregroundStyle(Color.white.opacity(0.35))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .allowsHitTesting(false)
    }

    /// 气泡头像（32pt + 头像框 + 段位角标，对齐安卓 SenderAvatar）
    @ViewBuilder
    private func senderAvatarView(_ msg: ChatMessage) -> some View {
        ZStack(alignment: .bottomTrailing) {
            if msg.isMine {
                AppAvatar(url: msg.senderAvatar ?? vm.myAvatar, size: 32,
                          frameURL: msg.senderAvatarFrame,
                          frameScale: msg.senderAvatarFrameScale)
                    .frame(width: 32, height: 32)
            } else {
                // 整蛊头像：3 秒连击 5 下弹特效窗；单击（380ms 判定）进主页（对齐安卓）
                PrankAvatar(url: msg.senderAvatar, size: 32,
                            frameURL: msg.senderAvatarFrame,
                            frameScale: msg.senderAvatarFrameScale,
                            tapKey: msg.senderId, targetId: msg.localId, prank: prank) {
                    peerProfileId = Int64(msg.senderId)
                }
            }
            if let levelName = msg.senderLevelName,
               !levelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(String(levelName.prefix(3)))
                    .font(.system(size: 7))
                    .foregroundStyle(Noir.goldText)
                    .lineLimit(1)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color(red: 0x0C/255, green: 0x0C/255, blue: 0x10/255).opacity(0xE6/255))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Noir.gold.opacity(0.6), lineWidth: 1))
                    .fixedSize()
                    .offset(x: 2, y: 2)
            }
        }
        .frame(width: 32, height: 32, alignment: .bottomTrailing)
    }

    /// 气泡列（群昵称 / @你 / 引用卡 / 消息内容；最大宽 260，对齐安卓 ChatBubble）
    private func messageColumn(_ msg: ChatMessage) -> some View {
        VStack(alignment: msg.isMine ? .trailing : .leading, spacing: 0) {
            if isGroup, !msg.isMine,
               !msg.senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(msg.senderName)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.35))
                    .lineLimit(1)
                    .padding(.leading, 2)
                    .padding(.bottom, 2)
            }
            if msg.isAtMe, !msg.isMine {
                Text("@你")
                    .font(.system(size: 10))
                    .foregroundStyle(Noir.gold)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Noir.gold.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .padding(.bottom, 2)
            }
            if let quoteText = msg.quoteText {
                quoteCard(msg, quoteText: quoteText)
                    .padding(.bottom, 4)
            }
            bubble(msg)
        }
    }

    private func quoteCard(_ msg: ChatMessage, quoteText: String) -> some View {
        HStack(alignment: .center, spacing: 0) {
            Rectangle()
                .fill(Noir.gold)
                .frame(width: 3, height: 32)
            Spacer().frame(width: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(msg.quoteSenderName ?? "用户")
                    .font(.system(size: 11))
                    .foregroundStyle(Noir.gold)
                    .lineLimit(1)
                Text(quoteText)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineLimit(2)
            }
        }
        .padding(8)
        .background(Noir.noir3)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func bubbleShape(_ isMine: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 16,
            bottomLeadingRadius: isMine ? 16 : 4,
            bottomTrailingRadius: isMine ? 4 : 16,
            topTrailingRadius: 16
        )
    }

    private func imageBubbleSize(_ msg: ChatMessage) -> CGSize {
        guard msg.imageWidth > 0, msg.imageHeight > 0 else {
            return CGSize(width: 160, height: 160)
        }
        let ratio = CGFloat(msg.imageWidth) / CGFloat(msg.imageHeight)
        let maxSide: CGFloat = 200
        let minSide: CGFloat = 80
        if ratio >= 1 {
            return CGSize(width: maxSide, height: max(minSide, maxSide / ratio))
        }
        return CGSize(width: max(minSide, maxSide * ratio), height: maxSide)
    }

    // MARK: - 气泡

    @ViewBuilder
    private func bubble(_ msg: ChatMessage) -> some View {
        switch msg.kind {
        case .text:
            textBubble(msg.text, msg: msg)
        case .image:
            imageBubble(msg)
        case .voice:
            ChatVoiceBubble(msg: msg) { handleVoiceTap(msg) }
        case .gift:
            giftBubble(msg)
        case .sticker:
            stickerBubble(msg)
        case .redPacket:
            redPacketBubble(msg)
        case .activity:
            if let type = msg.activityType, let id = msg.activityId, id > 0 {
                ChatActivityCard(activityType: type, title: msg.activityTitle, cover: msg.activityCover) {
                    openActivityCard(type: type, id: id)
                }
            } else {
                textBubble(msg.text.isEmpty ? "[活动]" : msg.text, msg: msg)
            }
        case .postShare:
            postShareBubble(msg)
        case .wish:
            WishChatCardView(
                wishId: msg.wishId,
                state: wishCardState(for: msg.wishId),
                onLoad: { wishChatVM.loadWish(wishId: $0) },
                onRetry: { wishChatVM.retryWish(wishId: $0) },
                onClick: { openWishCard($0) }
            )
        }
    }

    private func textBubble(_ text: String, msg: ChatMessage) -> some View {
        let shape = bubbleShape(msg.isMine)
        return Text(text)
            .font(.system(size: 13))
            .lineSpacing(4)
            .foregroundStyle(msg.isMine ? Color.white : Color.white.opacity(0.85))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(msg.isMine
                        ? AnyShapeStyle(LinearGradient(colors: [Noir.crimsonDeep, Noir.wine],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing))
                        : AnyShapeStyle(Noir.noir2))
            .clipShape(shape)
            .overlay(
                shape.stroke(
                    msg.isMine ? Color.clear
                        : (msg.isAtMe ? Noir.hairlineGold : Color.white.opacity(0.06)),
                    lineWidth: 1
                )
            )
    }

    private func imageBubble(_ msg: ChatMessage) -> some View {
        let src = msg.imageThumbUrl ?? msg.imageUrl ?? ""
        let size = imageBubbleSize(msg)
        return ZStack {
            if src.hasPrefix("http") || src.hasPrefix("https") {
                AsyncImage(url: webImageURL(src)) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Noir.noir3
                    }
                }
            } else if src.hasPrefix("/") {
                if let ui = UIImage(contentsOfFile: src) {
                    Image(uiImage: ui).resizable().scaledToFill()
                } else {
                    Noir.noir3
                }
            } else {
                Noir.noir3
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture {
            previewImageUrl = msg.imageUrl ?? msg.imageThumbUrl
        }
    }

    private func giftBubble(_ msg: ChatMessage) -> some View {
        let isMine = msg.isMine
        let shape = RoundedRectangle(cornerRadius: 16)
        let name = msg.giftName ?? "礼物"
        let prefix: String
        if isMine {
            prefix = "我送出了 "
        } else if let to = msg.giftToName {
            prefix = "送给 \(to) "
        } else {
            prefix = "送你 "
        }
        let subtitle: String
        if isMine {
            subtitle = msg.giftToName.map { "已赠予 \($0)" } ?? "对方已收到你的心意"
        } else {
            subtitle = isGroup ? "暗夜同贺" : "点击回赠"
        }
        let nameStyle: AnyShapeStyle = isMine
            ? AnyShapeStyle(Noir.goldText)
            : AnyShapeStyle(LinearGradient(
                colors: [
                    Color(red: 0xFF/255, green: 0x5F/255, blue: 0x7E/255),
                    Color(red: 0xC4/255, green: 0x12/255, blue: 0x30/255),
                    Color(red: 0x7A/255, green: 0x0A/255, blue: 0x1C/255),
                ],
                startPoint: .leading, endPoint: .trailing
            ))
        return HStack(spacing: 0) {
            ZStack {
                GiftIconView(icon: msg.giftIcon, size: 44, scale: CGFloat(msg.giftScale) / 100)
            }
            .frame(height: 48)
            Spacer().frame(width: 12)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 0) {
                    Text(prefix)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.85))
                    Text(name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(nameStyle)
                    Text(" ×\(msg.giftCount)")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.85))
                }
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.4))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0x3A/255, green: 0x0A/255, blue: 0x16/255).opacity(0xD9/255),
                    Color(red: 0x14/255, green: 0x08/255, blue: 0x0A/255).opacity(0xE6/255),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        )
        .clipShape(shape)
        .overlay(shape.stroke(isMine ? Noir.gold.opacity(0.4) : Noir.crimson.opacity(0.45), lineWidth: 1))
        // 收到单聊礼物卡片：点击回赠（对齐安卓 onGiftReply）
        .contentShape(shape)
        .onTapGesture {
            if !isMine && !isGroup && !isOfficialPeer { showGiftPanel = true }
        }
    }

    @ViewBuilder
    private func stickerBubble(_ msg: ChatMessage) -> some View {
        if let pack = msg.stickerPack, let name = msg.stickerName,
           let path = Bundle.main.path(forResource: name, ofType: nil, inDirectory: "stickers/\(pack)"),
           let ui = UIImage(contentsOfFile: path) {
            Image(uiImage: ui)
                .resizable()
                .scaledToFit()
                .frame(width: 100, height: 100)
        } else {
            textBubble("[表情]", msg: msg)
        }
    }

    private func redPacketBubble(_ msg: ChatMessage) -> some View {
        // 红金卡片：图标+祝福语+专属提示，底部币种条（对齐安卓 ChatScreen 红包气泡）
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                RedPacketIcon()
                VStack(alignment: .leading, spacing: 2) {
                    Text(msg.redPacketGreeting ?? "恭喜发财，大吉大利")
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    if let to = msg.redPacketToName {
                        Text("仅 \(to) 可领取")
                            .font(.system(size: 10))
                            .foregroundStyle(Noir.goldPale.opacity(0.9))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            Text("红包 · \(walletTypeLabel(msg.redPacketWalletType))")
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.6))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.18))
        }
        .frame(width: 190)
        .background(LinearGradient(colors: [Color(red: 0xC4/255, green: 0x38/255, blue: 0x2E/255), Color(red: 0x9E/255, green: 0x1B/255, blue: 0x1B/255)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Noir.gold.opacity(0.35), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { if let pid = msg.redPacketId { openPacketId = pid } }
    }

    private func postShareBubble(_ msg: ChatMessage) -> some View {
        VStack(spacing: 0) {
            if let cover = msg.postCover,
               !cover.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                WebImage(url: webImageURL(cover), contentMode: .fill) {
                    Color.black.opacity(0.3)
                }
                .frame(width: 200, height: 110)
                .clipped()
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(msg.postTitle ?? "分享了一篇帖子")
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("帖子 · 点击查看")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(width: 200, alignment: .leading)
        }
        .frame(width: 200)
        .background(Color(red: 0x14/255, green: 0x08/255, blue: 0x0A/255).opacity(0xE6/255))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Noir.crimson.opacity(0.35), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onTapGesture { if let pid = msg.postId { detailPostId = pid } }
    }

    // MARK: - 引用条

    @ViewBuilder
    private var quoteBar: some View {
        if let quote {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(Noir.gold)
                    .frame(width: 3, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("回复 \(quote.senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "用户\(quote.senderId)" : quote.senderName)")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.gold)
                        .lineLimit(1)
                    Text(String(quote.text.prefix(50)))
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                .padding(.leading, 10)
                Spacer(minLength: 8)
                Button { self.quote = nil } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("取消引用")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Noir.noir2)
        }
    }

    // MARK: - 输入区（引用栏 + 输入栏 + 面板统一衬底，避免切换时露出透明断带）

    private var composerArea: some View {
        VStack(spacing: 0) {
            quoteBar
            inputBar
            if panel == .actions { actionPanel }
            if panel == .emoji { emojiPanel }
            if panel == .stickers { stickerPanel }
        }
        .frame(maxWidth: .infinity)
        // 输入区衬底（对齐安卓 bbd5739：.chat-composer-adaptive 上 76% → 下 94% 不透明深色垂直渐变）。
        // 衬底覆盖引用栏 + 输入栏 + 面板并忽略底部安全区（含键盘区），键盘弹出/模式切换时不露透明断带。
        .background {
            LinearGradient(
                colors: [
                    Color(red: 0x08/255, green: 0x07/255, blue: 0x0A/255).opacity(0.76),
                    Color(red: 0x08/255, green: 0x07/255, blue: 0x0A/255).opacity(0.94),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea(.all, edges: .bottom)
        }
    }

    /// 点消息流空白：收起键盘与所有输入面板（对齐安卓点空白退出输入态）
    private func collapseInputState() {
        if inputFocused { inputFocused = false }
        if panel != nil { panel = nil }
    }

    // MARK: - 输入栏

    /// 有文字且非语音模式 → 发送；否则 + 号展开功能面板（对齐安卓 canSendText）
    private var canSendText: Bool {
        !voiceMode && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isEmojiPanelOpen: Bool {
        panel == .emoji || panel == .stickers
    }

    private var rightButtonBackground: AnyShapeStyle {
        if canSendText || voiceMode {
            return AnyShapeStyle(Color.white.opacity(0.05))
        }
        return AnyShapeStyle(LinearGradient(
            colors: [Color(red: 0xD9/255, green: 0x04/255, blue: 0x29/255), Noir.crimsonDeep, Noir.wine],
            startPoint: .topLeading, endPoint: .bottomTrailing
        ))
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            // 左：语音 / 键盘双向切换
            Button {
                toggleVoiceMode()
            } label: {
                Image(systemName: voiceMode ? "keyboard" : "mic")
                    .font(.system(size: 18))
                    .foregroundStyle(voiceMode ? Noir.gold : Color.white.opacity(0.75))
                    .frame(width: 38, height: 38)
                    .background(voiceMode ? Noir.wine.opacity(0.6) : Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceMode ? "切换键盘输入" : "切换语音输入")

            if voiceMode {
                voiceCapsule
            } else {
                textCapsule
            }

            // 表情按钮（emoji + 表情包二合一入口；lucide 笑脸矢量，对齐安卓 ic_lucide_smile）
            Button {
                toggleEmojiPanel()
            } label: {
                LucideSmileIcon(
                    size: 18,
                    color: isEmojiPanelOpen ? Noir.gold : Color.white.opacity(0.75)
                )
                .frame(width: 38, height: 38)
                .background(isEmojiPanelOpen ? Noir.wine.opacity(0.6) : Color.white.opacity(0.05))
                .clipShape(Circle())
                .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("表情")

            // 有文字 → 发送；无文字（含语音模式）→ + 号展开功能面板
            Button {
                handleRightButton()
            } label: {
                Image(systemName: canSendText ? "paperplane.fill" : "plus")
                    .font(.system(size: 17))
                    .foregroundStyle((canSendText || voiceMode) ? Noir.gold : Color.white)
                    .frame(width: 38, height: 38)
                    .background(rightButtonBackground)
                    .clipShape(Circle())
                    .overlay(Circle().stroke((canSendText || voiceMode) ? Noir.hairlineGold : Color.clear, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(canSendText ? "发送" : "更多功能")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .onChange(of: inputFocused) { _, focused in
            // 点输入框弹键盘时收起面板，避免面板被键盘盖住
            if focused, panel != nil { panel = nil }
        }
    }

    private var textCapsule: some View {
        TextField("", text: $input)
            .font(.system(size: 13))
            .foregroundStyle(Noir.ivory)
            .tint(Noir.crimsonHot)
            .focused($inputFocused)
            .submitLabel(.send)
            .onSubmit { sendText() }
            .overlay(alignment: .leading) {
                if input.isEmpty {
                    Text("说一句只有你们懂的话…")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.25))
                        .allowsHitTesting(false)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Color.white.opacity(0.05))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
    }

    private func handleRightButton() {
        if canSendText {
            sendText()
            return
        }
        let opening = panel != .actions
        if opening {
            inputFocused = false
            panel = .actions
        } else {
            panel = nil
        }
    }

    private func toggleEmojiPanel() {
        let opening = !isEmojiPanelOpen
        if opening {
            cancelVoiceRecording()
            voiceMode = false
            inputFocused = false
            panel = .emoji
        } else {
            panel = nil
        }
    }

    // MARK: - 语音（按住说话 60s / 上滑取消 / 发送走票 06 + 气泡点击播放）

    private var voiceCapsuleBackground: AnyShapeStyle {
        if recording {
            return AnyShapeStyle(cancelArmed ? Noir.noir3 : Noir.crimsonDeep)
        }
        return AnyShapeStyle(Color.white.opacity(0.05))
    }

    private var voiceCapsuleTitle: String {
        if !recording { return "按住 说话" }
        return cancelArmed ? "松开取消" : "松手发送 · \(recordSeconds)/60 秒"
    }

    private var voiceCapsule: some View {
        Text(voiceCapsuleTitle)
            .font(.system(size: 13))
            .foregroundStyle(recording ? Color.white : Color.white.opacity(0.55))
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(voiceCapsuleBackground)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(cancelArmed ? Noir.gold.opacity(0.7) : Noir.hairlineGold, lineWidth: 1))
            .contentShape(Capsule())
            .gesture(voiceGesture)
    }

    private var voiceGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !pressStarted {
                    pressStarted = true
                    cancelArmed = false
                    handleVoicePressStart()
                } else {
                    cancelArmed = value.translation.height < -60
                }
            }
            .onEnded { _ in
                guard pressStarted else { return }
                pressStarted = false
                let cancelled = cancelArmed
                cancelArmed = false
                if autoSent {
                    autoSent = false
                    return
                }
                if cancelled {
                    cancelVoiceRecording()
                } else {
                    finishVoiceRecording(send: true)
                }
            }
    }

    private func handleVoicePressStart() {
        autoSent = false
        recordSeconds = 0
        cancelArmed = false
        recordToken += 1
        let token = recordToken
        Task { @MainActor in
            if let err = await recorder.start() {
                if token == recordToken {
                    pressStarted = false
                    jjtShowToast(err)
                }
                return
            }
            // 授权/启动期间手指已松开或页面已离开：取消刚启动的录音，避免麦克风泄漏
            guard token == recordToken, pressStarted else {
                recorder.cancel()
                return
            }
            recording = true
            recordStartedAt = Date()
            recordTimer?.cancel()
            recordTimer = Task { @MainActor in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 200_000_000)
                    if Task.isCancelled { break }
                    guard recording else { break }
                    if let started = recordStartedAt {
                        recordSeconds = min(LobbyVoiceRecorder.maxSeconds,
                                            max(0, Int(Date().timeIntervalSince(started))))
                    }
                    if recordSeconds >= LobbyVoiceRecorder.maxSeconds {
                        // 满 60 秒自动停录并发送（对齐安卓）
                        finishVoiceRecording(send: true, auto: true)
                        break
                    }
                }
            }
        }
    }

    private func finishVoiceRecording(send: Bool, auto: Bool = false) {
        recordTimer?.cancel()
        recordTimer = nil
        guard recording else { return }
        if auto { autoSent = true }
        recording = false
        cancelArmed = false
        recordStartedAt = nil
        let r = recorder.stop()
        if send {
            if let path = r.path {
                vm.sendVoice(localPath: path, seconds: r.seconds)
            } else if let err = r.error {
                jjtShowToast(err)
            }
        } else if let path = r.path {
            try? FileManager.default.removeItem(atPath: path)
        }
    }

    private func toggleVoiceMode() {
        cancelVoiceRecording()
        voiceMode.toggle()
        if voiceMode {
            inputFocused = false
            panel = nil
        }
    }

    private func cancelVoiceRecording() {
        recordToken += 1
        recordTimer?.cancel()
        recordTimer = nil
        pressStarted = false
        autoSent = false
        cancelArmed = false
        if recording { recorder.cancel() }
        recording = false
        recordSeconds = 0
        recordStartedAt = nil
    }

    private func cleanupVoice() {
        cancelVoiceRecording()
        LobbyVoicePlayer.shared.stop()
    }

    private func resolveVoicePath(_ msg: ChatMessage) -> String? {
        if let path = msg.soundPath, !path.isEmpty {
            if path.hasPrefix("http") || FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        return ChatVoiceCache.shared.cachedPath(msg.msgId)
    }

    private func handleVoiceTap(_ msg: ChatMessage) {
        let key = msg.localId
        if let path = resolveVoicePath(msg) {
            // 模型里的 soundPath 可能还没被回调刷上；文件在盘上就直接播并顺手回填
            if msg.soundPath != path { vm.retrySoundDownload(msgId: msg.msgId) }
            if LobbyVoicePlayer.shared.playingMsgId == key {
                LobbyVoicePlayer.shared.stop()
            } else {
                LobbyVoicePlayer.shared.toggle(msgId: key, path: path) {
                    jjtShowToast("语音播放失败，请重试")
                }
            }
            return
        }
        // 接收方地址/文件还没就绪：明确提示并现场重试下载
        if msg.soundDownloadFailed {
            jjtShowToast("语音加载失败，请重试")
        } else {
            jjtShowToast("正在下载语音…")
        }
        vm.retrySoundDownload(msgId: msg.msgId)
    }

    private func sendText() {
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        input = ""
        vm.sendText(t, quote: quote)
        quote = nil
        // 发送后收起键盘（对齐安卓/微信行为）
        inputFocused = false
        panel = nil
    }

    /// 点击聊天中的活动卡片：选美 → 选美主页；组局 → 组局详情
    private func openActivityCard(type: String, id: Int64) {
        collapseInputState()
        if type == "pageant" {
            activityOpenTarget = .pageant
        } else if type == "group_event", id > 0 {
            activityOpenTarget = .groupEvent(id)
        }
    }

    /// 点击聊天中的心愿卡片：打开指定心愿详情（非法 id 不跳转）
    private func openWishCard(_ id: Int64) {
        guard id > 0 else { return }
        collapseInputState()
        wishDetailId = id
    }

    /// 取当前 wishId 的卡片加载状态（nil/非法 id 不查缓存，直接走不可用占位）
    private func wishCardState(for wishId: Int64?) -> WishCardLoadState? {
        guard let wishId, wishId > 0 else { return nil }
        return wishChatVM.state.cards[wishId]
    }

    /// 选择器点击某行发送心愿卡：先占发送态防重复，成功关闭选择器，失败保持弹层并展示错误
    private func handleWishPickerSend(_ wish: WishInfo) {
        let wishId = wish.id
        guard wishChatVM.beginSend(wishId: wishId) else { return }
        vm.sendWishCard(
            wishId: wishId,
            onSuccess: {
                wishChatVM.onSendSuccess()
                showWishPicker = false
            },
            onError: { message in
                wishChatVM.onSendFailed(message)
            }
        )
    }

    // MARK: - 功能面板（+ 号展开：相册 / 拍照 / 红包 / 礼物 / 活动 / 心愿）

    private var actionPanel: some View {
        HStack(spacing: 0) {
            functionPanelItem(
                label: "相册",
                icon: {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 24))
                        .foregroundStyle(Noir.gold)
                },
                action: { closePanelAndRun { showPhotoPicker() } }
            )
            functionPanelItem(
                label: "拍照",
                icon: {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(Noir.goldLight)
                },
                action: { closePanelAndRun { requestCameraAndPresent() } }
            )
            functionPanelItem(
                label: "红包",
                icon: { RedPacketIcon() },
                action: { closePanelAndRun { showRedPacketSend = true } }
            )
            functionPanelItem(
                label: "礼物",
                icon: {
                    Image(systemName: "giftcard")
                        .font(.system(size: 24))
                        .foregroundStyle(Noir.crimsonHot)
                },
                action: { closePanelAndRun { showGiftPanel = true } }
            )
            functionPanelItem(
                label: "活动",
                icon: {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(Noir.goldLight)
                },
                action: { closePanelAndRun { showActivityPicker = true } }
            )
            functionPanelItem(
                label: "心愿",
                icon: {
                    LucideIcon(name: "ic_lucide_heart_handshake", size: 24, color: Noir.goldLight)
                },
                action: {
                    closePanelAndRun {
                        wishChatVM.openPicker()
                        showWishPicker = true
                    }
                }
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(Noir.noir2.ignoresSafeArea(edges: .bottom))
    }

    private func functionPanelItem<Icon: View>(
        label: String,
        @ViewBuilder icon: @escaping () -> Icon,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Noir.noir3)
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Noir.hairlineGold, lineWidth: 1)
                    icon()
                }
                .frame(width: 50, height: 50)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func closePanelAndRun(_ action: () -> Void) {
        cancelVoiceRecording()
        panel = nil
        inputFocused = false
        action()
    }

    // MARK: - 表情面板（emoji 网格 + 底部入口切表情包；对齐安卓 EmojiPanel）

    private static let chatEmojis: [String] = [
        "😀", "😂", "🥰", "😘", "😎", "🤔", "😭", "😡",
        "🥺", "😴", "🤭", "🙄", "😈", "👻", "🖤", "❤️",
        "🌹", "🥀", "🦇", "🐰", "🔥", "✨", "🌙", "🍷",
        "🎁", "👏", "🙏", "👌", "✌️", "🤝", "💋", "💐",
    ]

    private var emojiPanel: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 8), spacing: 4) {
                    ForEach(Self.chatEmojis, id: \.self) { emoji in
                        Button {
                            input += emoji
                        } label: {
                            Text(emoji)
                                .font(.system(size: 21))
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .contentShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            Button {
                panel = .stickers
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "hare.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Noir.gold)
                    Text("表情包")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.7))
                    Spacer(minLength: 0)
                    Text("白兔 / 黑兔 ›")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.gold.opacity(0.8))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(Noir.noir3)
        }
        .frame(height: 224)
        .background(Noir.noir2.ignoresSafeArea(edges: .bottom))
    }

    // MARK: - 表情包面板（白兔/黑兔双包，对齐安卓 StickerPanel）

    private static let stickerPackKeys = ["white", "black"]

    private var stickerPanel: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                    let names = StickerAssets.names(pack: stickerPack)
                    ForEach(names, id: \.self) { name in
                        if let path = Bundle.main.path(forResource: name, ofType: nil, inDirectory: "stickers/\(stickerPack)"),
                           let ui = UIImage(contentsOfFile: path) {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFit()
                                .padding(4)
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    vm.sendSticker(pack: stickerPack, name: name)
                                }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            HStack(spacing: 0) {
                ForEach(Self.stickerPackKeys, id: \.self) { pack in
                    let selected = pack == stickerPack
                    let label = pack == "white" ? "白兔" : "黑兔"
                    VStack(spacing: 2) {
                        Text(label)
                            .font(.system(size: 12))
                            .foregroundStyle(selected ? Noir.gold : Color.white.opacity(0.45))
                        Rectangle()
                            .fill(selected ? Noir.gold : Color.clear)
                            .frame(width: 18, height: 2)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .onTapGesture { stickerPack = pack }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Noir.noir3)
        }
        .frame(height: 280)
        .background(Noir.noir2.ignoresSafeArea(edges: .bottom))
    }

    // MARK: - 图片 / 拍照发送

    private func showPhotoPicker() { showSystemPicker = true }
    @State private var showSystemPicker = false

    private func requestCameraAndPresent() {
        guard ChatCameraAccess.isCameraAvailable else {
            jjtShowToast("无法打开相机")
            return
        }
        if ChatCameraAccess.isAuthorized {
            showCamera = true
        } else if ChatCameraAccess.isNotDetermined {
            Task { @MainActor in
                if await ChatCameraAccess.requestAccess() {
                    showCamera = true
                } else {
                    showCameraDenied = true
                }
            }
        } else {
            showCameraDenied = true
        }
    }

    private func sendImage(uiImage: UIImage) {
        guard let prepared = ImageCompression.prepareForUpload(uiImage) else {
            jjtShowToast("图片处理失败，请重试")
            return
        }
        // IM 图片消息需要本地文件路径
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("imimg_\(Int(Date().timeIntervalSince1970 * 1000)).\(prepared.ext)")
        do {
            try prepared.data.write(to: file)
            vm.sendImage(localPath: file.path)
        } catch {
            jjtShowToast("图片发送失败，请重试")
        }
    }

    private func sendPickedImage(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task { @MainActor in
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let ui = UIImage(data: data) else {
                photoItem = nil
                jjtShowToast("图片读取失败，请重试")
                return
            }
            photoItem = nil
            sendImage(uiImage: ui)
        }
    }
}

// MARK: - 语音气泡（对齐安卓 ChatScreen VoiceBubble）

/// 语音气泡：宽度随时长增长（1 秒 84pt → 60 秒 200pt），点击播放一次。
/// 我方：时长在左、喇叭在右；对方相反。播放中图标切波形均衡器态。
private struct ChatVoiceBubble: View {

    let msg: ChatMessage
    let onTap: () -> Void

    @ObservedObject private var player = LobbyVoicePlayer.shared

    var body: some View {
        let seconds = min(60, max(1, msg.soundDuration))
        let width = min(200, 84 + CGFloat(seconds - 1) * 2)
        let playing = player.playingMsgId == msg.localId
        let icon = playing ? "waveform" : "speaker.wave.2.fill"
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 16,
            bottomLeadingRadius: msg.isMine ? 16 : 4,
            bottomTrailingRadius: msg.isMine ? 4 : 16,
            topTrailingRadius: 16
        )
        HStack(spacing: 8) {
            if msg.isMine {
                Text("\(seconds)″")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.9))
                Image(systemName: icon)
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.9))
                    .accessibilityLabel(playing ? "播放中" : "播放语音")
            } else {
                Image(systemName: icon)
                    .font(.system(size: 15))
                    .foregroundStyle(Noir.gold)
                    .accessibilityLabel(playing ? "播放中" : "播放语音")
                Text("\(seconds)″")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(width: width, alignment: .leading)
        .background(msg.isMine
                    ? AnyShapeStyle(LinearGradient(colors: [Noir.crimsonDeep, Noir.wine],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing))
                    : AnyShapeStyle(Noir.noir2))
        .clipShape(shape)
        .overlay(
            shape.stroke(Color.white.opacity(msg.isMine ? 0 : 0.06), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
    }
}

// MARK: - 表情包资源

enum StickerAssets {
    /// 列出包内文件名（Resources/stickers/{pack}/*.png）
    static func names(pack: String) -> [String] {
        guard let dir = Bundle.main.url(forResource: "stickers/\(pack)", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return files.filter { $0.lowercased().hasSuffix(".png") }.sorted()
    }
}

// MARK: - @ 成员选择器（对齐安卓 ChatScreen 的 AtMemberPicker）

private struct AtMemberPicker: View {

    let members: [GroupMember]
    /// 群主/管理员可见「@所有人」
    let isAdmin: Bool
    let onSelect: (GroupMember) -> Void
    let onSelectAll: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("选择要 @ 的成员")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.ivory)
                .padding(.bottom, 12)

            if isAdmin {
                Button {
                    onSelectAll()
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(LinearGradient(colors: [Noir.goldPale, Noir.gold], startPoint: .topLeading, endPoint: .bottomTrailing))
                            Text("全")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Color(red: 0x2A/255, green: 0x1C/255, blue: 0x06/255))
                        }
                        .frame(width: 36, height: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("@所有人")
                                .font(.system(size: 15))
                                .foregroundStyle(Noir.gold)
                            Text("提醒本群全部 \(members.count) 名成员")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.4))
                        }
                        Spacer()
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Rectangle().fill(Noir.goldLine).frame(height: 1).opacity(0.4)
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(members) { member in
                        Button {
                            onSelect(member)
                        } label: {
                            HStack(spacing: 12) {
                                AppAvatar(url: member.avatar, size: 36)
                                    .frame(width: 36, height: 36)
                                Text(member.nickname ?? "用户\(member.userId)")
                                    .font(.system(size: 14))
                                    .foregroundStyle(Noir.ivory)
                                    .lineLimit(1)
                                Spacer()
                                if member.role == 1 {
                                    Text("群主")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Color(red: 0xFF/255, green: 0x8A/255, blue: 0x65/255))
                                } else if member.role == 2 {
                                    Text("管理员")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Noir.goldLight)
                                }
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 360)

            Spacer().frame(height: 12)
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .background(Color(red: 0x14/255, green: 0x14/255, blue: 0x1A/255))
    }
}
