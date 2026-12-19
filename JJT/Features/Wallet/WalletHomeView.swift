import SwiftUI

/// 我的钱包（聚合页）— 对齐安卓 v214 WalletHomeScreen
/// 三账户卡（兔币 / 萝贝 / 我的收益）+ 我的收益双列 + 结算账户 + 签约服务收益结算记录
struct WalletHomeView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = WalletHomeViewModel()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var walletType: String?       // 流水页（nil 关闭）
    @State private var showWithdraw = false
    @State private var showBankCards = false
    @State private var showRecharge = false
    @State private var showWithdrawList = false
    @State private var infoType: WalletInfoType?

    var body: some View {
        ZStack(alignment: .top) {
            Noir.bg.ignoresSafeArea()
            walletAmbient

            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 16)
                        accountsSection
                        settlementAccountSection
                        settlementRecordsSection
                        footerNote
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
                .refreshable { await vm.reload() }
            }
        }
        .onAppear { vm.load() }
        // 从其它页面/后台返回时刷新余额（对齐安卓 LifecycleStartEffect）
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { vm.load() }
        }
        // 流水页
        .fullScreenCover(isPresented: Binding(
            get: { walletType != nil },
            set: { if !$0 { walletType = nil } }
        ), onDismiss: { vm.load() }) {
            if let type = walletType {
                WalletView(walletType: type, onRecharge: { () -> Void in
                    walletType = nil
                    reopenAfterDismiss { showRecharge = true }
                }, onWithdraw: { () -> Void in
                    walletType = nil
                    reopenAfterDismiss { showWithdraw = true }
                })
            }
        }
        .fullScreenCover(isPresented: $showWithdraw, onDismiss: { vm.load() }) {
            WithdrawView()
        }
        .fullScreenCover(isPresented: $showBankCards, onDismiss: { vm.load() }) {
            BankCardView()
        }
        .fullScreenCover(isPresented: $showRecharge, onDismiss: { vm.load() }) {
            CoinRechargeView()
        }
        .fullScreenCover(isPresented: $showWithdrawList, onDismiss: { vm.load() }) {
            WithdrawListView()
        }
        .sheet(item: $infoType) { type in
            WalletInfoSheet(type: type) { infoType = nil }
                .presentationDetents([.height(460)])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
                .presentationBackground(walletARGB(0xFF151013))
        }
        .jjtPageGestures()
    }

    // MARK: - 环境光

    private var walletAmbient: some View {
        RadialGradient(
            colors: [
                walletARGB(0x2EC5773E),
                walletARGB(0x14751C26),
                Color.clear
            ],
            center: UnitPoint(x: 0.95, y: 0),
            startRadius: 0,
            endRadius: 320
        )
        .frame(height: 390)
        .frame(maxWidth: .infinity)
    }

    // MARK: - 顶栏（固定，不随内容滚动）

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

            Spacer().frame(width: 12)

            Text("我的钱包")
                .font(.system(size: 17, weight: .bold, design: .serif))
                .foregroundStyle(Noir.ivory)

            Spacer().frame(width: 10)

            Text("WALLET")
                .font(.system(size: 9, design: .serif))
                .italic()
                .tracking(2.2)
                .foregroundStyle(.white.opacity(0.25))
                .padding(.bottom, 2)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .background(Noir.bg)
    }

    // MARK: - 三账户卡

    private var accountsSection: some View {
        VStack(spacing: 13) {
            WalletAccountCard(
                title: "兔币账户",
                icon: "ic_lucide_rabbit",
                gradient: [walletARGB(0x2989502E), walletARGB(0x4D2E1A19), walletARGB(0x8C120F10)],
                glow: walletARGB(0x21DB904E),
                onClick: { walletType = "rabbit_coin" },
                trailing: { WalletCardChevron() }
            ) {
                balanceRow(
                    label: "兔币余额",
                    value: walletFormatCount(vm.user?.freeCoin),
                    unit: "兔币",
                    valueColor: walletARGB(0xFFF3CF9E)
                )
                WalletRuleLink(text: "仅限平台内消费 · 查看说明") {
                    infoType = .rabbit
                }
            }

            WalletAccountCard(
                title: "萝贝账户",
                icon: "ic_lucide_carrot",
                gradient: [walletARGB(0x26693D4B), walletARGB(0x472A191E), walletARGB(0x8C120F11)],
                glow: walletARGB(0x1FDB904E),
                onClick: { walletType = "radish_coin" },
                trailing: { WalletCardChevron() }
            ) {
                balanceRow(
                    label: "萝贝余额",
                    value: walletFormatCount(vm.user?.giftCoin),
                    unit: "萝贝",
                    valueColor: walletARGB(0xFFE9C4C6)
                )
                WalletRuleLink(text: "完成任务获得 · 查看说明") {
                    infoType = .radish
                }
            }

            WalletAccountCard(
                title: "我的收益",
                icon: "ic_lucide_wallet",
                gradient: [walletARGB(0x368B482A), walletARGB(0x4F41201C), walletARGB(0x8F141011)],
                glow: walletARGB(0x24DB904E),
                onClick: { walletType = "earnings" },
                trailing: {
                    Text("申请提现")
                        .font(.system(size: 10))
                        .tracking(0.5)
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .overlay(Capsule().stroke(Noir.gold.opacity(0.42), lineWidth: 1))
                        .contentShape(Capsule())
                        .onTapGesture { showWithdraw = true }
                }
            ) {
                earningsRow(
                    available: walletFormatYuan(vm.user?.earnings),
                    withdrawn: walletFormatYuanFen(vm.withdrawnCents)
                )
                WalletRuleLink(text: "仅限签约服务指定场景提现 · 查看规则") {
                    infoType = .earnings
                }
            }
        }
    }

    private func balanceRow(label: String, value: String, unit: String, valueColor: Color) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(walletARGB(0x73F1DCC8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 4)
            Text(value)
                .font(.system(size: 27, weight: .medium, design: .serif))
                .tracking(-0.3)
                .foregroundStyle(valueColor)
            Spacer().frame(width: 6)
            Text(unit)
                .font(.system(size: 10))
                .foregroundStyle(walletARGB(0x73EFD1B1))
                .padding(.bottom, 4)
        }
        .padding(.top, 18)
    }

    private func earningsRow(available: String, withdrawn: String) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("可提现")
                    .font(.system(size: 10))
                    .foregroundStyle(walletARGB(0x73F1DCC8))
                Spacer().frame(height: 7)
                Text(available)
                    .font(.system(size: 22, weight: .medium, design: .serif))
                    .foregroundStyle(walletARGB(0xFFF2D2A7))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(walletARGB(0x17F0D3B4))
                .frame(width: 1, height: 44)

            VStack(alignment: .leading, spacing: 0) {
                Text("已提现")
                    .font(.system(size: 10))
                    .foregroundStyle(walletARGB(0x73F1DCC8))
                Spacer().frame(height: 7)
                Text(withdrawn)
                    .font(.system(size: 22, weight: .medium, design: .serif))
                    .foregroundStyle(walletARGB(0xFFF2D2A7))
            }
            .padding(.leading, 19)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 18)
    }

    // MARK: - 结算账户

    private var settlementAccountSection: some View {
        VStack(spacing: 0) {
            sectionHeader("结算账户", "CARDS") {
                Button { showBankCards = true } label: {
                    HStack(spacing: 3) {
                        LucideIcon(name: "ic_lucide_plus", size: 12, color: Noir.gold)
                        Text("添加")
                            .font(.system(size: 11))
                            .foregroundStyle(Noir.goldText)
                    }
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 10) {
                if vm.isLoading {
                    ProgressView()
                        .tint(Noir.gold)
                        .frame(width: 22, height: 22)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                } else if vm.cards.isEmpty {
                    Text("暂未绑定银行卡")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.3))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .multilineTextAlignment(.center)
                } else {
                    ForEach(vm.cards) { card in
                        WalletBankCardRow(card: card) { showBankCards = true }
                    }
                }
            }
            .padding(.top, 10)
        }
    }

    // MARK: - 签约服务收益结算记录

    private var settlementRecordsSection: some View {
        let rows = Array(vm.withdrawals.prefix(5))
        return VStack(spacing: 0) {
            sectionHeader("签约服务收益结算记录", nil) { EmptyView() }

            Button { showWithdrawList = true } label: {
                VStack(spacing: 0) {
                    if rows.isEmpty {
                        Text("暂无结算记录")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.3))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .multilineTextAlignment(.center)
                    } else {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, order in
                            WalletSettlementRecordRow(order: order)
                            if index < rows.count - 1 {
                                Rectangle()
                                    .fill(Color.white.opacity(0.05))
                                    .frame(height: 1)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity)
                .background(walletGlassGradient)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Noir.gold.opacity(0.18), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.top, 10)
        }
    }

    // MARK: - 底部说明

    private var footerNote: some View {
        Text("兔币、萝贝属于平台内权益，不存在兑现通道；我的收益仅来自平台签约服务指定场景，单独结算。")
            .font(.system(size: 10))
            .lineSpacing(6)
            .foregroundStyle(walletARGB(0x61EDD6BF))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 27)
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
    }

    // MARK: - 通用

    private func sectionHeader<Action: View>(
        _ title: String,
        _ en: String? = nil,
        @ViewBuilder action: () -> Action
    ) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundStyle(Noir.ivory)
            if let en, !en.isEmpty {
                Spacer().frame(width: 10)
                Text(en)
                    .font(.system(size: 9, design: .serif))
                    .italic()
                    .tracking(2.2)
                    .foregroundStyle(.white.opacity(0.25))
                    .padding(.bottom, 2)
            }
            Spacer(minLength: 0)
            action()
        }
        .padding(.top, 26)
    }

    /// 等 cover 关闭动画结束再打开下一个页面
    private func reopenAfterDismiss(_ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: action)
    }
}

