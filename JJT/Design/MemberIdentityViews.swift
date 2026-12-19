import SwiftUI

/// 会员段位主题与段位名映射（对齐安卓 `ui/member/MemberVipBadge.kt` / `TierEmblemV239.kt`）。
///
/// 本文件是票 17 的公共会员身份视觉基础，供后续 Space（票 32）/ 选美（票 18、19）/
/// 大厅资料卡（票 38）/ 我的页（票 39）等直接复用（internal）：
/// - 段位名 → 1..8：`MemberTierTheme.tier(fromName: "荆棘王座")`
/// - 段位色：`MemberTierTheme.color(hex: level.color, tier: level.tier ?? 1)`
/// - 头像（自动优先级：自选 `frameURL` > `TierFrame(tier)` > 基础圆头像）：
///   `AppAvatar(url: avatar, size: 112, frameURL: avatarFrame, frameScale: scale, tier: level?.tier)`
/// - 独立头像容器：`TierFrame(tier: level?.tier, size: 112, avatar: avatar)`
///   （`tier` 为 nil / 非 1...8 时不渲染，不伪造 V1；调用方回退基础头像）
/// - 段位纹章：`TierEmblem(tier: level?.tier, size: 94, animated: true)`
///   （`level` 为空时不要展示纹章；传 nil 本组件也返回空视图）
/// - 统一会员牌：`MemberVipBadge(tier: level?.tier, name: level?.name, levelInTier: level?.levelInTier, colorHex: level?.color, small: true)`
enum MemberTierTheme {

    /// 八级默认主题色（与安卓 TierColors / v252 MEMBER_TIERS 配置一致）
    static let tierColors: [Color] = [
        Color(red: 0x9A / 255, green: 0xA5 / 255, blue: 0xB1 / 255),
        Color(red: 0xC9 / 255, green: 0x80 / 255, blue: 0x55 / 255),
        Color(red: 0xD8 / 255, green: 0xE3 / 255, blue: 0xEE / 255),
        Color(red: 0xE8 / 255, green: 0xB6 / 255, blue: 0x4C / 255),
        Color(red: 0xB9 / 255, green: 0xC8 / 255, blue: 0xFF / 255),
        Color(red: 0x55 / 255, green: 0xC7 / 255, blue: 0x8A / 255),
        Color(red: 0xAD / 255, green: 0x83 / 255, blue: 0xE6 / 255),
        Color(red: 0xD8 / 255, green: 0xA4 / 255, blue: 0xFF / 255),
    ]

    /// 段位名别名分组（下标 + 1 即段位，对齐安卓 MemberVipBadge.kt `4686474` 口径）：
    /// - 线上 member_level_tier 配置名：刺芽/荆棘/绯瞳/夜爵/赤冕/鎏冕/月冕/荆棘王座（2026-12-16 核对生产库）
    /// - 旧客户端历史名：夜刃/日轮/月冠/王座
    /// - v248 新名：铁/铜/白银/金/钻石/翡翠/黑曜/星陨
    static let tierNameGroups: [[String]] = [
        ["刺芽", "铁"],
        ["荆棘", "铜"],
        ["绯瞳", "白银"],
        ["夜爵", "夜刃", "金"],
        ["赤冕", "钻石"],
        ["鎏冕", "日轮", "翡翠"],
        ["月冕", "月冠", "黑曜"],
        ["荆棘王座", "王座", "星陨"],
    ]

    /// 八级纹章 PNG 素材名（原图来自安卓 `drawable-nodpi/tier_*.png`）
    static let tierAssetNames: [String] = [
        "tier_1_iron",
        "tier_2_copper",
        "tier_3_silver",
        "tier_4_gold",
        "tier_5_diamond",
        "tier_6_jade",
        "tier_7_obsidian",
        "tier_8_meteor",
    ]

    /// 由段位名反推 1..8（兼容线上配置名、历史名与 v248 新名）；未知/空白返回 nil。
    static func tier(fromName name: String?) -> Int? {
        guard let name else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let index = tierNameGroups.firstIndex(where: { $0.contains(trimmed) }) else { return nil }
        return index + 1
    }

