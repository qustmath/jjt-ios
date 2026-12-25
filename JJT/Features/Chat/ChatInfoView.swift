import SwiftUI
import PhotosUI

/// 聊天信息页（对齐安卓 ChatInfoScreen）
///
/// 单聊：对方资料摘要、发起群聊、免打扰/置顶/星标、查找聊天内容、聊天背景。
/// 群聊：群成员四列网格 + 邀请、分享群聊、群资料编辑（封面/介绍/标签/加入方式，群主/管理员）、
/// 群管理入口（成员/禁言/扩容/解散，进入既有 GroupSettingsView）、免打扰/置顶、
/// 查找聊天内容、聊天背景、退出/解散群聊。
struct ChatInfoView: View {

    let peerId: String
    var title: String = ""
    var isGroup: Bool = false
    /// 查找聊天内容点击结果后回调（ChatView 关闭本页后滚动定位到该消息）
    var onLocateMessage: ((String) -> Void)? = nil
    /// 群聊退出/解散成功后回调（ChatView 用于关闭聊天页返回消息页）
    var onQuitGroup: (() -> Void)? = nil

    @StateObject private var vm = ChatInfoViewModel()
    @ObservedObject private var bgStore = ChatBackgroundStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var showSearch = false
    @State private var showBackgroundPicker = false
    @State private var showCreateGroup = false
    @State private var showGroupSettings = false
    @State private var showGroupInvite = false
    @State private var profileUserId: Int64?
    /// 从查找页选中消息后，等查找页关闭再关闭本页并让聊天页定位
    @State private var pendingLocateMsgId: String?
    /// 群资料编辑面板展开态
    @State private var editingGroup = false
    @State private var coverItem: PhotosPickerItem?
    @State private var showQuitConfirm = false
    @State private var showDissolveConfirm = false
    /// 群管理页里解散/退群成功后，等该页关闭再退出聊天
    @State private var exitAfterGroupSettings = false
    /// 完整群成员列表（成员卡「查看更多」）
    @State private var showMemberList = false
    /// 成员列表内点成员进主页返回后，等成员列表关闭再关闭本页回群聊
    @State private var leaveAfterMemberList = false
    /// 成员网格点成员进主页返回后关闭本页回群聊（对齐安卓 popUpTo chat-info inclusive）
    @State private var leaveAfterProfile = false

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
                        if isGroup { groupContent }
                        togglePanel
                        searchRow
                        backgroundPanel
                        if isGroup, vm.groupId > 0, !vm.isLoading {
                            groupExitButton.padding(.top, 4)
                        }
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
        .onChange(of: coverItem) { _, item in
            guard let item else { return }
            vm.uploadCover(item)
            coverItem = nil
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
        // 成员网格末位「＋」：选择好友邀请（不是群管理）
        .fullScreenCover(isPresented: $showGroupInvite) {
            GroupInviteView(groupId: vm.groupId, onInvited: {
                vm.reloadMembers()
            })
        }
        // 群管理（成员/禁言/扩容/解散）仍在既有 GroupSettingsView
        .fullScreenCover(isPresented: $showGroupSettings, onDismiss: {
            if exitAfterGroupSettings {
                exitAfterGroupSettings = false
                onQuitGroup?()
                dismiss()
            } else {
                // 群管理里踢人/审批入群/邀请等会改变成员与人数，普通返回时刷新人数/角色与成员首屏
                vm.reloadMembers()
            }
        }) {
            GroupSettingsView(imGroupId: peerId, onExited: {
                exitAfterGroupSettings = true
                showGroupSettings = false
            })
        }
        // 完整群成员列表（成员卡「查看更多」）
        .fullScreenCover(isPresented: $showMemberList, onDismiss: {
            if leaveAfterMemberList {
                leaveAfterMemberList = false
                dismiss()
            }
        }) {
            GroupMemberListView(
                groupId: vm.groupId,
                title: vm.displayName(peerId: peerId),
                onProfileBackToChat: {
                    leaveAfterMemberList = true
                    showMemberList = false
                }
            )
        }
        .fullScreenCover(item: Binding(
            get: { profileUserId.map { ProfileTarget(id: $0) } },
            set: { profileUserId = $0?.id }
        ), onDismiss: {
            if leaveAfterProfile {
                leaveAfterProfile = false
                dismiss()
            }
        }) { target in
            UserProfileView(userId: target.id)
        }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.error = nil } }
        )) {
            Button("确定") { vm.error = nil }
        } message: {
            Text(vm.error ?? "")
        }
        .alert("退出「\(vm.displayName(peerId: peerId))」？", isPresented: $showQuitConfirm) {
            Button("确认退出", role: .destructive) {
                vm.quitGroup { finishExit() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("退出后将不再接收本群消息")
        }
        .alert("确认解散群？", isPresented: $showDissolveConfirm) {
            Button("确认解散", role: .destructive) {
                vm.dissolveGroup { finishExit() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此操作不可撤销")
        }
    }

    private func close() {
        dismiss()
    }

    private func finishExit() {
        onQuitGroup?()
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
                    .overlay(Circle().stroke(Noir.gold.opacity(0.5), lineWidth: 1.5))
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
                        .fill(jjtColor(0x8B0A1E, opacity: 0x26 / 255))
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(jjtColor(0xC9A45C, opacity: 0x73 / 255),
                                      style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    Image(systemName: "plus")
                        .font(.system(size: 27, weight: .medium))
                        .foregroundStyle(jjtColor(0xD5B36A))
                }
                .frame(width: 64, height: 64)
                Text("发起群聊")
                    .font(.system(size: 14))
                    .foregroundStyle(jjtColor(0xD5B36A))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 群聊专属区块

    private var groupContent: some View {
        VStack(spacing: 12) {
            memberGridPanel
            shareButton
            if vm.canManage {
                groupProfileEditPanel
            }
            groupManageRow
        }
    }

    private var memberCellWidth: CGFloat {
        max(40, (JJTMetrics.screenWidth - 56 - 24) / 4)
    }

    private var memberGridPanel: some View {
        let shown = Array(vm.members.prefix(11))
        let rowCount = (shown.count + 3) / 4
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("群成员")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(jjtColor(0xF0DFBD))
                Spacer()
                // 人数未拿到前不显示「共 0 人」；get 返回后即可显示，分页返回后以 total 为准
                Group {
                    if let count = vm.memberCount {
                        Text("共 \(count) 人")
                    } else {
                        Text("加载中…")
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(jjtColor(0xB98568))
                if let count = vm.memberCount, count > 11 {
                    Button {
                        showMemberList = true
                    } label: {
                        HStack(spacing: 1) {
                            Text("查看更多")
                                .font(.system(size: 10))
                                .foregroundStyle(Noir.goldLight)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Noir.gold.opacity(0.8))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if vm.members.isEmpty && vm.membersError != nil {
                VStack(spacing: 6) {
                    Text("成员加载失败")
                        .font(.system(size: 11))
                        .foregroundStyle(jjtColor(0xB98568))
                    Button {
                        vm.retryMembers()
                    } label: {
                        Text("点击重试")
                            .font(.system(size: 11))
                            .foregroundStyle(Noir.goldLight)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Noir.crimsonDeep.opacity(0.35))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            } else if vm.members.isEmpty && vm.membersLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(Noir.gold)
                        .scaleEffect(0.8)
                    Text("成员加载中…")
                        .font(.system(size: 11))
                        .foregroundStyle(jjtColor(0xB98568))
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 8)
            }
            if rowCount > 0 {
                ForEach(0..<rowCount, id: \.self) { row in
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(0..<4, id: \.self) { col in
                            let idx = row * 4 + col
                            if idx < shown.count {
                                memberCell(shown[idx])
                            } else {
                                Color.clear.frame(width: memberCellWidth, height: 1)
                            }
                        }
                    }
                }
            }
            // 末位「＋」邀请：即使成员超过 11 人也始终保留这个入口
            HStack(alignment: .top, spacing: 8) {
                inviteCell
                Color.clear.frame(width: memberCellWidth, height: 1)
                Color.clear.frame(width: memberCellWidth, height: 1)
                Color.clear.frame(width: memberCellWidth, height: 1)
            }
            if let err = vm.membersError, !err.isEmpty, !vm.members.isEmpty {
                Button {
                    vm.retryMembers()
                } label: {
                    Text("成员刷新失败，点击重试")
                        .font(.system(size: 10))
                        .foregroundStyle(Noir.goldLight)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .chatInfoPanel()
    }

    private func memberCell(_ member: GroupMember) -> some View {
        let myId = TokenManager.shared.userId ?? 0
        return VStack(spacing: 0) {
            ZStack {
                AppAvatar(url: member.avatar, size: 42,
                          frameURL: member.avatarFrame,
                          frameScale: member.avatarFrameScale ?? 1.0)
                    .frame(width: 42, height: 42)
            }
            .frame(width: 46, height: 46)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Noir.gold.opacity(0.3), lineWidth: 1))
            Spacer().frame(height: 3)
            Text(member.nickname ?? "用户\(member.userId)")
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
            if let levelName = member.levelName,
               !levelName.trimmingCharacters(in: .whitespaces).isEmpty {
                Spacer().frame(height: 1)
                Text("\(levelName) · Lv.\(member.levelNum ?? 1)")
                    .font(.system(size: 8))
                    .foregroundStyle(Noir.tierColor(member.levelColor))
                    .lineLimit(1)
            }
        }
        .frame(width: memberCellWidth)
        .contentShape(Rectangle())
        .onTapGesture {
            // 群友头像 → 对方主页（自己的头像不跳）；从主页返回直接回群聊
            if member.userId != myId {
                leaveAfterProfile = true
                profileUserId = member.userId
            }
        }
    }

    private var inviteCell: some View {
        Button {
            if vm.groupId > 0 { showGroupInvite = true }
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(Noir.crimsonDeep.opacity(0.2))
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Noir.gold.opacity(0.45), lineWidth: 1)
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Noir.goldLight)
                }
                .frame(width: 46, height: 46)
                Text("邀请")
                    .font(.system(size: 9))
                    .foregroundStyle(jjtColor(0xB98568))
            }
            .frame(width: memberCellWidth)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var shareButton: some View {
        Button {
            shareGroup()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15))
                    .foregroundStyle(Noir.goldLight)
                Text("分享群聊")
                    .font(.system(size: 12))
                    .foregroundStyle(jjtColor(0xEAD7AA))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(Noir.crimsonDeep.opacity(0.2))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Noir.gold.opacity(0.4), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func shareGroup() {
        let text = "邀请你加入群聊「\(vm.displayName(peerId: peerId))」"
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let root = scene.windows.first?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        let vc = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        top.present(vc, animated: true)
    }

    // 群资料编辑（群主/管理员）
    private var groupProfileEditPanel: some View {
        VStack(spacing: 0) {
            Button {
                editingGroup.toggle()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 15))
                        .foregroundStyle(Noir.gold)
                        .frame(width: 17)
                    Text("编辑群资料")
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.ivory)
                    Spacer()
                    Text(editingGroup ? "收起" : "展开")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.3))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if editingGroup {
                groupProfileForm
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
            }
        }
        .chatInfoPanel()
    }

    private var groupProfileForm: some View {
        VStack(alignment: .leading, spacing: 0) {
            PhotosPicker(selection: $coverItem, matching: .images) {
                HStack(spacing: 10) {
                    ZStack {
                        if !vm.coverImage.isEmpty, let url = webImageURL(vm.coverImage) {
                            WebImage(url: url, contentMode: .fill) { Noir.noir2 }
                        } else if let url = webImageURL(vm.avatar) {
                            WebImage(url: url, contentMode: .fill) { Noir.noir2 }
                        } else {
                            Noir.noir2
                            Image(systemName: "person.2.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(Noir.gold.opacity(0.5))
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Text(vm.uploadingCover ? "上传中…" : "更换群封面")
                        .font(.system(size: 12))
                        .foregroundStyle(jjtColor(0xEAD7AA))
                    Spacer()
                }
                .padding(10)
                .background(Color.white.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer().frame(height: 10)
            TextField("", text: $vm.description, axis: .vertical)
                .lineLimit(3)
                .font(.system(size: 12))
                .foregroundStyle(Noir.ivory)
                .tint(Noir.goldLight)
                .padding(12)
                .background(Color.white.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if vm.description.isEmpty {
                        Text("群聊介绍")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.3))
                            .padding(12)
                            .allowsHitTesting(false)
                    }
                }
            Spacer().frame(height: 10)
            GroupTagEditor(
                tags: vm.tags,
                onAdd: { vm.addTag($0) },
                onRemove: { vm.removeTag($0) },
                onError: { vm.formError = $0 }
            )
            Spacer().frame(height: 10)
            JoinTypeSelector(value: vm.joinType, onChange: { vm.joinType = $0 })
            if let err = vm.formError, !err.isEmpty {
                Spacer().frame(height: 8)
                Text(err)
                    .font(.system(size: 10))
                    .foregroundStyle(Noir.crimsonHot)
            }
            Spacer().frame(height: 12)
            Button {
                vm.saveGroupProfile {
                    editingGroup = false
                }
            } label: {
                Text(vm.saving ? "保存中…" : "保存群资料")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Noir.crimsonDeep)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(vm.saving)
        }
    }

    // MARK: - 群管理入口

    private var groupManageRow: some View {
        Button { showGroupSettings = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15))
                    .foregroundStyle(Noir.gold)
                    .frame(width: 17)
                Text("群管理（成员/禁言/扩容/解散）")
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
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

    // MARK: - 退出 / 解散群聊

    private var groupExitButton: some View {
        Button {
            if vm.isOwner {
                showDissolveConfirm = true
            } else {
                showQuitConfirm = true
            }
        } label: {
            Text(vm.isOwner ? "解散群聊" : "退出群聊")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(jjtColor(0xFF8CA4))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(jjtColor(0x5C0A16, opacity: 0.35))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(jjtColor(0xA32642, opacity: 0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 开关控件

private struct ChatInfoSwitch: View {

    let isOn: Bool

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? Noir.crimsonDeep : jjtColor(0x27121B))
                .frame(width: 52, height: 32)
                .overlay(
                    Capsule().stroke(
                        isOn ? jjtColor(0xC9A45C, opacity: 0x99 / 255) : jjtColor(0x743047, opacity: 0x99 / 255),
                        lineWidth: 1
                    )
                )
            Circle()
                .fill(isOn ? jjtColor(0xE8CF9A) : jjtColor(0x8C6570))
                .frame(width: isOn ? 24 : 16, height: isOn ? 24 : 16)
                .padding(isOn ? 4 : 8)
        }
        .frame(width: 52, height: 32)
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
    @Published var error: String?

    // ===== 群聊专属 =====
    @Published var members: [GroupMember] = []
    @Published var memberCount: Int64?
    @Published var membersLoading = false
    @Published var membersError: String?
    @Published var groupId: Int64 = 0
    /// 我在群里的角色（来自 /group/get 的 myRole；老后端为空时仅在已加载成员里兜底）
    @Published var myRole: Int?
    @Published var isOwner = false
    @Published var coverImage = ""
    @Published var description = ""
    @Published var tags: [String] = []
    @Published var joinType = 0
    @Published var saving = false
    @Published var formError: String?
    @Published var uploadingCover = false

    private(set) var peerId = ""
    private(set) var isGroup = false
    private var convId = ""
    private var loadedKey = ""
    private var memberLoadToken = 0

    /// 我是否群主或管理员（可编辑资料）：优先 myRole；为空时兼容旧服务端在已加载成员里找自己
    var canManage: Bool {
        if let role = myRole { return role == 1 || role == 2 }
        let myId = TokenManager.shared.userId ?? 0
        let me = members.first { $0.userId == myId }
        return me?.role == 1 || me?.role == 2
    }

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
                error = "设置失败，请稍后重试"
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
                self.error = error.localizedDescription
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
                self.error = error.localizedDescription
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
        membersLoading = true
        membersError = nil
        do {
            let g = try await GroupAPI.get(imGroupId: peerId)
            if let status = g.status, status != 0 {
                error = "该群聊已删除"
                isLoading = false
                membersLoading = false
                return
            }
            // get 返回先回显群名/封面/人数/角色，不等待成员分页
            applyGroup(g)
            isLoading = false
            await loadFirstMembers(groupId: g.id)
        } catch {
            isLoading = false
            membersLoading = false
            self.error = error.localizedDescription
        }
    }

    private func applyGroup(_ g: GroupInfo) {
        if let n = g.name, !n.isEmpty { nickname = n }
        let cover = g.coverImage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        avatar = cover.isEmpty ? g.avatar : g.coverImage
        groupId = g.id
        if let c = g.memberCount { memberCount = c }
        // 无条件覆盖：响应 myRole 为 nil 时清空旧角色（被移出/撤权后不残留权限）
        myRole = g.myRole
        let myId = TokenManager.shared.userId ?? 0
        isOwner = (g.myRole == 1) || (g.ownerUserId == myId)
        coverImage = g.coverImage ?? ""
        description = g.description ?? ""
        tags = g.tags ?? []
        joinType = g.joinType ?? 0
    }

    /// 邀请群友/群管理返回后刷新人数/角色与成员首屏（保留正在编辑的群资料表单不被覆盖）
    func reloadMembers() {
        guard groupId > 0 || !peerId.isEmpty else { return }
        Task {
            if let g = try? await GroupAPI.get(imGroupId: peerId) {
                if let c = g.memberCount { memberCount = c }
                // 无条件覆盖：nil 即清空旧角色，canManage 随之走已加载成员兼容兜底
                myRole = g.myRole
                if g.id > 0 { groupId = g.id }
                let myId = TokenManager.shared.userId ?? 0
                isOwner = (g.myRole == 1) || (g.ownerUserId == myId)
            }
            let gid = groupId
            if gid > 0 { await loadFirstMembers(groupId: gid) }
        }
    }

    /// 群成员首屏：pageSize=12（前 11 人 + 1 条余量），头像框/段位/缩放直接用服务端返回字段，
    /// 不再调用 /member/user/list；失败写入 membersError 供成员卡重试。
    private func loadFirstMembers(groupId: Int64) async {
        memberLoadToken += 1
        let token = memberLoadToken
        membersLoading = true
        membersError = nil
        do {
            let page = try await GroupAPI.membersPage(
                groupId: groupId,
                pageNo: 1,
                pageSize: GroupMemberPaging.chatInfoPageSize
            )
            guard token == memberLoadToken else { return }
            members = (page.list ?? []).map(GroupMemberPaging.normalize)
            if let total = page.total { memberCount = total }
            membersLoading = false
        } catch {
            guard token == memberLoadToken else { return }
            membersLoading = false
            membersError = error.localizedDescription
        }
    }

    /// 成员卡加载失败后的重试入口
    func retryMembers() {
        if groupId > 0 {
            Task { await loadFirstMembers(groupId: groupId) }
        } else if !peerId.isEmpty {
            Task { await loadGroup() }
        }
    }

    // MARK: - 群资料编辑

    func setFormError(_ msg: String?) { formError = msg }

    func addTag(_ raw: String) {
        var tag = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if tag.hasPrefix("#") { tag.removeFirst() }
        tag = tag.replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "，", with: "")
        if tag.trimmingCharacters(in: .whitespaces).isEmpty { return }
        if tags.count >= GroupFormRules.tagMax || tags.contains(tag) { return }
        tags.append(tag)
        formError = nil
    }

    func removeTag(_ tag: String) {
        tags.removeAll { $0 == tag }
        formError = nil
    }

    func uploadCover(_ item: PhotosPickerItem?) {
        guard let item else { return }
        uploadingCover = true
        Task {
            defer { uploadingCover = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let ui = UIImage(data: data) else {
                    formError = "读取图片失败"
                    return
                }
                let uploadData: Data
                let ext: String
                let mime: String
                if let prepared = ImageCompression.prepareForUpload(ui, maxEdge: 1280) {
                    uploadData = prepared.data
                    ext = prepared.ext
                    mime = prepared.mime
                } else if let jpeg = ui.jpegData(compressionQuality: 0.85) {
                    uploadData = jpeg
                    ext = "jpg"
                    mime = "image/jpeg"
                } else {
                    formError = "读取图片失败"
                    return
                }
                let url = try await APIClient.shared.uploadFile(
                    data: uploadData,
                    filename: "group_cover_\(Int(Date().timeIntervalSince1970)).\(ext)",
                    mime: mime
                )
                coverImage = url
                formError = nil
            } catch {
                formError = error.localizedDescription
            }
        }
    }

    func saveGroupProfile(onSaved: @escaping () -> Void) {
        guard groupId > 0, !saving else { return }
        // 标签：允许清空，但非空时必须 2~8 个（与后端一致）
        if !GroupFormRules.tagsValid(tags, allowEmpty: true) {
            formError = "群标签需要 \(GroupFormRules.tagMin)~\(GroupFormRules.tagMax) 个，或全部清空"
            return
        }
        formError = nil
        saving = true
        let boundInviteOnly = joinType == 2
        Task {
            defer { saving = false }
            do {
                let updated = try await GroupAPI.update(
                    id: groupId,
                    coverImage: coverImage,
                    description: description,
                    tags: tags,
                    joinType: joinType
                )
                applyGroup(updated)
                // 已绑定组局的群（joinType=2）后端强制锁定仅邀请，响应可能回显请求值；
                // 以服务端锁定语义为准保持仅邀请，避免下次进入前误显示公开/审核
                if boundInviteOnly { joinType = 2 }
                onSaved()
            } catch {
                formError = error.localizedDescription
            }
        }
    }

    // MARK: - 退出 / 解散

    func quitGroup(onDone: @escaping () -> Void) {
        guard groupId > 0 else { return }
        Task {
            do {
                _ = try await GroupAPI.quit(groupId: groupId)
                onDone()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    func dissolveGroup(onDone: @escaping () -> Void) {
        guard groupId > 0 else { return }
        Task {
            do {
                _ = try await GroupAPI.dissolve(groupId: groupId)
                onDone()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
