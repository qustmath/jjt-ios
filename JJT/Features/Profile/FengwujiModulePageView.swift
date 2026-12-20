import SwiftUI
import UIKit

// MARK: - 风物集模块页（票 36；对齐安卓 FengwujiModulePage.kt）

/// 模块页底部安全区（模块页与详情正文共用；根视图已 ignoresSafeArea，需手动避让）
func fengwujiModuleBottomInset() -> CGFloat {
    let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
    return scene?.windows.first?.safeAreaInsets.bottom ?? 0
}

struct FengwujiModulePageView: View {

    let node: FengwujiNodeSpec
    let data: FengwujiResp?
    let loading: Bool
    let error: Bool
    let onBack: () -> Void
    let onRetry: () -> Void
    let onStartQuiz: () -> Void
    let onOpenDetail: (WindCardUi, CGRect) -> Void

    @State private var currentCardId: String?

    private var accent: Color { node.color }
    private var refreshFailed: Bool { data != nil && error }

    /// 首载失败/首载中不伪装成业务空态；已有 data 时保留旧数据（刷新失败仅附加提示）
    private var resolvedCards: [WindCardUi] {
        if let data = data {
            let built = buildWindCards(moduleId: node.id, data: data)
            return built.isEmpty ? [buildErrorCard(moduleId: node.id)] : built
        }
        return [error ? buildErrorCard(moduleId: node.id) : buildLoadingCard(moduleId: node.id)]
    }

    private var cardIds: [String] {
        resolvedCards.map { $0.id }
    }

    var body: some View {
        GeometryReader { geo in
            moduleBody(cards: resolvedCards, geometry: geo)
        }
        .ignoresSafeArea()
        .onAppear { syncCurrentCard() }
        .onChange(of: cardIds) { oldIds, newIds in
            normalizeCurrentCard(oldIds: oldIds, newIds: newIds)
        }
    }

    // MARK: - 主体

