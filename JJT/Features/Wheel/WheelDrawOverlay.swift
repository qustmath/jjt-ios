import SwiftUI
import Foundation

// MARK: - 抽取动效层（UI-SPEC 2.3）与开奖弹窗（UI-SPEC 2.4）
// 只按 WheelPageState 的 draw / result 渲染，节奏由 ViewModel 脚本驱动。

private let wheelCellBase = Color(wheelARGB: 0x0FFFFFFF)
private let wheelCellStroke = Color(wheelARGB: 0x24FFFFFF)
private let wheelChipBase = Color(wheelARGB: 0x14FFFFFF)
private let wheelChipStroke = Color(wheelARGB: 0x33FFFFFF)
private let wheelMarkGlow = Color(wheelRGB: 0xFFD282)

/// 落点滚动缓动：前 86% 线性走完 95% 路程，后 14% 二次缓出走完剩下 5%
private func wheelLandingEase(_ fraction: Double) -> Double {
    let f = min(max(fraction, 0), 1)
    if f < 0.86 {
        return (f / 0.86) * 0.95
    }
    let tail = (f - 0.86) / 0.14
    return 0.95 + 0.05 * (1 - (1 - tail) * (1 - tail))
}

// MARK: - 抽取动效层

struct WheelDrawLayer: View {
    let stage: WheelDrawStage
    let onSkip: () -> Void

    @State private var entered = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                WheelDrawBackdrop()
                    .frame(width: geo.size.width, height: geo.size.height)

                VStack(spacing: 0) {
                    Text(stage.title)
                        .font(.system(size: 20, weight: .black))
                        .tracking(3)
                        .foregroundStyle(Color(wheelRGB: 0xFFF2EA))
                        .shadow(color: Color(wheelARGB: 0x99FF6E5A), radius: 9)
                        .lineLimit(1)

                    Spacer().frame(height: 4)

                    Text(stage.subtitle)
                        .font(.system(size: 11))
                        .tracking(1)
                        .foregroundStyle(WheelPalette.textSub)
                        .lineLimit(1)

                    Spacer().frame(height: 16)

                    WheelDrawStrip(stage: stage)

                    Spacer().frame(height: 16)

                    WheelDrawCurrentName(current: stage.current)

                    Spacer().frame(height: 16)

                    WheelDrawTray(collected: stage.collected)

                    Spacer().frame(height: 16)

                    Text("点击任意位置可跳过")
                        .font(.system(size: 10.5))
                        .foregroundStyle(WheelPalette.textWeak)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .onTapGesture(perform: onSkip)
        }
        .opacity(entered ? 1 : 0)
        .onAppear {
            withAnimation(.easeOut(duration: 0.22)) { entered = true }
        }
    }
}

/// 动效层背景：径向渐变，中心 50% 42%
private struct WheelDrawBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let dx = Double(w) / 2
            let dy1 = Double(h) * 0.42
            let dy2 = Double(h) * 0.58
            let radius = CGFloat(max((dx * dx + dy1 * dy1).squareRoot(), (dx * dx + dy2 * dy2).squareRoot()))
            RadialGradient(
                gradient: Gradient(stops: [
                    .init(color: Color(wheelARGB: 0xEB3C1014), location: 0),
                    .init(color: Color(wheelARGB: 0xF5080304), location: 1),
                ]),
                center: UnitPoint(x: 0.5, y: 0.42),
                startRadius: 0,
                endRadius: radius
            )
            .frame(width: w, height: h)
        }
    }
}

/**
 * 滚动窗口：占满宽度、高 100，两端 17% / 83% 渐隐；
 * 奖品条位置由 stage.spin 与 stage.stripIndex 决定，只按脚本动。
 */
private struct WheelDrawStrip: View {
    let stage: WheelDrawStage

    @State private var animFrom: Double
    @State private var animTo: Double
    @State private var animStart: Date = .distantPast
    @State private var animDuration: Double = 0
    @State private var animEasing: WheelSpinEasing = .linear
    @State private var pulse: CGFloat = 0
    @State private var pulseTask: Task<Void, Never>?
    @State private var appeared = false

    private let itemSize: CGFloat = 84
    private let itemGap: CGFloat = 10
    private let windowHeight: CGFloat = 100
    private let itemTop: CGFloat = 8
    private let settleMs: Double = 100

