import Foundation
import SwiftUI

/// 会员中心（荆棘冠冕）— 对齐安卓 MemberCenterScreen（v239 + v248 段位视觉，ADR 0007 段位化模型）
/// 段位列表 + 层内等级点亮矩阵（点未点亮格 → 差额弹窗）+ 头像框更换 + 外显段位佩戴
struct MemberCenterView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = MemberCenterViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var showFrameSheet = false
    @State private var previewTier: MemberTierConfig?

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                if vm.isLoading {
                    Spacer()
                    ProgressView().tint(Noir.gold)
                    Spacer()
                } else if vm.page == nil {
                    Spacer()
                    Text("加载失败")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.4))
                    Spacer()
                } else {
                    tierListContent()
                }
            }
            // 购买弹窗（对齐安卓 PurchaseDialog，居中暗色卡片）
            if let target = vm.purchaseTarget {
                purchaseOverlay(target: target)
            }
            // 段位权益说明弹窗（对齐安卓 TierPreviewDialog）
            if let tier = previewTier {
                previewOverlay(tier: tier)
            }
        }
        .onAppear { vm.load() }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("知道了") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
        // 头像框更换弹层（保留旧功能）
        .sheet(isPresented: $showFrameSheet) {
            frameSheet
                .presentationDetents([.medium, .large])
                .presentationBackground(memberCenterDialogBackground)
        }
        .jjtPageGestures()
    }

    // MARK: - 顶栏（对齐安卓 MemberCenterScreen）

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    if let onBack { onBack() } else { dismiss() }
                } label: {
                    LucideIcon(name: "ic_lucide_chevron_left", size: 18, color: Noir.goldLight)
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
                }
                .buttonStyle(.plain)
                Spacer()
                VStack(spacing: 1) {
                    Text("荆棘冠冕")
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .tracking(4)
                        .foregroundStyle(Noir.goldText)
                    Text("NOIR CROWNS")
                        .font(.system(size: 8.5, design: .serif))
                        .italic()
                        .tracking(2.5)
                        .foregroundStyle(.white.opacity(0.3))
                }
                Spacer()
                Color.clear.frame(width: 36, height: 36)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)
            Rectangle().fill(Noir.goldLine).frame(height: 1)
        }
    }

    // MARK: - 内容列表

    private func tierListContent() -> some View {
        let tiers = vm.page?.tiers ?? []
        let my = vm.page?.my
        let myOrdinal = my?.ordinal ?? 0
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let my, let tierId = my.tier {
                    if let current = tiers.first(where: { $0.tier == tierId }) {
                        currentTierCard(current, my: my, tiers: tiers)
                    } else {
                        uncrownedCard
                    }
                } else {
                    uncrownedCard
                }
                frameCard
                ForEach(tiers) { tier in
                    let start = tier.startOrdinal ?? 0
                    let lit = max(0, min(tier.levelCount, myOrdinal - start + 1))
                    MemberTierRow(
                        tier: tier,
                        my: my,
                        lit: lit,
                        unlocked: start <= myOrdinal,
                        onCellClick: { lv in vm.openPurchase(tier: tier.tier, level: lv) },
                        onToggleDisplay: { display in vm.setDisplayTier(display ? tier.tier : nil) },
                        onPreview: {
                            // 彩蛋「第七层梦境」：冠冕之路点开「月冕」层级（tier 7，对齐安卓）
                            if tier.tier == 7 { EggTrigger.report("tier7") }
                            previewTier = tier
                        }
                    )
                }
                Text("兔币付费点亮等级 · 点哪买到哪中间全补 · 层级永久累计 · 只升不降")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.25))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
    }

    // MARK: - 当前层级卡（对齐安卓 CurrentTierCard）

    private func currentTierCard(_ tier: MemberTierConfig, my: MyLevelInfo, tiers: [MemberTierConfig]) -> some View {
        let color = Noir.tierColor(tier.color)
        let lit = my.levelInTier ?? 0
        let myOrdinal = my.ordinal ?? 0
        let progress: CGFloat = tier.levelCount > 0
            ? max(0, min(1, CGFloat(lit) / CGFloat(tier.levelCount)))
            : 0
        let nextTier = tiers.first { ($0.startOrdinal ?? 0) > myOrdinal }
        return HStack(alignment: .center, spacing: 0) {
            TierEmblem(tier: tier.tier, size: 68, animated: true)
            Spacer().frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: 0) {
                    Text(tier.name)
                        .font(.system(size: 22, weight: .bold, design: .serif))
                        .foregroundStyle(color)
                    Spacer().frame(width: 8)
                    Text("Lv.\(lit)")
                        .font(.system(size: 14, design: .serif))
                        .foregroundStyle(Noir.goldText)
                        .padding(.bottom, 2)
                    Spacer().frame(width: 6)
                    Text("\(tier.tier)层")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.4))
                        .padding(.bottom, 3)
                }
                Spacer().frame(height: 4)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(
                                colors: [
                                    color.opacity(0.33),
                                    color,
                                    Color(red: 0xF4 / 255, green: 0xEC / 255, blue: 0xFF / 255)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 5)
                Spacer().frame(height: 5)
                if lit < tier.levelCount {
                    nextCostText("距离下一等级还需", cost: tier.pricePerLevel)
                } else if let nextTier {
                    nextCostText("距离下一层级「\(nextTier.name)」还需", cost: nextTier.pricePerLevel)
                } else {
                    Text("已达最高等级")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [
                    color.opacity(0.14),
                    Color(red: 0x0E / 255, green: 0x0A / 255, blue: 0x10 / 255).opacity(0.92)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(color.opacity(0.4), lineWidth: 1))
    }

    /// 未加冕引导卡（对齐安卓 UncrownedCard）
    private var uncrownedCard: some View {
        VStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_crown", size: 28, color: Noir.gold.opacity(0.6))
            Spacer().frame(height: 8)
            Text("尚未加冕")
                .font(.system(size: 15, weight: .bold, design: .serif))
                .foregroundStyle(Noir.ivory)
            Spacer().frame(height: 4)
            Text("点击下方任意等级格子，点亮你的第一层冠冕")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.4))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Noir.hairlineGold, lineWidth: 1))
    }

    // MARK: - 头像框卡（保留旧功能）

    private var frameCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Noir.noir3)
                    .frame(width: 52, height: 52)
                if let cur = vm.frameOptions?.current, !cur.isEmpty {
                    framePreview(url: cur, size: 60)
                } else {
                    Image(systemName: "circle.dashed")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.25))
                }
            }
            .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text("头像框")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Noir.ivory)
                Text(vm.frameOptions?.current?.isEmpty == false ? "已佩戴" : "未佩戴")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.35))
            }
            Spacer()
            Button { showFrameSheet = true } label: {
                Text("更换")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(red: 0x2A / 255, green: 0x1C / 255, blue: 0x06 / 255))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(LinearGradient(colors: [Noir.goldPale, Noir.gold], startPoint: .leading, endPoint: .trailing))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color.white.opacity(0.045), Color.white.opacity(0.02)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Noir.gold.opacity(0.18), lineWidth: 1))
    }

    private func nextCostText(_ prefix: String, cost: Int64) -> some View {
        HStack(spacing: 0) {
            Text(prefix + " ")
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.35))
            Text("\(cost)")
                .font(.system(size: 10.5, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.goldText)
            Text(" 兔币")
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.35))
        }
    }

    // MARK: - 购买弹窗（对齐安卓 PurchaseDialog：付费升级已停用，仅展示差额明细）

    private func purchaseOverlay(target: (tier: Int, level: Int)) -> some View {
        let tier = vm.page?.tiers?.first { $0.tier == target.tier }
        return ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { vm.closePurchase() }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 0) {
                    TierEmblem(tier: target.tier, size: 40)
                    Spacer().frame(width: 10)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("升级至 \(tier?.name ?? "T\(target.tier)") Lv.\(target.level)")
                            .font(.system(size: 15, weight: .bold, design: .serif))
                            .foregroundStyle(Noir.ivory)
                        Text(tier?.enName ?? "")
                            .font(.system(size: 9, design: .serif))
                            .italic()
                            .tracking(2)
                            .foregroundStyle(.white.opacity(0.35))
                    }
                }
                Spacer().frame(height: 14)
                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
                Spacer().frame(height: 12)
                if vm.feeLoading {
                    ProgressView().tint(Noir.gold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 80)
                } else if let fee = vm.feeInfo {
                    VStack(spacing: 0) {
                        ForEach(Array((fee.items ?? []).enumerated()), id: \.offset) { _, item in
                            HStack {
                                Text("\(item.name) × \(item.count) 级")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.6))
                                Spacer()
                                Text("\(item.count) × \(item.pricePerLevel) = \(item.subtotal)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    Spacer().frame(height: 10)
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
                    Spacer().frame(height: 10)
                    HStack {
                        Text("还需消费")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Noir.ivory)
                        Spacer()
                        Text("\(fee.total ?? 0) 兔币")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Noir.goldText)
                    }
                    Spacer().frame(height: 16)
                    Button { vm.closePurchase() } label: {
                        Text("我知道了")
                            .font(.system(size: 14, weight: .bold))
                            .tracking(2)
                            .foregroundStyle(Noir.goldLight)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(memberCenterDialogBackground)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Noir.gold.opacity(0.3), lineWidth: 1))
            .padding(.horizontal, 24)
        }
    }

    // MARK: - 段位权益说明弹窗（对齐安卓 TierPreviewDialog）

    private func previewOverlay(tier: MemberTierConfig) -> some View {
        let my = vm.page?.my
        let myOrdinal = my?.ordinal ?? 0
        let unlocked = (tier.startOrdinal ?? 0) <= myOrdinal
        let isDisplay = my?.effectiveDisplayTier == tier.tier && unlocked
        let color = unlocked ? Noir.tierColor(tier.color) : memberCenterLockedAccent
        let benefits = parseMemberBenefits(tier.benefits)
        return ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { previewTier = nil }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 0) {
                    TierEmblem(tier: tier.tier, size: 46, locked: !unlocked, animated: unlocked)
                    Spacer().frame(width: 10)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(tier.tier)层 · \(tier.name)")
                            .font(.system(size: 16, weight: .bold, design: .serif))
                            .foregroundStyle(color)
                        Text(tier.enName ?? "")
                            .font(.system(size: 9, design: .serif))
                            .italic()
                            .tracking(2)
                            .foregroundStyle(.white.opacity(0.35))
                    }
                    Spacer(minLength: 0)
                    Button { previewTier = nil } label: {
                        LucideIcon(name: "ic_lucide_x", size: 14, color: Color.white.opacity(0.5))
                            .frame(width: 28, height: 28)
                            .background(Color.white.opacity(0.05))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭")
                }
                Spacer().frame(height: 14)
                HStack(spacing: 8) {
                    previewStat(value: "\(tier.levelCount) 级", label: "等级上限", color: color)
                    previewStat(value: "\(tier.pricePerLevel) 兔币", label: "每级单价", color: color)
                    previewStat(value: "No.\(tier.startOrdinal ?? 0)", label: "起始序号", color: color)
                }
                if !benefits.isEmpty {
                    Spacer().frame(height: 16)
                    Text("层 级 权 益")
                        .font(.system(size: 10))
                        .tracking(3)
                        .foregroundStyle(.white.opacity(0.4))
                    Spacer().frame(height: 8)
                    ForEach(Array(benefits.enumerated()), id: \.offset) { _, benefit in
                        HStack(spacing: 0) {
                            LucideIcon(name: "ic_lucide_check", size: 13, color: color)
                            Spacer().frame(width: 8)
                            Text(benefit)
                                .font(.system(size: 12))
                                .foregroundStyle(unlocked ? Color.white.opacity(0.8) : Color.white.opacity(0.35))
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.black.opacity(0.4))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.05), lineWidth: 1))
                        .padding(.vertical, 3)
                    }
                }
                Spacer().frame(height: 18)
                if unlocked {
                    if isDisplay {
                        HStack(spacing: 0) {
                            LucideIcon(name: "ic_lucide_check", size: 14, color: color)
                            Spacer().frame(width: 6)
                            Text("对外展示中")
                                .font(.system(size: 13))
                                .foregroundStyle(color)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .overlay(Capsule().stroke(color.opacity(0.4), lineWidth: 1))
                    } else {
                        Button {
                            vm.setDisplayTier(tier.tier)
                            previewTier = nil
                        } label: {
                            Text("切换为对外显示")
                                .font(.system(size: 14, weight: .bold))
                                .tracking(2)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(LinearGradient(
                                    colors: [Noir.crimson, Noir.crimsonHot],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(spacing: 0) {
                        LucideIcon(name: "ic_lucide_lock", size: 15, color: Noir.gold.opacity(0.6))
                        Spacer().frame(height: 6)
                        Text("尚未解锁")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                        Spacer().frame(height: 2)
                        Text("点击本层任意等级格子，兔币点亮即可解锁")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.35))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Noir.gold.opacity(0.3), lineWidth: 1))
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(memberCenterDialogBackground)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Noir.gold.opacity(0.3), lineWidth: 1))
            .padding(.horizontal, 24)
        }
    }

    private func previewStat(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color)
            Spacer().frame(height: 2)
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.35))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }

    // MARK: - 头像框弹层（保留旧功能）

    private var frameSheet: some View {
        AvatarFramePickerSheet(
            options: vm.frameOptions,
            saving: vm.frameSaving,
            onSelect: { vm.selectFrame(url: $0) { showFrameSheet = false } },
            onClose: { showFrameSheet = false }
        )
    }

    // MARK: - 头像框预览（SVGA 动效 / 静态图）

    private func framePreview(url: String, size: CGFloat) -> some View {
        Group {
            if url.lowercased().hasSuffix(".svga") {
                SvgaView(url: url)
            } else if let u = URL(string: url) {
                AsyncImage(url: u) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit()
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

// MARK: - 段位行（对齐安卓 TierRow）

private struct MemberTierRow: View {
    let tier: MemberTierConfig
    let my: MyLevelInfo?
    let lit: Int
    let unlocked: Bool
    let onCellClick: (Int) -> Void
    let onToggleDisplay: (Bool) -> Void
    let onPreview: () -> Void

    @State private var expanded = false

    init(
        tier: MemberTierConfig,
        my: MyLevelInfo?,
        lit: Int,
        unlocked: Bool,
        onCellClick: @escaping (Int) -> Void,
        onToggleDisplay: @escaping (Bool) -> Void,
        onPreview: @escaping () -> Void
    ) {
        self.tier = tier
        self.my = my
        self.lit = lit
        self.unlocked = unlocked
        self.onCellClick = onCellClick
        self.onToggleDisplay = onToggleDisplay
        self.onPreview = onPreview
    }

    private var tierColor: Color { Noir.tierColor(tier.color) }
    private var cardColor: Color { unlocked ? tierColor : memberCenterLockedAccent }
    private var color: Color { unlocked ? tierColor : memberCenterLockedDim }
    private var isDisplay: Bool { my?.effectiveDisplayTier == tier.tier && unlocked }
    private var benefits: [String] { parseMemberBenefits(tier.benefits) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Button(action: onPreview) {
                    HStack(alignment: .center, spacing: 0) {
                        TierEmblem(tier: tier.tier, size: 52, locked: !unlocked)
                        Spacer().frame(width: 12)
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .center, spacing: 0) {
                                Text("\(tier.tier)层 · \(tier.name)")
                                    .font(.system(size: 14, weight: .bold, design: .serif))
                                    .foregroundStyle(unlocked ? tierColor : memberCenterLockedText)
                                    .lineLimit(1)
                                if isDisplay {
                                    Spacer().frame(width: 6)
                                    Text("佩戴中")
                                        .font(.system(size: 8))
                                        .foregroundStyle(color)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(color.opacity(0.15))
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(color.opacity(0.4), lineWidth: 1))
                                }
                                if !unlocked {
                                    Spacer().frame(width: 6)
                                    LucideIcon(name: "ic_lucide_lock", size: 11, color: Color.white.opacity(0.25))
                                }
                            }
                            Spacer().frame(height: 3)
                            if let last = benefits.last {
                                Text("\(last) 等 \(benefits.count) 项权益")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white.opacity(0.35))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if unlocked {
                    VStack(spacing: 0) {
                        Button {
                            onToggleDisplay(!isDisplay)
                        } label: {
                            ZStack(alignment: isDisplay ? .trailing : .leading) {
                                Capsule()
                                    .fill(isDisplay ? color : Color.white.opacity(0.12))
                                    .frame(width: 34, height: 19)
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 15, height: 15)
                                    .padding(2)
                            }
                            .frame(width: 34, height: 19)
                        }
                        .buttonStyle(.plain)
                        Text(isDisplay ? "佩戴中" : "佩戴")
                            .font(.system(size: 8))
                            .foregroundStyle(isDisplay ? color : Color.white.opacity(0.3))
                            .padding(.top, 2)
                    }
                }
            }

            Spacer().frame(height: 10)
            Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
            Spacer().frame(height: 10)

            HStack(spacing: 0) {
                Text(lit > 0 ? "Lv\(lit) · 已点亮 \(lit)/\(tier.levelCount)" : "未踏入 · 0/\(tier.levelCount)")
                    .font(.system(size: 10))
                    .foregroundStyle(lit > 0 ? color : Color.white.opacity(0.3))
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    Text(expanded ? "收 起" : "等 级")
                        .font(.system(size: 9))
                        .tracking(2)
                        .foregroundStyle(Color.white.opacity(0.35))
                    Spacer().frame(width: 2)
                    LucideIcon(
                        name: expanded ? "ic_lucide_chevron_up" : "ic_lucide_chevron_down",
                        size: 13,
                        color: Color.white.opacity(0.35)
                    )
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { expanded.toggle() }

            if expanded {
                Spacer().frame(height: 8)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 21, maximum: 21), spacing: 5, alignment: .leading)],
                    alignment: .leading,
                    spacing: 5
                ) {
                    ForEach(0..<max(tier.levelCount, 0), id: \.self) { idx in
                        let lv = idx + 1
                        let on = lv <= lit
                        let cur = lv == lit && lit > 0
                        Text("\(lv)")
                            .font(.system(size: 8.5, weight: cur ? .bold : .regular))
                            .foregroundStyle(cur ? Noir.noir : (on ? color : Color.white.opacity(0.22)))
                            .frame(width: 21, height: 21)
                            .background(cur ? color : (on ? color.opacity(0.15) : Color.white.opacity(0.03)))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(
                                cur ? color : (on ? color.opacity(0.35) : Color.white.opacity(0.08)),
                                lineWidth: 1
                            ))
                            .onTapGesture {
                                if !on { onCellClick(lv) }
                            }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [
                    cardColor.opacity(unlocked && tier.tier >= 6 ? 0.13 : 0.06),
                    memberCenterRowGradientEnd.opacity(0.94)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(cardColor.opacity(unlocked ? 0.33 : 0.16), lineWidth: 1))
    }
}

