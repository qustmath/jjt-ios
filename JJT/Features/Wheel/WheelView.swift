import SwiftUI
import UIKit
import Foundation

/// 幸运抽奖 v2（对齐安卓 WheelScreen / WheelViewModel / WheelPageState）
struct WheelView: View {

    var onBack: (() -> Void)? = nil

    init(onBack: (() -> Void)? = nil) {
        self.onBack = onBack
    }

    @StateObject private var vm = WheelViewModel()
    @StateObject private var payGuard = PayPasswordGuard()
    @Environment(\.dismiss) private var dismiss

    @State private var showRecharge = false
    @State private var showPaySettings = false
    @State private var redeemOrderId: Int64?
    @State private var keyboardVisible = false
    /// 关掉浮层时状态里已经没有浮层了，沿用最后一个浮层的淡出时长恢复
    @State private var lastOverlayFadeSeconds: Double = 0.25

    private var hasChildCover: Bool {
        showRecharge || showPaySettings || redeemOrderId != nil
    }

    private func handleBack() {
        if let onBack = onBack {
            onBack()
        } else {
            dismiss()
        }
    }

    var body: some View {
        GeometryReader { geo in
            let insets = WheelSafeArea.insets
            let state = vm.state
            let fadeMs = state.fullScreenOverlayFadeMs
            let fadeSeconds = fadeMs > 0 ? Double(fadeMs) / 1000 : lastOverlayFadeSeconds
            let contentAlpha: Double = state.hasFullScreenOverlay ? 0 : 1
            ZStack {
                // 页面底色渐变（无背景图时只保留这层）
                LinearGradient(
                    colors: [WheelPalette.pageTop, WheelPalette.pageBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: geo.size.width, height: geo.size.height)

                // 第一层：背景（清晰版 / 磨砂版交叉淡入）
                WheelBackground(
                    cover: state.cover,
                    blurred: state.hasFullScreenOverlay,
                    fadeDuration: fadeSeconds
                )
                .frame(width: geo.size.width, height: geo.size.height)

                // 第二层：页面内容；有全屏浮层时淡出到看不见
                Group {
                    switch state.phase {
                    case .loading:
                        WheelLoadingContent(onBack: handleBack, topInset: insets.top)
                    case .failed(let message):
                        WheelFailedContent(
                            message: message,
                            onBack: handleBack,
                            onRetry: { vm.refresh() },
                            topInset: insets.top
                        )
                    case .noActivity:
                        WheelNoActivityContent(onBack: handleBack, topInset: insets.top)
                    default:
                        WheelActivityContent(
                            state: state,
                            compact: geo.size.width <= 350,
                            topInset: insets.top,
                            bottomInset: insets.bottom,
                            onBack: handleBack,
                            onDraw: { count in vm.requestDraw(count: count) },
                            onOpenExchange: { type in vm.openExchange(type: type) },
                            onShare: { vm.share() },
                            onOpenDrawer: { drawer in vm.openDrawer(drawer) }
                        )
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .opacity(contentAlpha)
                .allowsHitTesting(!state.hasFullScreenOverlay)
                .animation(.easeInOut(duration: fadeSeconds), value: state.hasFullScreenOverlay)

                // 第三层：浮层
                WheelExchangeSheetHost(
                    sheet: state.exchangeSheet,
                    bottomInset: keyboardVisible ? 0 : insets.bottom,
                    onClose: { vm.closeExchange() },
                    onInput: { raw in vm.setExchangeInput(raw: raw) },
                    onStep: { delta in vm.stepExchange(delta: delta) },
                    onMax: { vm.applyMaxExchange() },
                    onQuick: { quick in vm.selectQuickExchange(quick: quick) },
                    onConfirm: { confirmExchange() },
                    onRecharge: { openRecharge() }
                )
                .allowsHitTesting(state.exchangeSheet != nil)
                .zIndex(10)

                if let stage = state.draw {
                    WheelDrawLayer(stage: stage, onSkip: { vm.skipDraw() })
                        .zIndex(20)
                }

                WheelResultModalHost(
                    result: state.result,
                    onClose: { vm.closeResult() },
                    onDrawAgain: { vm.drawAgain() }
                )
                .allowsHitTesting(state.result != nil)
                .zIndex(30)

                WheelDrawerHost(
                    drawer: state.drawer,
                    prizes: state.prizes,
                    records: state.records,
                    rules: state.rules,
                    topInset: insets.top,
                    bottomInset: insets.bottom,
                    onClose: { vm.closeDrawer() },
                    onLoadMore: { vm.loadMoreRecords() },
                    onGoRedeem: { orderId in redeemOrderId = orderId }
                )
                .allowsHitTesting(state.drawer != nil)
                .zIndex(40)

                WheelToastHost(toast: state.toast)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .zIndex(50)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea(.container, edges: .all)
        .background(WheelPalette.pageBottom)
        .jjtPageGestures()
        .payPasswordGuard(payGuard, onNeedSetPassword: { showPaySettings = true })
        .fullScreenCover(isPresented: $showRecharge, onDismiss: {
            if vm.consumeRechargeReturn() {
                vm.refreshKeepingContent()
            }
        }) {
            CoinRechargeView()
        }
        .fullScreenCover(isPresented: $showPaySettings) {
            PayPasswordSettingsView()
        }
        .fullScreenCover(isPresented: Binding(
            get: { redeemOrderId != nil },
            set: { if !$0 { redeemOrderId = nil } }
        )) {
            if let orderId = redeemOrderId {
                OrderDetailView(orderId: orderId)
            }
        }
        .onChange(of: vm.state.fullScreenOverlayFadeMs) { _, ms in
            if ms > 0 {
                lastOverlayFadeSeconds = Double(ms) / 1000
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
        .onDisappear {
            // 子页面（充值/支付密码设置/订单详情）覆盖本页时不移除当前内容与任务
            if !hasChildCover {
                vm.cancelAllTasks()
            }
        }
    }

    private func confirmExchange() {
        guard let sheet = vm.state.exchangeSheet else { return }
        if sheet.kind == .coin {
            payGuard.require { pwd in
                try await vm.exchangeCoin(payPassword: pwd)
            }
        } else {
            vm.exchangeRadish()
        }
    }

    private func openRecharge() {
        vm.onRechargeOpened()
        showRecharge = true
    }
}

// MARK: - 背景

private struct WheelBackground: View {
    let cover: String?
    let blurred: Bool
    let fadeDuration: Double

    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                if let image = image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: geo.size.width)
                        .opacity(blurred ? 0 : 1)
                        .animation(.easeInOut(duration: fadeDuration), value: blurred)
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: geo.size.width)
                        .blur(radius: 18)
                        .opacity(blurred ? 1 : 0)
                        .animation(.easeInOut(duration: fadeDuration), value: blurred)
                }
                if wheelNonBlank(cover) != nil {
                    LinearGradient(
                        stops: [
                            .init(color: WheelPalette.dimColor.opacity(0.78), location: 0),
                            .init(color: WheelPalette.dimColor.opacity(0.12), location: 0.20),
                            .init(color: WheelPalette.dimColor.opacity(0), location: 0.40),
                            .init(color: WheelPalette.dimColor.opacity(0.78), location: 0.74),
                            .init(color: WheelPalette.dimColor.opacity(0.96), location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(width: geo.size.width, height: geo.size.height)

                    WheelWarmGlow()
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .clipped()
        }
        .task(id: cover) {
            image = nil
            let loaded = await wheelLoadUIImage(cover)
            if !Task.isCancelled {
                image = loaded
            }
        }
        .allowsHitTesting(false)
    }
}

/// 中心暖光：中心 50% 42%，尺寸 110% × 60%，rgba(255,120,90,.12) → 透明（62% 处）
private struct WheelWarmGlow: View {
    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let center = CGPoint(x: size.width / 2, y: size.height * 0.42)
            let radius = size.width * 0.55
            guard radius > 0 else { return }
            let verticalScale = (size.height * 0.30) / radius
            context.translateBy(x: center.x, y: center.y)
            context.scaleBy(x: 1, y: verticalScale == 0 ? 1 : verticalScale)
            context.translateBy(x: -center.x, y: -center.y)
            let gradient = Gradient(stops: [
                .init(color: Color(wheelRGB: 0xFF785A, opacity: 0.12), location: 0),
                .init(color: Color(wheelRGB: 0xFF785A, opacity: 0), location: 0.62),
            ])
            let rect = CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )
            context.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(gradient, center: center, startRadius: 0, endRadius: radius)
            )
        }
    }
}

// MARK: - 加载中 / 失败 / 无活动

private struct WheelLoadingContent: View {
    let onBack: () -> Void
    let topInset: CGFloat

    var body: some View {
        ZStack {
            WheelBackButton(onBack: onBack)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 10)
                .padding(.top, topInset + 8)
            ProgressView()
                .progressViewStyle(.circular)
                .tint(WheelPalette.textMain)
                .frame(width: 28, height: 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct WheelFailedContent: View {
    let message: String
    let onBack: () -> Void
    let onRetry: () -> Void
    let topInset: CGFloat

    var body: some View {
        ZStack {
            WheelBackButton(onBack: onBack)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 10)
                .padding(.top, topInset + 8)
            VStack(spacing: 0) {
                Text("加载失败")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(WheelPalette.textMain)
                Spacer().frame(height: 6)
                Text(message)
                    .font(.system(size: 12))
                    .lineSpacing(12 * 0.4)
                    .foregroundStyle(WheelPalette.textWeak)
                    .multilineTextAlignment(.center)
                Spacer().frame(height: 18)
                WheelRetryButton(onRetry: onRetry)
            }
            .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct WheelNoActivityContent: View {
    let onBack: () -> Void
    let topInset: CGFloat

    var body: some View {
        ZStack {
            WheelBackButton(onBack: onBack)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 10)
                .padding(.top, topInset + 8)
            Text("活动暂未开放")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(WheelPalette.textSub)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct WheelRetryButton: View {
    let onRetry: () -> Void

    var body: some View {
        Button(action: onRetry) {
            Text("重试")
                .font(.system(size: 14, weight: .heavy))
                .tracking(1)
                .foregroundStyle(.white)
                .frame(width: 140, height: 44)
                .background(WheelPalette.primaryGradient)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(wheelARGB: 0x99FFD696), lineWidth: 1))
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color(wheelARGB: 0x59FFFFFF))
                        .frame(height: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.5), radius: 8, x: 0, y: 6)
        }
        .buttonStyle(.plain)
    }
}

private struct WheelBackButton: View {
    let onBack: () -> Void

    var body: some View {
        Button(action: onBack) {
            LucideIcon(name: "ic_lucide_chevron_left", size: 18, color: .white.opacity(0.7))
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.05))
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回")
    }
}

// MARK: - 主界面

private struct WheelActivityContent: View {
    let state: WheelPageState
    let compact: Bool
    let topInset: CGFloat
    let bottomInset: CGFloat
    let onBack: () -> Void
    let onDraw: (Int) -> Void
    let onOpenExchange: (String) -> Void
    let onShare: () -> Void
    let onOpenDrawer: (WheelDrawer) -> Void

    var body: some View {
        ZStack {
            // 顶部：余额胶囊 + 标题
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    WheelBalanceCapsule(label: "萝贝", value: state.radishBalance)
                    WheelBalanceCapsule(label: "兔币", value: state.rabbitCoinBalance)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 52)
                .padding(.trailing, 10)
                .frame(height: 24)

                WheelTitleView(
                    text: state.title,
                    fontSize: compact ? 23 : 26,
                    tracking: compact ? 4 : 6
                )
                .padding(.top, 1)
                .padding(.horizontal, 52)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .padding(.top, topInset + 8)
            .frame(maxHeight: .infinity, alignment: .top)

            // 返回按钮单独叠在左侧，保持标题与设计稿的垂直位置不变
            WheelBackButton(onBack: onBack)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 10)
                .padding(.top, topInset + 8)

            // 右上角入口栏：奖品 / 记录 / 规则
            VStack(spacing: 6) {
                WheelRailButton(
                    iconName: "ic_lucide_gift",
                    label: "奖品",
                    selected: state.drawer == .prize,
                    onClick: { onOpenDrawer(.prize) }
                )
                WheelRailButton(
                    iconName: "ic_lucide_clock",
                    label: "记录",
                    selected: state.drawer == .record,
                    onClick: { onOpenDrawer(.record) }
                )
                WheelRailButton(
                    iconName: "ic_lucide_scroll_text",
                    label: "规则",
                    selected: state.drawer == .rule,
                    onClick: { onOpenDrawer(.rule) }
                )
            }
            .padding(.top, topInset + 36)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

            // 底部操作区：保底卡 → 抽奖按钮 → 次数/状态行 → 获取次数栏
            VStack(spacing: 0) {
                if let pity = state.pity {
                    WheelPityCard(pity: pity)
                    Spacer().frame(height: 9)
                }

                HStack(spacing: 10) {
                    WheelDrawButton(
                        state: state.singleDraw,
                        primary: false,
                        onTap: { onDraw(1) }
                    )
                    if let ten = state.tenDraw {
                        WheelDrawButton(
                            state: ten,
                            primary: true,
                            onTap: { onDraw(10) }
                        )
                    }
                }

                Spacer().frame(height: 9)

                switch state.phase {
                case .notStarted(let startTime):
                    WheelStatusLine(text: wheelNotStartedText(startTime))
                case .ended(_):
                    WheelStatusLine(text: "活动已结束")
                default:
                    WheelChancesRow(chances: state.chances, totalDraws: state.totalDraws)
                }

                if !state.sources.isEmpty {
                    Spacer().frame(height: 9)
                    HStack(spacing: 8) {
                        ForEach(Array(state.sources.enumerated()), id: \.offset) { _, source in
                            WheelSourceButton(
                                source: source,
                                sharing: state.sharing,
                                compact: compact,
                                onTap: {
                                    switch source.type {
                                    case "radish", "coin":
                                        onOpenExchange(source.type)
                                    case "share":
                                        onShare()
                                    default:
                                        break
                                    }
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, bottomInset + 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private func wheelNotStartedText(_ startTime: Int64?) -> String {
    if let startTime {
        return "活动未开始 · \(formatWheelTime(startTime)) 开始"
    }
    return "活动未开始"
}

private struct WheelBalanceCapsule: View {
    let label: String
    let value: Int64

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(WheelPalette.textWeak)
                .lineLimit(1)
            Text("\(value)")
                .font(.system(size: 12.5, weight: .heavy))
                .foregroundStyle(WheelPalette.textMain)
                .monospacedDigit()
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(WheelPalette.glass66)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(WheelPalette.strokeWarm, lineWidth: 1))
    }
}

/// 标题：26/900、字距 6，1px 描边在填充之下，三层投影
private struct WheelTitleView: View {
    let text: String
    let fontSize: CGFloat
    let tracking: CGFloat

    private static let outlineOffsets: [CGPoint] = [
        CGPoint(x: -1, y: 0), CGPoint(x: 1, y: 0),
        CGPoint(x: 0, y: -1), CGPoint(x: 0, y: 1),
        CGPoint(x: -0.7, y: -0.7), CGPoint(x: 0.7, y: -0.7),
        CGPoint(x: -0.7, y: 0.7), CGPoint(x: 0.7, y: 0.7),
    ]

    var body: some View {
        let base = Text(text)
            .font(.system(size: fontSize, weight: .black))
            .tracking(tracking)
            .lineLimit(1)
            .truncationMode(.tail)
            .multilineTextAlignment(.center)
        ZStack {
            base.foregroundColor(Color(wheelARGB: 0xA6000000))
                .offset(y: 6)
                .blur(radius: 8)
            base.foregroundColor(Color(wheelARGB: 0x80FF6054))
                .blur(radius: 10)
            base.foregroundColor(Color(wheelARGB: 0xFF470B13))
                .offset(y: 2)
            ForEach(Array(Self.outlineOffsets.enumerated()), id: \.offset) { _, point in
                base.foregroundColor(WheelPalette.titleStroke)
                    .offset(x: point.x, y: point.y)
            }
            base.foregroundColor(WheelPalette.titleFill)
        }
        .frame(maxWidth: .infinity)
        .frame(height: fontSize * 1.4)
    }
}

private struct WheelRailButton: View {
    let iconName: String
    let label: String
    let selected: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 2) {
                LucideIcon(name: iconName, size: 15, color: Color(wheelRGB: 0xF6E2DA))
                Text(label)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(wheelRGB: 0xF6E2DA))
                    .lineLimit(1)
            }
            .frame(width: 44)
            .padding(.top, 6)
            .padding(.bottom, 5)
            .background(selected ? Color(wheelRGB: 0xBE2830, opacity: 0.5) : WheelPalette.glass62)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(selected ? Color(wheelRGB: 0xFFCEAA, opacity: 0.55) : WheelPalette.strokeWarm, lineWidth: 1)
            )
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.white.opacity(0.1))
                    .frame(height: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(color: .black.opacity(0.45), radius: 6, x: 0, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 保底卡

private struct WheelPityCard: View {
    let pity: WheelPityView

    private var dotColor: Color {
        if let configured = wheelParseHexColor(pity.colorHex) { return configured }
        switch pity.tier {
        case "ur": return WheelPalette.tierUr
        case "ssr": return WheelPalette.tierSsr
        case "sr": return WheelPalette.tierSr
        default: return WheelPalette.textMain
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: dotColor.opacity(0.9), radius: 4)
                Spacer().frame(width: 6)
                Text("大奖保底")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(WheelPalette.textSub)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text("\(pity.pos)")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(WheelPalette.textMain)
                    .monospacedDigit()
                Text(" / \(pity.end)")
                    .font(.system(size: 11.5, weight: .heavy))
                    .foregroundStyle(WheelPalette.textMain)
                    .monospacedDigit()
            }

            Spacer().frame(height: 6)

            WheelPityBar(fill: pity.fill, tier: pity.tier, colorHex: pity.colorHex)

            Spacer().frame(height: 5)

            Text(pity.hint)
                .font(.system(size: 10.5))
                .foregroundStyle(WheelPalette.textWeak)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 11)
        .padding(.trailing, 11)
        .padding(.top, 8)
        .padding(.bottom, 9)
        .background(WheelPalette.glass72)
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(WheelPalette.strokeWarm, lineWidth: 1))
    }
}

private struct WheelPityBar: View {
    let fill: CGFloat
    let tier: String
    let colorHex: String?

    private var gradient: LinearGradient {
        if let configured = wheelParseHexColor(colorHex) {
            return LinearGradient(
                colors: [configured.opacity(0.65), configured],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        let colors: [Color]
        switch tier {
        case "ur":
            colors = [Color(wheelRGB: 0xE3A51C), Color(wheelRGB: 0xFFF0B8)]
        case "ssr":
            colors = [Color(wheelRGB: 0x9A5CF0), Color(wheelRGB: 0xE2B6FF)]
        default:
            colors = [Color(wheelRGB: 0x4F9DFF), Color(wheelRGB: 0x93D2FF)]
        }
        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.white.opacity(0.1))
                RoundedRectangle(cornerRadius: 6)
                    .fill(gradient)
                    .frame(width: max(0, geo.size.width * fill), height: 10)
                    .animation(
                        .timingCurve(0.3, 1.3, 0.5, 1, duration: 0.45),
                        value: fill
                    )
            }
        }
        .frame(height: 10)
    }
}

// MARK: - 抽奖按钮

private struct WheelDrawButton: View {
    let state: WheelDrawButtonState
    let primary: Bool
    let onTap: () -> Void

    private var backgroundColors: [Color] {
        if primary {
            return [WheelPalette.primaryTop, WheelPalette.primaryBottom]
        }
        return [Color(wheelARGB: 0xC7541C20), Color(wheelARGB: 0xDB220B0E)]
    }

    var body: some View {
        Button(action: onTap) {
            Text(state.label)
                .font(.system(size: 19, weight: .black))
                .tracking(2)
                .foregroundStyle(.white)
                .lineLimit(1)
                .shadow(color: Color(wheelARGB: 0xCC3C0A0E), radius: 0, x: 0, y: 1)
                .shadow(color: Color(wheelARGB: 0x73000000), radius: 4, x: 0, y: 2)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(
                    ZStack {
                        LinearGradient(
                            colors: backgroundColors,
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(primary ? Color(wheelARGB: 0x73FFFFFF) : Color(wheelARGB: 0x38FFFFFF))
                                .frame(height: 1)
                            Spacer(minLength: 0)
                            LinearGradient(
                                colors: [
                                    .clear,
                                    primary ? Color(wheelARGB: 0x2E000000) : Color(wheelARGB: 0x33000000),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 16)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 15)
                        .stroke(
                            primary ? Color(wheelARGB: 0xB3FFD696) : Color(wheelARGB: 0x57FFC496),
                            lineWidth: 1
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(WheelPressButtonStyle(offsetY: 2, scale: 0.985, brightness: 0.12))
        .saturation(state.enabled ? 1 : 0.35)
        .opacity(state.enabled ? 1 : 0.45)
        .shadow(color: .black.opacity(0.5), radius: 10, x: 0, y: 8)
        .shadow(color: primary ? Color(wheelARGB: 0x59E63C46) : Color.clear, radius: 10, x: 0, y: 4)
    }
}

// MARK: - 次数行 / 状态行

private struct WheelChancesRow: View {
    let chances: Int
    let totalDraws: Int

    var body: some View {
        HStack(spacing: 8) {
            Text("剩余抽奖次数")
                .font(.system(size: 12))
                .foregroundStyle(WheelPalette.textSub)
            Text("\(chances)")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .monospacedDigit()
            Circle()
                .fill(WheelPalette.textWeak)
                .frame(width: 4, height: 4)
            Text("累计")
                .font(.system(size: 12))
                .foregroundStyle(WheelPalette.textSub)
            Text("\(totalDraws)")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .monospacedDigit()
            Text("抽")
                .font(.system(size: 12))
                .foregroundStyle(WheelPalette.textSub)
        }
        .frame(maxWidth: .infinity)
        .lineLimit(1)
    }
}

private struct WheelStatusLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(WheelPalette.textSub)
            .monospacedDigit()
            .multilineTextAlignment(.center)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - 获取次数栏

private struct WheelSourceButton: View {
    let source: WheelSourceButtonState
    let sharing: Bool
    let compact: Bool
    let onTap: () -> Void

    private var active: Bool {
        source.enabled && !(source.type == "share" && sharing)
    }

    private var chipColors: (Color, Color) {
        switch source.type {
        case "radish":
            return (Color(wheelARGB: 0x29FFAA64), Color(wheelARGB: 0x4DFFBE82))
        case "share":
            return (Color(wheelARGB: 0x248CE6B4), Color(wheelARGB: 0x47A0F0C8))
        default:
            return (Color(wheelARGB: 0x2978BEFF), Color(wheelARGB: 0x4D96CDFF))
        }
    }

    private var iconName: String {
        switch source.type {
        case "radish": return "ic_wheel_luobei"
        case "share": return "ic_wheel_share"
        default: return "ic_wheel_tubi"
        }
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: compact ? 4 : 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: compact ? 7 : 9)
                        .fill(chipColors.0)
                    Image(iconName)
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: compact ? 13 : 18, height: compact ? 13 : 18)
                }
                .frame(width: compact ? 21 : 28, height: compact ? 21 : 28)
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 7 : 9)
                        .stroke(chipColors.1, lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 1) {
                    Text(source.title)
                        .font(.system(size: compact ? 10.5 : 12.5, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(source.subtitle)
                        .font(.system(size: compact ? 8.5 : 10, weight: .semibold))
                        .foregroundStyle(WheelPalette.textSub)
                        .monospacedDigit()
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, compact ? 4 : 7)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                ZStack {
                    LinearGradient(
                        colors: [Color(wheelARGB: 0xB348181C), Color(wheelARGB: 0xD11E0A0C)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(Color(wheelARGB: 0x2EFFFFFF))
                            .frame(height: 1)
                        Spacer(minLength: 0)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13)
                    .stroke(Color(wheelARGB: 0x3DFFC496), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(WheelPressButtonStyle(offsetY: 1.5, scale: 0.985, brightness: 0.16))
        .disabled(!active)
        .saturation(active ? 1 : 0.35)
        .opacity(active ? 1 : 0.42)
        .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 6)
    }
}

// MARK: - 兑换面板

private struct WheelExchangeSheetHost: View {
    let sheet: WheelExchangeSheet?
    let bottomInset: CGFloat
    let onClose: () -> Void
    let onInput: (String) -> Void
    let onStep: (Int) -> Void
    let onMax: () -> Void
    let onQuick: (Int) -> Void
    let onConfirm: () -> Void
    let onRecharge: () -> Void

    var body: some View {
        GeometryReader { geo in
            let slideActive = WheelOffsetTransitionModifier(offset: CGSize(width: 0, height: geo.size.height * 1.05))
            let slideIdentity = WheelOffsetTransitionModifier(offset: .zero)
            let slideTransition = AnyTransition.asymmetric(
                insertion: .modifier(active: slideActive, identity: slideIdentity),
                removal: .modifier(active: slideActive, identity: slideIdentity)
            )
            ZStack(alignment: .bottom) {
                ZStack {
                    if sheet != nil {
                        WheelPalette.sheetMask
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if sheet?.busy != true { onClose() }
                            }
                            .transition(.opacity)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .animation(.easeInOut(duration: 0.25), value: sheet != nil)

                ZStack(alignment: .bottom) {
                    if let sheet = sheet {
                        WheelExchangeSheetView(
                            sheet: sheet,
                            bottomInset: bottomInset,
                            onClose: onClose,
                            onInput: onInput,
                            onStep: onStep,
                            onMax: onMax,
                            onQuick: onQuick,
                            onConfirm: onConfirm,
                            onRecharge: onRecharge
                        )
                        .transition(slideTransition)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
                .animation(.timingCurve(0.3, 1, 0.4, 1, duration: 0.3), value: sheet != nil)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

private struct WheelExchangeSheetView: View {
    let sheet: WheelExchangeSheet
    let bottomInset: CGFloat
    let onClose: () -> Void
    let onInput: (String) -> Void
    let onStep: (Int) -> Void
    let onMax: () -> Void
    let onQuick: (Int) -> Void
    let onConfirm: () -> Void
    let onRecharge: () -> Void

    private let quickTiers = [1, 5, 10, 20, 50]

    var body: some View {
        VStack(spacing: 0) {
            // 标题行：标题 16/900，右侧关闭按钮 28×28
            HStack(spacing: 0) {
                Text(sheetTitle)
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(WheelPalette.textMain)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                WheelSheetCloseButton(onClose: onClose)
            }

            Spacer().frame(height: 10)

            WheelSheetBalanceRow(
                label: sheet.kind == .coin ? "兔币余额" : "萝贝余额",
                balance: sheet.balance,
                low: sheet.insufficient
            )

            if sheet.kind == .coin {
                coinContent
            } else {
                WheelCostRow(
                    prefix: "将消耗",
                    cost: sheet.cost,
                    low: sheet.insufficient,
                    suffix: "萝贝，获得 1 次抽奖次数",
                    topPadding: 11
                )
            }

            WheelSheetConfirmButton(
                sheet: sheet,
                onTap: {
                    if sheet.kind == .coin && sheet.insufficient {
                        onRecharge()
                    } else {
                        onConfirm()
                    }
                }
            )

            if sheet.kind == .coin {
                Spacer().frame(height: 8)
                Text("兔币不足时将跳转充值页面")
                    .font(.system(size: 10.5))
                    .lineSpacing(10.5 * 0.5)
                    .foregroundStyle(WheelPalette.textWeak)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 15)
        .padding(.bottom, 15 + bottomInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [WheelPalette.panelTop, WheelPalette.panelBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 22,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 22
            )
        )
        .overlay(
            UnevenRoundedRectangle(
                topLeadingRadius: 22,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 22
            )
            .stroke(WheelPalette.strokeWarm, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.6), radius: 25, x: 0, y: -18)
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private var sheetTitle: String {
        sheet.kind == .coin ? "兔币兑换抽奖次数" : "萝贝兑换抽奖次数"
    }

    private var coinLimitText: String {
        let price = "\(sheet.price) 兔币 / 次"
        if sheet.dailyLimit > 0 {
            return "\(price) · 今日剩 \(sheet.leftToday ?? 0) 次"
        }
        return "\(price) · 不限次数"
    }

    @ViewBuilder
    private var coinContent: some View {
        // 标签行：上 11、下 6
        HStack(spacing: 0) {
            Text("兑换数量（次）")
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(WheelPalette.textSub)
            Spacer(minLength: 6)
            Text(coinLimitText)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(WheelPalette.textWeak)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.top, 11)
        .padding(.bottom, 6)

        // 步进器：减号、输入框、加号、「最大」，间距 8
        HStack(spacing: 8) {
            WheelSheetStepButton(symbol: "−", enabled: !sheet.busy) {
                onStep(-1)
            }
            WheelAmountField(sheet: sheet, onInput: onInput)
            WheelSheetStepButton(symbol: "+", enabled: !sheet.busy) {
                onStep(1)
            }
            WheelSheetMaxButton(enabled: !sheet.busy, onClick: onMax)
        }

        // 快捷档：五列等分，间距 6，距步进器 8
        HStack(spacing: 6) {
            ForEach(quickTiers, id: \.self) { quick in
                WheelQuickTierButton(
                    quick: quick,
                    selected: sheet.isQuickSelected(quick),
                    enabled: !sheet.busy,
                    onClick: { onQuick(quick) }
                )
            }
        }
        .padding(.top, 8)

        WheelCostRow(
            prefix: "消耗兔币",
            cost: sheet.cost,
            low: sheet.insufficient,
            suffix: "",
            topPadding: 10
        )
    }
}

private struct WheelSheetCloseButton: View {
    let onClose: () -> Void

    var body: some View {
        Button(action: onClose) {
            LucideIcon(name: "ic_lucide_x", size: 14, color: WheelPalette.textMain)
                .frame(width: 28, height: 28)
                .background(Color(wheelARGB: 0x14FFFFFF))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(WheelPalette.strokeWarm, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("关闭")
    }
}

private struct WheelSheetBalanceRow: View {
    let label: String
    let balance: Int64
    let low: Bool

    var body: some View {
        HStack(spacing: 0) {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(WheelPalette.textSub)
            Spacer(minLength: 6)
            Text("\(balance)")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(low ? WheelPalette.insufficientText : WheelPalette.textMain)
                .monospacedDigit()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(Color(wheelARGB: 0x0DFFFFFF))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color(wheelARGB: 0x14FFFFFF), lineWidth: 1)
        )
    }
}

private struct WheelSheetStepButton: View {
    let symbol: String
    let enabled: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            Text(symbol)
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(WheelPalette.textMain)
                .frame(width: 42, height: 42)
                .background(Color(wheelARGB: 0x14FFFFFF))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(WheelPalette.strokeWarm, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(WheelPressButtonStyle(scale: 0.94))
        .disabled(!enabled)
    }
}

private struct WheelSheetMaxButton: View {
    let enabled: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            Text("最大")
                .font(.system(size: 12.5, weight: .heavy))
                .foregroundStyle(WheelPalette.textMain)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Color(wheelARGB: 0x14FFFFFF))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(WheelPalette.strokeWarm, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

private struct WheelAmountField: View {
    let sheet: WheelExchangeSheet
    let onInput: (String) -> Void

    var body: some View {
        TextField(
            "",
            text: Binding(
                get: { sheet.countInput },
                set: { onInput($0) }
            )
        )
        .textFieldStyle(.plain)
        .keyboardType(.numberPad)
        .multilineTextAlignment(.center)
        .font(.system(size: 19, weight: .black))
        .monospacedDigit()
        .foregroundStyle(.white)
        .tint(WheelPalette.textMain)
        .disabled(sheet.busy)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 42)
        .background(Color(wheelARGB: 0x12FFFFFF))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color(wheelARGB: 0x4DFFC496), lineWidth: 1)
        )
    }
}

private struct WheelQuickTierButton: View {
    let quick: Int
    let selected: Bool
    let enabled: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            Text("\(quick)")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(WheelPalette.textMain)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(selected ? Color(wheelARGB: 0x73C8323A) : Color(wheelARGB: 0x0FFFFFFF))
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(
                            selected ? Color(wheelARGB: 0x99FFCEAA) : Color(wheelARGB: 0x1AFFFFFF),
                            lineWidth: 1
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

private struct WheelCostRow: View {
    let prefix: String
    let cost: Int64
    let low: Bool
    let suffix: String
    let topPadding: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(prefix)
                .font(.system(size: 12))
                .foregroundStyle(WheelPalette.textSub)
            Text("\(cost)")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(low ? WheelPalette.insufficientText : .white)
                .monospacedDigit()
            if !suffix.isEmpty {
                Text(suffix)
                    .font(.system(size: 12))
                    .foregroundStyle(WheelPalette.textSub)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, topPadding)
    }
}

private struct WheelSheetConfirmButton: View {
    let sheet: WheelExchangeSheet
    let onTap: () -> Void

    private var rechargeMode: Bool {
        sheet.kind == .coin && sheet.insufficient
    }

    private var label: String {
        if rechargeMode {
            return "兔币不足，去充值"
        }
        if sheet.kind == .radish {
            return "确认兑换 1 次"
        }
        return "确认兑换 \(sheet.count) 次"
    }

    var body: some View {
        Button(action: onTap) {
            Text(label)
                .font(.system(size: 15, weight: .black))
                .tracking(1)
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    LinearGradient(
                        colors: rechargeMode
                            ? [WheelPalette.insufficientTop, WheelPalette.insufficientBottom]
                            : [WheelPalette.primaryTop, WheelPalette.primaryBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 13))
                .overlay(
                    RoundedRectangle(cornerRadius: 13)
                        .stroke(
                            rechargeMode ? Color(wheelARGB: 0x99FFE2BE) : Color(wheelARGB: 0x99FFD696),
                            lineWidth: 1
                        )
                )
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color(wheelARGB: 0x59FFFFFF))
                        .frame(height: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 13))
                .contentShape(RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(WheelPressButtonStyle(offsetY: 1.5))
        .disabled(sheet.busy)
        .opacity(sheet.busy ? 0.6 : 1)
        .shadow(color: .black.opacity(0.4), radius: 10, x: 0, y: 8)
        .padding(.top, 10)
    }
}

// MARK: - 提示条

private struct WheelToastHost: View {
    let toast: WheelToast?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if let toast = toast {
                    Text(toast.text)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 9)
                        .background(WheelPalette.toastBase)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(WheelPalette.strokeWarm, lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.5), radius: 12, x: 0, y: 8)
                        .id(toast.id)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 10)),
                            removal: .opacity.combined(with: .offset(y: 10))
                        ))
                        .padding(.bottom, geo.size.height * 0.42)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
            .animation(.easeOut(duration: 0.22), value: toast?.id)
            .allowsHitTesting(false)
        }
    }
}