    init(stage: WheelDrawStage) {
        self.stage = stage
        let initial = Double(stage.spin?.fromIndex ?? stage.stripIndex)
        _animFrom = State(initialValue: initial)
        _animTo = State(initialValue: initial)
    }

    private var selectedIndex: Int? {
        (stage.spin == nil && stage.current != nil) ? stage.stripIndex : nil
    }

    private func currentPosition(at date: Date) -> Double {
        guard animDuration > 0 else { return animTo }
        let elapsed = max(date.timeIntervalSince(animStart), 0)
        let fraction = elapsed / animDuration
        let eased: Double
        if fraction >= 1 {
            return animTo
        }
        switch animEasing {
        case .linear:
            eased = fraction
        case .landing:
            eased = wheelLandingEase(fraction)
        }
        return animFrom + (animTo - animFrom) * eased
    }

    private func startSpin(_ spin: WheelSpin) {
        let now = Date()
        // 正常情况下当前位置 == spin.fromIndex；周期变化重新起步时也保持不瞬移
        let current = currentPosition(at: now)
        animFrom = current
        animTo = Double(spin.toIndex)
        animStart = now
        animDuration = Double(spin.durationMs) / 1000
        animEasing = spin.easing
    }

    private func settle(at date: Date) {
        let current = currentPosition(at: date)
        let target = Double(stage.stripIndex)
        if abs(current - target) > 0.0001 {
            animFrom = current
            animTo = target
            animStart = date
            animDuration = settleMs / 1000
            animEasing = .linear
        } else {
            animFrom = target
            animTo = target
            animDuration = 0
            animStart = .distantPast
        }
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            TimelineView(.animation) { timeline in
                let position = currentPosition(at: timeline.date)
                let base = Int(position.rounded())
                let period = stage.prizes.count
                ZStack {
                    // 滚动内容：裁剪 + 两端渐隐
                    ZStack {
                        if period > 0 {
                            ForEach((base - 3)...(base + 4), id: \.self) { index in
                                let safeIndex = ((index % period) + period) % period
                                let prize = stage.prizes[safeIndex]
                                WheelDrawStripItem(prize: prize, selected: selectedIndex == index)
                                    .position(
                                        x: width / 2 + (CGFloat(index) - CGFloat(position)) * (itemSize + itemGap),
                                        y: itemTop + itemSize / 2
                                    )
                            }
                        }
                    }
                    .frame(width: width, height: windowHeight)
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black, location: 0.17),
                                .init(color: .black, location: 0.83),
                                .init(color: .clear, location: 1),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )

                    // 选中框画在裁剪层之外：发光不被窗口裁掉
                    WheelDrawMark(pulse: pulse)
                }
                .frame(width: width, height: windowHeight)
            }
        }
        .frame(height: windowHeight)
        .onAppear {
            appeared = true
            if let spin = stage.spin {
                startSpin(spin)
            }
        }
        .onChange(of: stage.spin) { _, newValue in
            guard appeared else { return }
            if let spin = newValue {
                startSpin(spin)
            } else {
                settle(at: Date())
            }
        }
        .onChange(of: stage.collected.count) { _, count in
            pulseTask?.cancel()
            pulse = 0
            guard count > 0 else { return }
            pulseTask = Task { @MainActor in
                // 选中框命中：0.34s，35% 处放大到 1.12
                withAnimation(.easeOut(duration: 0.119)) { pulse = 1 }
                try? await Task.sleep(nanoseconds: 119_000_000)
                if Task.isCancelled { return }
                withAnimation(.easeInOut(duration: 0.221)) { pulse = 0 }
            }
        }
        .onDisappear {
            pulseTask?.cancel()
            pulseTask = nil
        }
    }
}

/// 奖品格：84×84，圆角 14，图片 34；选中放大到 1.16、金色描边与发光（过渡 0.14s）
private struct WheelDrawStripItem: View {
    let prize: WheelPrizeView
    let selected: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(wheelCellBase)
            if selected {
                RoundedRectangle(cornerRadius: 14)
                    .fill(
                        RadialGradient(
                            colors: [.clear, wheelMarkGlow.opacity(0.3)],
                            center: .center,
                            startRadius: 8,
                            endRadius: 58
                        )
                    )
            }
            WheelRemoteImage(urlString: prize.icon, size: 34)
        }
        .frame(width: 84, height: 84)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(wheelTierCellStroke(prize.tier), lineWidth: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(WheelPalette.gold, lineWidth: 1)
                .opacity(selected ? 1 : 0)
        )
        .scaleEffect(selected ? 1.16 : 1)
        .shadow(color: wheelMarkGlow.opacity(selected ? 0.9 : 0), radius: selected ? 24 : 0)
        .animation(.easeOut(duration: 0.14), value: selected)
    }
}

