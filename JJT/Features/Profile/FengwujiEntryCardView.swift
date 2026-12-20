import SwiftUI

/// 动态 Tab · 风物集入口大卡（票 35；高保真对齐安卓 FengwujiEntryCard.kt）。
///
/// <p>静态无字封面（`fengwuji_cover`）+ 原生叠加动态 `{lit} / {total} 枚星光`；
/// 计数只消费服务端 `litTotal/total`，任一缺失时不显示占位数字。卡宽等比 4:3。
struct FengwujiEntryCardView: View {

    let data: FengwujiResp?
    let onClick: () -> Void

    private static let countGold = FengwujiPalette.argb(0xFFF2E3C9)

    var body: some View {
        Button(action: onClick) {
            Color.clear
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .overlay {
                    GeometryReader { proxy in
                        cardContent(width: proxy.size.width, height: proxy.size.height)
                    }
                }
        }
        .buttonStyle(.plain)
        .background(FengwujiPalette.argb(0xFF100911))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(FengwujiPalette.argb(0x0DCDA460), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 24))
        .accessibilityLabel(accessibilityText)
    }

    private func cardContent(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Image("fengwuji_cover")
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipped()
                .accessibilityHidden(true)

            if let lit = data?.litTotal, let total = data?.total {
                countText(lit: lit, total: total, cardWidth: width)
                    .padding(.trailing, width * 0.05)
                    .padding(.bottom, width * 0.117)
            }
        }
        .frame(width: width, height: height)
    }

    /// 对齐安卓 buildAnnotatedString：三段不同字号同一基线，serif 单行。
    private func countText(lit: Int, total: Int, cardWidth: CGFloat) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            Text("\(lit)")
                .font(.system(size: cardWidth * 0.045, design: .serif))
                .foregroundStyle(Self.countGold)
            Text(" / \(total)")
                .font(.system(size: cardWidth * 0.031, design: .serif))
                .foregroundStyle(Self.countGold)
            Text(" 枚星光")
                .font(.system(size: cardWidth * 0.026, design: .serif))
                .foregroundStyle(Self.countGold.opacity(0.55))
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var accessibilityText: String {
        if let lit = data?.litTotal, let total = data?.total {
            return "进入风物集星系，已获得 \(lit)/\(total) 枚星光"
        }
        return "进入风物集星系"
    }
}

// MARK: - 资料卡 · 风物集紧凑入口（票 38；高保真对齐安卓 FengwujiEntryCard.kt 的 FengwujiCompactEntry）

private let fengwujiCompactGold = FengwujiPalette.argb(0xFFCDA460)

/// 12 个固定粒子相对坐标（对齐安卓 COMPACT_PARTICLES）
private let fengwujiCompactParticlePoints: [(CGFloat, CGFloat)] = [
    (0.08, 0.25), (0.16, 0.72), (0.28, 0.18), (0.37, 0.62),
    (0.46, 0.30), (0.55, 0.80), (0.64, 0.20), (0.72, 0.55),
    (0.81, 0.35), (0.90, 0.70), (0.95, 0.22), (0.24, 0.85),
]

/// 资料卡 · 风物集紧凑入口（票 38）：
/// 粒子封面 + 动态 lit/total + 探索星系；点击在当前资料卡上覆盖打开完整星系。
/// 显隐只消费 profile-features（开关关闭/未加载不渲染）；计数只取服务端值，任一缺失不显示数字。
struct FengwujiCompactEntryView: View {

    let data: FengwujiResp?
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            ZStack {
                FengwujiCompactParticlesCanvas()
                contentRow
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(
                LinearGradient(
                    colors: [
                        FengwujiPalette.argb(0xFF1A0F1C),
                        FengwujiPalette.argb(0xFF0C0911),
                        FengwujiPalette.argb(0xFF120B0F)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(fengwujiCompactGold.opacity(0.24), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(accessibilityText)
    }

    private var contentRow: some View {
        HStack(spacing: 0) {
            Image(systemName: "star")
                .font(.system(size: 19))
                .foregroundStyle(fengwujiCompactGold)
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
            Spacer().frame(width: 10)
            VStack(alignment: .leading, spacing: 0) {
                Text("风物集")
                    .font(.system(size: 13, weight: .semibold, design: .serif))
                    .tracking(1.2)
                    .foregroundStyle(FengwujiPalette.argb(0xFFF0E5D2))
                    .lineLimit(1)
                Spacer().frame(height: 2)
                Text(subtitleText)
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.42))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 8)
            Text("探索星系")
                .font(.system(size: 10))
                .foregroundStyle(fengwujiCompactGold.opacity(0.85))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Spacer().frame(width: 2)
            Text("›")
                .font(.system(size: 16))
                .foregroundStyle(fengwujiCompactGold.opacity(0.85))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 计数只取服务端 litTotal/total，任一缺失返回 nil（不展示占位数字）
    private var countText: String? {
        guard let lit = data?.litTotal, let total = data?.total else { return nil }
        return "\(lit)/\(total)"
    }

    private var subtitleText: String {
        countText.map { "已收录 \($0) 枚星光" } ?? "星轨同步中"
    }

    private var accessibilityText: String {
        countText.map { "探索风物集星系，已获得 \($0) 枚星光" } ?? "探索风物集星系"
    }
}

/// 紧凑入口背景粒子：左侧柔光 + 12 个稀疏星点（对齐安卓 Canvas 绘制参数）
private struct FengwujiCompactParticlesCanvas: View {

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let glowRadius = size.height * 0.55
            let glowCenter = CGPoint(x: size.width * 0.07, y: size.height * 0.5)
            context.fill(
                Path(ellipseIn: CGRect(
                    x: glowCenter.x - glowRadius,
                    y: glowCenter.y - glowRadius,
                    width: glowRadius * 2,
                    height: glowRadius * 2
                )),
                with: .color(FengwujiPalette.argb(0x33CDA460))
            )
            for (index, point) in fengwujiCompactParticlePoints.enumerated() {
                let radius = 1 + CGFloat(index % 2) * 0.7
                let center = CGPoint(
                    x: size.width * point.0,
                    y: size.height * point.1
                )
                let alpha = 0.16 + Double(index % 3) * 0.10
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: center.x - radius,
                        y: center.y - radius,
                        width: radius * 2,
                        height: radius * 2
                    )),
                    with: .color(fengwujiCompactGold.opacity(alpha))
                )
            }
        }
        .allowsHitTesting(false)
    }
}