    /// 段位默认色（越界钳制到 1..8，与安卓 `TierColors[(tier - 1).coerceIn(0, lastIndex)]` 一致）
    static func color(forTier tier: Int) -> Color {
        let index = max(0, min(tier - 1, tierColors.count - 1))
        return tierColors[index]
    }

    /// 段位色：优先后台配置色值，否则按段位取 v248 默认色（对齐安卓 `vipTierColor`）。
    static func color(hex: String?, tier: Int) -> Color {
        if let hex, let parsed = parseHexColor(hex) { return parsed }
        return color(forTier: tier)
    }

    /// 段位纹章素材名（越界钳制到 1..8）
    static func assetName(forTier tier: Int) -> String {
        let index = max(0, min(tier - 1, tierAssetNames.count - 1))
        return tierAssetNames[index]
    }

    /// 颜色线性插值（sRGB，与现有 iOS `lerpColor` 口径一致）
    static func lerp(_ from: Color, _ to: Color, _ t: CGFloat) -> Color {
        let a = UIColor(from)
        let b = UIColor(to)
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return Color(
            red: Double(ar + (br - ar) * t),
            green: Double(ag + (bg - ag) * t),
            blue: Double(ab + (bb - ab) * t),
            opacity: Double(aa + (ba - aa) * t)
        )
    }

    private static func parseHexColor(_ raw: String) -> Color? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard !s.isEmpty, s.count == 3 || s.count == 6 || s.count == 8 else { return nil }
        var v: UInt64 = 0
        guard Scanner(string: s).scanHexInt64(&v) else { return nil }
        switch s.count {
        case 3:
            return Color(
                red: Double((v >> 8) & 0xF) / 15,
                green: Double((v >> 4) & 0xF) / 15,
                blue: Double(v & 0xF) / 15
            )
        case 6:
            return Color(
                red: Double((v >> 16) & 0xFF) / 255,
                green: Double((v >> 8) & 0xFF) / 255,
                blue: Double(v & 0xFF) / 255
            )
        case 8:
            return Color(
                red: Double((v >> 16) & 0xFF) / 255,
                green: Double((v >> 8) & 0xFF) / 255,
                blue: Double(v & 0xFF) / 255,
                opacity: Double((v >> 24) & 0xFF) / 255
            )
        default:
            return nil
        }
    }
}

/// 八级会员纹章（对齐安卓 `TierEmblemV239.kt`）：
/// V1 铁 / V2 铜 / V3 白银 / V4 金 / V5 钻石 / V6 翡翠 / V7 黑曜 / V8 星陨。
///
/// 主体使用 `tier_1_iron`…`tier_8_meteor` 原图，按原始宽高比居中 contain；
/// V3–V8 开启 `animated` 时 3 秒循环光效（背光呼吸 + 18 条旋转光芒 + 轮廓蒙版斜向扫光 + 闪点），
/// V1/V2 始终静态；锁定态灰度 15% + 42% 透明度；开启「减弱动态效果」时降级为静态图。
struct TierEmblem: View {

    let tier: Int?
    var size: CGFloat
    var locked: Bool
    var animated: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(tier: Int?, size: CGFloat = 48, locked: Bool = false, animated: Bool = false) {
        self.tier = tier
        self.size = size
        self.locked = locked
        self.animated = animated
    }

    var body: some View {
        if let rawTier = tier {
            let level = min(max(rawTier, 1), 8)
            let assetName = MemberTierTheme.assetName(forTier: level)
            if animated && level >= 3 && !locked && !reduceMotion {
                animatedEmblem(level: level, assetName: assetName)
            } else {
                Image(assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .saturation(locked ? 0.15 : 1)
                    .opacity(locked ? 0.42 : 1)
                    .accessibilityLabel("V\(level) 会员徽章")
            }
        }
    }

    private func animatedEmblem(level: Int, assetName: String) -> some View {
        let accent = MemberTierTheme.color(forTier: level)
        return TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 3) / 3
            ZStack {
                TierEmblemGlowLayer(accent: accent, phase: phase)
                    .frame(width: size, height: size)
                ZStack {
                    Image(assetName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: size, height: size)
                    TierEmblemSweepLayer(accent: accent, phase: phase)
                        .frame(width: size, height: size)
                        .mask {
                            Image(assetName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: size, height: size)
                        }
                    TierEmblemSparksLayer(accent: accent, phase: phase)
                        .frame(width: size, height: size)
                }
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("V\(level) 会员徽章")
    }
}

/// 背光呼吸 + 18 条 20° 间隔旋转细辐条（对齐安卓 `drawEmblemGlow`）
private struct TierEmblemGlowLayer: View {
    let accent: Color
    let phase: Double

