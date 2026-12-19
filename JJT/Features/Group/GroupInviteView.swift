import SwiftUI

/// 邀请群友：选择互关好友 → 确定 → 调后台邀请 → 返回群聊信息页
/// （对齐安卓 GroupInviteScreen；供群聊信息页成员网格末位「＋」使用）
struct GroupInviteView: View {

    let groupId: Int64
    var onInvited: (() -> Void)? = nil

    @StateObject private var vm = GroupInviteViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                HStack {
                    Text(vm.groupName.isEmpty ? "选择要邀请的圈友" : "邀请加入「\(vm.groupName)」")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                    Spacer()
                    Text("已选 \(vm.selectedIds.count) 人")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.gold)
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 10)
                Rectangle().fill(jjtColor(0x7D1B30, opacity: 0.4)).frame(height: 1)

                Group {
                    if vm.loading {
                        VStack {
                            Spacer()
                            ProgressView().tint(Noir.gold).scaleEffect(0.9)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if vm.friends.isEmpty {
                        VStack {
                            Spacer()
                            Text("暂无可邀请的圈友")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.35))
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(vm.friends) { friend in
                                    FriendSelectRow(
                                        friend: friend,
                                        selected: vm.selectedIds.contains(friend.userId),
                                        onToggle: { vm.toggle(friend.userId) }
                                    )
                                    Rectangle()
                                        .fill(jjtColor(0x7D1B30, opacity: 0.3))
                                        .frame(height: 1)
                                        .padding(.leading, 72)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Button {
                    vm.submit(groupId: groupId) {
                        onInvited?()
                        dismiss()
                    }
                } label: {
                    Text(vm.submitting ? "邀请中…" : "确定邀请（\(vm.selectedIds.count)）")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(vm.selectedIds.isEmpty || vm.submitting
                                         ? Color.white.opacity(0.3)
                                         : jjtColor(0x2A1C06))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(
                            vm.selectedIds.isEmpty || vm.submitting
                                ? AnyShapeStyle(Color.white.opacity(0.08))
                                : AnyShapeStyle(LinearGradient(colors: [Noir.goldPale, Noir.gold],
                                                               startPoint: .leading, endPoint: .trailing))
                        )
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(vm.selectedIds.isEmpty || vm.submitting)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 20)
            }
        }
        .jjtPageGestures()
        .onAppear { vm.load(groupId: groupId) }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("确定") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                    .frame(width: 36, height: 36)
                    .background(jjtColor(0x2B111B))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(jjtColor(0x7D1B30, opacity: 0.7), lineWidth: 1))
            }
            .buttonStyle(.plain)
            Spacer()
            Text("邀请群友")
                .font(.system(size: 18, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.goldText)
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }
}

// MARK: - ViewModel（对齐安卓 GroupInviteViewModel）

@MainActor
final class GroupInviteViewModel: ObservableObject {

    @Published var groupName = ""
    @Published var friends: [FollowUser] = []
    @Published var selectedIds: Set<Int64> = []
    @Published var loading = true
    @Published var submitting = false
    @Published var error: String?

    private var loadedGroupId: Int64?

    func load(groupId: Int64) {
        guard loadedGroupId != groupId else { return }
        loadedGroupId = groupId
        loading = true
        error = nil
        Task {
            defer { loading = false }
            let group = try? await GroupAPI.get(id: groupId)
            let members = (try? await GroupAPI.members(groupId: groupId)) ?? []
            let memberIds = Set(members.map(\.userId))
            let all = (try? await FollowAPI.friends())?.list ?? []
            groupName = group?.name ?? ""
            friends = all.filter { !memberIds.contains($0.userId) }
        }
    }

    func toggle(_ userId: Int64) {
        if selectedIds.contains(userId) { selectedIds.remove(userId) }
        else { selectedIds.insert(userId) }
    }

    func submit(groupId: Int64, onDone: @escaping () -> Void) {
        let ids = Array(selectedIds)
        guard !ids.isEmpty, !submitting else { return }
        submitting = true
        error = nil
        Task {
            defer { submitting = false }
            do {
                _ = try await GroupAPI.invite(groupId: groupId, userIds: ids)
                onDone()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    func clearError() { error = nil }
}