// MARK: - 账户卡组件

private struct WalletAccountCard<Trailing: View, Content: View>: View {

    let title: String
    let icon: String
    let gradient: [Color]
    let glow: Color
    let onClick: () -> Void
    let trailing: Trailing
    let content: Content

    init(
        title: String,
        icon: String,
        gradient: [Color],
        glow: Color,
        onClick: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.gradient = gradient
        self.glow = glow
        self.onClick = onClick
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // 右上角柔光
            Ellipse()
                .fill(RadialGradient(
                    colors: [glow, Color.clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: 70
                ))
                .frame(width: 150, height: 140)
                .offset(x: 45, y: -60)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(walletARGB(0x09FFE8CC))
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(walletARGB(0x24E9C295), lineWidth: 1)
                        LucideIcon(name: icon, size: 18, color: walletARGB(0xFFDFB783))
                    }
                    .frame(width: 34, height: 34)

                    Spacer().frame(width: 10)

                    Text(title)
                        .font(.system(size: 14, weight: .semibold, design: .serif))
                        .tracking(0.8)
                        .foregroundStyle(walletARGB(0xFFF5E9DD))

                    Spacer(minLength: 0)

                    trailing
                }
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 17)
        }
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(walletARGB(0x26EECDAE), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 24))
        .onTapGesture { onClick() }
    }
}

