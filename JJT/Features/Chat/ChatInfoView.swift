import SwiftUI

/// 聊天信息页（对齐安卓 ChatInfoScreen）
///
/// 单聊：对方资料摘要、发起群聊、免打扰/置顶/星标、查找聊天内容、聊天背景。
/// 群聊：本票承接可复用的群聊信息入口（群资料摘要 + 免打扰/置顶 + 查找 + 背景），
/// 群成员网格/群资料编辑/退出群聊等由票 04 的群信息页重写承接；
/// 既有「群管理」（成员/禁言/扩容/解散）仍从这里进入 GroupSettingsView。
struct ChatInfoView: View {

    let peerId: String
    var title: String = ""
    var isGroup: Bool = false
    /// 查找聊天内容点击结果后回调（ChatView 关闭本页后滚动定位到该消息）
    var onLocateMessage: ((String) -> Void)? = nil

    @StateObject private var vm = ChatInfoViewModel()
    @ObservedObject private var bgStore = ChatBackgroundStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var showSearch = false
    @State private var showBackgroundPicker = false
    @State private var showCreateGroup = false
    @State private var showGroupSettings = false
    @State private var profileUserId: Int64?
    /// 从查找页选中消息后，等查找页关闭再关闭本页并让聊天页定位
    @State private var pendingLocateMsgId: String?

    private struct ProfileTarget: Identifiable { let id: Int64 }

