import SwiftUI
import Foundation

// MARK: - 右侧三个抽屉（UI-SPEC 2.5）：奖品一览 / 抽奖记录 / 活动规则

private let drawerGlass = Color(wheelARGB: 0x0DFFFFFF)
private let drawerPrizeRowStroke = Color(wheelARGB: 0x12FFFFFF)
private let drawerRecordRowStroke = Color(wheelARGB: 0x0FFFFFFF)
private let drawerIconBase = Color(wheelARGB: 0x12FFFFFF)
private let drawerIconBaseStroke = Color(wheelARGB: 0x24FFFFFF)

struct WheelDrawerHost: View {
    let drawer: WheelDrawer?
    let prizes: [WheelPrizeView]
    let records: WheelRecordList
    let rules: [String]
    let topInset: CGFloat
    let bottomInset: CGFloat
    let onClose: () -> Void
    let onLoadMore: () -> Void
    let onGoRedeem: (Int64) -> Void

    var body: some View {
        GeometryReader { geo in
            let drawerWidth = min(geo.size.width * 0.88, 330)
            let slideActive = WheelOffsetTransitionModifier(offset: CGSize(width: drawerWidth * 1.04, height: 0))
            let slideIdentity = WheelOffsetTransitionModifier(offset: .zero)
            let slideTransition = AnyTransition.asymmetric(
                insertion: .modifier(active: slideActive, identity: slideIdentity),
                removal: .modifier(active: slideActive, identity: slideIdentity)
            )
            ZStack(alignment: .trailing) {
                ZStack {
                    if drawer != nil {
                        WheelPalette.sheetMask
                            .contentShape(Rectangle())
                            .onTapGesture(perform: onClose)
                            .transition(.opacity)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .animation(.easeInOut(duration: 0.25), value: drawer != nil)

                ZStack(alignment: .trailing) {
                    if let drawer = drawer {
                        WheelDrawerPanel(
                            drawer: drawer,
                            prizes: prizes,
                            records: records,
                            rules: rules,
                            topInset: topInset,
                            bottomInset: bottomInset,
                            onClose: onClose,
                            onLoadMore: onLoadMore,
                            onGoRedeem: onGoRedeem
                        )
                        .frame(width: drawerWidth, height: geo.size.height)
                        .transition(slideTransition)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .trailing)
                .animation(.timingCurve(0.3, 1, 0.4, 1, duration: 0.3), value: drawer != nil)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// 抽屉本体：贴右、通到顶和底，左侧上下圆角 20，抽屉渐变底，1px 描边
private struct WheelDrawerPanel: View {
    let drawer: WheelDrawer
    let prizes: [WheelPrizeView]
    let records: WheelRecordList
    let rules: [String]
    let topInset: CGFloat
    let bottomInset: CGFloat
    let onClose: () -> Void
    let onLoadMore: () -> Void
    let onGoRedeem: (Int64) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text(drawer.title)
                    .font(.system(size: 15, weight: .black))
                    .tracking(1)
                    .foregroundStyle(WheelPalette.textMain)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                WheelDrawerCloseButton(onClose: onClose)
            }
            .frame(height: 26)

            Spacer().frame(height: 8)

            contentArea
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if drawer == .prize {
                Spacer().frame(height: 6)
                Text("边框颜色 = 奖品品质：金色至臻 / 紫色史诗 / 蓝色稀有 / 白色普通")
                    .font(.system(size: 10))
                    .lineSpacing(10 * 0.45)
                    .foregroundStyle(WheelPalette.textWeak)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, topInset + 12)
        .padding(.bottom, bottomInset + 12)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            LinearGradient(
                colors: [WheelPalette.drawerTop, WheelPalette.drawerBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 20,
                bottomLeadingRadius: 20,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0
            )
        )
        .overlay(
            UnevenRoundedRectangle(
                topLeadingRadius: 20,
                bottomLeadingRadius: 20,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0
            )
            .stroke(WheelPalette.strokeWarm, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.6), radius: 20, x: 0, y: 0)
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    @ViewBuilder
    private var contentArea: some View {
        switch drawer {
        case .prize:
            WheelPrizeDrawer(prizes: prizes)
        case .record:
            WheelRecordDrawer(records: records, onLoadMore: onLoadMore, onGoRedeem: onGoRedeem)
        case .rule:
            WheelRuleDrawer(rules: rules)
        }
    }
}

private struct WheelDrawerCloseButton: View {
    let onClose: () -> Void

    var body: some View {
        Button(action: onClose) {
            LucideIcon(name: "ic_lucide_x", size: 13, color: WheelPalette.textMain)
                .frame(width: 26, height: 26)
                .background(Color(wheelARGB: 0x14FFFFFF))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(WheelPalette.strokeWarm, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 奖品一览

private struct WheelPrizeDrawer: View {
    let prizes: [WheelPrizeView]

    private var sortedPrizes: [WheelPrizeView] {
        sortPrizesByTierDesc(prizes)
    }

    var body: some View {
        if prizes.isEmpty {
            WheelDrawerEmpty(text: "暂无奖品")
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 5) {
                    ForEach(Array(sortedPrizes.enumerated()), id: \.offset) { _, prize in
                        WheelPrizeDrawerRow(prize: prize)
                    }
                }
            }
        }
    }
}

private struct WheelPrizeDrawerRow: View {
    let prize: WheelPrizeView

    private var subtitle: String {
        wheelNonBlank(prize.desc) ?? ""
    }

    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 11)
                    .fill(wheelDrawerIconBase(prize.tier))
                WheelRemoteImage(urlString: prize.icon, size: 19)
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 11))
            .overlay(
                RoundedRectangle(cornerRadius: 11)
                    .stroke(wheelDrawerIconStroke(prize.tier), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 0) {
                Text(prize.name)
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(WheelPalette.textMain)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !subtitle.isEmpty || prize.exhausted {
                    HStack(spacing: 4) {
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 10))
                                .foregroundStyle(WheelPalette.textWeak)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if prize.exhausted {
                            Text("已达上限")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(WheelPalette.gold)
                                .lineLimit(1)
                        }
                    }
                    .padding(.top, 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 0) {
                Text("已获得")
                    .font(.system(size: 10))
                    .foregroundStyle(WheelPalette.textWeak)
                Text("\(prize.myWins)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            if let colors = wheelDrawerRowFill(prize.tier) {
                WheelDrawerAngledBackground(colors: colors, dirX: 0.985, dirY: 0.174)
            } else {
                drawerGlass
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(wheelDrawerRowStroke(prize.tier), lineWidth: 1)
        )
    }
}

/// 奖品行底渐变（100°）：至臻 .16 / 史诗 .15 / 稀有 .12 → 白色 .04；普通无渐变
private func wheelDrawerRowFill(_ tier: String?) -> [Color]? {
    switch tier {
    case "ur": return [Color(wheelARGB: 0x29F6D57A), Color(wheelARGB: 0x0AFFFFFF)]
    case "ssr": return [Color(wheelARGB: 0x26C08CFF), Color(wheelARGB: 0x0AFFFFFF)]
    case "sr": return [Color(wheelARGB: 0x1F6FB6FF), Color(wheelARGB: 0x0AFFFFFF)]
    default: return nil
    }
}

private func wheelDrawerRowStroke(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelARGB: 0x99F6D57A)
    case "ssr": return Color(wheelARGB: 0x8CC08CFF)
    case "sr": return Color(wheelARGB: 0x736FB6FF)
    default: return drawerPrizeRowStroke
    }
}

private func wheelDrawerIconBase(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelARGB: 0x24F6D57A)
    case "ssr": return Color(wheelARGB: 0x21C08CFF)
    case "sr": return Color(wheelARGB: 0x1F6FB6FF)
    default: return drawerIconBase
    }
}

private func wheelDrawerIconStroke(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelARGB: 0xB3F6D57A)
    case "ssr": return Color(wheelARGB: 0xA6C08CFF)
    case "sr": return Color(wheelARGB: 0x8C6FB6FF)
    default: return drawerIconBaseStroke
    }
}