private func wheelTierCellStroke(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelARGB: 0x73F6D57A)
    case "ssr": return Color(wheelARGB: 0x73C08CFF)
    case "sr": return Color(wheelARGB: 0x666FB6FF)
    default: return wheelCellStroke
    }
}

/// 选中框：96×96、圆角 17、2px 金色描边，外发光 22 与内发光 18（无上下小三角）
private struct WheelDrawMark: View {
    let pulse: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 17)
                .stroke(wheelMarkGlow.opacity(0.22 + 0.28 * pulse), lineWidth: 6)
                .blur(radius: 5)
                .clipShape(RoundedRectangle(cornerRadius: 17))
            RoundedRectangle(cornerRadius: 17)
                .stroke(WheelPalette.gold, lineWidth: 2)
                .padding(1)
        }
        .frame(width: 96, height: 96)
        .scaleEffect(1 + 0.12 * pulse)
        .shadow(color: wheelMarkGlow.opacity(0.5 + 0.45 * pulse), radius: 11)
    }
}

/// 当前奖品名：高 20，稀有及以上按品质名称色；出现时上移 4 并淡入（0.18s）
private struct WheelDrawCurrentName: View {
    let current: WheelPrizeView?

    var body: some View {
        ZStack {
            if let current = current {
                WheelCurrentNameText(prize: current)
                    .id(current)
            }
        }
        .frame(height: 20)
    }
}

private struct WheelCurrentNameText: View {
    let prize: WheelPrizeView
    @State private var shown = false

    var body: some View {
        Text(prize.label)
            .font(.system(size: 13.5, weight: .heavy))
            .tracking(1)
            .foregroundStyle(wheelDrawPrizeNameColor(prize.tier))
            .lineLimit(1)
            .truncationMode(.tail)
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 4)
            .onAppear {
                withAnimation(.easeOut(duration: 0.18)) { shown = true }
            }
    }
}

private func wheelDrawPrizeNameColor(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelRGB: 0xF6D57A)
    case "ssr": return Color(wheelRGB: 0xD6A8FF)
    case "sr": return Color(wheelRGB: 0x9FD0FF)
    default: return .white
    }
}

/// 已抽奖品栏：居中可换行、间距 5、最小高 36、最大宽 330
private struct WheelDrawTray: View {
    let collected: [WheelPrizeView]

    var body: some View {
        WheelFlowLayout(spacing: 5) {
            ForEach(Array(collected.enumerated()), id: \.offset) { _, prize in
                WheelTrayChip(prize: prize)
            }
        }
        .frame(maxWidth: 330)
        .frame(minHeight: 36, alignment: .top)
    }
}

/// 已抽小片：34×34，圆角 10，图片 17；弹出 0.26s 缩放 0.2 → 1 并淡入
private struct WheelTrayChip: View {
    let prize: WheelPrizeView
    @State private var shown = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(wheelTierChipBase(prize.tier))
            WheelRemoteImage(urlString: prize.icon, size: 17)
        }
        .frame(width: 34, height: 34)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(wheelTierChipStroke(prize.tier), lineWidth: 1)
        )
        .scaleEffect(shown ? 1 : 0.2)
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(.easeOut(duration: 0.26)) { shown = true }
        }
    }
}

private func wheelTierChipBase(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelARGB: 0x29F6D57A)
    case "ssr": return Color(wheelARGB: 0x29C08CFF)
    case "sr": return Color(wheelARGB: 0x246FB6FF)
    default: return wheelChipBase
    }
}

private func wheelTierChipStroke(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelARGB: 0xBFF6D57A)
    case "ssr": return Color(wheelARGB: 0xB3C08CFF)
    case "sr": return Color(wheelARGB: 0xA66FB6FF)
    default: return wheelChipStroke
    }
}

