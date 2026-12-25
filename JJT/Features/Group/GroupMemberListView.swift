import SwiftUI

/// 完整群成员列表（群聊信息页成员卡「查看更多」进入；对齐安卓 GroupMemberListScreen）
/// 标题「群成员 (total)」；首屏 pageSize=30，滑到底/点「加载更多」按游标翻页，
/// 按成员记录 id 去重；行展示头像+头像框、昵称、群主/管理员标签、段位；点非自己成员进主页。
struct GroupMemberListView: View {

    let groupId: Int64
    var title: String = ""
    /// 从成员行进入主页返回时回调（由 ChatInfoView 关闭成员页/群信息页，直接回群聊）
    var onProfileBackToChat: (() -> Void)? = nil

    @StateObject private var vm = GroupMemberListViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var profileUserId: Int64?
    @State private var leaveAfterProfile = false

    private struct ProfileTarget: Identifiable { let id: Int64 }

    var body: some View {
        ZStack {
            jjtColor(0x0C080D).ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                content
            }
        }
        .jjtPageGestures()
        .onAppear { vm.load(groupId: groupId) }
        .fullScreenCover(item: Binding(
            get: { profileUserId.map { ProfileTarget(id: $0) } },
            set: { profileUserId = $0?.id }
        ), onDismiss: {
            if leaveAfterProfile {
                leaveAfterProfile = false
                if let onProfileBackToChat {
                    onProfileBackToChat()
                } else {
                    dismiss()
                }
            }
        }) { target in
            UserProfileView(userId: target.id)
        }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(jjtColor(0xD5B36A))
                    .frame(width: 34, height: 34)
                    .background(jjtColor(0x2B111B))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(jjtColor(0x7D1B30, opacity: 0.7), lineWidth: 1))
            }
            .buttonStyle(.plain)
            Text(vm.paging.loaded ? "群成员 (\(vm.paging.total))" : "群成员")
                .font(.system(size: 18, weight: .semibold, design: .serif))
                .foregroundStyle(jjtColor(0xF0DFBD))
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: - 列表内容

    @ViewBuilder
    private var content: some View {
        if !vm.paging.loaded, let err = vm.paging.error, !err.isEmpty {
            VStack(spacing: 8) {
                Text("成员加载失败")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(jjtColor(0xF0DFBD))
                Text(err)
                    .font(.system(size: 11))
                    .foregroundStyle(jjtColor(0xB98568))
                    .multilineTextAlignment(.center)
                Button {
                    vm.retry()
                } label: {
                    Text("点击重试")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Noir.crimsonDeep.opacity(0.35))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !vm.paging.loaded {
            ProgressView()
                .tint(Noir.gold)
                .scaleEffect(0.9)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if vm.paging.members.isEmpty {
            Text(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                 ? "暂无成员"
                 : "「\(title)」暂无成员")
                .font(.system(size: 13))
                .foregroundStyle(jjtColor(0xB98568))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(vm.paging.members) { member in
                        memberRow(member)
                        Rectangle()
                            .fill(jjtColor(0x7D1B30, opacity: 0.3))
                            .frame(height: 1)
                            .padding(.leading, 70)
                    }
                    listFooter
                }
            }
        }
    }

    private func memberRow(_ member: GroupMember) -> some View {
        let myId = TokenManager.shared.userId ?? 0
        let canOpenProfile = member.userId != myId && member.userId > 0
        let rawName = member.nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayName = rawName.isEmpty ? "用户\(member.userId)" : rawName
        let levelName = member.levelName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return HStack(spacing: 12) {
            AppAvatar(
                url: member.avatar,
                size: 42,
                frameURL: member.avatarFrame,
                frameScale: CGFloat(member.avatarFrameScale ?? 1.0)
            )
            .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(displayName)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Noir.ivory)
                        .lineLimit(1)
                    if let label = roleLabel(member.role) {
                        Text(label)
                            .font(.system(size: 10))
                            .foregroundStyle(member.role == 1
                                             ? Color(red: 0xFF/255, green: 0x8A/255, blue: 0x65/255)
                                             : Noir.goldLight)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(member.role == 1
                                        ? Color(red: 0x3D/255, green: 0x2E/255, blue: 0x1A/255)
                                        : Noir.crimsonDeep.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    Spacer(minLength: 0)
                }
                if !levelName.isEmpty {
                    Text("\(levelName) · Lv.\(member.levelNum ?? 1)")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.tierColor(member.levelColor))
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            if canOpenProfile {
                leaveAfterProfile = true
                profileUserId = member.userId
            }
        }
    }

    private func roleLabel(_ role: Int?) -> String? {
        switch role {
        case 1: return "群主"
        case 2: return "管理员"
        default: return nil
        }
    }

    // MARK: - 分页页脚

    @ViewBuilder
    private var listFooter: some View {
        Group {
            if vm.paging.loading {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(Noir.gold)
                        .scaleEffect(0.8)
                    Text("加载中…")
                        .font(.system(size: 11))
                        .foregroundStyle(jjtColor(0xB98568))
                }
            } else if vm.paging.error != nil {
                Button {
                    vm.retry()
                } label: {
                    Text("加载失败，点击重试")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(Noir.crimsonDeep.opacity(0.35))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            } else if vm.paging.hasMore {
                Button {
                    vm.loadMore()
                } label: {
                    Text("加载更多")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(Noir.crimsonDeep.opacity(0.3))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .onAppear { vm.loadMore() }
            } else {
                Text("没有更多了")
                    .font(.system(size: 11))
                    .foregroundStyle(Noir.textDim)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }
}

// MARK: - ViewModel（对齐安卓 GroupMemberListViewModel）

@MainActor
final class GroupMemberListViewModel: ObservableObject {

    @Published var paging = GroupMemberPagingState()
    private var groupId: Int64 = 0
    /// 请求代次：reset 请求递增，在途旧响应/错误因代次不匹配被丢弃
    private var loadToken = 0

    func load(groupId: Int64) {
        guard groupId > 0 else { return }
        // 同一 group 已加载完成或首屏仍在途时不重复发起（避免 onAppear 重建触发并发首屏）
        if self.groupId == groupId && (paging.loaded || paging.loading) { return }
        self.groupId = groupId
        paging = GroupMemberPagingState()
        loadPage(reset: true)
    }

    /// 加载失败后的重试：首屏没成功重拉第 1 页，已加载则用当前游标重试下一页
    func retry() {
        let s = paging
        if s.loading { return }
        if !s.loaded {
            loadPage(reset: true)
        } else if s.error != nil && s.hasMore && s.lastId != nil {
            loadPage(reset: false)
        } else {
            loadPage(reset: true)
        }
    }

    func loadMore() {
        let s = paging
        guard !s.loading, s.hasMore, s.error == nil, s.lastId != nil else { return }
        loadPage(reset: false)
    }

    private func loadPage(reset: Bool) {
        guard groupId > 0 else { return }
        let cur = paging
        if !reset && (cur.loading || cur.lastId == nil || !cur.hasMore) { return }
        let lastId = reset ? nil : cur.lastId
        if reset { loadToken += 1 }
        let token = loadToken
        let targetGroupId = groupId
        paging = GroupMemberPaging.beginLoad(cur)
        Task {
            do {
                // 首屏/刷新不带 lastId（offset 第 1 页）；翻页用上一成功页原始列表最后一项 id 作游标，
                // pageNo 传 1（游标模式服务端忽略），不再靠 pageNo+1 翻页
                let page = try await GroupAPI.membersPage(
                    groupId: targetGroupId,
                    pageNo: 1,
                    pageSize: GroupMemberPaging.pageSize,
                    lastId: lastId
                )
                guard token == self.loadToken, targetGroupId == self.groupId else { return }
                paging = GroupMemberPaging.applyPage(
                    paging,
                    page: page,
                    reset: reset,
                    pageSize: GroupMemberPaging.pageSize
                )
            } catch {
                guard token == self.loadToken, targetGroupId == self.groupId else { return }
                paging = GroupMemberPaging.fail(paging, error: error.localizedDescription)
            }
        }
    }
}
