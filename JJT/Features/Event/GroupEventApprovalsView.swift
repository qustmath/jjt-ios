import SwiftUI

/// 金主局报名审批页 — 对齐安卓 `GroupEventApprovalsScreen.kt`（票 13）。
/// 拉取 `/v2/detail` 的 `pendingApprovals`：通过直接提交；拒绝弹出原因输入确认（≤120 字）；
/// 动作成功即时重拉列表，失败提示；初始加载失败展示错误与重试。
/// 注：Android 审批页只有「通过 / 拒绝」两个动作；没收保证金（爽约裁决）在详情页「设置爽约名单」，
/// 走同一后端 `/v2/forfeit`（票 12 已接入），本页不臆造额外动作。
struct GroupEventApprovalsView: View {

    let eventId: Int64
    var onBack: (() -> Void)? = nil

    @StateObject private var vm = GroupEventApprovalsViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var rejectReason = ""

    private var pendingItems: [JoinRecordItem] {
        vm.detail?.pendingApprovals ?? []
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Rectangle()
                    .fill(Noir.goldLine)
                    .frame(height: 1)
                content
            }

            if let target = vm.rejectTarget {
                rejectDialog(target)
            }
        }
        .task(id: eventId) { await vm.load(eventId) }
        .alert("提示", isPresented: Binding(
            get: { vm.alertMessage != nil },
            set: { if !$0 { vm.alertMessage = nil } }
        )) {
            Button("知道了") { vm.alertMessage = nil }
        } message: {
            Text(vm.alertMessage ?? "")
        }
        .jjtPageGestures()
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 0) {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                LucideIcon(name: "ic_lucide_chevron_left", size: 18, color: .white.opacity(0.7))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)

            Spacer().frame(width: 10)

            Text("审批报名")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.ivory)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    // MARK: - 列表 / 三态

    @ViewBuilder
    private var content: some View {
        if vm.isLoading && vm.detail == nil {
            Spacer(minLength: 0)
            ProgressView()
                .tint(Noir.crimson)
            Spacer(minLength: 0)
        } else if vm.detail == nil, let error = vm.loadError, !error.isEmpty {
            Spacer(minLength: 0)
            VStack(spacing: 12) {
                Text(error)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                Button {
                    Task { await vm.load(eventId) }
                } label: {
                    Text("重试")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 32)
            Spacer(minLength: 0)
        } else if pendingItems.isEmpty {
            Spacer(minLength: 0)
            Text("暂无待审批报名")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.4))
            Spacer(minLength: 0)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(pendingItems) { item in
                        pendingRow(item)
                    }
                }
                .padding(16)
            }
        }
    }

    private func pendingRow(_ item: JoinRecordItem) -> some View {
        HStack(spacing: 0) {
            AppAvatar(url: item.avatar, size: 40)
            Spacer().frame(width: 10)
            Text(item.nickname ?? "用户\(item.userId)")
                .font(.system(size: 13))
                .foregroundStyle(Noir.ivory)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Task { await vm.approve(targetUserId: item.userId) }
            } label: {
                Text("通过")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(vm.busy)
            .opacity(vm.busy ? 0.45 : 1)

            Button {
                rejectReason = ""
                vm.askReject(item)
            } label: {
                Text("拒绝")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Noir.crimsonHot)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(vm.busy)
            .opacity(vm.busy ? 0.45 : 1)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - 拒绝原因确认弹层

    private func rejectDialog(_ target: JoinRecordItem) -> some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture {
                    vm.askReject(nil)
                    rejectReason = ""
                }

            VStack(alignment: .leading, spacing: 0) {
                Text("拒绝报名")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Noir.ivory)

                TextField("", text: $rejectReason, axis: .vertical)
                    .lineLimit(1...3)
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                    .tint(Noir.goldLight)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 13)
                    .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Noir.gold.opacity(0.35), lineWidth: 1)
                    )
                    .overlay(alignment: .topLeading) {
                        if rejectReason.isEmpty {
                            Text("拒绝原因（可选）")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.3))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 13)
                                .allowsHitTesting(false)
                        }
                    }
                    .onChange(of: rejectReason) { _, newValue in
                        if newValue.count > 120 {
                            rejectReason = String(newValue.prefix(120))
                        }
                    }
                    .padding(.top, 16)

                HStack(spacing: 18) {
                    Spacer()
                    Button {
                        vm.askReject(nil)
                        rejectReason = ""
                    } label: {
                        Text("取消")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Noir.textDim)
                    }
                    .buttonStyle(.plain)

                    Button {
                        let trimmed = rejectReason.trimmingCharacters(in: .whitespacesAndNewlines)
                        Task {
                            await vm.reject(
                                targetUserId: target.userId,
                                reason: trimmed.isEmpty ? nil : trimmed
                            )
                        }
                    } label: {
                        Text("确认拒绝")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Noir.crimsonHot)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.busy)
                    .opacity(vm.busy ? 0.45 : 1)
                }
                .padding(.top, 22)
            }
            .padding(22)
            .frame(maxWidth: 340)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Noir.hairlineGold, lineWidth: 1)
            )
            .padding(.horizontal, 28)
        }
    }
}

// MARK: - ViewModel

@MainActor
final class GroupEventApprovalsViewModel: ObservableObject {

    @Published var detail: GroupEventDetailInfo?
    @Published var isLoading = true
    @Published var busy = false
    @Published var loadError: String?
    @Published var alertMessage: String?
    @Published var rejectTarget: JoinRecordItem?

    private var eventId: Int64 = 0

    func load(_ id: Int64) async {
        eventId = id
        isLoading = true
        loadError = nil
        await performLoad(showFailureAsAlert: false)
    }

    private func performLoad(showFailureAsAlert: Bool) async {
        do {
            detail = try await GroupEventAPI.v2Detail(id: eventId)
        } catch {
            let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            if showFailureAsAlert || detail != nil {
                alertMessage = message.isEmpty ? "操作失败，请稍后重试" : message
            } else {
                loadError = message.isEmpty ? "加载失败" : message
            }
        }
        isLoading = false
    }

    func askReject(_ target: JoinRecordItem?) {
        rejectTarget = target
    }

    func approve(targetUserId: Int64) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await GroupEventAPI.v2Approve(id: eventId, targetUserId: targetUserId)
            await performLoad(showFailureAsAlert: true)
        } catch {
            let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            alertMessage = message.isEmpty ? "操作失败，请稍后重试" : message
        }
    }

    func reject(targetUserId: Int64, reason: String?) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await GroupEventAPI.v2Reject(
                id: eventId,
                targetUserId: targetUserId,
                reason: reason
            )
            rejectTarget = nil
            await performLoad(showFailureAsAlert: true)
        } catch {
            let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            alertMessage = message.isEmpty ? "操作失败，请稍后重试" : message
        }
    }
}