private struct WalletCardChevron: View {
    var body: some View {
        LucideIcon(name: "ic_lucide_chevron_right", size: 15, color: .white.opacity(0.25))
    }
}

private struct WalletRuleLink: View {
    let text: String
    let onClick: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(walletARGB(0x14F1D5B8))
                .frame(maxWidth: .infinity)
                .frame(height: 1)

            HStack(spacing: 2) {
                Text(text)
                    .font(.system(size: 10))
                    .foregroundStyle(walletARGB(0x94E8C197))
                LucideIcon(name: "ic_lucide_chevron_right", size: 12, color: walletARGB(0x94E8C197))
                Spacer(minLength: 0)
            }
            .padding(.top, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { onClick() }
        }
        .padding(.top, 14)
    }
}

private struct WalletBankCardRow: View {
    let card: BankCardInfo
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [walletARGB(0xFF3D2B0E), walletARGB(0xFF140D04)],
                            center: .center,
                            startRadius: 0,
                            endRadius: 28
                        ))
                        .frame(width: 40, height: 40)
                        .overlay(Circle().stroke(Noir.goldLight.opacity(0.5), lineWidth: 1))
                    LucideIcon(name: "ic_lucide_landmark", size: 16, color: Noir.goldLight)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(card.bankName ?? "银行卡")
                            .font(.system(size: 13.5))
                            .foregroundStyle(Noir.ivory)
                        Text("储蓄卡")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.35))
                        if card.isDefault == true {
                            Text("默认")
                                .font(.system(size: 8))
                                .foregroundStyle(Noir.goldLight)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Noir.gold.opacity(0.15))
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(Noir.gold.opacity(0.4), lineWidth: 1))
                        }
                    }
                    Text("**** **** **** \(card.cardNo?.suffix(4) ?? "----")")
                        .font(.system(size: 12, design: .serif))
                        .tracking(1.5)
                        .foregroundStyle(.white.opacity(0.5))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                LucideIcon(name: "ic_lucide_chevron_right", size: 15, color: .white.opacity(0.25))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(walletGlassGradient)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Noir.gold.opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct WalletSettlementRecordRow: View {
    let order: WithdrawOrder

    var body: some View {
        HStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_receipt", size: 16, color: Noir.gold.opacity(0.7))

            Spacer().frame(width: 12)

            VStack(alignment: .leading, spacing: 0) {
                Text(walletFormatYuanFen(order.actualAmount ?? order.amount ?? 0))
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(Noir.ivory)
                Spacer().frame(height: 2)
                Text(formatWalletTime(order.createTime))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.35))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(walletSettlementStatusText(order.status))
                .font(.system(size: 11))
                .foregroundStyle(order.status == "SUCCESS" ? Noir.goldLight.opacity(0.9) : Noir.crimsonHot)
        }
        .padding(.vertical, 14)
    }
}

