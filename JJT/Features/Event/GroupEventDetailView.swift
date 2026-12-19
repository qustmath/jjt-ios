import SwiftUI
import UIKit

/// 组局详情 — 对齐安卓 `GroupEventV2DetailScreen.kt` 当前 V2 实现（v239 / 12-13 / 12-15 修复口径）。
/// 结构：顶栏 → 300pt 通栏 Hero（封面 / 金主局金印 / 状态与模式徽标 / 标题）→ 信息网格 → 发起人
///   → 邀请小卡 → 订单进度 → 套餐券 → 成员 → 待审批 → 履约保证金/爽约裁决 → 付款退款记录
///   → 组局介绍 → 图集 → 底部横向动作栏。
/// legacy 旧局（`mode == nil`）共用本页只读兼容展示，动作走旧 join/quit/cancel 接口。
///
/// 票 13 接入点（均可注入回调；未注入时给最小可用兜底，不留死链）：
/// `onVerifyClick`（核销页）、`onApprovalsClick`（审批页）、`onResubmitClick`（重审页）、
/// `onNeedPaySettings`（支付密码设置）、`onUserClick`、`onGroupChatClick`。
struct GroupEventDetailView: View {

    let eventId: Int64
    var onBack: (() -> Void)? = nil
    /// 点击发起人/成员头像（未注入时默认打开 UserProfileView）
    var onUserClick: ((Int64) -> Void)? = nil
    /// 进群 / 查看历史消息（未注入时默认打开 ChatView）
    var onGroupChatClick: ((_ imGroupId: String, _ title: String) -> Void)? = nil
    /// 「核销码」入口（票 13 核销页接入点；未注入时打开最小只读核销码兜底）
    var onVerifyClick: ((Int64) -> Void)? = nil
    /// 「审批报名」入口（票 13 审批页接入点；未注入时打开最小只读待审批兜底）
    var onApprovalsClick: ((Int64) -> Void)? = nil
    /// 「去重审」入口（票 13 重审页接入点；未注入时复用 CreateGroupEventV2View(resubmitId:)）
    var onResubmitClick: ((Int64) -> Void)? = nil
    /// 未设置支付密码时去设置（未注入时弹出 PayPasswordSettingsView）
    var onNeedPaySettings: (() -> Void)? = nil

    @StateObject private var vm = GroupEventDetailViewModel()
    @StateObject private var payGuard = PayPasswordGuard()
    @Environment(\.dismiss) private var dismiss

    @State private var payAction: DetailPayAction?
    @State private var peerProfileId: Int64?
    @State private var groupChatTarget: GroupChatTarget?
    @State private var showPaySettings = false
    @State private var showVerifyFallback = false
    @State private var showApprovalsFallback = false
    @State private var showResubmitFallback = false

    private enum DetailPayAction: String, Identifiable {
        case topup
        case retryPay
        case join

        var id: String { rawValue }
    }

    private struct GroupChatTarget: Identifiable {
        let imGroupId: String
        let title: String
        var id: String { imGroupId + "|" + title }
    }