    var body: some View {
        Canvas { context, size in
            let minDim = min(size.width, size.height)
            guard minDim > 0 else { return }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let pulse = (sin(phase * 2 * .pi - .pi / 2) + 1) / 2
            let glowScale = 0.88 + 0.22 * pulse
            let glowAlpha = 0.28 + 0.60 * pulse
            let radius = minDim * 0.44 * CGFloat(glowScale)
            let glowRect = CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )
            context.fill(
                Path(ellipseIn: glowRect),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: accent.opacity(0.56 * glowAlpha), location: 0.0),
                        .init(color: accent.opacity(0.15 * glowAlpha), location: 0.5),
                        .init(color: .clear, location: 1.0),
                    ]),
                    center: center,
                    startRadius: 0,
                    endRadius: radius
                )
            )
            let inner = minDim * 0.30
            let outer = minDim * 0.66
            let stroke = max(minDim * 0.022, 1)
            var rays = Path()
            for i in 0..<18 {
                let rad = Double(i) * 20.0 * .pi / 180.0 + phase * 2 * .pi
                let dx = CGFloat(cos(rad))
                let dy = CGFloat(sin(rad))
                rays.move(to: CGPoint(x: center.x + dx * inner, y: center.y + dy * inner))
                rays.addLine(to: CGPoint(x: center.x + dx * outer, y: center.y + dy * outer))
            }
            context.stroke(rays, with: .color(accent.opacity(0.34)), lineWidth: stroke)
        }
    }
}

/// 19° 斜向扫光（以纹章轮廓为蒙版，对齐安卓 `drawEmblemSweep` 的 SrcAtop 效果）
private struct TierEmblemSweepLayer: View {
    let accent: Color
    let phase: Double

    var body: some View {
        Canvas { context, size in
            let sweepAlpha: Double
            if phase < 0.18 {
                sweepAlpha = 0
            } else if phase < 0.28 {
                sweepAlpha = 0.9 * ((phase - 0.18) / 0.10)
            } else if phase < 0.62 {
                sweepAlpha = 0.9 - 0.2 * ((phase - 0.28) / 0.34)
            } else if phase < 0.72 {
                sweepAlpha = 0.7 * (1 - (phase - 0.62) / 0.10)
            } else {
                sweepAlpha = 0
            }
            guard sweepAlpha > 0, size.width > 0, size.height > 0 else { return }
            let moveT = min(max((phase - 0.18) / 0.44, 0), 1)
            let leftFrac = -0.65 + 1.95 * moveT
            let bandW = size.width * 0.34
            let bandH = size.height * 1.75
            let left = size.width * CGFloat(leftFrac)
            let top = -size.height * 0.35
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let gradient = Gradient(stops: [
                .init(color: .clear, location: 0.00),
                .init(color: Color.white.opacity(0.08), location: 0.18),
                .init(color: Color.white.opacity(0.88), location: 0.50),
                .init(color: accent.opacity(0.25), location: 0.82),
                .init(color: .clear, location: 1.00),
            ])
            context.drawLayer { layer in
                layer.opacity = sweepAlpha
                layer.translateBy(x: center.x, y: center.y)
                layer.rotate(by: .degrees(19))
                layer.translateBy(x: -center.x, y: -center.y)
                layer.fill(
                    Path(CGRect(x: left, y: top, width: bandW, height: bandH)),
                    with: .linearGradient(
                        gradient,
                        startPoint: CGPoint(x: left, y: 0),
                        endPoint: CGPoint(x: left + bandW, y: 0)
                    )
                )
            }
        }
    }
}