    private func moduleBody(cards: [WindCardUi], geometry geo: GeometryProxy) -> some View {
        let screenWidth = geo.size.width
        let screenHeight = geo.size.height
        let index = currentIndex(in: cards)
        return ZStack {
            LinearGradient(
                colors: [node.deep.opacity(0.96), FengwujiPalette.argb(0xFF070508)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                titleBlock
                if refreshFailed {
                    retryRefreshButton
                }
                Spacer().frame(height: 14)
                carousel(cards: cards, screenWidth: screenWidth, screenHeight: screenHeight)
                Spacer().frame(height: 16)
                indicatorView(cards: cards, currentIndex: index, accent: accent)
                Spacer().frame(height: 10)
                hintText
                Spacer(minLength: 0)
                backButton
                Spacer().frame(height: 18)
            }
            .padding(.top, JJTMetrics.topSafeInset + 64)
            .padding(.bottom, fengwujiModuleBottomInset())
            .frame(width: screenWidth, height: screenHeight, alignment: .topLeading)
        }
        .frame(width: screenWidth, height: screenHeight)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("风物集 · 五颗星体")
                .font(.system(size: 9))
                .tracking(2)
                .foregroundStyle(accent.opacity(0.68))
            Spacer().frame(height: 8)
            Text(node.name)
                .font(.system(size: 28, design: .serif))
                .tracking(1.2)
                .foregroundStyle(accent)
            Spacer().frame(height: 6)
            Text(node.description)
                .font(.system(size: 10))
                .lineSpacing(4)
                .foregroundStyle(Color.white.opacity(0.46))
                .lineLimit(2)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 刷新失败（保留旧 data）时的可点文字（描述下 / 上距 4）
    private var retryRefreshButton: some View {
        HStack(spacing: 0) {
            Button(action: onRetry) {
                Text("刷新失败 · 点击重试")
                    .font(.system(size: 10))
                    .foregroundStyle(accent.opacity(0.80))
                    .padding(.horizontal, 28)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("刷新失败，点击重试")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private var hintText: some View {
        Text("拖动翻阅 · 松手吸附")
            .font(.system(size: 8))
            .tracking(1)
            .foregroundStyle(Color.white.opacity(0.28))
            .frame(maxWidth: .infinity)
    }

    private var backButton: some View {
        Button(action: onBack) {
            HStack(spacing: 4) {
                Image(systemName: "arrow.left")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
                Text("返回星系")
                    .font(.system(size: 10))
            }
            .foregroundStyle(Color.white.opacity(0.55))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回星系")
    }

    @ViewBuilder
    private func indicatorView(cards: [WindCardUi], currentIndex: Int, accent: Color) -> some View {
        if useDotIndicators(total: cards.count) {
            HStack(spacing: 0) {
                ForEach(cards.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == currentIndex ? accent : Color.white.opacity(0.22))
                        .frame(width: index == currentIndex ? 23 : 5, height: 5)
                        .padding(.horizontal, 3)
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            Text(pageIndicatorText(current: currentIndex, total: cards.count))
                .font(.system(size: 9))
                .tracking(0.8)
                .foregroundStyle(accent.opacity(0.75))
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: - 轮播

    private func carousel(cards: [WindCardUi], screenWidth: CGFloat, screenHeight: CGFloat) -> some View {
        let slide: CGFloat = node.id == "medals" ? 0.90 : 0.76
        let cardWidth = screenWidth * slide
        let cardHeight = min(max(screenHeight * 0.45, 310), 390)
        let sideInset = max((screenWidth - cardWidth) / 2, 0)
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(cards) { card in
                    cardPage(
                        card: card,
                        cardWidth: cardWidth,
                        cardHeight: cardHeight,
                        screenWidth: screenWidth,
                        screenHeight: screenHeight
                    )
                    .id(card.id)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, sideInset, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $currentCardId)
        .frame(width: screenWidth, height: cardHeight)
    }

    private func cardPage(
        card: WindCardUi,
        cardWidth: CGFloat,
        cardHeight: CGFloat,
        screenWidth: CGFloat,
        screenHeight: CGFloat
    ) -> some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .named(FengwujiCoordinateSpace.root))
            let step = max(cardWidth + 12, 1)
            let distance = abs(frame.midX - screenWidth / 2) / step
            let clamped = min(distance, 1)
            let scale = 1 - clamped * 0.12
            let dim = clamped * 0.38
            cardLayer(
                card: card,
                width: proxy.size.width,
                height: proxy.size.height,
                scale: scale,
                dim: dim,
                frame: frame,
                cardWidth: cardWidth,
                cardHeight: cardHeight,
                screenWidth: screenWidth,
                screenHeight: screenHeight
            )
        }
        .frame(width: cardWidth, height: cardHeight)
    }

    @ViewBuilder
    private func cardLayer(
        card: WindCardUi,
        width: CGFloat,
        height: CGFloat,
        scale: CGFloat,
        dim: CGFloat,
        frame: CGRect,
        cardWidth: CGFloat,
        cardHeight: CGFloat,
        screenWidth: CGFloat,
        screenHeight: CGFloat
    ) -> some View {
        if windCardOpenable(card) {
            cardVisual(card: card, width: width, height: height, scale: scale, dim: dim)
                .contentShape(RoundedRectangle(cornerRadius: 25))
                .onTapGesture {
                    handleCardTap(
                        card: card,
                        origin: frame,
                        cardWidth: cardWidth,
                        cardHeight: cardHeight,
                        screenWidth: screenWidth,
                        screenHeight: screenHeight
                    )
                }
        } else {
            cardVisual(card: card, width: width, height: height, scale: scale, dim: dim)
        }
    }

    private func cardVisual(card: WindCardUi, width: CGFloat, height: CGFloat, scale: CGFloat, dim: CGFloat) -> some View {
        FengwujiWindCardView(card: card, node: node, onStartQuiz: onStartQuiz, onRetry: onRetry)
            .frame(width: width, height: height)
            .overlay {
                if dim > 0 {
                    RoundedRectangle(cornerRadius: 25)
                        .fill(Color.black.opacity(Double(dim)))
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(scale)
    }

    /// 点两侧卡片先吸附居中；只有当前居中卡进入共享元素详情
    private func handleCardTap(
        card: WindCardUi,
        origin: CGRect,
        cardWidth: CGFloat,
        cardHeight: CGFloat,
        screenWidth: CGFloat,
        screenHeight: CGFloat
    ) {
        guard windCardOpenable(card) else { return }
        if card.id == currentCardId {
            let resolvedOrigin: CGRect
            if isValidOrigin(origin) {
                resolvedOrigin = origin
            } else {
                let left = (screenWidth - cardWidth) / 2
                let top = (screenHeight - cardHeight) / 2
                resolvedOrigin = CGRect(x: left, y: top, width: cardWidth, height: cardHeight)
            }
            onOpenDetail(card, resolvedOrigin)
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                currentCardId = card.id
            }
        }
    }

    private func isValidOrigin(_ rect: CGRect) -> Bool {
        rect.width > 1 && rect.height > 1
            && rect.minX.isFinite && rect.minY.isFinite
            && rect.width.isFinite && rect.height.isFinite
    }

    // MARK: - 当前页归一化（数据刷新后保持合法）

    private func currentIndex(in cards: [WindCardUi]) -> Int {
        guard !cards.isEmpty else { return 0 }
        if let id = currentCardId, let index = cards.firstIndex(where: { $0.id == id }) {
            return index
        }
        return 0
    }

    private func syncCurrentCard() {
        let ids = cardIds
        guard !ids.isEmpty else {
            currentCardId = nil
            return
        }
        if let id = currentCardId, ids.contains(id) { return }
        currentCardId = ids[0]
    }

    private func normalizeCurrentCard(oldIds: [String], newIds: [String]) {
        guard !newIds.isEmpty else {
            currentCardId = nil
            return
        }
        if let id = currentCardId, newIds.contains(id) { return }
        if let id = currentCardId, let oldIndex = oldIds.firstIndex(of: id) {
            let targetIndex = min(max(oldIndex, 0), newIds.count - 1)
            currentCardId = newIds[targetIndex]
        } else {
            currentCardId = newIds[0]
        }
    }
}

// MARK: - 卡片容器（对齐安卓 WindCard）

private struct FengwujiWindCardView: View {

    let card: WindCardUi
    let node: FengwujiNodeSpec
    let onStartQuiz: () -> Void
    let onRetry: () -> Void

    private var accent: Color { node.color }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [node.deep.opacity(0.98), FengwujiPalette.argb(0xFF070508)],
                startPoint: .top,
                endPoint: .bottom
            )
            cardContent
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 25))
        .overlay(
            RoundedRectangle(cornerRadius: 25)
                .stroke(accent.opacity(0.28), lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private var cardContent: some View {
        switch card.kind {
        case .stores:
            FengwujiStoreCardView(card: card, accent: accent)
        case .knowledge:
            FengwujiKnowledgeCardView(card: card, accent: accent)
        case .orders:
            FengwujiOrderCardView(card: card, accent: accent)
        case .badges:
            FengwujiBadgeWallCardView(card: card, accent: accent)
        case .quiz:
            FengwujiQuizCardView(card: card, accent: accent)
        case .empty:
            FengwujiEmptyCardView(
                card: card,
                accent: accent,
                onStartQuiz: onStartQuiz,
                onRetry: onRetry
            )
        }
    }
}

// MARK: - 门店卡

private struct FengwujiStoreCardView: View {

    let card: WindCardUi
    let accent: Color

    var body: some View {
        ZStack {
            FengwujiCardImage(url: card.imageUrl)
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.10), location: 0.0),
                    .init(color: Color.clear, location: 0.45),
                    .init(color: Color.black.opacity(0.90), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            if let level = card.level {
                FengwujiLevelBadge(
                    level: level,
                    count: card.count,
                    unit: "组局成功",
                    compact: false
                )
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(card.title)
                    .font(.system(size: 23, design: .serif))
                    .foregroundStyle(FengwujiPalette.argb(0xFFF0DDBA))
                Spacer().frame(height: 6)
                HStack(alignment: .bottom, spacing: 0) {
                    Text("\(card.count)")
                        .font(.system(size: 46, weight: .light))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                    Text("次")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .padding(.bottom, 8)
                        .padding(.leading, 6)
                    Text("组局成功")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.50))
                        .padding(.bottom, 8)
                        .padding(.leading, 8)
                }
                if let dateText = card.dateText {
                    Spacer().frame(height: 4)
                    Text("\(dateText) —— 最近一次")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.white.opacity(0.38))
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}

// MARK: - 知识卡

private struct FengwujiKnowledgeCardView: View {

    let card: WindCardUi
    let accent: Color

    var body: some View {
        ZStack {
            FengwujiCardImage(url: card.imageUrl, alpha: 0.30)
            LinearGradient(
                colors: [
                    fengwujiNodeShade(accent).opacity(0.30),
                    Color.black.opacity(0.72)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 0) {
                FengwujiStampSeal(label: "学习解锁证明", accent: accent, glyph: .book)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
                Text(card.proof ?? card.title)
                    .font(.system(size: 21, design: .serif))
                    .foregroundStyle(FengwujiPalette.argb(0xFFF0DDBA))
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                if let teacher = card.teacherName, !fengwujiIsBlank(teacher) {
                    Spacer().frame(height: 4)
                    Text(teacher)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.50))
                }
                Spacer().frame(height: 8)
                FengwujiDateLine(dateText: card.dateText)
                Spacer().frame(height: 6)
                Text(card.caption ?? "")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.36))
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - 集物卡

private struct FengwujiOrderCardView: View {

    let card: WindCardUi
    let accent: Color

    var body: some View {
        ZStack {
            FengwujiCardImage(url: card.imageUrl)
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.15), location: 0.0),
                    .init(color: Color.clear, location: 0.40),
                    .init(color: Color.black.opacity(0.90), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 0) {
                FengwujiStampSeal(label: "购物证明", accent: accent, glyph: .shoppingBag)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
                Text(card.proof ?? card.title)
                    .font(.system(size: 21, design: .serif))
                    .foregroundStyle(FengwujiPalette.argb(0xFFF0DDBA))
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                Spacer().frame(height: 8)
                FengwujiDateLine(dateText: card.dateText)
                Spacer().frame(height: 6)
                Text(card.caption ?? "")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.36))
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if let level = card.level {
                FengwujiLevelBadge(
                    level: level,
                    count: card.count,
                    unit: "累计核销",
                    compact: true
                )
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
    }
}

// MARK: - 勋章墙卡

private struct FengwujiBadgeWallCardView: View {

    let card: WindCardUi
    let accent: Color

    private var badgeRows: [[WindBadgeChip]] {
        Array(fengwujiChunked(card.badges, size: 3).prefix(2))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(card.eyebrow)
                        .font(.system(size: 9))
                        .tracking(1.2)
                        .foregroundStyle(accent.opacity(0.70))
                    Spacer().frame(height: 4)
                    Text(card.title)
                        .font(.system(size: 21, design: .serif))
                        .foregroundStyle(FengwujiPalette.argb(0xFFEAF4FF))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .bottom, spacing: 0) {
                    Text("\(card.wallLit)")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(accent)
                    Text(" / \(card.wallTotal)")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .padding(.bottom, 3)
                    Spacer().frame(width: 4)
                    Text("已点亮")
                        .font(.system(size: 8))
                        .foregroundStyle(Color.white.opacity(0.40))
                        .padding(.bottom, 3)
                }
            }
            Spacer().frame(height: 16)
            badgeWallBody
            Text(card.caption ?? "")
                .font(.system(size: 9))
                .foregroundStyle(Color.white.opacity(0.36))
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var badgeWallBody: some View {
        if card.badges.isEmpty {
            Text(card.wallTotal > 0 ? "还没有点亮的勋章" : "暂无勋章")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.35))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(badgeRows.indices, id: \.self) { rowIndex in
                    badgeRow(badgeRows[rowIndex])
                }
                if card.badges.count > 6 {
                    Text("另有 \(card.badges.count - 6) 枚徽章")
                        .font(.system(size: 8))
                        .foregroundStyle(Color.white.opacity(0.30))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func badgeRow(_ row: [WindBadgeChip]) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(0..<3, id: \.self) { column in
                if column < row.count {
                    FengwujiBadgeChipView(chip: row[column], accent: accent)
                        .frame(maxWidth: .infinity)
                } else {
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: 0)
                }
            }
        }
    }
}

// MARK: - 属性测试卡

private struct FengwujiQuizCardView: View {

    let card: WindCardUi
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(card.eyebrow)
                .font(.system(size: 9))
                .tracking(1.2)
                .foregroundStyle(accent.opacity(0.70))
            Spacer().frame(height: 18)
            Text(card.subtitle)
                .font(.system(size: 30, design: .serif))
                .lineSpacing(2)
                .foregroundStyle(FengwujiPalette.argb(0xFFF3DDE4))
                .lineLimit(3)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
            Spacer().frame(height: 10)
            Text(card.title)
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.55))
            Spacer(minLength: 0)
            if card.quizVisible == false {
                Text("仅自己可见")
                    .font(.system(size: 9))
                    .foregroundStyle(accent.opacity(0.80))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.30), lineWidth: 1))
                Spacer().frame(height: 8)
            }
            FengwujiDateLine(dateText: card.dateText)
            Spacer().frame(height: 6)
            Text(card.caption ?? "")
                .font(.system(size: 9))
                .foregroundStyle(Color.white.opacity(0.36))
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - 占位 / 加载 / 失败卡