private struct WheelDrawerAngledBackground: View {
    let colors: [Color]
    let dirX: CGFloat
    let dirY: CGFloat

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            if w > 0 && h > 0 {
                let half = (w * dirX + h * dirY) / 2
                let cx = w / 2
                let cy = h / 2
                LinearGradient(
                    colors: colors,
                    startPoint: UnitPoint(
                        x: (cx - dirX * half) / w,
                        y: (cy - dirY * half) / h
                    ),
                    endPoint: UnitPoint(
                        x: (cx + dirX * half) / w,
                        y: (cy + dirY * half) / h
                    )
                )
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 抽奖记录

private struct WheelRecordDrawer: View {
    let records: WheelRecordList
    let onLoadMore: () -> Void
    let onGoRedeem: (Int64) -> Void

    var body: some View {
        if records.items.isEmpty {
            if records.loading {
                WheelDrawerEmpty(text: "加载中…")
            } else if records.failed {
                WheelDrawerRetry(onRetry: onLoadMore)
                    .padding(.vertical, 30)
            } else if records.loaded {
                WheelDrawerEmpty(text: "还没有抽奖记录")
            } else {
                WheelDrawerEmpty(text: "加载中…")
            }
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 5) {
                    ForEach(Array(records.items.enumerated()), id: \.offset) { index, record in
                        WheelRecordDrawerRow(record: record, onGoRedeem: onGoRedeem)
                            .onAppear {
                                if index >= records.items.count - 2 && records.hasMore && !records.loading {
                                    onLoadMore()
                                }
                            }
                    }
                    if records.loading || records.failed {
                        if records.failed {
                            WheelDrawerRetry(onRetry: onLoadMore)
                                .padding(.vertical, 10)
                        } else {
                            Text("加载中…")
                                .font(.system(size: 10.5))
                                .foregroundStyle(WheelPalette.textWeak)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                    }
                }
            }
        }
    }
}

/// 记录行：时间、图标、奖品名、品质名；商品类在名称下方追加状态行
private struct WheelRecordDrawerRow: View {
    let record: WheelRecordView
    let onGoRedeem: (Int64) -> Void