/// 三枚四角星错相闪烁（对齐安卓 `drawEmblemSparks`）
private struct TierEmblemSparksLayer: View {
    let accent: Color
    let phase: Double

    var body: some View {
        Canvas { context, size in
            let minDim = min(size.width, size.height)
            guard minDim > 0 else { return }
            let specs: [(fx: CGFloat, fy: CGFloat, sparkSize: CGFloat, delay: Double)] = [
                (0.12, 0.23, 0.07, 0),
                (0.88, 0.42, 0.05, 1.0 / 3.0),
                (0.25, 0.90, 0.04, 2.0 / 3.0),
            ]
            let sparkColor = MemberTierTheme.lerp(accent, .white, 0.7)
            for spec in specs {
                let local = ((phase - spec.delay).truncatingRemainder(dividingBy: 1) + 1)
                    .truncatingRemainder(dividingBy: 1)
                let alpha: Double
                let scale: Double
                let rotation: Double
                if local < 0.18 {
                    alpha = 0
                    scale = 0.35
                    rotation = 0
                } else if local < 0.36 {
                    let k = (local - 0.18) / 0.18
                    alpha = k
                    scale = 0.35 + 0.65 * k
                    rotation = 45 * k
                } else if local < 0.54 {
                    let k = (local - 0.36) / 0.18
                    alpha = 1 - k
                    scale = 1 - 0.55 * k
                    rotation = 45 + 45 * k
                } else {
                    alpha = 0
                    scale = 0.45
                    rotation = 90
                }
                if alpha <= 0 { continue }
                let center = CGPoint(x: size.width * spec.fx, y: size.height * spec.fy)
                let half = minDim * spec.sparkSize
                let scaleFactor = CGFloat(scale)
                context.drawLayer { layer in
                    layer.opacity = alpha
                    layer.translateBy(x: center.x, y: center.y)
                    layer.rotate(by: .degrees(rotation))
                    layer.scaleBy(x: scaleFactor, y: scaleFactor)
                    var star = Path()
                    star.move(to: CGPoint(x: 0, y: -half))
                    star.addLine(to: CGPoint(x: half * 0.18, y: -half * 0.18))
                    star.addLine(to: CGPoint(x: half, y: 0))
                    star.addLine(to: CGPoint(x: half * 0.18, y: half * 0.18))
                    star.addLine(to: CGPoint(x: 0, y: half))
                    star.addLine(to: CGPoint(x: -half * 0.18, y: half * 0.18))
                    star.addLine(to: CGPoint(x: -half, y: 0))
                    star.addLine(to: CGPoint(x: -half * 0.18, y: -half * 0.18))
                    star.closeSubpath()
                    layer.fill(star, with: .color(sparkColor))
                }
            }
        }
    }
}

/// 会员头像容器（对齐安卓 `TierFrameV239.kt`，v248 口径）。
///
/// 安卓当前实现已不再绘制八级段位头像框：统一为圆形头像 + `#141419` 深色圆底 + 1pt 白色 14% 细描边；
/// 分等级视觉由 `TierEmblem` + `MemberVipBadge` 承担（素材 `tier_1_iron`…`tier_8_meteor`）。
/// 接入口径：
/// - 优先级：用户自选头像框 `frameURL`（由 `AppAvatar` 渲染）> `TierFrame(tier:)` > 基础圆头像；
/// - `tier` 为 nil 或非 1...8（未拥有/未知段位）时本组件不渲染，**不回落 V1**，调用方回退基础头像；
/// - 推荐直接给 `AppAvatar` 传 `tier: level?.tier`，自动按上述优先级渲染。
struct TierFrame: View {

    let tier: Int?
    var size: CGFloat
    var avatar: String?
    var contentDescription: String?

    init(tier: Int?, size: CGFloat = 36, avatar: String? = nil, contentDescription: String? = nil) {
        self.tier = tier
        self.size = size
        self.avatar = avatar
        self.contentDescription = contentDescription
    }