private func walletSettlementStatusText(_ status: String?) -> String {
    switch status {
    case "SUCCESS": return "已结算"
    case "FAILED": return "失败"
    default: return "待结算"
    }
}

// MARK: - 账户说明弹层

private enum WalletInfoType: String, Identifiable {
    case rabbit, radish, earnings
    var id: String { rawValue }
}

private struct WalletInfoCopy {
    let title: String
    let body: String
}

private func walletInfoCopy(_ type: WalletInfoType) -> WalletInfoCopy {
    switch type {
    case .rabbit:
        return WalletInfoCopy(
            title: "兔币账户说明",
            body: "兔币可用于 APP 内购买助力道具、赠送礼物、解锁付费内容、商城及线下门店核销消费。接收方仅收入兔币，不转化为收益，不可提现或兑换现金。兔币不可转让交易。"
        )
    case .radish:
        return WalletInfoCopy(
            title: "萝贝账户说明",
            body: "萝贝是平台活动奖励，可参与平台限定活动、兑换专属礼品；萝贝不可提现、不可兑换现金，与兔币、收益不互通。"
        )
    case .earnings:
        return WalletInfoCopy(
            title: "我的收益账户说明",
            body: "仅限平台签约服务人员在指定服务场景产生的收益可申请提现；礼物、帖子及其他兔币支付场景均只收入兔币。签约服务收益按约定周期结算，平台依法代扣个税；本账户资金无法由兔币、萝贝转换而来。提现将于 1-3 个工作日内到账。"
        )
    }
}

private struct WalletInfoSheet: View {
    let type: WalletInfoType
    let onDismiss: () -> Void

    private var copy: WalletInfoCopy { walletInfoCopy(type) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(walletARGB(0x17C88048))
                Circle().stroke(walletARGB(0x52E7BC8C), lineWidth: 1)
                LucideIcon(name: "ic_lucide_wallet", size: 22, color: walletARGB(0xFFE5BC8B))
            }
            .frame(width: 48, height: 48)

            Spacer().frame(height: 15)

            Text(copy.title)
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .tracking(1.5)
                .foregroundStyle(walletARGB(0xFFF8ECDF))

            Spacer().frame(height: 17)

            Rectangle()
                .fill(walletARGB(0x17EFD1B3))
                .frame(maxWidth: .infinity)
                .frame(height: 1)