    private var peerProfileBinding: Binding<Bool> {
        Binding(
            get: { peerProfileId != nil },
            set: { if !$0 { peerProfileId = nil } }
        )
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                if vm.isLoading && vm.detail == nil {
                    ProgressView()
                        .tint(Noir.crimson)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let detail = vm.detail {
                    ScrollView {
                        VStack(spacing: 0) {
                            hero(detail)
                            bodyContent(detail)
                        }
                        .padding(.bottom, 96)
                    }
                    bottomBar(detail)
                } else {
                    emptyState
                }
            }

            // 付款确认弹窗（补差 / 重试 / 报名）
            if let action = payAction, let detail = vm.detail {
                paymentConfirm(action: action, detail: detail)
            }

            // 退出 / 取消二次确认
            if vm.showQuitConfirm {
                confirmOverlay(
                    title: "退出组局",
                    message: "退出后不可再次报名，保证金/份额将按规则退还。",
                    confirmText: "确认",
                    confirmColor: Noir.crimsonHot,
                    onDismiss: { vm.setQuitConfirm(false) },
                    onConfirm: {
                        Task { @MainActor in
                            do { try await vm.quit() } catch { vm.presentError(error) }
                        }
                    }
                )
            }
            if vm.showCancelConfirm {
                confirmOverlay(
                    title: "取消组局",
                    message: "将逐笔退款/解冻保证金并解锁套餐券，取消后不可恢复。",
                    confirmText: "确认",
                    confirmColor: Noir.crimsonHot,
                    onDismiss: { vm.setCancelConfirm(false) },
                    onConfirm: {
                        Task { @MainActor in
                            do { try await vm.cancel() } catch { vm.presentError(error) }
                        }
                    }
                )
            }

            // 爽约名单（覆盖式）
            if vm.showForfeit, let detail = vm.detail {
                forfeitOverlay(detail)
            }

            if let toast = vm.toast {
                toastOverlay(toast)
            }
        }
        .onAppear { vm.load(eventId) }
        .onChange(of: vm.toast) { _, newValue in
            guard let text = newValue else { return }
            Task {
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                await MainActor.run {
                    if vm.toast == text { vm.clearToast() }
                }
            }
        }
        .alert("提示", isPresented: Binding(
            get: { vm.showError },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("知道了") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
        .payPasswordGuard(payGuard) {
            if let onNeedPaySettings { onNeedPaySettings() } else { showPaySettings = true }
        }
        .fullScreenCover(isPresented: $showPaySettings) {
            PayPasswordSettingsView()
        }
        .fullScreenCover(isPresented: peerProfileBinding) {
            if let id = peerProfileId {
                UserProfileView(userId: id)
            }
        }
        .fullScreenCover(item: $groupChatTarget) { target in
            ChatView(peerId: target.imGroupId, isGroup: true, title: target.title)
        }
        .fullScreenCover(isPresented: $showResubmitFallback, onDismiss: {
            vm.reload()
        }) {
            CreateGroupEventV2View(
                resubmitId: eventId,
                onNeedPaySettings: onNeedPaySettings
            )
        }
        .sheet(isPresented: $showVerifyFallback, onDismiss: {
            vm.reload()
        }) {
            VerifyCodeFallbackSheet(eventId: eventId)
        }
        .sheet(isPresented: $showApprovalsFallback, onDismiss: {
            vm.reload()
        }) {
            ApprovalsFallbackSheet(pending: vm.detail?.pendingApprovals ?? [])
        }
        .jjtPageGestures()
    }

    // MARK: - 顶栏 / 空态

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

            Text("组局详情")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.ivory)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let detail = vm.detail {
                Button {
                    copyInvite(detail)
                } label: {
                    LucideIcon(name: "ic_lucide_share_2", size: 18, color: .white.opacity(0.65))
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("分享")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text(vm.error ?? "组局不存在")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                vm.reload()
            } label: {
                Text("重试")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 7)
                    .background(Noir.gold.opacity(0.12), in: Capsule())
                    .overlay(Capsule().stroke(Noir.gold.opacity(0.4), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Hero（300pt 通栏封面）

    private var coverFallback: some View {
        LinearGradient(
            colors: [Noir.wine, Noir.bg],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func hero(_ d: GroupEventDetailInfo) -> some View {
        let v2 = d.mode != nil
        let isPatron = v2 && d.mode == 1
        return ZStack(alignment: .bottomLeading) {
            Group {
                if let url = webImageURL(d.coverImage) {
                    WebImage(url: url, contentMode: .fill) {
                        coverFallback
                    }
                } else {
                    coverFallback
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 300)
            .clipped()

            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.45), location: 0.0),
                    .init(color: Color.clear, location: 0.35),
                    .init(color: Noir.noir, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: 300)

            if isPatron {
                PatronBadgeView(detail: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.trailing, 17)
                    .padding(.top, 72)
            }

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    statusBadge(d)
                    if v2 { modeBadge(d) }
                }
                Spacer().frame(height: 12)
                Text(d.title ?? "未命名组局")
                    .font(.system(size: 28, weight: .bold, design: .serif))
                    .lineSpacing(6)
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .clipped()
    }

    private func statusBadgeText(_ d: GroupEventDetailInfo) -> String {
        if d.status == 2 { return "已取消" }
        if d.status == 3 { return "已完结" }
        if d.auditStatus == 2 { return "审核拒绝" }
        if d.auditStatus == 0 { return "待审核" }
        // 12-13 修复口径：AA 发起人已付首份后订单仍未付清，但局本身已在招募中 → 不显示待支付
        if d.orderStatus == 0 && (d.paidAmount ?? 0) <= 0 { return "待支付" }
        if d.status == 1 { return "已成局" }
        return "组局中"
    }

    private func statusBadge(_ d: GroupEventDetailInfo) -> some View {
        let color: Color = (d.status == 1 || d.status == 3) ? Noir.goldLight : Color.white
        return Text(statusBadgeText(d))
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Noir.noir.opacity(0.72), in: Capsule())
            .overlay(Capsule().stroke(color.opacity(0.6), lineWidth: 1))
    }

    @ViewBuilder
    private func modeBadge(_ d: GroupEventDetailInfo) -> some View {
        if d.mode == 2 {
            Text("AA众筹局")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Noir.goldPale)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Noir.noir.opacity(0.72), in: Capsule())
                .overlay(Capsule().stroke(Noir.goldPale.opacity(0.6), lineWidth: 1))
        } else {
            Text("全额买单局")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color(noirHex: 0x2A1B06))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    LinearGradient(
                        colors: [Color(noirHex: 0xF7D98C), Color(noirHex: 0xD49A35)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: Capsule()
                )
                .overlay(Capsule().stroke(Color(noirHex: 0xFFE9AE), lineWidth: 1))
        }
    }

    // MARK: - 正文

    private func bodyContent(_ d: GroupEventDetailInfo) -> some View {
        let derived = GroupEventDetailDerived(d)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                infoGrid(d)
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)
                organizerRow(d)
                inviteCard(d)
                orderSection(d)
                voucherSection(d)
                memberSection(d, derived: derived)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                pendingSection(d)
                depositSection(d, derived: derived)
                refundSection(d)
                descriptionSection(d)
                imagesSection(d)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoGrid(_ d: GroupEventDetailInfo) -> some View {
        var seen = Set<String>()
        var parts: [String] = []
        for candidate in [d.storeName, d.location] {
            guard let value = candidate else { continue }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(value).inserted else { continue }
            parts.append(value)
        }
        let locationText = parts.isEmpty ? "待定" : parts.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 0) {
            infoRow(
                iconName: "ic_lucide_calendar_days",
                label: "活动时间",
                value: GroupEventCard.formatCardDate(d.eventTime)
            )
            Spacer().frame(height: 20)
            infoRow(
                iconName: "ic_lucide_map_pin",
                label: "活动地点",
                value: locationText
            )
            Spacer().frame(height: 20)
            infoRow(
                iconName: "ic_lucide_users",
                label: "组局席位",
                value: "\(d.currentCount ?? 0)/\(d.participantLimit ?? 0) 人"
            )
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoRow(iconName: String, label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 0) {
            LucideIcon(name: iconName, size: 18, color: Noir.goldLight)
                .frame(width: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.4))
                Text(value)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func organizerRow(_ d: GroupEventDetailInfo) -> some View {
        let organizerId = d.organizerId ?? d.userId
        return HStack(spacing: 0) {
            AppAvatar(url: d.organizerAvatar, size: 34)
                .contentShape(Circle())
                .onTapGesture {
                    if let organizerId { openUser(organizerId) }
                }
            Spacer().frame(width: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(d.organizerName ?? "发起人")
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                    .lineLimit(1)
                Text("发起人")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.35))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(d.currentCount ?? 0)/\(d.participantLimit ?? 0) 人")
                .font(.system(size: 12))
                .foregroundStyle(Noir.goldLight)
        }
        .padding(.top, 20)
    }

    private func inviteCard(_ d: GroupEventDetailInfo) -> some View {
        let modeLabel = (d.mode != nil && d.mode == 2) ? "AA 众筹" : "组局"
        let sub = "\(modeLabel) · \(GroupEventCard.formatCardDate(d.eventTime)) · " +
            "\(d.currentCount ?? 0)/\(d.participantLimit ?? 0) 人"
        return Button {
            copyInvite(d)
        } label: {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("邀请好友参加")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Noir.goldPale)
                    Text(sub)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 8)
                Text("复制邀请")
                    .font(.system(size: 11))
                    .foregroundStyle(Noir.goldLight)
            }
            .padding(12)
            .background(Noir.gold.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Noir.gold.opacity(0.35), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.top, 14)
    }

    @ViewBuilder
    private func orderSection(_ d: GroupEventDetailInfo) -> some View {
        if let totalAmount = d.totalAmount {
            VStack(alignment: .leading, spacing: 0) {
                DetailSectionTitle(text: "订单进度")
                orderCard(d, total: totalAmount)
            }
        }
    }

    private func orderCard(_ d: GroupEventDetailInfo, total: Int) -> some View {
        let paid = d.paidAmount ?? 0
        let deducted = d.deductedAmount ?? 0
        let due = max(total - paid - deducted, 0)
        let progress: Double = total > 0
            ? min(max(Double(paid + deducted) / Double(total), 0), 1)
            : 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                orderMetric("总额", total)
                orderMetric("已付", paid)
                orderMetric("待付", due)
                orderMetric("券抵扣", deducted)
            }
            Spacer().frame(height: 10)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(Noir.goldLight)
                        .frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 6)
            if d.myShareAmount != nil || d.myPaidAmount != nil {
                Text("我的一份 \(d.myShareAmount ?? 0) · 我已付 \(d.myPaidAmount ?? 0) 兔币")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 8)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func orderMetric(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.4))
            Text("\(value)")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Noir.ivory)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func voucherSection(_ d: GroupEventDetailInfo) -> some View {
        if let vouchers = d.vouchers, !vouchers.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                DetailSectionTitle(text: "套餐券")
                ForEach(Array(vouchers.enumerated()), id: \.offset) { _, voucher in
                    voucherRow(voucher)
                }
            }
        }
    }

    private func voucherRow(_ v: GroupEventVoucherInfo) -> some View {
        let cover = v.cover ?? ""
        let hasCover = !cover.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let title = v.title ?? "套餐券"
        let sub = "\(v.price ?? 0) 兔币 × \(v.quantity ?? 1)" + ((v.isMain ?? 0) == 1 ? " · 主券" : "")
        return HStack(spacing: 0) {
            if hasCover {
                WebImage(url: webImageURL(cover), contentMode: .fill) {
                    Noir.noir3
                }
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Spacer().frame(width: 8)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(Noir.ivory)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(sub)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.vertical, 4)
    }

    private func memberSection(_ d: GroupEventDetailInfo, derived: GroupEventDetailDerived) -> some View {
        let records = d.joinRecords ?? []
        return VStack(alignment: .leading, spacing: 0) {
            DetailSectionTitle(text: "成员（\(records.count)/\(d.participantLimit ?? 0)）")
            if !derived.organizer && !derived.joined && derived.v2 {
                Text("成员列表仅成员可见")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.4))
            } else if records.isEmpty {
                Text("暂无成员")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.4))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(records) { member in
                            VStack(spacing: 0) {
                                AppAvatar(url: member.avatar, size: 40)
                                Text(member.nickname ?? "成员")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white.opacity(0.6))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .padding(.top, 4)
                            }
                            .frame(width: 56)
                            .contentShape(Rectangle())
                            .onTapGesture { openUser(member.userId) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func pendingSection(_ d: GroupEventDetailInfo) -> some View {
        if d.isOrganizer == true,
           let pending = d.pendingApprovals,
           !pending.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                DetailSectionTitle(text: "待审批报名")
                Button {
                    openApprovals(d.id)
                } label: {
                    Text("审批报名（\(pending.count)）")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func depositSection(_ d: GroupEventDetailInfo, derived: GroupEventDetailDerived) -> some View {
        if derived.v2 && d.mode == 1,
           let deposits = d.deposits,
           !deposits.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                DetailSectionTitle(text: "履约保证金")
                ForEach(Array(deposits.enumerated()), id: \.offset) { _, dep in
                    depositRow(d, dep: dep)
                }
                if d.canForfeit == true {
                    Button {
                        vm.setForfeitVisible(true)
                    } label: {
                        Text("设置爽约名单")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Noir.crimsonHot)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func depositRow(_ d: GroupEventDetailInfo, dep: V2DepositItem) -> some View {
        let user = dep.userId.flatMap { uid in
            (d.joinRecords ?? []).first { $0.userId == uid }
        }
        let forfeit = dep.forfeitFlag == 1
        let text = "\(dep.amount ?? 0) 兔币 · \(depositStatusText(dep.status))" +
            (forfeit ? " · 爽约" : "")
        return HStack(spacing: 0) {
            Text(user?.nickname ?? "成员")
                .font(.system(size: 12))
                .foregroundStyle(Noir.ivory)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 8)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(forfeit ? Noir.crimsonHot : Color.white.opacity(0.5))
        }
        .padding(.vertical, 4)
    }

    private func depositStatusText(_ status: Int?) -> String {
        switch status {
        case 0: return "处理中"
        case 1: return "已冻结"
        case 2: return "已退还"
        case 3: return "已扣留"
        case 4: return "结算中"
        default: return "异常"
        }
    }

    @ViewBuilder
    private func refundSection(_ d: GroupEventDetailInfo) -> some View {
        if let refunds = d.refundRecords, !refunds.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                DetailSectionTitle(text: "付款/退款记录")
                ForEach(Array(refunds.enumerated()), id: \.offset) { _, record in
                    refundRow(record)
                }
            }
        }
    }

    private func refundRow(_ r: V2RefundItem) -> some View {
        let statusText = refundStatusText(r.status)
        let typeText = refundTypeText(r.type)
        let rawName = r.nickname ?? ""
        let payerName = rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "用户" : rawName
        let avatar = r.avatar ?? ""
        let hasAvatar = !avatar.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 0) {
            if hasAvatar {
                AppAvatar(url: avatar, size: 26)
            } else {
                ZStack {
                    Circle().fill(Noir.noir3)
                    Text(String(payerName.prefix(1)))
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.goldLight)
                }
                .frame(width: 26, height: 26)
            }
            Spacer().frame(width: 9)
            VStack(alignment: .leading, spacing: 0) {
                Text(payerName)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(typeText)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.top, 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 8)
            Text("\(r.amount ?? 0) 兔币 · \(statusText)")
                .font(.system(size: 11))
                .foregroundStyle(r.status == 4 ? Noir.goldLight : Color.white.opacity(0.55))
        }
        .padding(.vertical, 4)
    }

    private func refundStatusText(_ status: Int?) -> String {
        switch status {
        case 0: return "支付中"
        case 1: return "已支付"
        case 3: return "退款中"
        case 4: return "已退款"
        default: return "失败"
        }
    }

    private func refundTypeText(_ type: Int?) -> String {
        switch type {
        case 2: return "补差"
        case 3: return "发起人全款"
        default: return "份额"
        }
    }

    @ViewBuilder
    private func descriptionSection(_ d: GroupEventDetailInfo) -> some View {
        if let desc = d.description, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                DetailSectionTitle(text: "组局介绍")
                Text(desc)
                    .font(.system(size: 12))
                    .lineSpacing(7)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func imagesSection(_ d: GroupEventDetailInfo) -> some View {
        if let images = d.images, !images.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                DetailSectionTitle(text: "图集")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(images.enumerated()), id: \.offset) { _, image in
                            WebImage(url: webImageURL(image), contentMode: .fill) {
                                Noir.noir3
                            }
                            .frame(width: 110, height: 110)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }
            }
        }
    }

    // MARK: - 底部动作栏

    private func bottomBar(_ d: GroupEventDetailInfo) -> some View {
        let derived = GroupEventDetailDerived(d)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if derived.organizer {
                    if d.canTopup == true {
                        actionButton("待补差", primary: true, loading: vm.actionLoading) {
                            if derived.topupAmount > 0 {
                                payAction = .topup
                            } else {
                                Task { @MainActor in
                                    do { try await vm.topup(payPassword: nil) } catch { vm.presentError(error) }
                                }
                            }
                        }
                    }
                    if d.canVerify == true {
                        actionButton("核销码", primary: true, loading: false) {
                            openVerify(d.id)
                        }
                    }
                    if d.auditStatus == 2 {
                        actionButton("去重审", primary: true, loading: false) {
                            openResubmit(d.id)
                        }
                    }
                    // 12-13 口径：去支付只用于金主局首份未付；AA 发起人补差走「待补差」
                    if d.mode == 1 && !derived.ended && d.orderStatus == 0 && (d.paidAmount ?? 0) <= 0 {
                        actionButton("去支付", primary: true, loading: vm.actionLoading) {
                            if derived.dueAmount > 0 {
                                payAction = .retryPay
                            } else {
                                Task { @MainActor in
                                    do { try await vm.retryPay(payPassword: nil) } catch { vm.presentError(error) }
                                }
                            }
                        }
                    }
                    if !derived.ended && d.orderStatus != 2 {
                        actionButton("取消组局", primary: false, loading: vm.actionLoading) {
                            vm.setCancelConfirm(true)
                        }
                    }
                } else if derived.pending {
                    actionButton("待发起人审批", primary: false, loading: false) {}
                } else if derived.joined {
                    if !derived.ended && (derived.recruitDeadlineBlank || !derived.recruitDeadlineStarted) {
                        actionButton("取消报名", primary: false, loading: vm.actionLoading) {
                            vm.setQuitConfirm(true)
                        }
                    }
                } else if derived.canJoin {
                    actionButton("报名", primary: true, loading: vm.actionLoading) {
                        handleJoinTap(d, derived: derived)
                    }
                } else if derived.previouslyLeft {
                    actionButton(derived.myStatus == 3 ? "待审批" : "已退出", primary: false, loading: false) {}
                } else if derived.full && !derived.ended {
                    actionButton("席位已满", primary: false, loading: false) {}
                } else if derived.ended {
                    actionButton("已结束", primary: false, loading: false) {}
                }

                if let groupId = d.imGroupIdStr,
                   !groupId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   (derived.joined || derived.organizer) {
                    actionButton(derived.ended ? "查看历史" : "进群", primary: false, loading: false) {
                        openGroupChat(
                            imGroupId: groupId,
                            title: d.imGroupName ?? d.title ?? "组局群"
                        )
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Noir.noir2.ignoresSafeArea(edges: .bottom))
    }

    private func actionButton(
        _ text: String,
        primary: Bool,
        loading: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(loading ? "处理中…" : text)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(primary ? Color.white : Noir.ivory)
                .lineLimit(1)
                .frame(width: 96)
                .padding(.vertical, 11)
                .background {
                    if primary {
                        LinearGradient(
                            colors: [Noir.crimsonHot, Noir.crimsonDeep, Noir.wine],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    } else {
                        Color.white.opacity(0.06)
                    }
                }
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(loading)
    }

    private func handleJoinTap(_ d: GroupEventDetailInfo, derived: GroupEventDetailDerived) {
        if d.mode == nil {
            Task { @MainActor in
                do { try await vm.join(payPassword: nil) } catch { vm.presentError(error) }
            }
        } else if derived.joinAmount > 0 {
            payAction = .join
        } else {
            // V2 金额未知时绝不直发空密码请求，提示用户重试
            vm.showToast("报名金额获取中，请稍后重试或重新进入页面")
        }
    }

    // MARK: - 付款确认（补差 / 重试 / 报名）

    private func paymentConfirm(action: DetailPayAction, detail: GroupEventDetailInfo) -> some View {
        let derived = GroupEventDetailDerived(detail)
        let amount: Int
        let lines: [PaymentRowItem]
        var notice: String? = nil
        var noticeDetail: String? = nil
        switch action {
        case .topup:
            amount = derived.topupAmount
            lines = [PaymentRowItem(label: "AA 补差", value: "\(amount) 兔币")]
        case .retryPay:
            amount = derived.dueAmount
            lines = [PaymentRowItem(label: "待付金额", value: "\(amount) 兔币")]
        case .join:
            amount = derived.joinAmount
            if detail.mode == 2 {
                lines = [PaymentRowItem(label: "AA 份额", value: "\(amount) 兔币")]
                notice = GroupEventPayNotice.aaJoinNotice(amount)
                noticeDetail = GroupEventPayNotice.aaJoinDetail(amount)
            } else {
                lines = [
                    PaymentRowItem(
                        label: "报名保证金",
                        value: "\(amount) 兔币",
                        note: "成局核销后退还"
                    )
                ]
                notice = GroupEventPayNotice.patronJoinNotice(amount)
                noticeDetail = GroupEventPayNotice.patronJoinDetail(amount)
            }
        }
        return PaymentConfirmDialog(
            lines: lines,
            total: amount,
            notice: notice,
            noticeDetail: noticeDetail,
            onDismiss: { payAction = nil },
            onConfirm: {
                payAction = nil
                payGuard.require { pwd in
                    switch action {
                    case .topup:
                        try await vm.topup(payPassword: pwd)
                    case .retryPay:
                        try await vm.retryPay(payPassword: pwd)
                    case .join:
                        try await vm.join(payPassword: pwd)
                    }
                }
            }
        )
    }

    // MARK: - 弹层 / 提示

    private func confirmOverlay(
        title: String,
        message: String,
        confirmText: String,
        confirmColor: Color,
        onDismiss: @escaping () -> Void,
        onConfirm: @escaping () -> Void
    ) -> some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Noir.ivory)
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                HStack(spacing: 18) {
                    Spacer()
                    Button(action: onDismiss) {
                        Text("取消")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Noir.textDim)
                    }
                    .buttonStyle(.plain)
                    Button(action: onConfirm) {
                        Text(confirmText)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(confirmColor)
                    }
                    .buttonStyle(.plain)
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

    private func forfeitOverlay(_ d: GroupEventDetailInfo) -> some View {
        let members = (d.joinRecords ?? []).filter { member in
            guard let organizerId = d.userId else { return true }
            return member.userId != organizerId
        }
        return ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture { vm.setForfeitVisible(false) }

            VStack(alignment: .leading, spacing: 0) {
                Text("设置爽约名单")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Noir.ivory)
                Text("被选中的成员保证金将被扣留，其余成员退还。")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 8)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(members.enumerated()), id: \.offset) { _, member in
                            Button {
                                vm.toggleForfeit(userId: member.userId)
                            } label: {
                                HStack(spacing: 10) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .stroke(Noir.gold.opacity(0.6), lineWidth: 1)
                                            .frame(width: 18, height: 18)
                                        if vm.forfeitSelected.contains(member.userId) {
                                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                .fill(Noir.gold)
                                                .frame(width: 18, height: 18)
                                            LucideIcon(name: "ic_lucide_check", size: 12, color: Noir.noir)
                                        }
                                    }
                                    Text(member.nickname ?? "成员")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Noir.ivory)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 240)
                .padding(.top, 8)
                HStack(spacing: 18) {
                    Spacer()
                    Button {
                        vm.setForfeitVisible(false)
                    } label: {
                        Text("取消")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Noir.textDim)
                    }
                    .buttonStyle(.plain)
                    Button {
                        Task { @MainActor in
                            do { try await vm.submitForfeit() } catch { vm.presentError(error) }
                        }
                    } label: {
                        Text("提交")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Noir.goldLight)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 16)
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

    private func toastOverlay(_ text: String) -> some View {
        VStack {
            Spacer()
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(Noir.ivory)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Noir.noir3.opacity(0.95), in: Capsule())
                .padding(.bottom, 98)
        }
        .allowsHitTesting(false)
    }

    // MARK: - 交互 / 复制邀请

    private func copyInvite(_ d: GroupEventDetailInfo) {
        let mode: String
        if d.mode == 2 {
            mode = "AA 众筹局"
        } else if d.mode == 1 {
            mode = "金主局"
        } else {
            mode = "组局"
        }
        let text = "我在荆棘兔发起了一场\(mode)：《\(d.title ?? "")》，" +
            "\(GroupEventCard.formatCardDate(d.eventTime))，\(d.currentCount ?? 0)/\(d.participantLimit ?? 0) 人，" +
            "查看并加入：jjt://social/group-event/\(d.id)"
        UIPasteboard.general.string = text
        vm.showToast("邀请已复制")
    }

    private func openUser(_ userId: Int64) {
        if let onUserClick {
            onUserClick(userId)
            return
        }
        peerProfileId = userId
    }

    private func openGroupChat(imGroupId: String, title: String) {
        if let onGroupChatClick {
            onGroupChatClick(imGroupId, title)
            return
        }
        groupChatTarget = GroupChatTarget(imGroupId: imGroupId, title: title)
    }

    private func openVerify(_ id: Int64) {
        if let onVerifyClick {
            onVerifyClick(id)
            return
        }
        showVerifyFallback = true
    }

    private func openApprovals(_ id: Int64) {
        if let onApprovalsClick {
            onApprovalsClick(id)
            return
        }
        showApprovalsFallback = true
    }

    private func openResubmit(_ id: Int64) {
        if let onResubmitClick {
            onResubmitClick(id)
            return
        }
        showResubmitFallback = true
    }
}