private struct FengwujiEmptyCardView: View {

    let card: WindCardUi
    let accent: Color
    let onStartQuiz: () -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ZStack {
                Circle()
                    .fill(accent.opacity(0.08))
                    .frame(width: 54, height: 54)
                Circle()
                    .stroke(accent.opacity(0.35), lineWidth: 1)
                    .frame(width: 54, height: 54)
                if card.loading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(accent)
                        .scaleEffect(1.2)
                        .frame(width: 24, height: 24)
                } else {
                    FengwujiGlyphView(
                        glyph: card.startQuiz ? .explore : .star,
                        size: 24,
                        color: accent
                    )
                }
            }
            Spacer().frame(height: 12)
            Text(card.eyebrow)
                .font(.system(size: 9))
                .tracking(1.2)
                .foregroundStyle(accent.opacity(0.65))
                .multilineTextAlignment(.center)
            Spacer().frame(height: 6)
            Text(card.title)
                .font(.system(size: 24, design: .serif))
                .foregroundStyle(FengwujiPalette.argb(0xFFF0DDBA))
                .multilineTextAlignment(.center)
            Spacer().frame(height: 8)
            Text(card.subtitle)
                .font(.system(size: 10))
                .lineSpacing(5)
                .foregroundStyle(Color.white.opacity(0.42))
                .multilineTextAlignment(.center)
            if card.startQuiz || card.retry {
                Spacer().frame(height: 18)
                Button(action: {
                    if card.startQuiz {
                        onStartQuiz()
                    } else {
                        onRetry()
                    }
                }) {
                    Text(card.startQuiz ? "开始属性测试" : "重新加载")
                        .font(.system(size: 11))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .overlay(Capsule().stroke(accent.opacity(0.45), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(card.startQuiz ? "开始属性测试" : "重新加载")
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 通用件（卡片 + 详情复用）

enum FengwujiGlyph {
    case book
    case shoppingBag
    case star
    case explore
    case share
}

/// 图标映射：优先复用现有 `ic_lucide_shopping_bag` / `ic_lucide_share_2`；
/// 其余用 SF Symbols 近似安卓 Material Outlined（book → book / shopping bag → 资产 / star → star /
/// explore → safari / share → share_2 资产 / arrow → arrow.left）。
struct FengwujiGlyphView: View {

    let glyph: FengwujiGlyph
    let size: CGFloat
    let color: Color

    @ViewBuilder
    var body: some View {
        switch glyph {
        case .book:
            Image(systemName: "book")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .foregroundStyle(color)
        case .shoppingBag:
            LucideIcon(name: "ic_lucide_shopping_bag", size: size, color: color)
        case .star:
            Image(systemName: "star")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .foregroundStyle(color)
        case .explore:
            Image(systemName: "safari")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .foregroundStyle(color)
        case .share:
            LucideIcon(name: "ic_lucide_share_2", size: size, color: color)
        }
    }
}

/// 底图：深酒红→近黑渐变兜底；有 URL 时 WebImage cover 裁切（对齐安卓 CardImage）
struct FengwujiCardImage: View {

    let url: String?
    let alpha: Double

    init(url: String?, alpha: Double = 1) {
        self.url = url
        self.alpha = alpha
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [FengwujiPalette.argb(0xFF241019), FengwujiPalette.argb(0xFF070508)],
                startPoint: .top,
                endPoint: .bottom
            )
            if let resolved = webImageURL(url) {
                WebImage(url: resolved, contentMode: .fill) {
                    Color.clear
                }
                .opacity(alpha)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }
}

/// 印章圆章：126 圆边 accent38% 底 accent5% + 图标 30 + 文案 11 + BRAMBLES RABBIT 6
private struct FengwujiStampSeal: View {

    let label: String
    let accent: Color
    let glyph: FengwujiGlyph

    var body: some View {
        ZStack {
            Circle()
                .fill(accent.opacity(0.05))
                .frame(width: 126, height: 126)
            Circle()
                .stroke(accent.opacity(0.38), lineWidth: 1)
                .frame(width: 126, height: 126)
            VStack(spacing: 0) {
                FengwujiGlyphView(glyph: glyph, size: 30, color: accent.opacity(0.85))
                Spacer().frame(height: 5)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(accent.opacity(0.90))
                Text("BRAMBLES RABBIT")
                    .font(.system(size: 6))
                    .tracking(0.5)
                    .foregroundStyle(accent.opacity(0.45))
            }
        }
        .frame(width: 126, height: 126)
    }
}

/// 日期行：dateText 10 白58 + 6 + 14×1 线白22 + 6 + 「获得」10 白38（nil/空白隐藏）
private struct FengwujiDateLine: View {

    let dateText: String?

    var body: some View {
        if let text = dateText, !fengwujiIsBlank(text) {
            HStack(alignment: .center, spacing: 0) {
                Text(text)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.58))
                Spacer().frame(width: 6)
                Rectangle()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 14, height: 1)
                Spacer().frame(width: 6)
                Text("获得")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.38))
            }
        }
    }
}

