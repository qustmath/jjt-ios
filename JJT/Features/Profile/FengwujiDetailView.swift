import SwiftUI
import UIKit

// MARK: - 共享元素详情层（票 36；对齐安卓 FengwujiDetail.kt）

/// 全屏共享元素详情层：从卡片 origin 矩形展开到全屏（0.46s 线性），返回反向缩回后回调关闭。
/// 属性测试详情复用完整结果，并在本人视角提供可见性开关（票 37）；分享仅本地预览 toast。
struct FengwujiDetailOverlayView: View {

    let request: FengwujiDetailRequest
    let isSelf: Bool
    /// 聚合快照里当前测验的权威 visible；nil=未知（回退卡片快照）
    let quizVisible: Bool?
    /// 当前测验正在保存可见性（全局单飞，任意测验保存中当前详情也显示保存中）
    let savingVisibility: Bool
    let onSetQuizVisibility: (Int64, Int) -> Void
    let onClosed: () -> Void

    @State private var progress: CGFloat = 0
    @State private var closing = false
    @State private var requestedQuizId: Int64?
    @State private var shareToast: String?
    @State private var shareToastNonce = 0
    @StateObject private var quizVM = QuizResultViewModel()

    var body: some View {
        ZStack {
            FengwujiDetailAnimatableView(
                progress: progress,
                origin: request.origin,
                nodeId: request.node.id
            ) { p in
                FengwujiDetailContentView(
                    request: request,
                    isSelf: isSelf,
                    quizVisible: quizVisible,
                    savingVisibility: savingVisibility,
                    contentAlpha: detailContentAlpha(progress: p),
                    quizVM: quizVM,
                    quizRequestedId: requestedQuizId,
                    onBack: { dismiss() },
                    onRetryQuiz: { retryQuizLoad() },
                    onShareQuiz: { showSharePreviewToast() },
                    onSetQuizVisibility: onSetQuizVisibility
                )
            }
            if let toast = shareToast {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Text(toast)
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.ivory)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Noir.noir3.opacity(0.95), in: Capsule())
                        .padding(.bottom, 100)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            syncQuizRequest()
            DispatchQueue.main.async {
                guard !closing else { return }
                withAnimation(.linear(duration: FENGWUJI_DETAIL_ANIMATION_SECONDS)) {
                    progress = 1
                }
            }
        }
        .onChange(of: request.card.id) { _, _ in
            syncQuizRequest()
        }
        .onChange(of: isSelf) { _, _ in
            syncQuizRequest()
        }
    }

    // MARK: - 关闭

    private func dismiss() {
        guard !closing else { return }
        closing = true
        withAnimation(.linear(duration: FENGWUJI_DETAIL_ANIMATION_SECONDS)) {
            progress = 0
        }
        let completion = onClosed
        DispatchQueue.main.asyncAfter(deadline: .now() + FENGWUJI_DETAIL_ANIMATION_SECONDS) {
            completion()
        }
    }

    // MARK: - 完整结果（仅本人加载）

    private func syncQuizRequest() {
        if isSelf, request.card.kind == .quiz, let quizId = request.card.quizId {
            if requestedQuizId != quizId {
                loadQuiz(quizId: quizId)
            }
        } else if requestedQuizId != nil {
            requestedQuizId = nil
            resetQuizResult()
        }
    }

    private func retryQuizLoad() {
        guard isSelf, request.card.kind == .quiz, let quizId = request.card.quizId else { return }
        loadQuiz(quizId: quizId)
    }

    private func loadQuiz(quizId: Int64) {
        requestedQuizId = quizId
        quizVM.resultInfo = nil
        quizVM.resultDetail = nil
        quizVM.dimScores = [:]
        quizVM.dimLabels = [:]
        quizVM.isLoading = true
        quizVM.load(quizId: quizId)
    }

    private func resetQuizResult() {
        quizVM.resultInfo = nil
        quizVM.resultDetail = nil
        quizVM.dimScores = [:]
        quizVM.dimLabels = [:]
        quizVM.isLoading = false
    }

    // MARK: - 分享预览 toast

    private func showSharePreviewToast() {
        shareToastNonce += 1
        let nonce = shareToastNonce
        withAnimation {
            shareToast = QUIZ_SHARE_PREVIEW_TOAST
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                guard shareToastNonce == nonce else { return }
                withAnimation {
                    shareToast = nil
                }
            }
        }
    }
}

// MARK: - 共享元素形变（Animatable 线性进度 -> 矩形/圆角/内容渐显）

private struct FengwujiDetailAnimatableView<Content: View>: View, Animatable {

