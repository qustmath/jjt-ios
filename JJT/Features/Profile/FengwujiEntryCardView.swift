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
