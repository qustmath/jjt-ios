import SwiftUI
import PhotosUI

/// 聊天页 — 单聊/群聊（对齐安卓 ChatScreen）
/// 支持：文本 / 语音 / 图片(双指缩放预览) / 礼物 / 表情包 / 红包 / 帖子分享卡片 / 引用 / 历史翻页
struct ChatView: View {

    let peerId: String
    let isGroup: Bool
    var title: String? = nil
    var onBack: (() -> Unit)? = nil

    @StateObject private var vm = ChatViewModel()
    @StateObject private var prank = PrankState()
    @ObservedObject private var bgStore = ChatBackgroundStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var input = ""
    @State private var quote: ChatMessage?
    @State private var panel: PanelKind?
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

    // 最小语音输入入口（正式输入区重构由票 07 承接；对齐安卓按住说话 60s 自动发送）
    @State private var voiceMode = false
    @State private var recorder = LobbyVoiceRecorder()
    @State private var recording = false
    @State private var recordSeconds = 0
    @State private var pressStarted = false
    /// 满 60 秒自动发送标记：松手分支据此跳过二次 stop，避免重复发送/误报太短
    @State private var autoSent = false
    @State private var recordStartedAt: Date?
    @State private var recordTimer: Task<Void, Never>?
    @State private var recordToken = 0