    var body: some View {
        if let rawTier = tier, (1...8).contains(rawTier) {
            ZStack {
                Circle()
                    .fill(Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x19 / 255))
                if let avatar, !avatar.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    AsyncImage(url: webImageURL(avatar)) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 1))
            .accessibilityLabel(contentDescription ?? "会员头像")
        }
    }
}

/// 统一会员昵称旁小牌（对齐安卓 `MemberVipBadge.kt` v248 口径）。
///
/// - 3 秒斜向金属流光 + V 等级（衬线超粗）+ 段位名 + 分隔线 + Lv（默认 `small: true`）；
/// - `small: false` 为个人页身份区普通尺寸；`compact: true` 为广场作者小卡（隐藏纹章与 Lv）；
/// - 纹章使用 v248 段位 PNG（`TierEmblem`，`showEmblem` 默认开启）；段位色优先后台 `colorHex`，
///   否则按 `tier` 取默认色；未知段位名按安卓逻辑回落 V1（生产配置名/历史别名/v248 新名均已覆盖）；
/// - 开启「减弱动态效果」时不播放流光（静态降级）。
///
/// 用法：
/// ```swift
/// MemberVipBadge(tier: level.tier, name: level.name, levelInTier: level.levelInTier,
///                colorHex: level.color, small: true)
/// MemberVipBadge(tier: level?.tier, name: level?.name, levelInTier: level?.levelInTier,
///                colorHex: level?.color, small: false)
/// ```
struct MemberVipBadge: View {