// MARK: - 派生状态（对齐安卓 GroupEventV2DetailScreen 顶部计算）

private struct GroupEventDetailDerived {

    let v2: Bool
    let organizer: Bool
    let myStatus: Int?
    let joined: Bool
    let pending: Bool
    let previouslyLeft: Bool
    let ended: Bool
    let full: Bool
    let canJoin: Bool
    let dueAmount: Int
    let topupAmount: Int
    let joinAmount: Int
    let recruitDeadlineBlank: Bool
    let recruitDeadlineStarted: Bool

    init(_ d: GroupEventDetailInfo) {
        let isV2 = d.mode != nil
        let isOrganizer = d.isOrganizer == true
        let status = d.myJoinStatus
        let isJoined = isV2 ? (status == 0) : (d.joined == true)
        let isPending = status == 3
        let isPreviouslyLeft = isV2 && (status == 1 || status == 2 || status == 4)
        let isEnded = d.status == 2 || d.status == 3
        let isFull = (d.remainCount ?? 0) <= 0 || d.status == 1

        let eventTime = d.eventTime ?? ""
        let eventTimeBlank = eventTime.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let recruitText = d.recruitDeadline ?? ""
        let recruitBlank = recruitText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let recruitStarted = GroupEventCard.isEventStarted(d.recruitDeadline)
        let auditOK = !isV2 || d.auditStatus == 1

        let canJoin = !isOrganizer && !isJoined && !isPending && !isPreviouslyLeft
            && d.status == 0
            && auditOK
            && !isEnded
            && !isFull
            && !eventTimeBlank
            && !GroupEventCard.isEventStarted(d.eventTime)
            && (recruitBlank || !recruitStarted)

        let total = d.totalAmount ?? 0
        let deducted = d.deductedAmount ?? 0
        let paid = d.paidAmount ?? 0
        let cash = max(total - deducted, 0)
        let due = max(total - deducted - paid, 0)
        let topup = d.shortfallAmount ?? max((d.myShareAmount ?? 0) - (d.myPaidAmount ?? 0), 0)
        let share = Int(ceil(Double(cash) / Double(max(d.participantLimit ?? 1, 1))))
        let fallbackJoin: Int
        if d.mode == 2 {
            fallbackJoin = share
        } else if let depositAmount = (d.deposits ?? []).first(where: { ($0.amount ?? 0) > 0 })?.amount {
            fallbackJoin = depositAmount
        } else {
            let ratio = Double(d.depositRatio ?? 15)
            fallbackJoin = max(10, Int(ceil(Double(total) * ratio / 100.0)))
        }

        self.v2 = isV2
        self.organizer = isOrganizer
        self.myStatus = status
        self.joined = isJoined
        self.pending = isPending
        self.previouslyLeft = isPreviouslyLeft
        self.ended = isEnded
        self.full = isFull
        self.canJoin = canJoin
        self.dueAmount = due
        self.topupAmount = topup
        self.joinAmount = d.joinAmount ?? fallbackJoin
        self.recruitDeadlineBlank = recruitBlank
        self.recruitDeadlineStarted = recruitStarted
    }
}