    private var timeText: String {
        if let time = record.time {
            return formatWheelTime(time)
        }
        return ""
    }

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Text(timeText)
                .font(.system(size: 11.5))
                .foregroundStyle(WheelPalette.textWeak)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    if let icon = record.icon, !icon.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        WheelRemoteImage(urlString: icon, size: 16)
                    }
                    Text(record.label)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(wheelRecordNameColor(record.tier))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                if let status = record.status {
                    Spacer().frame(height: 3)
                    HStack(spacing: 6) {
                        Text(status.text)
                            .font(.system(size: 10))
                            .foregroundStyle(wheelProductStatusColor(status.status))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if status.showRedeem, let orderId = record.orderId {
                            WheelRedeemButton {
                                onGoRedeem(orderId)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(wheelTierName(record.tier))
                .font(.system(size: 11.5))
                .foregroundStyle(WheelPalette.textWeak)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(drawerGlass)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(drawerRecordRowStroke, lineWidth: 1)
        )
    }
}

private struct WheelRedeemButton: View {
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            Text("去核销")
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(WheelPalette.gold)
                .lineLimit(1)
                .frame(height: 22)
                .padding(.horizontal, 8)
                .background(Color(wheelARGB: 0x1FF3C66A))
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(Color(wheelARGB: 0x80F3C66A), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

private func wheelRecordNameColor(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelRGB: 0xF6D57A)
    case "ssr": return Color(wheelRGB: 0xD6A8FF)
    case "sr": return Color(wheelRGB: 0x9FD0FF)
    default: return WheelPalette.textMain
    }
}

private func wheelProductStatusColor(_ status: WheelProductStatus) -> Color {
    switch status {
    case .pending: return WheelPalette.gold
    case .redeemed: return Color(wheelRGB: 0x9FE0B8)
    case .expired: return WheelPalette.textWeak
    case .granting: return Color(wheelRGB: 0x9FD0FF)
    case .failed: return Color(wheelRGB: 0xFF9C9C)
    }
}

// MARK: - 活动规则

private struct WheelRuleDrawer: View {
    let rules: [String]

    var body: some View {
        if rules.isEmpty {
            WheelDrawerEmpty(text: "暂无规则")
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 5) {
                    ForEach(Array(rules.enumerated()), id: \.offset) { index, rule in
                        WheelRuleItem(number: index + 1, text: rule)
                    }
                }
            }
        }
    }
}

/// 规则条目：序号徽标 18、正文 11.5/1.45，数字金色加粗
private struct WheelRuleItem: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Text("\(number)")
                .font(.system(size: 10.5))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(width: 18, height: 18)
                .background(WheelPalette.primaryGradient)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            wheelRuleBodyText(text)
                .lineSpacing(11.5 * 0.45)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(drawerGlass)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(drawerPrizeRowStroke, lineWidth: 1)
        )
    }
}

/// 正文里的阿拉伯数字标金色、字重 800（UI-SPEC 2.5）
private func wheelRuleBodyText(_ text: String) -> Text {
    let baseFont = Font.system(size: 11.5)
    let normalColor = Color(wheelRGB: 0xF0DCD5)
    var output = Text("")
    var normal = ""
    var number = ""

    func flushNormal() {
        guard !normal.isEmpty else { return }
        output = output + Text(normal).font(baseFont).foregroundColor(normalColor)
        normal = ""
    }
    func flushNumber() {
        guard !number.isEmpty else { return }
        output = output + Text(number)
            .font(.system(size: 11.5, weight: .heavy))
            .foregroundColor(WheelPalette.gold)
        number = ""
    }

    for ch in text {
        if ch >= "0" && ch <= "9" {
            flushNormal()
            number.append(ch)
        } else {
            flushNumber()
            normal.append(ch)
        }
    }
    flushNormal()
    flushNumber()
    return output
}

// MARK: - 空态 / 失败

private struct WheelDrawerEmpty: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(WheelPalette.textWeak)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
    }
}

private struct WheelDrawerRetry: View {
    let onRetry: () -> Void

    var body: some View {
        Button(action: onRetry) {
            Text("加载失败，点击重试")
                .font(.system(size: 12))
                .foregroundStyle(WheelPalette.textWeak)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
