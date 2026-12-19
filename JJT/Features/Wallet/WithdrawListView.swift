import SwiftUI

/// 提现记录 — 对齐安卓 WithdrawListScreen（票 14 新状态文案与配色口径）
struct WithdrawListView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = WithdrawListViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                if vm.isLoading {
                    Spacer()
                    ProgressView().tint(Noir.gold)
                    Spacer()
                } else if vm.orders.isEmpty {
                    Spacer()
                    Text("暂无提现记录")
                        .font(.system(size: 13))
                        .foregroundStyle(Color(noirHex: 0x8C8C8C))
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(vm.orders) { order in
                                orderCard(order)
                            }
                        }
                        .padding(16)
                    }
                }
            }
        }
        .jjtPageGestures()
        .onAppear { vm.load() }
    }

    private var topBar: some View {
        HStack(spacing: 0) {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                ZStack {
                    Circle().fill(Color.white.opacity(0.05))
                    Circle().stroke(Noir.hairlineGold, lineWidth: 1)
                    LucideIcon(name: "ic_lucide_chevron_left", size: 18, color: Noir.goldLight)
                }
                .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            Spacer()
            Text("提现记录")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .tracking(4)
                .foregroundStyle(Noir.goldText)
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private func orderCard(_ order: WithdrawOrder) -> some View {
        let status = withdrawOrderStatusStyle(order)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Text("提现 \(fenToYuan(order.amount ?? 0)) 元")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
                Text(order.statusText)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(status.color)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(status.background)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            Spacer().frame(height: 6)
            Text("实际到账 \(fenToYuan(order.actualAmount ?? 0)) 元")
                .font(.system(size: 12))
                .foregroundStyle(Color(noirHex: 0x8C8C8C))
            if let createTime = order.createTime {
                Spacer().frame(height: 2)
                Text("申请时间：\(formatWithdrawOrderTime(createTime))")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(noirHex: 0x8C8C8C))
            }
            if let completedAt = order.completedAt {
                Spacer().frame(height: 2)
                Text("完成时间：\(formatWithdrawOrderTime(completedAt))")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(noirHex: 0x8C8C8C))
            }
            if let failReason = order.failReason,
               !failReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Spacer().frame(height: 4)
                Text("失败原因：\(failReason)")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(noirHex: 0xFF7043))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(noirHex: 0x1E1E1E))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - 工具

/// 状态文案配色（对齐安卓 WithdrawListScreen：退汇/退款优先橙、成功绿、失败橙、处理中琥珀、待处理灰）
private func withdrawOrderStatusStyle(_ order: WithdrawOrder) -> (color: Color, background: Color) {
    if order.manualStatus == "REVERT_PENDING" || order.manualStatus == "REFUND_PENDING" {
        let color = Color(noirHex: 0xFF7043)
        return (color, color.opacity(0.15))
    }
    switch order.status {
    case "SUCCESS":
        let color = Color(noirHex: 0x66BB6A)
        return (color, color.opacity(0.15))
    case "FAILED":
        let color = Color(noirHex: 0xFF7043)
        return (color, color.opacity(0.15))
    case "PROCESSING":
        let color = Color(noirHex: 0xFFB300)
        return (color, color.opacity(0.15))
    default:
        return (Color(noirHex: 0x8C8C8C), Color(noirHex: 0x2A2A2A))
    }
}

/// 后端 LocalDateTime 为毫秒时间戳；非数字/非正数原样展示（对齐安卓 formatOrderTime）
private func formatWithdrawOrderTime(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespaces)
    guard let ms = Int64(trimmed), ms > 0 else { return raw }
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
}

// MARK: - ViewModel

@MainActor
final class WithdrawListViewModel: ObservableObject {

    @Published var orders: [WithdrawOrder] = []
    @Published var isLoading = true

    func load() {
        isLoading = true
        Task {
            defer { isLoading = false }
            do {
                orders = try await WithdrawAPI.withdrawList()
            } catch {
                jjtShowToast(error.localizedDescription)
            }
        }
    }
}