    var body: some View {
        ZStack(alignment: .top) {
            jjtColor(0x0C080D).ignoresSafeArea()
            // 顶部酒红环境光：radial-gradient(at top, rgba(139,10,30,.26), transparent 70%)，高 288
            RadialGradient(
                colors: [jjtColor(0x8B0A1E, opacity: 0.26), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 216
            )
            .frame(maxWidth: .infinity)
            .frame(height: 288)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                ScrollView {
                    VStack(spacing: 14) {
                        profileCard
                        if isGroup { groupManageRow }
                        togglePanel
                        searchRow
                        backgroundPanel
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                    .padding(.bottom, 10)
                }
            }
        }
        .jjtPageGestures()
        .onAppear { vm.load(peerId: peerId, isGroup: isGroup, title: title) }
        .onChange(of: bgStore.version) { _, _ in
            vm.background = bgStore.get(peerId)
        }
        // 查找聊天内容（单聊/群聊通用）
        .fullScreenCover(isPresented: $showSearch, onDismiss: {
            if pendingLocateMsgId != nil { close() }
        }) {
            ChatSearchView(peerId: peerId, isGroup: isGroup, onSelectMessage: { msgId in
                pendingLocateMsgId = msgId
                onLocateMessage?(msgId)
                showSearch = false
            })
        }
        // 发起群聊：把当前单聊对象预选进成员列表
        .fullScreenCover(isPresented: $showCreateGroup) {
            CreateGroupView(initialMemberIds: Self.initialMemberIds(peerId))
        }
        // 既有群管理（票 04 重写群信息页后在此衔接）
        .fullScreenCover(isPresented: $showGroupSettings) {
            GroupSettingsView(imGroupId: peerId)
        }
        .fullScreenCover(item: Binding(
            get: { profileUserId.map { ProfileTarget(id: $0) } },
            set: { profileUserId = $0?.id }
        )) { target in
            UserProfileView(userId: target.id)
        }
    }

    private func close() {
        dismiss()
    }

    private static func initialMemberIds(_ peerId: String) -> Set<Int64> {
        guard let uid = Int64(peerId) else { return [] }
        return [uid]
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { close() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(jjtColor(0xD5B36A))
                    .frame(width: 34, height: 34)
                    .background(jjtColor(0x2B111B))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(jjtColor(0x7D1B30, opacity: 0.7), lineWidth: 1))
            }
            .buttonStyle(.plain)
            Text(isGroup ? "群聊信息" : "聊天信息")
                .font(.system(size: 18, weight: .semibold, design: .serif))
                .foregroundStyle(jjtColor(0xF0DFBD))
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: - 资料卡

    private var profileCard: some View {
        HStack(spacing: 14) {
            HStack(spacing: 14) {
                if isGroup {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14).fill(Noir.noir3)
                        if let avatar = vm.avatar, let url = webImageURL(avatar) {
                            WebImage(url: url, contentMode: .fill) { Noir.noir3 }
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        } else {
                            Image(systemName: "person.2.fill")
                                .font(.system(size: 22))
                                .foregroundStyle(Noir.gold.opacity(0.5))
                        }
                    }
                    .frame(width: 52, height: 52)
                    .padding(2)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Noir.gold.opacity(0.5), lineWidth: 1.5))
                } else {
                    AppAvatar(url: vm.avatar, size: 52,
                              frameURL: vm.avatarFrame,
                              frameScale: vm.avatarFrameScale)
                        .padding(2)
                        .overlay(Circle().stroke(Noir.gold.opacity(0.5), lineWidth: 1.5))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(vm.displayName(peerId: peerId))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                    if !isGroup, let levelName = vm.levelName,
                       !levelName.trimmingCharacters(in: .whitespaces).isEmpty {
                        NotificationVipChip(
                            name: levelName,
                            levelInTier: vm.levelNum,
                            colorHex: vm.levelColor
                        )
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                // 单聊：点对方资料卡 → 对方主页（官方号不提供）
                if !isGroup, let uid = Int64(peerId), !jjtIsOfficialUserId(uid) {
                    profileUserId = uid
                }
            }
            Spacer(minLength: 0)
            if !isGroup {
                startGroupButton
            }
        }
        .padding(14)
        .chatInfoPanel()
    }

    private var startGroupButton: some View {
        Button {
            showCreateGroup = true
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Noir.crimsonDeep.opacity(0.15))
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Noir.gold.opacity(0.45),
                                      style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    Image(systemName: "plus")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(jjtColor(0xD5B36A))
                }
                .frame(width: 64, height: 64)
                Text("发起群聊")
                    .font(.system(size: 14))
                    .foregroundStyle(jjtColor(0xD5B36A))
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 群管理入口（既有能力，票 04 重写群信息页后衔接）

    private var groupManageRow: some View {
        Button { showGroupSettings = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15))
                    .foregroundStyle(Noir.gold)
                    .frame(width: 17)
                Text("群管理（成员/禁言/扩容/解散）")
                    .font(.system(size: 13))
                    .foregroundStyle(jjtColor(0xF0DFBD))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundStyle(Noir.gold.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .chatInfoPanel()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 开关组

    private var togglePanel: some View {
        VStack(spacing: 0) {
            toggleRow(icon: "bell.slash", label: "免打扰", isOn: vm.muted) {
                vm.toggleMute()
            }
            chatInfoDivider
            toggleRow(icon: "pin", label: "置顶聊天", isOn: vm.pinned) {
                vm.togglePin()
            }
            if !isGroup {
                chatInfoDivider
                toggleRow(icon: "star", label: "星标圈友", isOn: vm.starred) {
                    vm.toggleStar()
                }
            }
        }
        .chatInfoPanel()
    }

    private var chatInfoDivider: some View {
        Rectangle()
            .fill(jjtColor(0x7D1B30, opacity: 0.45))
            .frame(height: 1)
            .padding(.leading, 16)
    }

    private func toggleRow(icon: String, label: String, isOn: Bool,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 15))
                    .foregroundStyle(Noir.gold)
                    .frame(width: 17)
                Text(label)
                    .font(.system(size: 13))
                    .foregroundStyle(jjtColor(0xF0DFBD))
                Spacer()
                ChatInfoSwitch(isOn: isOn)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 查找聊天内容

    private var searchRow: some View {
        Button { showSearch = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14))
                    .foregroundStyle(Noir.gold)
                    .frame(width: 17)
                Text("查找聊天内容")
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundStyle(Noir.gold.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 15)
            .chatInfoPanel()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 聊天背景

    private var backgroundPanel: some View {
        VStack(spacing: 0) {
            Button {
                showBackgroundPicker.toggle()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "photo")
                        .font(.system(size: 14))
                        .foregroundStyle(Noir.gold)
                        .frame(width: 17)
                    Text("聊天背景")
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.ivory)
                    Spacer()
                    Text(vm.background.isEmpty ? "暗夜默认" : "已设置")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.3))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.gold.opacity(0.6))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 15)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showBackgroundPicker {
                ChatBackgroundPicker(convKey: peerId, value: $vm.background)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
            }
        }
        .chatInfoPanel()
    }
}

// MARK: - 开关控件

private struct ChatInfoSwitch: View {

    let isOn: Bool

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? Noir.crimsonDeep : jjtColor(0x27121B))
                .frame(width: 44, height: 26)
                .overlay(
                    Capsule().stroke(
                        isOn ? Noir.gold.opacity(0.6) : jjtColor(0x743047, opacity: 0.6),
                        lineWidth: 1
                    )
                )
            Circle()
                .fill(isOn ? Noir.goldLight : jjtColor(0x8C6570))
                .frame(width: 20, height: 20)
                .padding(3)
        }
        .frame(width: 44, height: 26)
        .animation(.easeInOut(duration: 0.15), value: isOn)
    }
}

// MARK: - 面板样式（对齐安卓 chatInfoPanel）