    private enum PanelKind { case actions, stickers }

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
                        messageList
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                quoteBar
                inputBar
                if panel == .actions { actionPanel }
                if panel == .stickers { stickerPanel }
            }
            // 整蛊：特效选择窗 + 购买确认（对齐安卓 PrankOverlay）
            PrankOverlayHost(prank: prank)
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
        // 送礼面板（群聊带收礼人选择行；单聊固定收礼人）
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

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    closeChat()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Noir.goldLight)
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
                }
                .buttonStyle(.plain)
                if isGroup {
                    groupHeaderAvatar
                } else {
                    AppAvatar(url: vm.peerAvatar, size: 34,
                              frameURL: vm.peerAvatarFrame,
                              frameScale: vm.peerAvatarFrameScale)
                        .frame(width: 34, height: 34)
                        // 官方号只能聊天：头像不可点进个人中心
                        .onTapGesture { if !isOfficialPeer { peerProfileId = Int64(peerId) } }
                }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(displayTitle)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Noir.ivory)
                            .lineLimit(1)
                        if vm.isPinned {
                            Text("置顶")
                                .font(.system(size: 9))
                                .foregroundStyle(Noir.gold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Noir.gold.opacity(0.12))
                                .clipShape(Capsule())
                                .fixedSize()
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
                            Text("暗夜群聊")
                                .font(.system(size: 10))
                                .foregroundStyle(Noir.crimsonHot)
                        }
                    } else if let ln = vm.peerLevelName {
                        Text("\(ln) · Lv.\(vm.peerLevelNum ?? 1)")
                            .font(.system(size: 9))
                            .foregroundStyle(Noir.gold)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // 聊天信息入口（单聊/群聊均为横排省略号，对齐安卓 ChatHeader MoreHoriz）
                Button { showChatInfo = true } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isGroup ? "群聊信息" : "聊天信息")
                // 单聊：加好友入口（非好友场景，对齐安卓 ChatScreen 顶栏；官方号不提供）
                if !isGroup, !isOfficialPeer {
                    FriendApplyButton(targetUserId: Int64(peerId))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)
            Rectangle().fill(Noir.goldLine).frame(height: 1)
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
        .padding(2)
        .overlay(Circle().stroke(Noir.gold.opacity(0.6), lineWidth: 1.5))
    }

    // MARK: - 群公告横幅（有公告时展示，点击看全文；对齐安卓 ChatScreen 公告横幅）

    @ViewBuilder
    private var noticeBanner: some View {
        if isGroup, let notice = vm.groupNotice {
            HStack(spacing: 8) {
                Image(systemName: "megaphone")
                    .font(.system(size: 11))
                    .foregroundStyle(Noir.gold)
                Text(notice)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.3))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Noir.gold.opacity(0.06))
            .overlay(alignment: .bottom) { Rectangle().fill(Noir.hairlineGold).frame(height: 1) }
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
                LazyVStack(spacing: 12) {
                    if vm.isLoadingMore {
                        ProgressView().tint(Noir.gold).scaleEffect(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(8)
                    } else if vm.hasMoreHistory {
                        Text("加载更早的消息…")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.3))
                            .frame(maxWidth: .infinity)
                            .padding(8)
                            .onAppear { vm.loadMoreHistory() }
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
                            messageRow(msg)
                                .id(msg.localId)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .onChange(of: scrollTargetId) { _, target in
                guard let target else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    withAnimation { proxy.scrollTo(target, anchor: .center) }
                    scrollTargetId = nil
                }
            }
            .onChange(of: vm.messages.last?.localId) { _, last in
                // 新消息（尾部追加）才滚到底；加载更早历史（头部前插）last 不变，不打扰阅读位置
                guard let last else { return }
                let first = lastScrolledMsg == nil
                lastScrolledMsg = last
                if first {
                    // 首次进会话瞬时定位到底：fullScreenCover 转场 + 图片异步加载会改变布局，
                    // 分几个时点补滚，确保最终停在最底（对齐安卓 firstScroll 瞬时定位）
                    for delay in [0.05, 0.4, 1.0] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                            proxy.scrollTo(last, anchor: .bottom)
                        }
                    }
                } else {
                    DispatchQueue.main.async {
                        withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                    }
                }
            }
        }
    }

    private func messageRow(_ msg: ChatMessage) -> some View {
        HStack(alignment: .top, spacing: 8) {
            if msg.isMine { Spacer(minLength: 40) }
            if !msg.isMine {
                // 整蛊头像：3 秒连击 5 下弹特效窗；单击（380ms 判定）进主页（对齐安卓）
                PrankAvatar(url: msg.senderAvatar, size: 36,
                            frameURL: msg.senderAvatarFrame,
                            frameScale: msg.senderAvatarFrameScale,
                            tapKey: msg.senderId, targetId: msg.localId, prank: prank) {
                    peerProfileId = Int64(msg.senderId)
                }
            }
            VStack(alignment: msg.isMine ? .trailing : .leading, spacing: 3) {
                if isGroup, !msg.isMine {
                    Text(msg.senderName)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.35))
                }
                if let quoteText = msg.quoteText {
                    HStack(spacing: 4) {
                        Rectangle().fill(Noir.gold.opacity(0.5)).frame(width: 2)
                        Text("\(msg.quoteSenderName ?? "")：\(quoteText)")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.35))
                            .lineLimit(1)
                    }
                }
                bubble(msg)
            }
            if msg.isMine {
                AppAvatar(url: vm.myAvatar, size: 36,
                          frameURL: msg.senderAvatarFrame,
                          frameScale: msg.senderAvatarFrameScale)
                    .frame(width: 36, height: 36)
            }
            if !msg.isMine { Spacer(minLength: 40) }
        }
        .frame(maxWidth: .infinity, alignment: msg.isMine ? .trailing : .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(highlightedMsgId == msg.localId ? Noir.gold.opacity(0.12) : Color.clear)
        )
        .contentShape(Rectangle())
        .onLongPressGesture { quote = msg }
    }

    // MARK: - 气泡

    @ViewBuilder
    private func bubble(_ msg: ChatMessage) -> some View {
        switch msg.kind {
        case .text:
            Text(msg.text)
                .font(.system(size: 14.5))
                .foregroundStyle(msg.isMine ? .white : Noir.ivory)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background(msg.isMine
                            ? AnyShapeStyle(LinearGradient(colors: [Noir.crimsonDeep, Noir.wine], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(Noir.noir2))
                .clipShape(RoundedRectangle(cornerRadius: 14))
        case .image:
            let thumb = msg.imageThumbUrl ?? msg.imageUrl ?? ""

            Group {
                if thumb.hasPrefix("http") || thumb.hasPrefix("/") {
                    if thumb.hasPrefix("http") {
                        AsyncImage(url: URL(string: thumb)) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else {
                                Noir.noir3
                            }
                        }
                    } else if let ui = UIImage(contentsOfFile: thumb) {
                        Image(uiImage: ui).resizable().scaledToFill()
                    }
                }
            }
            .frame(maxWidth: 180, maxHeight: 240)
            .aspectRatio(contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .onTapGesture {
                previewImageUrl = msg.imageUrl ?? msg.imageThumbUrl
            }
        case .voice:
            ChatVoiceBubble(msg: msg) { handleVoiceTap(msg) }
        case .gift:
            HStack(spacing: 10) {
                GiftIconView(icon: msg.giftIcon, size: 44, scale: CGFloat(msg.giftScale) / 100)
                VStack(alignment: .leading, spacing: 2) {
                    Text(msg.giftName ?? "礼物")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                    Text(msg.giftToName.map { "赠予 \($0) ×\(msg.giftCount)" } ?? "×\(msg.giftCount)")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(10)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Noir.gold.opacity(0.35), lineWidth: 1))
        case .sticker:
            if let pack = msg.stickerPack, let name = msg.stickerName,
               let path = Bundle.main.path(forResource: name, ofType: nil, inDirectory: "stickers/\(pack)"),
               let ui = UIImage(contentsOfFile: path) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
            } else {
                Text("[表情]")
                    .font(.system(size: 14))
                    .foregroundStyle(Noir.ivory)
            }
        case .redPacket:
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
            .onTapGesture { if let pid = msg.redPacketId { openPacketId = pid } }
        case .postShare:
            HStack(spacing: 10) {
                if let cover = msg.postCover, let url = URL(string: cover) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Noir.noir3
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(msg.postTitle ?? "分享帖子")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(2)
                    Text("帖子")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .padding(10)
            .frame(width: 220, alignment: .leading)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Noir.hairlineGold, lineWidth: 1))
            .onTapGesture { if let pid = msg.postId { detailPostId = pid } }
        }
    }

    // MARK: - 引用条

    @ViewBuilder
    private var quoteBar: some View {
        if let quote {
            HStack {
                Rectangle().fill(Noir.gold).frame(width: 2)
                Text("引用 \(quote.senderName.isEmpty ? "消息" : quote.senderName)：\(quote.text)")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                Spacer()
                Button { self.quote = nil } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.04))
        }
    }

    // MARK: - 输入区

    private var inputBar: some View {
        HStack(spacing: 10) {
            // 左：语音 / 键盘双向切换（最小入口，正式输入区重构归票 07）
            Button {
                toggleVoiceMode()
            } label: {
                Image(systemName: voiceMode ? "keyboard" : "mic")
                    .font(.system(size: 17))
                    .foregroundStyle(voiceMode ? Noir.gold : .white.opacity(0.75))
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
                TextField("说点什么…", text: $input)
                    .noirField()
                    .focused($inputFocused)
                    .onSubmit { sendText() }
                Button { sendText() } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(LinearGradient(colors: [Color(red: 0xD9/255, green: 0x04/255, blue: 0x29/255), Noir.crimsonDeep, Noir.wine],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing))
                        .clipShape(Circle())
                }
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Button {
                // 展开面板前先收键盘，两者同槽位互斥（对齐微信/安卓）
                inputFocused = false
                withAnimation { panel = panel == .actions ? nil : .actions }
            } label: {
                Image(systemName: panel == .actions ? "xmark" : "plus")
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(red: 0x0C/255, green: 0x0C/255, blue: 0x10/255))
        .onChange(of: inputFocused) { _, focused in
            // 点输入框弹键盘时收起面板，避免面板被键盘盖住
            if focused, panel != nil { withAnimation { panel = nil } }
        }
    }

    // MARK: - 语音（最小录音入口 + 气泡点击播放）

    private var voiceCapsule: some View {
        Text(recording ? "松手发送 · \(recordSeconds)/60 秒" : "按住 说话")
            .font(.system(size: 13))
            .foregroundStyle(recording ? .white : .white.opacity(0.55))
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(recording ? Noir.crimsonDeep : Color.white.opacity(0.05))
            .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
            .clipShape(Capsule())
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !pressStarted { handleVoicePressStart() }
                    }
                    .onEnded { _ in
                        guard pressStarted else { return }
                        pressStarted = false
                        if autoSent {
                            autoSent = false
                            return
                        }
                        finishVoiceRecording(send: true)
                    }
            )
    }

    private func handleVoicePressStart() {
        pressStarted = true
        autoSent = false
        recordSeconds = 0
        recordToken += 1
        let token = recordToken
        Task { @MainActor in
            if let err = await recorder.start() {
                if token == recordToken { pressStarted = false }
                jjtShowToast(err)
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
        if voiceMode {
            cancelVoiceRecording()
        }
        voiceMode.toggle()
        if voiceMode {
            inputFocused = false
            withAnimation { panel = nil }
        }
    }

    private func cancelVoiceRecording() {
        recordToken += 1
        recordTimer?.cancel()
        recordTimer = nil
        pressStarted = false
        autoSent = false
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
        let t = input
        input = ""
        vm.sendText(t, quote: quote)
        quote = nil
        // 发送后收起键盘（对齐安卓/微信行为）
        inputFocused = false
    }

    // MARK: - 功能面板

    private var actionPanel: some View {
        HStack(spacing: 0) {
            panelAction("photo", "图片") { panel = nil; showPhotoPicker() }
            panelAction("face.smiling", "表情") { withAnimation { panel = .stickers } }
            // 官方号不收礼，不显示礼物入口
            if !isOfficialPeer {
                panelAction("gift", "礼物") { panel = nil; showGiftPanel = true }
            }
            panelAction("envelope", "红包") { panel = nil; showRedPacketSend = true }
        }
        .padding(.vertical, 14)
        .background(Color(red: 0x0C/255, green: 0x0C/255, blue: 0x10/255))
    }

    private func panelAction(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 0x2E/255, green: 0x0A/255, blue: 0x14/255), Color(red: 0x10/255, green: 0x06/255, blue: 0x0A/255)],
                                             center: .center, startRadius: 0, endRadius: 26))
                        .frame(width: 48, height: 48)
                        .overlay(Circle().stroke(Noir.gold.opacity(0.32), lineWidth: 1))
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundStyle(Noir.goldLight)
                }
                Text(label)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 表情包面板

    @State private var stickerPack = "white"

    private var stickerPanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                ForEach(["white", "black"], id: \.self) { pack in
                    Text(pack == "white" ? "白兔" : "黑兔")
                        .font(.system(size: 12, weight: stickerPack == pack ? .bold : .regular))
                        .foregroundStyle(stickerPack == pack ? Noir.gold : .white.opacity(0.4))
                        .onTapGesture { stickerPack = pack }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            let names = StickerAssets.names(pack: stickerPack)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(names, id: \.self) { name in
                        if let path = Bundle.main.path(forResource: name, ofType: nil, inDirectory: "stickers/\(stickerPack)"),
                           let ui = UIImage(contentsOfFile: path) {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 52)
                                .onTapGesture {
                                    vm.sendSticker(pack: stickerPack, name: name)
                                    withAnimation { panel = nil }
                                }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 180)
        }
        .padding(.top, 8)
        .background(Color(red: 0x0C/255, green: 0x0C/255, blue: 0x10/255))
    }

    // MARK: - 图片发送

    private func showPhotoPicker() { showSystemPicker = true }
    @State private var showSystemPicker = false

    private func sendPickedImage(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let ui = UIImage(data: data),
                  let jpeg = ui.jpegData(compressionQuality: 0.85) else { return }
            // IM 图片消息需要本地文件路径
            let file = FileManager.default.temporaryDirectory
                .appendingPathComponent("imimg_\(Int(Date().timeIntervalSince1970)).jpg")
            try? jpeg.write(to: file)
            vm.sendImage(localPath: file.path)
            photoItem = nil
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
        HStack(spacing: 8) {
            if msg.isMine {
                Text("\(seconds)″")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.9))
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.9))
                    .accessibilityLabel(playing ? "播放中" : "播放语音")
            } else {
                Image(systemName: icon)
                    .font(.system(size: 14))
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
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(msg.isMine ? 0 : 0.06), lineWidth: 1)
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