// MARK: - 付款规则文案（对齐安卓 PartyCreateComponents.kt）

private enum GroupEventPayNotice {

    /// 金主局报名付款提示（短提示 + 展开详情）
    static func patronJoinNotice(_ amount: Int) -> String {
        "报名冻结保证金 \(amount) 兔币，非扣款；成团前取消全额退回，履约后退还，无故缺席可能被扣除。"
    }

    static func patronJoinDetail(_ amount: Int) -> String {
        "本局为金主局，套餐费用由发起人承担。报名将冻结履约保证金 \(amount) 兔币（仅冻结，非扣款）。" +
            "成团前取消报名，保证金立即解冻并全额退回兔币账户；成团后退出须按平台规则通过协商退款处理。" +
            "正常履约的，活动开始后由发起人发起保证金退款，发起人未操作的，24小时后自动全额退回；" +
            "无故未到场的，发起人可指定扣除相应保证金，扣除部分归入平台公共资金池。" +
            "兔币不可提现、不可转赠。点击付款即视为已阅读并同意上述规则。"
    }

    /// AA 众筹局报名付款提示（短提示 + 展开详情）
    static func aaJoinNotice(_ amount: Int) -> String {
        "预交分摊款 \(amount) 兔币；成团前取消全额退回，成团后退出走协商退款，未核销自动退。"
    }

