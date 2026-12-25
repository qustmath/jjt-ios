import SwiftUI

/// 群设置（对齐安卓 GroupSettingsScreen，Noir 风重制）
/// 群公告（群主可编辑）/ 群信息 / 邀请好友 / 进群申请审批 / 全员禁言 / 加群审核 /
/// 解散·退群 / 成员列表（踢出/禁言/设撤管理员/转让群主/查看主页）
struct GroupSettingsView: View {

    let imGroupId: String
    var onBack: (() -> Void)? = nil
    /// 解散/退群成功后的去向（由上层如群聊信息页衔接关闭聊天）；nil 时默认关闭本页
    var onExited: (() -> Void)? = nil

    @StateObject private var vm = GroupSettingsViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var showInvite = false
    @State private var showDissolveConfirm = false
    @State private var showQuitConfirm = false
    @State private var profileUserId: Int64?
    /// 成员列表底部哨兵上报值（全局 minY + loading 结束后递增的复核 token）
    @State private var memberFooter = GroupSettingsMemberFooterValue()
    /// 每次成员分页 loading 结束递增：哨兵重建后即使位置与上一页相同也会触发一次复核
    @State private var memberFooterToken = 0

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                if vm.isLoading, vm.group == nil {
                    Spacer()
                    ProgressView().tint(Noir.gold)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            noticeSection
                            infoSection
                            actionSection
                            memberSection
                        }
                        .padding(.bottom, 40)
                    }
                    .onPreferenceChange(GroupSettingsMemberFooterKey.self) { value in
                        memberFooter = value
                    }
                    .onChange(of: memberFooter) { _, footer in
                        // 滚到底部（哨兵进入屏幕）自动加载下一页；失败后由底部「点击重试」手动触发，避免反复请求
                        autoLoadMoreMembersIfNeeded(footerMinY: footer.minY)
                    }
                }
            }
        }
        .jjtPageGestures()
        .onAppear { vm.load(imGroupId: imGroupId) }
        .onChange(of: vm.memberPaging.loading) { _, loading in
            if loading {
                // 加载中哨兵被卸载（页脚切到加载中分支）：重置位置，避免残留上一页 minY
                memberFooter = GroupSettingsMemberFooterValue()
            } else {
                // 加载结束递增 token：哨兵重建后即便 minY 与上一页相同，上报值也会变化并触发复核
                memberFooterToken += 1
            }
        }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.error = nil } }
        )) {
            Button("知道了") { vm.error = nil }
        } message: {
            Text(vm.error ?? "")
        }
        .alert(vm.successMsg ?? "", isPresented: Binding(
            get: { vm.successMsg != nil },
            set: { if !$0 { vm.successMsg = nil } }
        )) {
            Button("确定") { vm.successMsg = nil }
        }
        .confirmationDialog("确认解散群？", isPresented: $showDissolveConfirm, titleVisibility: .visible) {
            Button("确认解散", role: .destructive) {
                vm.dissolve {
                    if let onExited { onExited() } else { closeAll() }
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此操作不可撤销")
        }
        .confirmationDialog("确认退出群聊？", isPresented: $showQuitConfirm, titleVisibility: .visible) {
            Button("确认退出", role: .destructive) {
                vm.quit {
                    if let onExited { onExited() } else { closeAll() }
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("退出后将不再收到此群消息")
        }
        .sheet(isPresented: $showInvite) {
            inviteSheet
                .presentationDetents([.medium, .large])
                .presentationBackground(Noir.noir)
        }
        .fullScreenCover(item: Binding(
            get: { profileUserId.map { ProfileTarget(id: $0) } },
            set: { profileUserId = $0?.id }
        )) { target in
            UserProfileView(userId: target.id)
        }
    }

    private struct ProfileTarget: Identifiable { let id: Int64 }

    private func closeAll() {
        if let onBack { onBack() } else { dismiss() }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack {
            Button { closeAll() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
            }
            Spacer()
            Text(vm.group?.name ?? "群设置")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .tracking(2)
                .foregroundStyle(Noir.goldText)
                .lineLimit(1)
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold, design: .serif))
            .tracking(2)
            .foregroundStyle(Noir.goldText)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)
    }

    // MARK: - 群公告

    @ViewBuilder
    private var noticeSection: some View {
        sectionTitle("群公告")
        if vm.isOwner {
            VStack(spacing: 10) {
                TextEditor(text: $vm.notice)
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 90)
                    .padding(10)
                    .background(Noir.noir2)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Noir.hairlineGold, lineWidth: 1))
                Button { vm.saveNotice() } label: {
                    Text("保存公告")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 0x2A/255, green: 0x1C/255, blue: 0x06/255))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 7)
                        .background(LinearGradient(colors: [Noir.goldPale, Noir.gold], startPoint: .leading, endPoint: .trailing))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 20)
        } else {
            Text(vm.notice.isEmpty ? "暂无群公告" : vm.notice)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.55))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
        }
    }

    // MARK: - 群信息

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("群信息")
            VStack(spacing: 0) {
                infoRow("群名称", vm.group?.name ?? "")
                infoRow("群号码", String(vm.group?.id ?? 0))
                infoRow("成员上限", String(vm.group?.maxMemberCount ?? 200), divider: false)
            }
            .padding(.horizontal, 20)
            .background(LinearGradient(colors: [Color.white.opacity(0.045), Color.white.opacity(0.02)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Noir.gold.opacity(0.18), lineWidth: 1))
            .padding(.horizontal, 20)
        }
    }

    private func infoRow(_ label: String, _ value: String, divider: Bool = true) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(label)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.4))
                Spacer()
                Text(value)
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                    .lineLimit(1)
            }
            .padding(.vertical, 12)
            if divider {
                Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
            }
        }
    }

    // MARK: - 操作区

    @ViewBuilder
    private var actionSection: some View {
        sectionTitle("管理")
        VStack(spacing: 0) {
            // 邀请好友（所有成员可见）
            actionRow("邀请好友", "person.badge.plus") {
                vm.loadInviteFriends()
                showInvite = true
            }
            // 进群申请（群主/管理员）
            if vm.myRole == 1 || vm.myRole == 2 {
                actionRow("进群申请", "person.text.rectangle", badge: vm.pendingRequestCount) {
                    Task { await vm.tapRequests() }
                }
            }
            if vm.myRole == 1 || vm.myRole == 2, vm.showRequests, !vm.requests.isEmpty {
                requestsList
            }
            if vm.isOwner {
                actionRow(vm.group?.mutedAll == true ? "取消全员禁言" : "全员禁言", "speaker.slash") {
                    vm.toggleMuteAll()
                }
                // 已绑定组局的群（joinType=2 仅邀请）加入方式由组局管理，服务端已拒绝切换，UI 不再展示
                if vm.group?.joinType != 2 {
                    actionRow(vm.group?.joinApproval == true ? "关闭加群审核" : "开启加群审核", "checkmark.shield") {
                        vm.toggleJoinApproval()
                    }
                } else {
                    Text("该群已绑定组局，加入方式由组局管理")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.textDim)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                actionRow("解散群", "trash", tint: Noir.crimsonHot, divider: false) {
                    showDissolveConfirm = true
                }
            } else {
                actionRow("退出群聊", "rectangle.portrait.and.arrow.right", tint: Noir.crimsonHot, divider: false) {
                    showQuitConfirm = true
                }
            }
        }
        .padding(.horizontal, 20)
        .background(LinearGradient(colors: [Color.white.opacity(0.045), Color.white.opacity(0.02)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Noir.gold.opacity(0.18), lineWidth: 1))
        .padding(.horizontal, 20)
    }

    private func actionRow(_ title: String, _ icon: String, tint: Color? = nil,
                           badge: Int = 0, divider: Bool = true, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 14) {
                    Image(systemName: icon)
                        .font(.system(size: 16))
                        .foregroundStyle(tint ?? Noir.gold.opacity(0.7))
                        .frame(width: 20)
                    Text(title)
                        .font(.system(size: 13.5))
                        .foregroundStyle(tint ?? Color.white.opacity(0.85))
                    if badge > 0 {
                        CountBadge(count: badge)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.25))
                }
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if divider {
                Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
            }
        }
    }

    /// 待处理申请列表（内嵌展开；handleStatus 缺省按待处理 0 计）
    private var requestsList: some View {
        VStack(spacing: 0) {
            ForEach(vm.requests.filter { ($0.handleStatus ?? 0) == 0 }) { req in
                HStack(spacing: 10) {
                    AppAvatar(url: req.avatar, size: 30)
                        .frame(width: 30, height: 30)
                    Text(req.nickname ?? "用户\(req.userId)")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                    Spacer()
                    Button("同意") { vm.agree(req.id) }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(red: 0x66/255, green: 0xBB/255, blue: 0x6A/255))
                    Button("拒绝") { vm.refuse(req.id) }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Noir.crimsonHot)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(Color.white.opacity(0.03))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.vertical, 3)
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    // MARK: - 成员列表

    /// 哨兵仍在屏幕内且当前允许续页时继续自动加载下一页：
    /// 加载中/失败态/无更多/无游标不触发（失败后保留底部「点击重试」手动重试，避免反复请求）
    private func autoLoadMoreMembersIfNeeded(footerMinY y: CGFloat) {
        guard y <= JJTMetrics.screenHeight else { return }
        let paging = vm.memberPaging
        guard paging.hasMore, !paging.loading, paging.error == nil, paging.lastId != nil else { return }
        vm.loadMoreMembers()
    }

    private var memberSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("群成员（\(vm.memberTotal)）")
            VStack(spacing: 0) {
                if vm.members.isEmpty && vm.memberPaging.loading && vm.memberPaging.error == nil {
                    HStack(spacing: 8) {
                        ProgressView()
                            .tint(Noir.gold)
                            .scaleEffect(0.8)
                        Text("成员加载中…")
                            .font(.system(size: 11))
                            .foregroundStyle(Noir.textDim)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                } else if vm.members.isEmpty, let err = vm.memberPaging.error, !err.isEmpty {
                    VStack(spacing: 6) {
                        Text("成员加载失败：\(err)")
                            .font(.system(size: 11))
                            .foregroundStyle(Noir.textDim)
                            .multilineTextAlignment(.center)
                        Button { vm.retryLoadMembers() } label: {
                            Text("重试")
                                .font(.system(size: 12))
                                .foregroundStyle(Noir.goldLight)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                } else {
                    ForEach(vm.members) { member in
                        memberRow(member)
                    }
                    memberPagingFooter
                }
            }
            .padding(.horizontal, 20)
            .background(LinearGradient(colors: [Color.white.opacity(0.045), Color.white.opacity(0.02)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Noir.gold.opacity(0.18), lineWidth: 1))
            .padding(.horizontal, 20)
        }
    }

    /// 分页页脚：加载中 / 失败重试 / 加载更多 / 没有更多了
    @ViewBuilder
    private var memberPagingFooter: some View {
        VStack(spacing: 0) {
            if vm.memberPaging.loading {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(Noir.gold)
                        .scaleEffect(0.8)
                    Text("加载中…")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.textDim)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            } else if vm.memberPaging.error != nil {
                Button { vm.retryLoadMembers() } label: {
                    Text("加载失败，点击重试")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            } else if vm.memberPaging.hasMore {
                Button { vm.loadMoreMembers() } label: {
                    Text("加载更多")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                // 底部哨兵：滚到真实底部才自动续页（成员区是非懒加载 VStack，不能用 onAppear）
                // 上报值带 loading 结束后的复核 token，哨兵重建后即使位置与上一页相同也会触发复核
                GeometryReader { geo in
                    Color.clear.preference(
                        key: GroupSettingsMemberFooterKey.self,
                        value: GroupSettingsMemberFooterValue(
                            minY: geo.frame(in: .global).minY,
                            token: memberFooterToken
                        )
                    )
                }
                .frame(height: 1)
            } else if vm.members.isEmpty {
                Text("暂无成员")
                    .font(.system(size: 11))
                    .foregroundStyle(Noir.textDim)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            } else {
                Text("没有更多了")
                    .font(.system(size: 11))
                    .foregroundStyle(Noir.textDim)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
        }
    }

    private func memberRow(_ member: GroupMember) -> some View {
        let isMuted = (member.muteEndTime ?? 0) > Int64(Date().timeIntervalSince1970)
        return HStack(spacing: 10) {
            AppAvatar(url: member.avatar, size: 36)
                .frame(width: 36, height: 36)
            Text(member.nickname ?? "用户\(member.userId)")
                .font(.system(size: 13.5))
                .foregroundStyle(Noir.ivory)
                .lineLimit(1)
            Spacer()
            if member.role == 1 {
                roleBadge("群主", fg: Color(red: 0xFF/255, green: 0x8A/255, blue: 0x65/255), bg: Color(red: 0x3D/255, green: 0x2E/255, blue: 0x1A/255))
            } else if member.role == 2 {
                roleBadge("管理员", fg: Noir.goldLight, bg: Noir.goldDeep.opacity(0.3))
            }
            if isMuted {
                roleBadge("禁言", fg: Noir.crimsonHot, bg: Color(red: 0x3D/255, green: 0x1A/255, blue: 0x1A/255))
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .contextMenu { memberMenu(member, isMuted: isMuted) }
    }

    @ViewBuilder
    private func memberMenu(_ member: GroupMember, isMuted: Bool) -> some View {
        let myId = TokenManager.shared.userId ?? 0
        if member.userId != myId {
            Button { profileUserId = member.userId } label: {
                Label("查看主页", systemImage: "person")
            }
        }
        // 管理权限：群主可管所有人；管理员可管普通成员
        let canManage = vm.isOwner || (vm.myRole == 2 && member.role != 1 && member.role != 2)
        if canManage, member.userId != myId {
            Button(role: .destructive) { vm.kick(member.userId) } label: {
                Label("踢出", systemImage: "xmark.circle")
            }
            if isMuted {
                Button { vm.unmute(member.userId) } label: {
                    Label("取消禁言", systemImage: "speaker")
                }
            } else {
                Button { vm.mute(member.userId) } label: {
                    Label("禁言", systemImage: "speaker.slash")
                }
            }
        }
        if vm.isOwner, member.userId != myId {
            if member.role == 2 {
                Button { vm.removeAdmin(member.userId) } label: {
                    Label("撤销管理员", systemImage: "shield.slash")
                }
            } else if member.role != 1 {
                Button { vm.setAdmin(member.userId) } label: {
                    Label("设为管理员", systemImage: "shield")
                }
            }
            Button { vm.transferOwner(member.userId) } label: {
                Label("转让群主", systemImage: "crown")
            }
        }
    }

    private func roleBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    // MARK: - 邀请好友弹层

    private var inviteSheet: some View {
        VStack(spacing: 0) {
            Text("邀请好友加入")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.goldText)
                .padding(.top, 20)
                .padding(.bottom, 12)
            if vm.inviteLoading {
                Spacer()
                ProgressView().tint(Noir.gold)
                Spacer()
            } else if vm.inviteFriends.isEmpty {
                Spacer()
                if let err = vm.inviteError, !err.isEmpty {
                    VStack(spacing: 8) {
                        Text(err)
                            .font(.system(size: 12))
                            .foregroundStyle(Noir.crimsonHot)
                            .multilineTextAlignment(.center)
                        Button { vm.loadInviteFriends() } label: {
                            Text("点击重试")
                                .font(.system(size: 12))
                                .foregroundStyle(Noir.goldLight)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(Noir.crimsonDeep.opacity(0.35))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)
                } else {
                    Text("没有可邀请的好友")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.35))
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(vm.inviteFriends) { friend in
                            inviteRow(friend)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            Button {
                vm.submitInvite()
                showInvite = false
            } label: {
                Text("邀请（已选 \(vm.selectedInviteIds.count) 人）")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(
                        vm.selectedInviteIds.isEmpty
                            ? AnyShapeStyle(Color.white.opacity(0.08))
                            : AnyShapeStyle(LinearGradient(colors: [Color(red: 0xD9/255, green: 0x04/255, blue: 0x29/255), Noir.crimsonDeep, Noir.wine],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(vm.selectedInviteIds.isEmpty)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
    }

    private func inviteRow(_ friend: FollowUser) -> some View {
        let selected = vm.selectedInviteIds.contains(friend.userId)
        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(selected
                          ? AnyShapeStyle(LinearGradient(colors: [Noir.goldPale, Noir.gold], startPoint: .topLeading, endPoint: .bottomTrailing))
                          : AnyShapeStyle(Color.clear))
                    .frame(width: 20, height: 20)
                    .overlay(Circle().stroke(selected ? .clear : Noir.hairlineGold, lineWidth: 1))
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(red: 0x2A/255, green: 0x1C/255, blue: 0x06/255))
                }
            }
            AppAvatar(url: friend.avatar, size: 34)
                .frame(width: 34, height: 34)
            Text(friend.nickname ?? "用户\(friend.userId)")
                .font(.system(size: 13.5))
                .foregroundStyle(Noir.ivory)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(selected ? Noir.noir3 : Noir.noir2)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .stroke(selected ? Noir.gold.opacity(0.45) : Noir.hairlineGold, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { vm.toggleInvite(friend.userId) }
    }
}

// MARK: - ViewModel（对齐安卓 GroupSettingsViewModel）

@MainActor
final class GroupSettingsViewModel: ObservableObject {

    @Published var group: GroupInfo?
    @Published var memberPaging = GroupMemberPagingState()
    /// 成员总数（来自分页接口 total / 群详情 memberCount）
    @Published var memberTotal: Int64 = 0
    /// 当前登录用户在该群的角色（/group/list 的 myRole；旧后端为空时回退 /group/get）；不再从已加载成员里 find
    @Published var myRole: Int?
    @Published var notice = ""
    @Published var isOwner = false
    @Published var isLoading = false
    @Published var requests: [GroupRequest] = []
    @Published var showRequests = false
    @Published var inviteFriends: [FollowUser] = []
    /// 邀请好友候选加载失败提示（失败时 inviteFriends 保持为空，不展示未过滤候选）
    @Published var inviteError: String?
    @Published var inviteLoading = false
    @Published var selectedInviteIds: Set<Int64> = []
    @Published var error: String?
    @Published var successMsg: String?

    private var memberLoadToken = 0
    private var memberResetFailed = false

    var members: [GroupMember] { memberPaging.members }

    var pendingRequestCount: Int {
        requests.filter { ($0.handleStatus ?? 0) == 0 }.count
    }

    func load(imGroupId: String) {
        isLoading = true
        Task {
            do {
                // 对齐安卓：list() 里按 imGroupId 找（get 接口只有内部 id 查法才返回全字段）
                let list = try await GroupAPI.list()
                guard let g = list.first(where: { $0.imGroupId == imGroupId }) else {
                    isLoading = false
                    error = "群不存在"
                    return
                }
                // /list 已回填 myRole/memberCount；仅 myRole 为空（兼容旧后端）时才尝试 /get 补 myRole/memberCount，
                // 兜底结果仍为空则保持 nil（不残留旧角色，普通成员处理）
                var role = g.myRole
                var count = g.memberCount
                if role == nil, let fallback = try? await GroupAPI.get(id: g.id) {
                    role = fallback.myRole
                    if count == nil { count = fallback.memberCount }
                }
                apply(g)
                if let role { myRole = role }
                if let count { memberTotal = count }
                isLoading = false
                await loadMembers(g.id)
                if myRole == 1 || myRole == 2 { await loadRequestsAsync(g.id) }
            } catch {
                isLoading = false
                self.error = error.localizedDescription
            }
        }
    }

    private func apply(_ g: GroupInfo) {
        group = g
        notice = g.notice ?? ""
        isOwner = g.ownerUserId == (TokenManager.shared.userId ?? 0)
        // 无条件覆盖：响应 myRole 为 nil 时清空旧角色（被移出/撤权后不残留管理员/群主权限）
        myRole = g.myRole
        if let count = g.memberCount { memberTotal = count }
    }

    private func reload() async {
        guard let g = group else { return }
        if let imGroupId = g.imGroupId,
           let list = try? await GroupAPI.list(),
           let fresh = list.first(where: { $0.imGroupId == imGroupId }) {
            apply(fresh)
            // /list 未回填 myRole（旧后端或已失去活跃角色）时用 /get 兜底；失败保持 nil（按普通成员处理）
            if fresh.myRole == nil, let fallback = try? await GroupAPI.get(id: fresh.id) {
                myRole = fallback.myRole
                if fresh.memberCount == nil, let count = fallback.memberCount {
                    memberTotal = count
                }
            }
        }
        await loadMembers(g.id)
    }

    /// 群成员首屏：只拉第 1 页（pageSize=30），不再全量拉取所有成员
    private func loadMembers(_ groupId: Int64) async {
        await loadMemberPage(groupId: groupId, reset: true)
    }

    func loadMoreMembers() {
        guard let g = group else { return }
        let s = memberPaging
        if s.loading || !s.hasMore || s.error != nil || s.lastId == nil { return }
        Task { await loadMemberPage(groupId: g.id, reset: false) }
    }

    func retryLoadMembers() {
        guard let g = group, !memberPaging.loading else { return }
        if !memberPaging.loaded || memberResetFailed {
            Task { await loadMemberPage(groupId: g.id, reset: true) }
        } else {
            Task { await loadMemberPage(groupId: g.id, reset: false) }
        }
    }

    /// 分页加载群成员（pageSize=30，游标 lastId）：reset=true 拉第 1 页（不带 lastId）并替换列表，
    /// false 用当前 lastId 追加下一页；hasMore 由本页原始条数 >= pageSize 判定；
    /// 失败保留已加载列表/游标，仅记录错误，可重试。
    private func loadMemberPage(groupId: Int64, reset: Bool) async {
        let cur = memberPaging
        if !reset && (cur.loading || cur.lastId == nil || !cur.hasMore) { return }
        let lastId = reset ? nil : cur.lastId
        if reset {
            memberLoadToken += 1
            memberResetFailed = false
        }
        let token = memberLoadToken
        memberPaging = GroupMemberPaging.beginLoad(cur)
        do {
            // 第 1 页不带 lastId（offset 首屏）；游标页 pageNo 传 1（服务端游标模式忽略 pageNo）
            let page = try await GroupAPI.membersPage(
                groupId: groupId,
                pageNo: 1,
                pageSize: GroupMemberPaging.pageSize,
                lastId: lastId
            )
            guard token == memberLoadToken else { return }
            memberPaging = GroupMemberPaging.applyPage(
                memberPaging,
                page: page,
                reset: reset,
                pageSize: GroupMemberPaging.pageSize
            )
            memberTotal = memberPaging.total
            memberResetFailed = false
        } catch {
            guard token == memberLoadToken else { return }
            if reset { memberResetFailed = true }
            memberPaging = GroupMemberPaging.fail(memberPaging, error: error.localizedDescription)
        }
    }

    func saveNotice() {
        guard let g = group else { return }
        Task {
            do {
                _ = try await GroupAPI.update(id: g.id, notice: notice)
                successMsg = "公告已保存"
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    // MARK: - 成员操作

    func kick(_ userId: Int64) { run("踢出") { try await GroupAPI.kick(groupId: $0, userIds: [userId]) } }
    func mute(_ userId: Int64) { run("禁言") { try await GroupAPI.muteMember(groupId: $0, userId: userId) } }
    func unmute(_ userId: Int64) { run("取消禁言") { try await GroupAPI.unmuteMember(groupId: $0, userId: userId) } }
    func setAdmin(_ userId: Int64) { run("设管理员") { try await GroupAPI.addAdmin(groupId: $0, userIds: [userId]) } }
    func removeAdmin(_ userId: Int64) { run("撤管理员") { try await GroupAPI.removeAdmin(groupId: $0, userIds: [userId]) } }
    func transferOwner(_ userId: Int64) { run("转让群主") { try await GroupAPI.transferOwner(groupId: $0, newOwnerUserId: userId) } }

    func toggleMuteAll() {
        let newVal = group?.mutedAll != true
        run(newVal ? "全员禁言" : "取消全员禁言") { try await GroupAPI.muteAll(groupId: $0, mutedAll: newVal) }
    }

    func toggleJoinApproval() {
        let newVal = group?.joinApproval != true
        run(newVal ? "已开启加群审核" : "已关闭加群审核") { try await GroupAPI.setJoinApproval(groupId: $0, enable: newVal) }
    }

    // MARK: - 审批

    func loadRequests() {
        guard let g = group else { return }
        Task { await loadRequestsAsync(g.id) }
    }

    /// 点击「进群申请」：拉完后有则展开、无则提示（修点击无反应——空列表时界面毫无变化）
    func tapRequests() async {
        guard let g = group else { return }
        await loadRequestsAsync(g.id)
        if pendingRequestCount == 0 {
            showRequests = false
            jjtShowToast("暂无待处理申请")
        } else {
            showRequests = true
        }
    }

    private func loadRequestsAsync(_ groupId: Int64) async {
        requests = (try? await GroupAPI.requests(groupId: groupId)) ?? []
    }

    func agree(_ requestId: Int64) {
        Task {
            do {
                _ = try await GroupAPI.agreeRequest(requestId: requestId)
                guard let g = group else { return }
                await reload()
                await loadRequestsAsync(g.id)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    func refuse(_ requestId: Int64) {
        Task {
            do {
                _ = try await GroupAPI.refuseRequest(requestId: requestId)
                guard let g = group else { return }
                await loadRequestsAsync(g.id)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    // MARK: - 邀请

    func loadInviteFriends() {
        guard let g = group else {
            inviteFriends = []
            inviteError = "群信息未加载，请稍后重试"
            return
        }
        // 先清空旧候选与旧错误，避免成员过滤失败时残留未过滤/过期候选
        inviteFriends = []
        inviteError = nil
        selectedInviteIds = []
        inviteLoading = true
        Task {
            // 候选过滤必须用全量活跃成员（旧 /members 全量接口），不能用分页已加载的 members：
            // 大群只加载了前几页时，未加载页里的已入群成员会被误当作可邀请好友
            let fullMembers: [GroupMember]
            do {
                fullMembers = try await GroupAPI.members(groupId: g.id)
            } catch {
                inviteFriends = []
                inviteError = "群成员加载失败，请重试"
                inviteLoading = false
                return
            }
            let existingIds = Set(fullMembers.map(\.userId))
            do {
                let page = try await FollowAPI.friends()
                let all = page.list ?? []
                inviteFriends = all.filter { !existingIds.contains($0.userId) }
                inviteError = nil
                inviteLoading = false
            } catch {
                inviteFriends = []
                inviteError = "好友列表加载失败，请重试"
                inviteLoading = false
            }
        }
    }

    func toggleInvite(_ userId: Int64) {
        if selectedInviteIds.contains(userId) { selectedInviteIds.remove(userId) }
        else { selectedInviteIds.insert(userId) }
    }

    func submitInvite() {
        let ids = Array(selectedInviteIds)
        guard !ids.isEmpty else { return }
        run("邀请") { try await GroupAPI.invite(groupId: $0, userIds: ids) }
        selectedInviteIds = []
    }

    // MARK: - 解散 / 退群

    func dissolve(onDone: @escaping () -> Void) {
        guard let g = group else { return }
        Task {
            do {
                _ = try await GroupAPI.dissolve(groupId: g.id)
                onDone()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    func quit(onDone: @escaping () -> Void) {
        guard let g = group else { return }
        Task {
            do {
                _ = try await GroupAPI.quit(groupId: g.id)
                onDone()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    // MARK: - 通用操作

    private func run(_ name: String, _ work: @escaping (Int64) async throws -> Bool) {
        guard let g = group else { return }
        Task {
            do {
                _ = try await work(g.id)
                successMsg = "\(name)成功"
                await reload()
                if myRole == 1 || myRole == 2 { await loadRequestsAsync(g.id) }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

// MARK: - 成员列表底部哨兵

/// 群管理页成员列表底部哨兵上报值：
/// - `minY`：哨兵全局 y（`.greatestFiniteMagnitude` 表示无哨兵/不在屏幕内）
/// - `token`：每次成员分页 loading 结束递增，保证哨兵重建后即便位置不变也能触发一次复核
private struct GroupSettingsMemberFooterValue: Equatable {
    var minY: CGFloat = .greatestFiniteMagnitude
    var token: Int = 0
}

/// 群管理页成员列表底部哨兵：仅当滚动到底部（哨兵进入屏幕）才自动加载下一页
private struct GroupSettingsMemberFooterKey: PreferenceKey {
    static var defaultValue = GroupSettingsMemberFooterValue()
    static func reduce(value: inout GroupSettingsMemberFooterValue, nextValue: () -> GroupSettingsMemberFooterValue) {
        let next = nextValue()
        if next.minY < value.minY { value = next }
    }
}