// MARK: - 调色与解析辅助

private let memberCenterDialogBackground = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x1A / 255)
private let memberCenterRowGradientEnd = Color(red: 0x0C / 255, green: 0x0C / 255, blue: 0x10 / 255)
private let memberCenterLockedAccent = Color(red: 0x8A / 255, green: 0x8A / 255, blue: 0x94 / 255)
private let memberCenterLockedText = Color(red: 0x6A / 255, green: 0x6A / 255, blue: 0x74 / 255)
private let memberCenterLockedDim = Color(red: 0x55 / 255, green: 0x55 / 255, blue: 0x5F / 255)

/// `benefits` JSON 字符串（如 `["专属层级徽章","等级标识展示"]`）→ 文案数组
private func parseMemberBenefits(_ raw: String?) -> [String] {
    guard let raw, let data = raw.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data),
          let list = obj as? [String] else { return [] }
    return list
}

// MARK: - ViewModel（对齐安卓 MemberCenterViewModel）

@MainActor
final class MemberCenterViewModel: ObservableObject {

    @Published var isLoading = true
    @Published var page: MemberLevelPage?
    @Published var frameOptions: AvatarFrameOptions?
    @Published var frameSaving = false
    @Published var purchaseTarget: (tier: Int, level: Int)?
    @Published var feeInfo: UpgradeFeeInfo?
    @Published var feeLoading = false
    @Published var error: String?