/// 等级角标：容器圆角 12、黑 35%、#E8CF9A 22% 边、等级名 + 4 刻度 + 次数文案
private struct FengwujiLevelBadge: View {

    let level: WindLevel
    let count: Int
    let unit: String
    let compact: Bool

    private let levelAccent = FengwujiPalette.argb(0xFFE8CF9A)

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(level.name)
                .font(.system(size: compact ? 9 : 10))
                .foregroundStyle(levelAccent)
            Spacer().frame(height: 4)
            HStack(spacing: 3) {
                ForEach(0..<4, id: \.self) { index in
                    Rectangle()
                        .fill(index < level.tier ? levelAccent : Color.white.opacity(0.18))
                        .frame(width: 10, height: 2)
                }
            }
            Spacer().frame(height: 3)
            Text("\(unit) \(count) 次")
                .font(.system(size: 8))
                .foregroundStyle(Color.white.opacity(0.45))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(levelAccent.opacity(0.22), lineWidth: 1))
    }
}

/// 勋章菱形芯片（卡片墙与详情陈列复用）
struct FengwujiBadgeChipView: View {

    let chip: WindBadgeChip
    let accent: Color

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(chip.owned ? accent.opacity(0.10) : Color.white.opacity(0.03))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(
                                chip.owned ? accent.opacity(0.60) : Color.white.opacity(0.10),
                                lineWidth: 1
                            )
                    )
                    .frame(width: 58, height: 58)
                    .rotationEffect(.degrees(45))
                chipIcon
            }
            .frame(width: 58, height: 58)
            Spacer().frame(height: 6)
            Text(chip.name)
                .font(.system(size: 9))
                .foregroundStyle(chip.owned ? Color.white.opacity(0.78) : Color.white.opacity(0.35))
                .lineLimit(1)
                .truncationMode(.tail)
                .multilineTextAlignment(.center)
            if chip.stages > 1 {
                Text("\(chip.stage)/\(chip.stages) 阶")
                    .font(.system(size: 8))
                    .foregroundStyle(Color.white.opacity(0.30))
            }
        }
    }

    @ViewBuilder
    private var chipIcon: some View {
        if let icon = chip.icon,
           icon.hasPrefix("http://") || icon.hasPrefix("https://") {
            WebImage(url: webImageURL(icon), contentMode: .fill) {
                Color.clear
            }
            .frame(width: 32, height: 32)
            .clipShape(Circle())
            .opacity(badgeIconAlpha(owned: chip.owned))
            .grayscale(badgeIconNeedsGrayscale(owned: chip.owned) ? 1 : 0)
        } else {
            FengwujiGlyphView(
                glyph: .star,
                size: 24,
                color: chip.owned ? accent : Color.white.opacity(0.25)
            )
        }
    }
}

/// 知识卡叠色：accent RGB × 0.25（对齐安卓 nodeShade）
private func fengwujiNodeShade(_ accent: Color) -> Color {
    let uiColor = UIColor(accent)
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    if uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
        return Color(
            red: Double(red) * 0.25,
            green: Double(green) * 0.25,
            blue: Double(blue) * 0.25,
            opacity: 1.0
        )
    }
    return accent.opacity(0.25)
}