private struct ChatInfoPanelModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0x41/255, green: 0x0E/255, blue: 0x1C/255).opacity(0.52),
                        Color(red: 0x12/255, green: 0x0A/255, blue: 0x0F/255).opacity(0.96),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(jjtColor(0x7D1B30, opacity: 0.65), lineWidth: 1)
            )
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Noir.gold.opacity(0.07))
                    .frame(height: 1)
            }
    }
}

private extension View {
    func chatInfoPanel() -> some View { modifier(ChatInfoPanelModifier()) }
}

// MARK: - ViewModel（对齐安卓 ChatInfoViewModel）

@MainActor
final class ChatInfoViewModel: ObservableObject {

    @Published var nickname = ""
    @Published var avatar: String?
    @Published var avatarFrame: String?
    @Published var avatarFrameScale: Double = 1.0
    @Published var levelName: String?
    @Published var levelNum: Int?
    @Published var levelColor: String?
    @Published var muted = false
    @Published var pinned = false
    @Published var starred = false
    @Published var background = ""
    @Published var isLoading = true

    private(set) var peerId = ""
    private(set) var isGroup = false
    private var convId = ""
    private var loadedKey = ""

    func load(peerId: String, isGroup: Bool, title: String) {
        let key = "\(isGroup ? "g" : "c")_\(peerId)"
        guard loadedKey != key else { return }
        loadedKey = key
        self.peerId = peerId
        self.isGroup = isGroup
        convId = isGroup ? "group_\(peerId)" : "c2c_\(peerId)"
        nickname = title
        background = ChatBackgroundStore.shared.get(peerId)
        isLoading = true

        Task { await loadImState() }
        if isGroup {
            Task { await loadGroup() }
        } else {
            Task { await loadPeer() }
        }
    }

    func displayName(peerId: String) -> String {
        let n = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? peerId : n
    }

    func toggleMute() {
        let target = !muted
        Task {
            let ok = await ImManager.shared.setMute(peerId: peerId, isGroup: isGroup, muted: target)
            guard ok else {
                jjtShowToast("设置失败，请稍后重试")
                return
            }
            ChatMuteStore.setMuted(convId, target)
            muted = target
            ImManager.shared.notifyConversationLocalChanged()
        }
    }

    func togglePin() {
        let target = !pinned
        Task {
            do {
                try await ImManager.shared.pinConversation(convId, pinned: target)
                pinned = target
            } catch {
                jjtShowToast(error.localizedDescription)
            }
        }
    }

    func toggleStar() {
        guard !isGroup, let uid = Int64(peerId) else { return }
        let target = !starred
        Task {
            do {
                _ = try await FollowAPI.star(userId: uid, starred: target)
                starred = target
            } catch {
                jjtShowToast(error.localizedDescription)
            }
        }
    }

    // MARK: - 数据加载

    private func loadImState() async {
        try? await ImManager.shared.ensureLoggedIn()
        let flags = await ImManager.shared.conversationFlags(conversationID: convId)
        pinned = flags.pinned
        muted = flags.muted || ChatMuteStore.isMuted(convId)
    }

    private func loadPeer() async {
        guard let uid = Int64(peerId) else {
            isLoading = false
            return
        }
        // 缓存立即填充（对齐安卓 UserDisplayCache）：头像框/段位不等网络
        if let d = UserDisplayCache.getMap([uid])[uid] {
            if let n = d.nickname, !n.isEmpty { nickname = n }
            avatar = d.avatar ?? avatar
            avatarFrame = d.avatarFrame
            avatarFrameScale = d.avatarFrameScale
            levelName = d.levelName
            levelNum = d.levelNum
            levelColor = d.levelColor
        }
        if let users = try? await UserAPI.getUserInfoList(ids: [uid]), let u = users.first {
            if let n = u.nickname, !n.isEmpty { nickname = n }
            avatar = u.avatar
            avatarFrame = u.avatarFrame
            avatarFrameScale = u.avatarFrameScale ?? 1.0
            if let lv = u.level {
                levelName = lv.name
                levelNum = lv.levelInTier
                levelColor = lv.color
            }
            UserDisplayCache.putAll([u.toCachedDisplay()])
        }
        if let profile = try? await UserAPI.getProfile(userId: uid), let lv = profile.level {
            levelName = lv.name
            levelNum = lv.levelInTier
            levelColor = lv.color
        }
        // 星标：从互关好友列表里查（该接口返回全部好友，含 starred）
        let friends = (try? await FollowAPI.friends())?.list ?? []
        starred = friends.first(where: { $0.userId == uid })?.starred == true
        isLoading = false
    }

    private func loadGroup() async {
        if let g = try? await GroupAPI.get(imGroupId: peerId) {
            if let n = g.name, !n.isEmpty { nickname = n }
            avatar = g.avatar
        }
        isLoading = false
    }
}