/// 居中换行布局（替代 Compose FlowRow）
private struct WheelFlowLayout: Layout {
    var spacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = min(proposal.width ?? 330, 330)
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0
        var hasAny = false
        for size in sizes {
            hasAny = true
            if rowWidth > 0 && rowWidth + spacing + size.width > maxWidth {
                maxRowWidth = max(maxRowWidth, rowWidth)
                totalHeight += rowHeight + spacing
                rowWidth = 0
                rowHeight = 0
            }
            if rowWidth > 0 { rowWidth += spacing }
            rowWidth += size.width
            rowHeight = max(rowHeight, size.height)
        }
        if rowWidth > 0 || !hasAny {
            maxRowWidth = max(maxRowWidth, rowWidth)
            totalHeight += rowHeight
        }
        return CGSize(width: min(maxRowWidth, maxWidth), height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = max(min(bounds.width, 330), 1)
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var rows: [[(index: Int, size: CGSize)]] = []
        var current: [(index: Int, size: CGSize)] = []
        var rowWidth: CGFloat = 0
        for (index, size) in sizes.enumerated() {
            if !current.isEmpty && rowWidth + spacing + size.width > maxWidth {
                rows.append(current)
                current = []
                rowWidth = 0
            }
            if !current.isEmpty { rowWidth += spacing }
            rowWidth += size.width
            current.append((index, size))
        }
        if !current.isEmpty { rows.append(current) }
        var y = bounds.minY
        for row in rows {
            let rowWidth = row.reduce(CGFloat(0)) { $0 + $1.size.width }
                + CGFloat(max(row.count - 1, 0)) * spacing
            let rowHeight = row.map { $0.size.height }.max() ?? 0
            var x = bounds.minX + (bounds.width - rowWidth) / 2
            for item in row {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: item.size.width, height: item.size.height)
                )
                x += item.size.width + spacing
            }
            y += rowHeight + spacing
        }
    }
}

// MARK: - 开奖弹窗

/**
 * 开奖弹窗宿主：遮罩 0.25s 淡入、面板 0.3s 缩放 0.86 → 1 并淡入（UI-SPEC 2.4）。
 */
struct WheelResultModalHost: View {
    let result: WheelResultView?
    let onClose: () -> Void
    let onDrawAgain: () -> Void