    static func aaJoinDetail(_ amount: Int) -> String {
        "本局为AA众筹局，报名即预交分摊费用 \(amount) 兔币，预交款即为履约抵押，不另收保证金。" +
            "成团前取消报名，预交款立即解冻并全额退回兔币账户（退出后原则上不可再次报名本局）；" +
            "成团后退出仅可通过协商退款处理。招募截止后人数不足且发起人24小时内未处理的，系统自动解散本局，" +
            "已交兔币全额退回；活动开始后订单未核销的，24小时后自动全额退款。" +
            "退款均退回兔币账户，兔币不可提现、不可转赠。点击付款即视为已阅读并同意上述规则。"
    }
}

// MARK: - 分组标题

private struct DetailSectionTitle: View {

    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .bold, design: .serif))
            .foregroundStyle(Noir.ivory)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 18)
            .padding(.bottom, 8)
    }
}

// MARK: - 票 13 兜底：最小只读核销码（未注入 onVerifyClick 时使用）

private struct VerifyCodeFallbackSheet: View {

    let eventId: Int64
    @Environment(\.dismiss) private var dismiss
    @State private var code: String?
    @State private var loading = true
    @State private var error: String?
    @State private var copied = false

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Button {
                        dismiss()
                    } label: {
                        LucideIcon(name: "ic_lucide_chevron_left", size: 18, color: .white.opacity(0.7))
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.05))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer().frame(width: 10)
                    Text("组局核销码")
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .foregroundStyle(Noir.ivory)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 8)
                Rectangle()
                    .fill(Noir.goldLine)
                    .frame(height: 1)
                Spacer()
                if loading {
                    ProgressView()
                        .tint(Noir.crimson)
                } else if let code, !code.isEmpty {
                    VStack(spacing: 0) {
                        Text("向门店/运营出示以下核销码")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.5))
                        Text(groupedCode(code))
                            .font(.system(size: 34, weight: .bold, design: .monospaced))
                            .tracking(4)
                            .foregroundStyle(Noir.goldPale)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                            .background(
                                Noir.gold.opacity(0.1),
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .stroke(Noir.gold.opacity(0.45), lineWidth: 1)
                            )
                            .padding(.top, 18)
                        Button {
                            UIPasteboard.general.string = code
                            copied = true
                            Task {
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                await MainActor.run { copied = false }
                            }
                        } label: {
                            Text(copied ? "已复制" : "复制核销码")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Noir.goldLight)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 8)
                        Text("组局已付清即可核销；组局将在活动开始 24 小时后自动结束，保证金届时按裁决结算。")
                            .font(.system(size: 11))
                            .lineSpacing(4)
                            .foregroundStyle(.white.opacity(0.35))
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 32)
                    .frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: 12) {
                        Text(error ?? "核销码暂不可用")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.6))
                            .multilineTextAlignment(.center)
                        Button {
                            load()
                        } label: {
                            Text("重试")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Noir.goldLight)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 32)
                }
                Spacer()
            }
        }
        .task { load() }
        .presentationDetents([.medium, .large])
        .presentationBackground(Noir.noir)
    }

    private func load() {
        loading = true
        error = nil
        Task { @MainActor in
            do {
                let resp = try await GroupEventAPI.v2VerifyCode(id: eventId)
                code = resp.code
                loading = false
            } catch {
                self.error = error.localizedDescription
                code = nil
                loading = false
            }
        }
    }

    private func groupedCode(_ raw: String) -> String {
        var parts: [String] = []
        var current = ""
        for ch in raw {
            current.append(ch)
            if current.count == 4 {
                parts.append(current)
                current = ""
            }
        }
        if !current.isEmpty { parts.append(current) }
        return parts.joined(separator: " ")
    }
}

