import SwiftUI

/// 付款确认弹窗的一行明细（对齐安卓 `PaymentRowItem`）
struct PaymentRowItem {
    let label: String
    let value: String
    var note: String? = nil
}

/// 统一付款确认弹窗（对齐安卓 `PaymentConfirmDialog`）：
/// 创建页发布 / 列表「去支付」/ 详情页补差·重试·报名共用；先展示明细与本次合计，
/// 点「确认付款」后再由调用方进入 `PayPasswordGuard` 密码框。
/// `total` 为本次支付合计（兔币），为 0 时调用方不应打开本弹窗。
struct PaymentConfirmDialog: View {

    let lines: [PaymentRowItem]
    let total: Int
    var notice: String? = nil
    var noticeDetail: String? = nil
    let onDismiss: () -> Void
    let onConfirm: () -> Void

    @State private var detailExpanded = false

    init(
        lines: [PaymentRowItem],
        total: Int,
        notice: String? = nil,
        noticeDetail: String? = nil,
        onDismiss: @escaping () -> Void,
        onConfirm: @escaping () -> Void
    ) {
        self.lines = lines
        self.total = total
        self.notice = notice
        self.noticeDetail = noticeDetail
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.65)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("PAYMENT")
                        .font(.system(size: 9))
                        .tracking(2.4)
                        .foregroundStyle(Noir.gold.opacity(0.9))
                    Text("确认付款")
                        .font(.system(size: 22, weight: .bold, design: .serif))
                        .foregroundStyle(Color(red: 0xF4/255, green: 0xEE/255, blue: 0xE8/255))
                }

                VStack(spacing: 0) {
                    ForEach(lines.indices, id: \.self) { idx in
                        PaymentLineRow(item: lines[idx])
                    }
                }
                .padding(.top, 16)

                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)
                    .padding(.top, 12)

                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("本次支付")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text("\(total)")
                        .font(.system(size: 24, weight: .bold, design: .serif))
                        .foregroundStyle(Noir.goldLight)
                    Text(" 兔币")
                        .font(.system(size: 9))
                        .foregroundStyle(Noir.goldLight)
                }
                .padding(.top, 12)

                if let notice, !notice.isEmpty {
                    noticeBox(notice)
                        .padding(.top, 10)
                }

                HStack(spacing: 10) {
                    Button(action: onDismiss) {
                        Text("取消")
                            .font(.system(size: 14, weight: .medium))
                            .tracking(1.1)
                            .foregroundStyle(Noir.goldLight)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 52)
                            .background(Color.white.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Noir.gold.opacity(0.4), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)

                    Button(action: onConfirm) {
                        Text("确认付款")
                            .font(.system(size: 14, weight: .semibold))
                            .tracking(1.1)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 52)
                            .background(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0xB8/255, green: 0x89/255, blue: 0x42/255).opacity(0.95),
                                        Color(red: 0xB8/255, green: 0x89/255, blue: 0x42/255).opacity(0.58)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Color(red: 0xB8/255, green: 0x89/255, blue: 0x42/255).opacity(0.7), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 18)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Noir.hairlineGold, lineWidth: 1)
            )
            .padding(.horizontal, 28)
        }
    }

    private func noticeBox(_ notice: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 6) {
                Text(notice)
                    .font(.system(size: 9))
                    .lineSpacing(5)
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let noticeDetail, !noticeDetail.isEmpty {
                    Button {
                        detailExpanded.toggle()
                    } label: {
                        Text(detailExpanded ? "收起" : "查看详情")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Noir.goldLight)
                    }
                    .buttonStyle(.plain)
                }
            }
            if detailExpanded, let noticeDetail, !noticeDetail.isEmpty {
                ScrollView {
                    Text(noticeDetail)
                        .font(.system(size: 9))
                        .lineSpacing(5)
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 168)
                .padding(.top, 6)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Noir.gold.opacity(0.18), lineWidth: 1)
        )
    }
}

private struct PaymentLineRow: View {

    let item: PaymentRowItem

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.label)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
                if let note = item.note {
                    Text(note)
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
            Spacer(minLength: 8)
            Text(item.value)
                .font(.system(size: 14, weight: .bold, design: .serif))
                .foregroundStyle(Noir.goldLight)
        }
        .padding(.vertical, 5)
    }
}