    var progress: CGFloat
    let origin: CGRect
    let nodeId: String
    let content: (CGFloat) -> Content

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let p = min(max(progress, 0), 1)
            let safeOrigin = resolvedOrigin(width: width, height: height)
            let rect = detailRect(
                origin: safeOrigin,
                fullWidth: width,
                fullHeight: height,
                progress: p
            )
            let ratioX = width > 0 ? rect.width / width : 1
            let ratioY = height > 0 ? rect.height / height : 1
            ZStack(alignment: .topLeading) {
                // 遮罩：0.78 * progress，吞掉底层点击但不关闭（仅返回动作关闭）
                Color.black
                    .opacity(0.78 * Double(p))
                    .frame(width: width, height: height)
                    .contentShape(Rectangle())
                    .onTapGesture { }
                content(p)
                    .frame(width: width, height: height)
                    .clipShape(RoundedRectangle(cornerRadius: max(25 * (1 - p), 0)))
                    .scaleEffect(x: ratioX, y: ratioY, anchor: .topLeading)
                    .offset(x: rect.minX, y: rect.minY)
            }
            .frame(width: width, height: height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    private func resolvedOrigin(width: CGFloat, height: CGFloat) -> CGRect {
        let valid = origin.width > 1 && origin.height > 1
            && origin.minX.isFinite && origin.minY.isFinite
            && origin.width.isFinite && origin.height.isFinite
        if valid { return origin }
        return fengwujiCenteredCardRect(screenWidth: width, screenHeight: height, nodeId: nodeId)
    }
}

// MARK: - 详情内容

private struct FengwujiDetailContentView: View {

    let request: FengwujiDetailRequest
    let isSelf: Bool
    let quizVisible: Bool?
    let savingVisibility: Bool
    let contentAlpha: CGFloat
    @ObservedObject var quizVM: QuizResultViewModel
    let quizRequestedId: Int64?
    let onBack: () -> Void
    let onRetryQuiz: () -> Void
    let onShareQuiz: () -> Void
    let onSetQuizVisibility: (Int64, Int) -> Void

    private var card: WindCardUi { request.card }
    private var node: FengwujiNodeSpec { request.node }
    private var accent: Color { node.color }

    /// 聚合快照的 visible 是服务端权威值；未知时才回退卡片快照
    private var liveVisible: Bool {
        quizVisible ?? (card.quizVisible == true)
    }

    /// 完整结果是否匹配当前详情：仅本人、测验卡且 resultInfo.quizId 一致
    private var quizMatches: Bool {
        guard isSelf, card.kind == .quiz, let quizId = card.quizId else { return false }
        return quizVM.resultInfo?.quizId == quizId
    }

    private var resolvedTitle: String {
        if quizMatches, let title = quizVM.resultDetail?.title, !fengwujiIsBlank(title) {
            return title
        }
        return windDetailTitle(card)
    }

    private var detailInfos: [WindDetailInfo] {
        let base = windDetailInfo(card)
        guard card.kind == .quiz else { return base }
        let visible = liveVisible
        return base.map { info in
            guard info.label == "可见性" else { return info }
            return WindDetailInfo(
                label: info.label,
                value: visible ? "对外可见" : "仅自己可见"
            )
        }
    }

    private var badgeDetailRows: [[WindBadgeChip]] {
        fengwujiChunked(card.badges, size: 3)
    }

    var body: some View {
        GeometryReader { geo in
            detailRoot(width: geo.size.width, height: geo.size.height)
        }
    }

    private func detailRoot(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [node.deep, FengwujiPalette.argb(0xFF070508)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: width, height: height)

            VStack(spacing: 0) {
                headerArea(width: width, height: height * 0.48)
                ScrollView(.vertical, showsIndicators: false) {
                    bodyContent
                }
                .frame(width: width, height: height * 0.52)
                .opacity(Double(contentAlpha))
            }
            .frame(width: width, height: height, alignment: .topLeading)
        }
        .frame(width: width, height: height)
    }

    // MARK: - 顶部 48% 图区 + 标题 + 返回胶囊

