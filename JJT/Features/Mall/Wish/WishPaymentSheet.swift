import SwiftUI

/// 心愿回应支付确认层（视觉对齐安卓 `WishPaymentSheet.kt` + v258 `WishPayment` + mall.css 最终覆盖）。
/// 真实交易界面：金额与完成状态均以服务端返回为准。
struct WishPaymentOverlay: View {

    let state: WishPaymentState
    let onDismiss: () -> Void
    let onRetry: () -> Void
    let onConfirm: () -> Void
    let onRecharge: () -> Void

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 18)
    }

    var body: some View {
        ZStack {
            WishColors.overlay
                .ignoresSafeArea()
                .onTapGesture {
                    if !state.submitting { onDismiss() }
                }

            cardPanel
                .padding(.horizontal, 24)
        }
    }

    private var cardPanel: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                LucideIcon(name: "ic_lucide_coins", size: 25, color: WishColors.acidBright)
                Spacer().frame(height: 11)
                titleText
                productNameText
                contentBody
            }
            .padding(.top, 26)
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity)
            .background(WishColors.panel)
            .clipShape(cardShape)
            .overlay(cardShape.stroke(WishColors.acid, lineWidth: 2))
            .wishHardShadow(radius: 18, color: WishColors.paymentShadow, dx: 9, dy: 12)
            .contentShape(cardShape)
            .onTapGesture {}

            closeButton
                .padding(12)
        }
        .frame(maxWidth: 350)
    }

    private var titleText: some View {
        Text("完成这个心愿")
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(WishColors.ink)
            .multilineTextAlignment(.center)
            .lineLimit(1)
    }

    @ViewBuilder
    private var productNameText: some View {
        if let name = state.productName,
           !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Spacer().frame(height: 8)
            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(WishColors.body)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        if state.loading || (!state.showAmounts && state.error == nil) {
            loadingBody
        } else if let errorMessage = state.error {
            errorBody(errorMessage)
        } else {
            amountsBody
        }
    }

    private var loadingBody: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 26)
            WishSpinner(size: 24, color: WishColors.acid)
            Spacer().frame(height: 12)
            Text("正在查询心愿信息与兔币余额…")
                .font(.system(size: 12))
                .foregroundStyle(WishColors.body)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
        }
    }

    private func errorBody(_ message: String) -> some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 22)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(WishColors.danger)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .lineLimit(3)
                .frame(maxWidth: .infinity)
            Spacer().frame(height: 20)
            WishPaymentButton(
                label: "点击重试",
                enabled: !state.submitting,
                loading: false,
                action: onRetry
            )
        }
    }

    private var amountsBody: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 22)
            infoDivider
            amountRow(
                label: "需支付",
                value: state.requiredText,
                valueSize: 18,
                valueColor: WishColors.acidBright
            )
            infoDivider
            amountRow(
                label: "当前余额",
                value: state.balanceText,
                valueSize: 12,
                valueColor: WishColors.ink
            )
            infoDivider
            if let shortfall = state.shortfallText {
                Spacer().frame(height: 14)
                Text(shortfall)
                    .font(.system(size: 12))
                    .foregroundStyle(WishColors.shortfallText)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
            }
            Spacer().frame(height: 20)
            WishPaymentButton(
                label: state.confirmLabel,
                enabled: !state.submitting,
                loading: state.submitting,
                action: state.insufficient ? onRecharge : onConfirm
            )
        }
    }

    private var infoDivider: some View {
        Rectangle()
            .fill(WishColors.infoLine)
            .frame(height: 1)
    }

    private func amountRow(
        label: String,
        value: String,
        valueSize: CGFloat,
        valueColor: Color
    ) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(WishColors.body)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(value)
                .font(.system(size: valueSize, weight: .bold))
                .foregroundStyle(valueColor)
                .lineLimit(1)
        }
        .padding(.vertical, 14)
    }

    private var closeButton: some View {
        Button {
            onDismiss()
        } label: {
            ZStack {
                Circle().fill(WishColors.panelDeep)
                LucideIcon(name: "ic_lucide_x", size: 19, color: WishColors.body)
            }
            .frame(width: 40, height: 40)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(state.submitting)
        .accessibilityLabel("关闭支付确认")
    }
}

private struct WishPaymentButton: View {

    let label: String
    let enabled: Bool
    let loading: Bool
    let action: () -> Void

    var body: some View {
        Button {
            if enabled { action() }
        } label: {
            Group {
                if loading {
                    WishSpinner(size: 16, color: WishColors.bg)
                } else {
                    Text(label)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(WishColors.bg)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(WishColors.acid)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(WishColors.acidBright, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}
