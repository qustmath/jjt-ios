import SwiftUI
import ImSDK_Plus

/// 密语（会话列表）— 对齐安卓 ConversationScreen
struct ConversationListView: View {

    @StateObject private var vm = ConversationListViewModel()
    @State private var chatTarget: ChatTarget?
    @State private var peerProfileId: Int64?
    /// 0=私聊 1=群聊（对齐安卓 ConversationScreen 双 tab）
    @State private var tab = 0
    @State private var showCreateGroup = false
    @State private var showSearchGroup = false
    /// 群聊总览（我的群聊 / 群聊大厅）
    @State private var showGroupHall = false
    /// 系统消息页入口（票 02；票 08 消息首页重写后由 4 卡「系统消息」承接）
    @State private var showNotifications = false
    /// 圈友通讯录入口（票 05；票 08 消息首页重写后替换为右上角圈友入口）
    @State private var showContacts = false

    /// 跳转目标（fullScreenCover 用 Binding 呈现）
    struct ChatTarget {
        let peerId: String
        let isGroup: Bool
        let title: String
    }

    var body: some View {
        ZStack {
            Noir.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                // 顶栏
                HStack {
                    Text("密语")
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                        .tracking(3.6)
                        .foregroundStyle(Noir.goldText)
                    Text("MESSAGES")
                        .font(.system(size: 9, design: .serif))
                        .italic()
                        .tracking(2.2)
                        .foregroundStyle(.white.opacity(0.25))
                    Spacer()
                    Button { showNotifications = true } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bell")
                                .font(.system(size: 12, weight: .medium))
                            Text("系统消息")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    Button { showContacts = true } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "person.2")
                                .font(.system(size: 12, weight: .medium))
                            Text("圈友")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 12)

                tabBar
                Rectangle().fill(Noir.goldLine).frame(height: 1).opacity(0.4)

                TabView(selection: $tab) {
                    conversationPage(isGroup: false).tag(0)
                    conversationPage(isGroup: true).tag(1)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
        }
        .onAppear {
            vm.start()
        }
        .fullScreenCover(isPresented: Binding(
            get: { chatTarget != nil },
            set: { if !$0 { chatTarget = nil } }
        ), onDismiss: { Task { await vm.load() } }) {
            if let t = chatTarget {
                ChatView(peerId: t.peerId, isGroup: t.isGroup, title: t.title)
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { peerProfileId != nil },
            set: { if !$0 { peerProfileId = nil } }
        )) {
            if let id = peerProfileId {
                UserProfileView(userId: id)
            }
        }
        .fullScreenCover(isPresented: $showCreateGroup, onDismiss: { Task { await vm.load() } }) {
            // 建群成功：关闭建群页，由会话页打开新群聊天（对齐安卓 popUpTo 行为）
            CreateGroupView(onCreated: { imGroupId, name in
                showCreateGroup = false
                chatTarget = ChatTarget(peerId: imGroupId, isGroup: true, title: name)
            })
        }
        .fullScreenCover(isPresented: $showSearchGroup, onDismiss: { Task { await vm.load() } }) {
            SearchGroupView()
        }
        .fullScreenCover(isPresented: $showGroupHall, onDismiss: { Task { await vm.load() } }) {
            GroupHallView()
        }
        .fullScreenCover(isPresented: $showNotifications, onDismiss: { Task { await vm.load() } }) {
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
    }

    // MARK: - 私聊/群聊 tab（绯红下划线，对齐安卓）

    private var tabBar: some View {
        HStack(spacing: 24) {
            tabButton(index: 0, label: "私聊")
            tabButton(index: 1, label: "群聊")
            Spacer()
            // 群聊 tab：搜索群 + 建群（对齐安卓群聊 tab 操作钮）
            if tab == 1 {
                Button { showSearchGroup = true } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16))
                        .foregroundStyle(Noir.gold.opacity(0.7))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                Button { showCreateGroup = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(LinearGradient(colors: [Noir.crimson, Noir.wine],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private func tabButton(index: Int, label: String) -> some View {
        let selected = tab == index
        return Button {
            withAnimation { tab = index }
        } label: {
            VStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 15, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Noir.crimsonHot : Color.white.opacity(0.4))
                Rectangle()
                    .fill(selected
                          ? LinearGradient(colors: [Noir.crimson, Noir.crimsonHot], startPoint: .leading, endPoint: .trailing)
                          : LinearGradient(colors: [.clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 24, height: 2.5)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
            }
            .padding(.bottom, 2)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 会话分页

    /// 群聊总览入口（我的群聊 / 群聊大厅）
    private var groupHallEntry: some View {
        Button { showGroupHall = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "rectangle.grid.2x2")
                    .font(.system(size: 15))
                    .foregroundStyle(Noir.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("群聊总览")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                    Text("我的群聊 · 群聊大厅")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.35))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundStyle(Noir.gold.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Noir.hairlineGold, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func conversationPage(isGroup: Bool) -> some View {
        let filtered = vm.conversations.filter { $0.isGroup == isGroup }
        if vm.isLoading, vm.conversations.isEmpty {
            VStack {
                Spacer()
                ProgressView().tint(Noir.gold)
                Spacer()
            }
        } else if filtered.isEmpty {
            VStack(spacing: 12) {
                Spacer()
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(.system(size: 40))
                    .foregroundStyle(Noir.gold.opacity(0.5))
                Text(isGroup ? "暂无群聊，去圈子逛逛吧" : "暂无私语")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.35))
                if isGroup {
                    groupHallEntry
                        .padding(.horizontal, 24)
                }
                Spacer()
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    if isGroup {
                        groupHallEntry
                    }
                    ForEach(filtered) { conv in
                        conversationRow(conv)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .refreshable { await vm.load() }
        }
    }

    private func conversationRow(_ conv: ConversationItem) -> some View {
        HStack(spacing: 12) {
            AppAvatar(url: conv.faceUrl, size: 46,
                      frameURL: conv.avatarFrame, frameScale: conv.avatarFrameScale)
                .frame(width: 46, height: 46)
                .onTapGesture {
                    if !conv.isGroup, let uid = Int64(conv.peerId) { peerProfileId = uid }
                }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    if conv.pinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(Noir.gold)
                    }
                    Text(conv.showName)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                    if conv.isOfficial {
                        Text("官方")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color(red: 0x2A/255, green: 0x1C/255, blue: 0x06/255))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(LinearGradient(colors: [Noir.goldPale, Noir.gold],
                                                       startPoint: .leading, endPoint: .trailing))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    if conv.isMuted {
                        Image(systemName: "bell.slash.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.35))
                    }
                    Spacer()
                    Text(conv.timeText)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.3))
                }
                HStack {
                    Text(conv.lastMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.4))
                        .lineLimit(1)
                    Spacer()
                    if conv.unreadCount > 0 {
                        if conv.isMuted {
                            // 免打扰会话不显示红色数字角标，用静音图标代替（对齐安卓）
                            ZStack {
                                Circle().fill(Noir.noir2)
                                Image(systemName: "bell.slash.fill")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                            .frame(width: 18, height: 18)
                        } else {
                            CountBadge(count: conv.unreadCount, background: Noir.crimson)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Noir.noir2)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(
            conv.pinned ? Noir.gold.opacity(0.35) : Noir.hairlineGold, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture {
            if conv.isGroup {
                // 群聊进入前校验：群状态异常/后台无记录时再查 IM 是否存在
                vm.enterConversation(conv) {
                    chatTarget = ChatTarget(peerId: conv.peerId, isGroup: true, title: conv.showName)
                }
            } else {
                chatTarget = ChatTarget(peerId: conv.peerId, isGroup: false, title: conv.showName)
            }
        }
        .contextMenu {
            Button(conv.pinned ? "取消置顶" : "置顶") { vm.togglePin(conv) }
            // 官方号不能删会话（不能取关，对齐安卓禁止滑动删除）
            if !conv.isOfficial {
                Button("删除会话", role: .destructive) { vm.delete(conv) }
            }
        }
    }
}

// MARK: - 会话项 + ViewModel

struct ConversationItem: Identifiable {
    let id: String           // conversationID
    let peerId: String       // userID / groupID
    let isGroup: Bool
    var showName: String
    var faceUrl: String?
    var lastMessage: String
    var unreadCount: Int
    var timeText: String
    var pinned: Bool
    /// 排序时间（毫秒）：私聊=最后消息时间；群聊=max(最后消息时间, 建群时间)
    var sortTime: Int64 = 0
    /// 免打扰（SDK recvOpt=2 或本地覆盖）
    var isMuted: Bool = false
    /// 官方号（1001 荆棘兔 / 1002 客服 / 1003 VIP客服）
    var isOfficial: Bool = false
    // 头像框（后端补全）
    var avatarFrame: String?
    var avatarFrameScale: Double = 1.0
}

/// 官方号判定（数字 ID：1001 荆棘兔 / 1002 客服 / 1003 VIP客服，对齐安卓）。
/// 官方号只能聊天：没有个人中心入口、不能加好友、不能送礼。
func jjtIsOfficialUserId(_ id: Int64?) -> Bool {
    guard let id else { return false }
    return id == 1001 || id == 1002 || id == 1003
}

@MainActor
final class ConversationListViewModel: ObservableObject {

    @Published var conversations: [ConversationItem] = []
    @Published var isLoading = false
    /// 点击进入时发现群已解散 / 群在 IM 侧已删除（提示后可删除会话）
    @Published var dissolvedGroup: ConversationItem?
    @Published var deletedGroup: ConversationItem?

    private var started = false
    private var observers: [NSObjectProtocol] = []

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// 进入密语 tab：登录 IM（若未登录）并加载会话；监听数据刷新信号
    func start() {
        if !started {
            started = true
            for name in [Notification.Name.jjtIMDataRefresh, .jjtIMConversationLocalChanged, .jjtIMNewMessage] {
                observers.append(NotificationCenter.default.addObserver(
                    forName: name, object: nil, queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in await self?.load() }
                })
            }
        }
        Task { await ensureLoginAndLoad() }
    }

    private func ensureLoginAndLoad() async {
        if !ImManager.shared.isLoggedIn {
            isLoading = true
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

    /// 官方号（数字 ID：1001 荆棘兔 / 1002 客服 / 1003 VIP客服），注册即自动关注，会话始终显示
    private static let officialAccounts: [(id: String, name: String)] = [
        ("1001", "荆棘兔"), ("1002", "客服"), ("1003", "VIP客服")
    ]
    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let list = try await ImManager.shared.conversationList()
            // 群会话白名单（对齐安卓 bcaef97）：语音房/大厅系群的成员增删全在服务端 REST
            // （退房/被移出/关房解散），SDK 不会清本地会话，退出后群会话一直残留；
            // 已加入群列表 = 显示白名单，不在名单 = 已不在此群，本地残留一律不显示。
            // 直播群（门店群/聚合群，AVChatRoom）本就不进已加入列表，同样被挡住。
            // 例外的例外：当前所在的语音房群即使仍在名单也不显示（「留在房里」时去密语）。
            let joined = await ImManager.shared.joinedGroupIds()
            let currentVoiceRoomGroup = VoiceRoomSession.shared.detail?.imGroupIdStr
            var items = list.compactMap { conv -> ConversationItem? in
                let isGroup = conv.type == .GROUP
                if isGroup {
                    guard let gid = conv.groupID, !gid.isEmpty, joined.contains(gid),
                          gid != currentVoiceRoomGroup else { return nil }
                }
                let lastMsg = Self.lastMessageText(conv.lastMessage)
                let lastDate = conv.lastMessage?.timestamp
                let lastMs = Int64((lastDate?.timeIntervalSince1970 ?? 0) * 1000)
                let convId = conv.conversationID ?? (isGroup ? "group_\(conv.groupID ?? "")" : "c2c_\(conv.userID ?? "")")
                let muted = conv.recvOpt.rawValue == 2 || ChatMuteStore.isMuted(convId)
                return ConversationItem(
                    id: convId,
                    peerId: isGroup ? (conv.groupID ?? "") : (conv.userID ?? ""),
                    isGroup: isGroup,
                    showName: conv.showName ?? "",
                    faceUrl: conv.faceUrl,
                    lastMessage: lastMsg,
                    unreadCount: Int(conv.unreadCount),
                    timeText: Self.timeText(lastDate),
                    pinned: conv.isPinned,
                    sortTime: lastMs,
                    isMuted: muted
                )
            }
            // 官方号会话始终显示（无 IM 会话时补一条空会话）
            for official in Self.officialAccounts where !items.contains(where: { !$0.isGroup && $0.peerId == official.id }) {
                items.append(ConversationItem(
                    id: "c2c_\(official.id)", peerId: official.id, isGroup: false,
                    showName: official.name, faceUrl: nil, lastMessage: "",
                    unreadCount: 0, timeText: "", pinned: false, isOfficial: true
                ))
            }
            // 已有 IM 会话的官方号补 isOfficial 标记与固定名称
            items = items.map { item in
                guard !item.isGroup, let official = Self.officialAccounts.first(where: { $0.id == item.peerId }) else { return item }
                var item = item
                item.isOfficial = true
                if item.showName.isEmpty || item.showName == item.peerId { item.showName = official.name }
                return item
            }
            // 单聊：用后端昵称/头像/头像框覆盖 IM showName（官方号除外，对齐安卓 enrichUserInfo）
            let c2cIds = items.filter { !$0.isGroup && !$0.isOfficial }.compactMap { Int64($0.peerId) }
            // 缓存立即填充：头像框即时显示，不等 1 秒网络往返（对齐安卓 UserDisplayCache）
            let cached = UserDisplayCache.getMap(c2cIds)
            if !cached.isEmpty {
                items = items.map { item in
                    guard !item.isGroup, let uid = Int64(item.peerId), let d = cached[uid] else { return item }
                    var item = item
                    if item.showName.isEmpty || item.showName == item.peerId, let n = d.nickname {
                        item.showName = n
                    }
                    if item.faceUrl == nil { item.faceUrl = d.avatar }
                    item.avatarFrame = d.avatarFrame
                    item.avatarFrameScale = d.avatarFrameScale
                    return item
                }
            }
            if !c2cIds.isEmpty, let users = try? await UserAPI.getUserInfoList(ids: c2cIds) {
                UserDisplayCache.putAll(users.map { $0.toCachedDisplay() })
                let map = Dictionary<String, UserInfoResp>(uniqueKeysWithValues: users.map { (String($0.id), $0) })
                items = items.map { item in
                    guard let u = map[item.peerId] else { return item }
                    var item = item
                    if item.showName.isEmpty || item.showName == item.peerId {
                        item.showName = u.nickname ?? "用户\(u.id)"
                    }
                    item.faceUrl = u.avatar ?? item.faceUrl
                    item.avatarFrame = u.avatarFrame
                    item.avatarFrameScale = u.avatarFrameScale ?? 1.0
                    return item
                }
            }
            // 群会话补群名/群头像：IM 会话的 faceUrl 对群经常为空，后台 im_group 才有封面（对齐安卓 enrichGroups）
            let groupIds = items.filter(\.isGroup).map(\.peerId)
            if !groupIds.isEmpty || !joined.isEmpty {
                let groups = (try? await GroupAPI.list()) ?? []
                var map: [String: GroupInfo] = [:]
                for g in groups {
                    if let gid = g.imGroupId, !gid.isEmpty { map[gid] = g }
                }
                items = items.map { item in
                    guard item.isGroup, let g = map[item.peerId] else { return item }
                    var item = item
                    if let n = g.name, !n.isEmpty { item.showName = n }
                    let cover = g.coverImage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let face = cover.isEmpty ? g.avatar : g.coverImage
                    if let face, !face.isEmpty { item.faceUrl = face }
                    item.sortTime = max(item.sortTime, g.createTime ?? 0)
                    return item
                }
                // 没有对应 IM 会话的已加入群补占位条目（对齐安卓：新群无消息也出现在群聊列表）
                let existingGroupIds = Set(items.filter(\.isGroup).map(\.peerId))
                for g in groups {
                    guard let gid = g.imGroupId, !gid.isEmpty,
                          joined.contains(gid), gid != currentVoiceRoomGroup,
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
                        unreadCount: 0,
                        timeText: "",
                        pinned: false,
                        sortTime: g.createTime ?? 0
                    ))
                }
            }
            // 置顶在前，其余按最近消息/建群时间倒序
            conversations = items.sorted { a, b in
                if a.pinned != b.pinned { return a.pinned }
                return a.sortTime > b.sortTime
            }
        } catch {
            jjtShowToast(error.localizedDescription)
        }
    }

    func togglePin(_ item: ConversationItem) {
        Task {
            try? await ImManager.shared.pinConversation(item.id, pinned: !item.pinned)
            await load()
        }
    }

    func delete(_ item: ConversationItem) {
        removeConversation(item)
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

    func clearDeletedGroup() { deletedGroup = nil }
    func clearDissolvedGroup() { dissolvedGroup = nil }

    func deleteDeletedConversation() {
        guard let conv = deletedGroup else { return }
        deletedGroup = nil
        removeConversation(conv)
    }

    func deleteDissolvedConversation() {
        guard let conv = dissolvedGroup else { return }
        dissolvedGroup = nil
        removeConversation(conv)
    }

    private func removeConversation(_ item: ConversationItem) {
        conversations.removeAll { $0.id == item.id }
        Task {
            try? await ImManager.shared.deleteConversation(item.id)
            await load()
        }
    }

    /// 会话最后一条消息摘要
    private static func lastMessageText(_ msg: V2TIMMessage?) -> String {
        guard let msg else { return "" }
        switch msg.elemType {
        case .ELEM_TYPE_TEXT: return msg.textElem?.text ?? ""
        case .ELEM_TYPE_IMAGE: return "[图片]"
        // 带上时长，私聊列表也能看出是语音且多长（对齐安卓 toBrief）
        case .ELEM_TYPE_SOUND:
            let sec = Int(msg.soundElem?.duration ?? 0)
            return sec > 0 ? "[语音] \(sec)″" : "[语音]"
        case .ELEM_TYPE_CUSTOM:
            if let data = msg.customElem?.data,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let type = obj["type"] as? String {
                switch type {
                case "gift": return "[礼物] \(obj["name"] as? String ?? "")"
                case "sticker": return "[表情]"
                case "red_packet": return "[红包] \(obj["greeting"] as? String ?? "")"
                case "post_share": return "[帖子] \(obj["title"] as? String ?? "")"
                case "image": return "[图片]"
                default: return ""
                }
            }
            return ""
        default: return ""
        }
    }

    private static func timeText(_ date: Date?) -> String {
        guard let date else { return "" }
        let now = Date()
        let cal = Calendar.current
        let f = DateFormatter()
        if cal.isDateInToday(date) {
            f.dateFormat = "HH:mm"
        } else if cal.isDateInYesterday(date) {
            return "昨天"
        } else if cal.dateComponents([.day], from: date, to: now).day ?? 0 < 7 {
            f.dateFormat = "EEE"
            f.locale = Locale(identifier: "zh_CN")
        } else {
            f.dateFormat = "MM-dd"
        }
        return f.string(from: date)
    }
}