    private func headerArea(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if let imageUrl = card.imageUrl, !fengwujiIsBlank(imageUrl) {
                FengwujiCardImage(url: imageUrl)
                    .frame(width: width, height: height)
            } else {
                ZStack {
                    RadialGradient(
                        colors: [
                            accent.opacity(0.30),
                            node.deep,
                            FengwujiPalette.argb(0xFF070508)
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: max(width, 1)
                    )
                    FengwujiGlyphView(
                        glyph: card.kind == .badges ? .star : .explore,
                        size: 132,
                        color: accent.opacity(0.18)
                    )
                }
                .frame(width: width, height: height)
            }
            LinearGradient(
                stops: [
                    .init(color: Color.clear, location: 0.0),
                    .init(color: Color.clear, location: 0.52),
                    .init(color: FengwujiPalette.argb(0xFF070508), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: width, height: height)

            VStack(alignment: .leading, spacing: 0) {
                Text(card.eyebrow)
                    .font(.system(size: 9))
                    .tracking(1.2)
                    .foregroundStyle(accent.opacity(0.75))
                Spacer().frame(height: 8)
                Text(resolvedTitle)
                    .font(.system(size: 30, design: .serif))
                    .lineSpacing(2)
                    .foregroundStyle(FengwujiPalette.argb(0xFFF0DDBA))
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
            }
            .padding(24)
            .frame(width: width, height: height, alignment: .bottomLeading)

            backCapsule
                .padding(.leading, 16)
                .padding(.top, JJTMetrics.topSafeInset + 16)
                .frame(width: width, height: height, alignment: .topLeading)
        }
        .frame(width: width, height: height)
        .clipped()
    }

    private var backCapsule: some View {
        Button(action: onBack) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.left")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
                    .foregroundStyle(Color.white.opacity(0.82))
                Text("返回")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.82))
            }
            .padding(.horizontal, 13)
            .frame(height: 40)
            .background(Capsule().fill(Color.black.opacity(0.38)))
            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel("返回模块")
    }

    // MARK: - 正文（滚动，随内容渐显）

    @ViewBuilder
    private var bodyContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !detailInfos.isEmpty {
                infoGrid(infos: detailInfos, accent: accent)
                Spacer().frame(height: 18)
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(maxWidth: .infinity)
                    .frame(height: 1)
                Spacer().frame(height: 16)
            }
            Text(node.description)
                .font(.system(size: 11))
                .lineSpacing(6.5)
                .foregroundStyle(Color.white.opacity(0.60))
            if let caption = card.caption, !fengwujiIsBlank(caption) {
                Spacer().frame(height: 6)
                Text(caption)
                    .font(.system(size: 9))
                    .foregroundStyle(accent.opacity(0.65))
            }
            if card.kind == .badges {
                Spacer().frame(height: 22)
                badgeDetailSection(accent: accent)
            }
            if card.kind == .quiz {
                Spacer().frame(height: 22)
                quizDetailSection(accent: accent)
            }
            Spacer().frame(height: 28)
            Text("BRAMBLES RABBIT")
                .font(.system(size: 8))
                .tracking(1.2)
                .foregroundStyle(Color.white.opacity(0.22))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 20 + fengwujiModuleBottomInset())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoGrid(infos: [WindDetailInfo], accent: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(infos) { info in
                VStack(alignment: .leading, spacing: 0) {
                    Text(info.value)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer().frame(height: 4)
                    Text(info.label)
                        .font(.system(size: 9))
                        .foregroundStyle(Color.white.opacity(0.40))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 勋章陈列

    private func badgeDetailSection(accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("勋章陈列")
                .font(.system(size: 10))
                .tracking(1.2)
                .foregroundStyle(accent.opacity(0.70))
            Spacer().frame(height: 12)
            if card.badges.isEmpty {
                Text("暂无已点亮勋章")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.35))
            } else {
                ForEach(badgeDetailRows.indices, id: \.self) { rowIndex in
                    badgeDetailRow(badgeDetailRows[rowIndex], accent: accent)
                        .padding(.bottom, 10)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func badgeDetailRow(_ row: [WindBadgeChip], accent: Color) -> some View {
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

    // MARK: - 属性测试详情区块

    private func quizDetailSection(accent: Color) -> some View {
        let quizId = card.quizId
        let loading = quizVM.isLoading || quizRequestedId != quizId
        let hasAuthoritativeVisible = quizVisible != nil
        let toggleEnabled = isSelf && card.kind == .quiz && quizId != nil
            && quizMatches && hasAuthoritativeVisible && !loading && !savingVisibility
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Text("属性测试结果")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.50))
                Spacer(minLength: 0)
                if isSelf, card.kind == .quiz, let quizId = card.quizId {
                    Button {
                        onSetQuizVisibility(quizId, liveVisible ? 0 : 1)
                    } label: {
                        Text(quizVisibilityTitle(loading: loading))
                            .font(.system(size: 11))
                            .foregroundStyle(liveVisible ? accent : Color.white.opacity(0.60))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(liveVisible ? accent.opacity(0.15) : Color.white.opacity(0.05))
                            )
                            .overlay(
                                Capsule().stroke(
                                    liveVisible ? accent.opacity(0.55) : Color.white.opacity(0.15),
                                    lineWidth: 1
                                )
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!toggleEnabled)
                    .accessibilityLabel("属性测试结果可见性")
                } else {
                    Text(liveVisible ? "对外可见" : "仅自己可见")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.38))
                }
            }
            Spacer().frame(height: 12)
            HStack(alignment: .center, spacing: 0) {
                Text("分享结果")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.50))
                Spacer(minLength: 0)
                shareCapsuleButton
            }
            if isSelf, let quizId = card.quizId {
                Spacer().frame(height: 18)
                quizResultArea(quizId: quizId, accent: accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quizVisibilityTitle(loading: Bool) -> String {
        if savingVisibility { return "保存中…" }
        if loading { return "读取中…" }
        if !quizMatches || quizVisible == nil { return "暂不可用" }
        return liveVisible ? "对外可见" : "仅自己可见"
    }

    private var shareCapsuleButton: some View {
        Button(action: onShareQuiz) {
            HStack(spacing: 5) {
                FengwujiGlyphView(glyph: .share, size: 13, color: Color.white.opacity(0.72))
                Text("分享")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.72))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.white.opacity(0.05)))
            .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("分享结果")
    }

    @ViewBuilder
    private func quizResultArea(quizId: Int64, accent: Color) -> some View {
        if quizRequestedId != quizId || quizVM.isLoading {
            HStack(spacing: 10) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(accent)
                    .scaleEffect(0.8)
                    .frame(width: 16, height: 16)
                Text("正在读取完整结果")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.42))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
        } else if quizMatches, let detail = quizVM.resultDetail {
            quizFullResult(detail: detail, accent: accent)
        } else {
            quizResultError(accent: accent)
        }
    }

    private func quizFullResult(detail: ResultDetailInfo, accent: Color) -> some View {
        let playStyles = (detail.playStyles ?? []).filter { !fengwujiIsBlank($0) }
        return VStack(alignment: .leading, spacing: 0) {
            if let description = detail.description, !fengwujiIsBlank(description) {
                Text(description)
                    .font(.system(size: 11))
                    .lineSpacing(6.5)
                    .foregroundStyle(Color.white.opacity(0.60))
                Spacer().frame(height: 16)
            }
            if !quizVM.dimScores.isEmpty {
                quizDetailHeader("维度得分", accent: accent)
                Spacer().frame(height: 10)
                ForEach(quizVM.dimScores.keys.sorted(), id: \.self) { key in
                    HStack(alignment: .center, spacing: 0) {
                        Text(quizDimensionLabel(key))
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.55))
                        Spacer(minLength: 0)
                        Text("\(quizVM.dimScores[key] ?? 0)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(accent)
                    }
                    .padding(.vertical, 4)
                }
                Spacer().frame(height: 16)
            }
            if let compatible = detail.compatible, !fengwujiIsBlank(compatible) {
                quizDetailHeader("适合搭档", accent: accent)
                Spacer().frame(height: 8)
                Text(compatible)
                    .font(.system(size: 11))
                    .lineSpacing(6.5)
                    .foregroundStyle(Color.white.opacity(0.60))
                Spacer().frame(height: 16)
            }
            if !playStyles.isEmpty {
                quizDetailHeader("玩法风格", accent: accent)
                Spacer().frame(height: 8)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(playStyles.indices, id: \.self) { index in
                            Text(playStyles[index])
                                .font(.system(size: 10))
                                .foregroundStyle(Color.white.opacity(0.72))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Color.white.opacity(0.05)))
                                .overlay(Capsule().stroke(accent.opacity(0.28), lineWidth: 1))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(height: 16)
            }
            if let createTime = quizVM.resultInfo?.createTime, !fengwujiIsBlank(createTime) {
                Text("测试时间 · \(createTime)")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.32))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quizResultError(accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("完整结果暂时无法加载")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.55))
            Spacer().frame(height: 8)
            Button(action: onRetryQuiz) {
                Text("重新加载")
                    .font(.system(size: 11))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.white.opacity(0.05)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("重新加载完整结果")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private func quizDetailHeader(_ title: String, accent: Color) -> some View {
        Text(title)
            .font(.system(size: 10))
            .tracking(1.2)
            .foregroundStyle(accent.opacity(0.70))
    }

    private func quizDimensionLabel(_ key: String) -> String {
        if let label = quizVM.dimLabels[key], !fengwujiIsBlank(label) {
            return label
        }
        return key
    }
}