// MARK: - 票 13 兜底：最小只读待审批名单（未注入 onApprovalsClick 时使用）

private struct ApprovalsFallbackSheet: View {

    let pending: [JoinRecordItem]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Button {
                        dismiss()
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
                Rectangle()
                    .fill(Noir.goldLine)
                    .frame(height: 1)
                if pending.isEmpty {
                    Spacer()
                    Text("暂无待审批报名")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.4))
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(pending) { item in
                                HStack(spacing: 10) {
                                    AppAvatar(url: item.avatar, size: 40)
                                    Text(item.nickname ?? "用户\(item.userId)")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Noir.ivory)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text("待审批")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(Noir.goldLight)
                                }
                                .padding(12)
                                .background(
                                    Color.white.opacity(0.04),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )
                            }
                        }
                        .padding(16)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Noir.noir)
    }
}

// MARK: - ViewModel

@MainActor
final class GroupEventDetailViewModel: ObservableObject {

    @Published var detail: GroupEventDetailInfo?
    @Published var isLoading = false
    @Published var actionLoading = false
    @Published var error: String?
    @Published var showError = false
    @Published var toast: String?
    @Published var showQuitConfirm = false
    @Published var showCancelConfirm = false
    @Published var showForfeit = false
    @Published var forfeitSelected: Set<Int64> = []