            Text(copy.body)
                .font(.system(size: 12))
                .lineSpacing(10)
                .foregroundStyle(walletARGB(0xADF8E6D5))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 17)

            Rectangle()
                .fill(walletARGB(0x17EFD1B3))
                .frame(maxWidth: .infinity)
                .frame(height: 1)

            Spacer().frame(height: 20)

            Button { onDismiss() } label: {
                Text("我知道了")
                    .font(.system(size: 13))
                    .tracking(1.5)
                    .foregroundStyle(walletARGB(0xFFFFF1E2))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(LinearGradient(
                        colors: [walletARGB(0xA694432B), walletARGB(0xAD5E2422)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(walletARGB(0x4DEFC597), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 30)
    }
}

// MARK: - 工具

/// ARGB 十六进制（对齐安卓 Color(0xAARRGGBB)）
private func walletARGB(_ hex: UInt32) -> Color {
    Color(noirHex: hex & 0xFFFFFF, alpha: Double((hex >> 24) & 0xFF) / 255.0)
}

private var walletGlassGradient: LinearGradient {
    LinearGradient(
        colors: [walletARGB(0xEB1A1A20), walletARGB(0xF50C0C10)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

private func walletFormatDecimal(_ value: Double, fractionDigits: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.minimumFractionDigits = fractionDigits
    formatter.maximumFractionDigits = fractionDigits
    formatter.usesGroupingSeparator = true
    return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.\(fractionDigits)f", value)
}

/// 千分位整数（兔币 / 萝贝，对齐安卓 NumberFormat.getIntegerInstance）
private func walletFormatCount(_ value: Int?) -> String {
    walletFormatDecimal(Double(value ?? 0), fractionDigits: 0)
}

/// 元金额（后端 earnings 为元，对齐安卓 formatYuan）
private func walletFormatYuan(_ value: FlexibleDecimal?) -> String {
    let raw = value?.value.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let number = Double(raw) ?? 0
    return "¥" + walletFormatDecimal(number, fractionDigits: 2)
}

/// 分金额转元（对齐安卓 formatYuanFen）
private func walletFormatYuanFen(_ cents: Int64) -> String {
    "¥" + walletFormatDecimal(Double(cents) / 100.0, fractionDigits: 2)
}

// MARK: - 工具（钱包模块内共用）

/// 分 → 元（两位小数）
func fenToYuan(_ fen: Int64) -> String {
    String(format: "%.2f", Double(fen) / 100.0)
}

/// 后端时间：毫秒时间戳字符串 → yyyy-MM-dd；非纯数字原样截取前 10 位
func formatWalletTime(_ raw: String?) -> String {
    guard let raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return "" }
    let trimmed = raw.trimmingCharacters(in: .whitespaces)
    if let ms = Int64(trimmed), ms > 0 {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
    }
    return String(trimmed.prefix(10))
}

// MARK: - ViewModel

@MainActor
final class WalletHomeViewModel: ObservableObject {

    @Published var isLoading = true
    @Published var user: UserInfoResp?
    @Published var cards: [BankCardInfo] = []
    @Published var withdrawals: [WithdrawOrder] = []

    /// 已提现 = 成功提现单实际到账合计（对齐安卓 WalletHomeScreen：actualAmount ?: amount ?: 0）
    var withdrawnCents: Int64 {
        withdrawals
            .filter { $0.status == "SUCCESS" }
            .reduce(Int64(0)) { $0 + ($1.actualAmount ?? $1.amount ?? 0) }
    }

    /// 三路并行，单项失败静默（对齐安卓 WalletHomeViewModel.load）
    func load() {
        Task { await reload() }
    }

    func reload() async {
        async let userTask = UserAPI.getUserInfo()
        async let cardsTask = WithdrawAPI.cards()
        async let listTask = WithdrawAPI.withdrawList()
        let loadedUser = try? await userTask
        let loadedCards = (try? await cardsTask) ?? []
        let loadedOrders = (try? await listTask) ?? []
        user = loadedUser
        cards = loadedCards
        withdrawals = loadedOrders
        isLoading = false
    }
}