    func load() {
        Task {
            do {
                page = try await MemberLevelAPI.levelPage()
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
        loadFrameOptions()
    }

    /// 点未点亮格：查看升级差额（付费升级已停用，弹窗仅展示，对齐安卓）
    func openPurchase(tier: Int, level: Int) {
        purchaseTarget = (tier, level)
        feeInfo = nil
        feeLoading = true
        Task {
            do {
                feeInfo = try await MemberLevelAPI.upgradeFee(targetTier: tier, targetLevel: level)
                feeLoading = false
            } catch {
                feeLoading = false
                purchaseTarget = nil
                self.error = error.localizedDescription
            }
        }
    }

    func closePurchase() {
        purchaseTarget = nil
        feeInfo = nil
        feeLoading = false
    }

    /// 佩戴/取消佩戴外显段位
    func setDisplayTier(_ tier: Int?) {
        Task {
            do {
                _ = try await MemberLevelAPI.setDisplayTier(tier)
                load()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    func loadFrameOptions() {
        Task {
            frameOptions = try? await AvatarFrameAPI.options()
        }
    }

    /// 更换头像框（url 为空串 = 摘下）
    func selectFrame(url: String, onDone: @escaping () -> Void) {
        guard !frameSaving else { return }
        frameSaving = true
        Task {
            defer { frameSaving = false }
            do {
                _ = try await UserAPI.updateUserInfo(UpdateUserReq(avatarFrame: url))
                jjtShowToast(url.isEmpty ? "已摘下头像框" : "已更换头像框")
                loadFrameOptions()
                onDone()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    func clearError() { error = nil }
}