    private var eventId: Int64 = 0
    private var loadTask: Task<Void, Never>?

    // MARK: 加载 / 错误 / 提示

    func load(_ id: Int64) {
        eventId = id
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }
            await self.performLoad(id)
        }
    }

    /// 拉取详情；动作成功时由动作 await 完成，保证按钮/密码弹窗在刷新完成前保持处理中态
    private func performLoad(_ id: Int64) async {
        isLoading = true
        do {
            let d = try await GroupEventAPI.v2Detail(id: id)
            guard !Task.isCancelled else { return }
            detail = d
            isLoading = false
        } catch {
            guard !Task.isCancelled else { return }
            isLoading = false
            self.error = error.localizedDescription
            showError = true
        }
    }

    func reload() {
        let id = eventId
        if id > 0 { load(id) }
    }

    func clearError() {
        error = nil
        showError = false
    }

    func presentError(_ error: Error) {
        self.error = error.localizedDescription
        showError = true
    }

    func showToast(_ message: String) {
        toast = message
    }

    func clearToast() {
        toast = nil
    }

    // MARK: 确认 / 裁决弹层状态

    func setQuitConfirm(_ show: Bool) {
        showQuitConfirm = show
    }

    func setCancelConfirm(_ show: Bool) {
        showCancelConfirm = show
    }

    func setForfeitVisible(_ show: Bool) {
        if show {
            let selected = (detail?.deposits ?? [])
                .filter { $0.forfeitFlag == 1 }
                .compactMap { $0.userId }
            forfeitSelected = Set(selected)
        } else {
            forfeitSelected = []
        }
        showForfeit = show
    }

    func toggleForfeit(userId: Int64) {
        if forfeitSelected.contains(userId) {
            forfeitSelected.remove(userId)
        } else {
            forfeitSelected.insert(userId)
        }
    }

    // MARK: 报名 / 退出 / 取消

    /// V2 报名必须先有支付密码；任何路径都不能把空密码发给钱包（legacy mode==nil 走旧报名接口）
    func join(payPassword: String?) async throws {
        guard let d = detail, !actionLoading else { return }
        if d.mode != nil && (payPassword ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw APIError.business(code: -1, message: "请输入支付密码")
        }
        actionLoading = true
        defer { actionLoading = false }
        if d.mode == nil {
            _ = try await GroupEventAPI.join(id: d.id, participantCount: 1)
        } else {
            let result = try await GroupEventAPI.v2Join(id: d.id, payPassword: payPassword)
            if result.pendingApproval == true {
                toast = "已提交报名，等待发起人审批"
            }
        }
        loadTask?.cancel()
        await performLoad(d.id)
    }

    func quit() async throws {
        guard let d = detail, !actionLoading else { return }
        actionLoading = true
        showQuitConfirm = false
        defer { actionLoading = false }
        if d.mode == nil {
            _ = try await GroupEventAPI.quit(id: d.id)
        } else {
            _ = try await GroupEventAPI.v2Quit(id: d.id)
        }
        loadTask?.cancel()
        await performLoad(d.id)
    }

    func cancel() async throws {
        guard let d = detail, !actionLoading else { return }
        actionLoading = true
        showCancelConfirm = false
        defer { actionLoading = false }
        if d.mode == nil {
            _ = try await GroupEventAPI.cancel(id: d.id)
        } else {
            _ = try await GroupEventAPI.v2Cancel(id: d.id)
        }
        loadTask?.cancel()
        await performLoad(d.id)
    }

    // MARK: 补差 / 重试支付 / 爽约裁决

    func topup(payPassword: String?) async throws {
        guard let d = detail, !actionLoading else { return }
        actionLoading = true
        defer { actionLoading = false }
        _ = try await GroupEventAPI.v2Topup(id: d.id, payPassword: payPassword)
        loadTask?.cancel()
        await performLoad(d.id)
    }

    func retryPay(payPassword: String?) async throws {
        guard let d = detail, !actionLoading else { return }
        actionLoading = true
        defer { actionLoading = false }
        _ = try await GroupEventAPI.v2RetryPay(id: d.id, payPassword: payPassword)
        loadTask?.cancel()
        await performLoad(d.id)
    }

    func submitForfeit() async throws {
        guard let d = detail, !actionLoading else { return }
        actionLoading = true
        defer { actionLoading = false }
        _ = try await GroupEventAPI.v2Forfeit(
            id: d.id,
            userIds: Array(forfeitSelected),
            reason: nil
        )
        showForfeit = false
        forfeitSelected = []
        loadTask?.cancel()
        await performLoad(d.id)
    }
}