    var body: some View {
        GeometryReader { geo in
            let maxHeight = geo.size.height * 0.88
            ZStack {
                ZStack {
                    if result != nil {
                        WheelPalette.resultMask
                            .contentShape(Rectangle())
                            .onTapGesture(perform: onClose)
                            .transition(.opacity)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .animation(.easeInOut(duration: 0.25), value: result != nil)

                ZStack {
                    if let result = result {
                        WheelResultPanel(
                            result: result,
                            maxHeight: maxHeight,
                            onClose: onClose,
                            onDrawAgain: onDrawAgain
                        )
                        .frame(maxWidth: 360)
                        .padding(16)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.86)),
                            removal: .opacity
                        ))
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .animation(.timingCurve(0.3, 1.4, 0.5, 1, duration: 0.3), value: result != nil)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

private struct WheelPanelContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct WheelCardHeightKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        for (key, height) in nextValue() {
            value[key] = max(value[key] ?? 0, height)
        }
    }
}

/// 弹窗面板：最大宽 360、最大高 88%、内容可滚动，圆角 20
private struct WheelResultPanel: View {
    let result: WheelResultView
    let maxHeight: CGFloat
    let onClose: () -> Void
    let onDrawAgain: () -> Void

    @State private var contentHeight: CGFloat = 0

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                Text(result.title)
                    .font(.system(size: 18, weight: .black))
                    .tracking(2)
                    .foregroundStyle(WheelPalette.textMain)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)

                Spacer().frame(height: 2)

                Text(result.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(WheelPalette.textSub)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)

                Spacer().frame(height: 10)

                cards

                Spacer().frame(height: 9)

                VStack(spacing: 6) {
                    if let best = result.best {
                        WheelBestBar(best: best)
                    }
                    if !result.notes.isEmpty {
                        WheelNoteBar(notes: result.notes)
                    }
                }
                .frame(maxWidth: .infinity)

                Spacer().frame(height: 10)

                HStack(spacing: 8) {
                    WheelResultButton(label: "知道了", primary: false, action: onClose)
                        .frame(maxWidth: .infinity)
                    WheelResultButton(label: result.againLabel, primary: true, action: onDrawAgain)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 13)
            .padding(.top, 15)
            .padding(.bottom, 13)
            .frame(maxWidth: .infinity)
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: WheelPanelContentHeightKey.self, value: proxy.size.height)
                }
            )
        }
        .frame(height: contentHeight > 0 ? min(contentHeight, maxHeight) : maxHeight)
        .background(
            LinearGradient(
                colors: [WheelPalette.panelTop, WheelPalette.panelBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(WheelPalette.strokeWarm, lineWidth: 1))
        .shadow(color: .black.opacity(0.6), radius: 30, x: 0, y: 24)
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture {}
        .onPreferenceChange(WheelPanelContentHeightKey.self) { height in
            if height > 0 {
                contentHeight = height
            }
        }
    }

    @ViewBuilder
    private var cards: some View {
        if result.count >= 10 {
            let rowCount = (result.prizes.count + 4) / 5
            VStack(spacing: 6) {
                ForEach(0..<rowCount, id: \.self) { rowIndex in
                    let start = rowIndex * 5
                    let end = min(start + 5, result.prizes.count)
                    if start < end {
                        WheelResultRow(
                            prizes: Array(result.prizes[start..<end]),
                            startIndex: start
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 6) {
                ForEach(Array(result.prizes.enumerated()), id: \.offset) { index, prize in
                    WheelResultCard(prize: prize, index: index, single: true, minHeight: 0)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// 十连一行 5 列：同一行卡片等高（行高取该行最高内容）
private struct WheelResultRow: View {
    let prizes: [WheelPrizeView]
    let startIndex: Int

    @State private var heights: [Int: CGFloat] = [:]

    var body: some View {
        let rowMax = heights.values.max() ?? 0
        HStack(alignment: .top, spacing: 6) {
            ForEach(Array(prizes.enumerated()), id: \.offset) { offset, prize in
                WheelResultCard(
                    prize: prize,
                    index: startIndex + offset,
                    single: false,
                    minHeight: rowMax
                )
                .frame(maxWidth: .infinity)
            }
            if prizes.count < 5 {
                ForEach(0..<(5 - prizes.count), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onPreferenceChange(WheelCardHeightKey.self) { newValues in
            var merged = heights
            for (key, value) in newValues {
                merged[key] = value
            }
            if merged != heights {
                heights = merged
            }
        }
    }
}

/// 开奖卡片：圆角 12；单抽一张大卡，十连 5 列小卡；翻入 0.42s、逐张延迟 45ms（封顶 450ms）
private struct WheelResultCard: View {
    let prize: WheelPrizeView
    let index: Int
    let single: Bool
    let minHeight: CGFloat

    @State private var started = false

    private var paddingHorizontal: CGFloat { single ? 11 : 5 }
    private var paddingTop: CGFloat { single ? 17 : 9 }
    private var paddingBottom: CGFloat { single ? 13 : 8 }

    var body: some View {
        VStack(spacing: 0) {
            WheelRemoteImage(urlString: prize.icon, size: single ? 46 : 24)

            Spacer().frame(height: single ? 7 : 3)

            Text(prize.label)
                .font(.system(size: single ? 15 : 10, weight: .bold))
                .lineSpacing(single ? 15 * 0.4 : 10 * 0.3)
                .foregroundStyle(Color(wheelRGB: 0xF6E2DA))
                .multilineTextAlignment(.center)
                .lineLimit(single ? 2 : 3)
                .truncationMode(.tail)
                .frame(minHeight: single ? 0 : 26)

            Spacer().frame(height: single ? 4 : 2)

            Text(wheelTierName(prize.tier))
                .font(.system(size: single ? 11 : 9, weight: .heavy))
                .foregroundStyle(wheelResultTierNameColor(prize.tier))
                .lineLimit(1)
        }
        .padding(.horizontal, paddingHorizontal)
        .padding(.top, paddingTop)
        .padding(.bottom, paddingBottom)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: WheelCardHeightKey.self,
                    value: [index: proxy.size.height]
                )
            }
        )
        .frame(minHeight: minHeight, alignment: .top)
        .background(
            WheelAngledGradientBackground(
                colors: wheelTierCardBackgroundColors(prize.tier),
                dirX: 0.342,
                dirY: 0.940
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(wheelTierCardStroke(prize.tier), lineWidth: 1)
        )
        .rotation3DEffect(
            .degrees(started ? 0 : 90),
            axis: (x: 0, y: 1, z: 0),
            perspective: 0.4
        )
        .scaleEffect(started ? 1 : 0.8)
        .opacity(started ? 1 : 0)
        .task {
            started = false
            let delayMs = min(index * 45, 450)
            if delayMs > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
            }
            if Task.isCancelled { return }
            withAnimation(.timingCurve(0.3, 1.3, 0.5, 1, duration: 0.42)) {
                started = true
            }
        }
    }
}

/// 规则/奖品行/开奖卡片共用的定向线性渐变背景
private struct WheelAngledGradientBackground: View {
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

private func wheelTierCardBackgroundColors(_ tier: String?) -> [Color] {
    switch tier {
    case "ur": return [Color(wheelARGB: 0x42F6D57A), Color(wheelARGB: 0x0DF6D57A)]
    case "ssr": return [Color(wheelARGB: 0x3DC08CFF), Color(wheelARGB: 0x0DC08CFF)]
    case "sr": return [Color(wheelARGB: 0x336FB6FF), Color(wheelARGB: 0x0A6FB6FF)]
    default: return [wheelCellBase, wheelCellBase]
    }
}

private func wheelTierCardStroke(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelARGB: 0xCCF6D57A)
    case "ssr": return Color(wheelARGB: 0xBFC08CFF)
    case "sr": return Color(wheelARGB: 0x996FB6FF)
    default: return wheelCellStroke
    }
}

private func wheelResultTierNameColor(_ tier: String?) -> Color {
    switch tier {
    case "ur": return Color(wheelRGB: 0xF6D57A)
    case "ssr": return Color(wheelRGB: 0xD6A8FF)
    case "sr": return Color(wheelRGB: 0x9FD0FF)
    default: return WheelPalette.textWeak
    }
}

private struct WheelResultBar<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(wheelARGB: 0x0DFFFFFF))
            .clipShape(RoundedRectangle(cornerRadius: 11))
            .overlay(
                RoundedRectangle(cornerRadius: 11)
                    .stroke(Color(wheelARGB: 0x14FFFFFF), lineWidth: 1)
            )
    }
}

/// 十连的「本次最佳」：奖品图 + 奖品名，名字用金色强调
private struct WheelBestBar: View {
    let best: WheelPrizeView

    var body: some View {
        WheelResultBar {
            HStack(alignment: .center, spacing: 0) {
                Text("本次最佳：")
                    .font(.system(size: 11.5))
                    .foregroundStyle(WheelPalette.textSub)
                WheelRemoteImage(urlString: best.icon, size: 14)
                Spacer().frame(width: 2)
                Text(best.label)
                    .font(.system(size: 11.5, weight: .heavy))
                    .foregroundStyle(WheelPalette.gold)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }
}

/// 底部说明条：按奖品类型生成，一条一行，强调字用金色
private struct WheelNoteBar: View {
    let notes: [WheelResultNote]

    var body: some View {
        WheelResultBar {
            VStack(spacing: 2) {
                ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                    wheelAnnotatedNoteText(note)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }
}

private func wheelAnnotatedNoteText(_ note: WheelResultNote) -> Text {
    let baseFont = Font.system(size: 11.5)
    guard let highlight = note.highlight, !highlight.isEmpty,
          let range = note.text.range(of: highlight) else {
        return Text(note.text)
            .font(baseFont)
            .foregroundColor(WheelPalette.textSub)
    }
    let prefix = String(note.text[..<range.lowerBound])
    let suffix = String(note.text[range.upperBound...])
    return Text(prefix)
        .font(baseFont)
        .foregroundColor(WheelPalette.textSub)
        + Text(highlight)
        .font(.system(size: 11.5, weight: .heavy))
        .foregroundColor(WheelPalette.gold)
        + Text(suffix)
        .font(baseFont)
        .foregroundColor(WheelPalette.textSub)
}

/// 弹窗按钮：高 40、圆角 11；「再抽」用主按钮渐变，按下下移 1.5
private struct WheelResultButton: View {
    let label: String
    let primary: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .heavy))
                .tracking(1)
                .foregroundStyle(primary ? Color.white : WheelPalette.textMain)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(
                    primary
                        ? AnyShapeStyle(WheelPalette.primaryGradient)
                        : AnyShapeStyle(Color(wheelARGB: 0x12FFFFFF))
                )
                .clipShape(RoundedRectangle(cornerRadius: 11))
                .overlay(
                    RoundedRectangle(cornerRadius: 11)
                        .stroke(primary ? Color(wheelARGB: 0x99FFD696) : WheelPalette.strokeWarm, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(WheelPressButtonStyle(offsetY: 1.5))
    }
}