    let tier: Int?
    let name: String?
    let levelInTier: Int?
    let colorHex: String?
    let compact: Bool
    let small: Bool
    let showEmblem: Bool
    let showLevel: Bool
    let onTap: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        tier: Int? = nil,
        name: String? = nil,
        levelInTier: Int? = nil,
        colorHex: String? = nil,
        compact: Bool = false,
        small: Bool = true,
        showEmblem: Bool = true,
        showLevel: Bool = true,
        onTap: (() -> Void)? = nil
    ) {
        self.tier = tier
        self.name = name
        self.levelInTier = levelInTier
        self.colorHex = colorHex
        self.compact = compact
        self.small = small
        self.showEmblem = showEmblem
        self.showLevel = showLevel
        self.onTap = onTap
    }

    private var badgeShape: UnevenRoundedRectangle {
        if compact || small {
            return UnevenRoundedRectangle(
                topLeadingRadius: 7,
                bottomLeadingRadius: 7,
                bottomTrailingRadius: 11,
                topTrailingRadius: 11
            )
        }
        return UnevenRoundedRectangle(
            topLeadingRadius: 9,
            bottomLeadingRadius: 9,
            bottomTrailingRadius: 14,
            topTrailingRadius: 14
        )
    }

    var body: some View {
        if let rawName = name,
           !rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let level = resolvedLevel(name: rawName)
            let color = MemberTierTheme.color(hex: colorHex, tier: level)
            if let onTap {
                badgeContent(name: rawName, level: level, color: color)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onTap)
            } else {
                badgeContent(name: rawName, level: level, color: color)
            }
        }
    }

    private func resolvedLevel(name: String) -> Int {
        if let tier, (1...8).contains(tier) { return tier }
        return MemberTierTheme.tier(fromName: name) ?? 1
    }

    private func badgeContent(name: String, level: Int, color: Color) -> some View {
        let minHeight: CGFloat = compact ? 23 : (small ? 25 : 31)
        let padH: CGFloat = compact ? 6 : (small ? 6 : 8)
        let padV: CGFloat = compact ? 2 : (small ? 1 : 2)
        let emblemSize: CGFloat = small ? 20 : 25
        let vSize: CGFloat = small ? 10 : 12
        let nameSize: CGFloat = small ? 9 : 11
        let lvSize: CGFloat = small ? 8 : 9
        let bgStart = compact
            ? MemberTierTheme.lerp(Color(red: 0x18 / 255, green: 0x15 / 255, blue: 0x1B / 255), color, 0.22)
            : MemberTierTheme.lerp(Color(red: 0x16 / 255, green: 0x11 / 255, blue: 0x17 / 255), color, 0.13)
        let bgEnd = Color(red: 0x0C / 255, green: 0x0C / 255, blue: 0x10 / 255)
        return HStack(spacing: 0) {
            if !compact && showEmblem {
                TierEmblem(tier: level, size: emblemSize)
                Spacer().frame(width: small ? 3 : 5)
            }
            Text("V\(level)")
                .font(.system(size: vSize, weight: .heavy, design: .serif))
                .foregroundStyle(color)
                .lineLimit(1)
            Spacer().frame(width: compact ? 3 : 4)
            Text(name)
                .font(.system(size: nameSize, weight: .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .truncationMode(.tail)
            if !compact && showLevel {
                Spacer().frame(width: 4)
                Rectangle()
                    .fill(color.opacity(0.26))
                    .frame(width: 1, height: small ? 8 : 9)
                Spacer().frame(width: 4)
                Text("Lv\(levelInTier ?? 1)")
                    .font(.system(size: lvSize, weight: .semibold))
                    .foregroundStyle(MemberTierTheme.lerp(color, .white, 0.30))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, padH)
        .padding(.vertical, padV)
        .frame(minHeight: minHeight)
        .background(
            LinearGradient(
                stops: [
                    .init(color: bgStart, location: 0),
                    .init(color: bgEnd, location: 0.72),
                    .init(color: bgEnd, location: 1),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(badgeShape)
        .overlay {
            if !reduceMotion {
                MemberVipSheenLayer(color: color)
                    .clipShape(badgeShape)
                    .allowsHitTesting(false)
            }
        }
        .overlay(badgeShape.stroke(color.opacity(0.48), lineWidth: 1))
    }
}

/// 会员牌 3 秒斜向金属流光（对齐安卓 MemberVipBadge `drawWithContent`）
private struct MemberVipSheenLayer: View {
    let color: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { timeline in
            let sheen = timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 3) / 3
            Canvas { context, size in
                context.drawMemberVipSheen(color: color, size: size, sheen: sheen)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private extension GraphicsContext {

    mutating func drawMemberVipSheen(color: Color, size: CGSize, sheen: Double) {
        guard size.width > 0, size.height > 0 else { return }
        let sheenAlpha: Double
        if sheen <= 0.16 {
            sheenAlpha = 0
        } else if sheen < 0.28 {
            sheenAlpha = 0.9 * ((sheen - 0.16) / 0.12)
        } else if sheen < 0.68 {
            sheenAlpha = 0.9 - 0.15 * ((sheen - 0.28) / 0.40)
        } else if sheen < 0.78 {
            sheenAlpha = 0.75 * (1 - (sheen - 0.68) / 0.10)
        } else {
            sheenAlpha = 0
        }
        guard sheenAlpha > 0 else { return }
        let moveT = min(max((sheen - 0.16) / 0.52, 0), 1)
        let diag = (size.width * size.width + size.height * size.height).squareRoot()
        let bandW = diag * 0.22
        let cx = -diag * 0.7 + (size.width + diag * 1.4) * CGFloat(moveT)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let gradient = Gradient(stops: [
            .init(color: .clear, location: 0.00),
            .init(color: color.opacity(0.20), location: 0.25),
            .init(color: Color.white.opacity(0.56), location: 0.50),
            .init(color: color.opacity(0.20), location: 0.75),
            .init(color: .clear, location: 1.00),
        ])
        drawLayer { layer in
            layer.opacity = sheenAlpha
            layer.translateBy(x: center.x, y: center.y)
            layer.rotate(by: .degrees(-20))
            layer.translateBy(x: -center.x, y: -center.y)
            layer.fill(
                Path(CGRect(x: cx - bandW, y: -diag, width: bandW * 2, height: diag * 3)),
                with: .linearGradient(
                    gradient,
                    startPoint: CGPoint(x: cx - bandW, y: 0),
                    endPoint: CGPoint(x: cx + bandW, y: 0)
                )
            )
        }
    }
}
