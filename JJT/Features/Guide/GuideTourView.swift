import SwiftUI
import UIKit

/// 首启功能指引 4 步聚光灯（高保真对齐安卓 GuideTour.kt + 设计文档 §5 / v203 交互）。
struct GuideTourView: View {

    let uid: Int64
    @Binding var selection: Int
    let paused: Bool

    @ObservedObject private var runtime = GuideRuntime.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: Int
    /// 当前步已就绪的锚点（统一根坐标系）；nil = 气泡不显示（等锚点）
    @State private var rect: CGRect? = nil
    /// 高亮洞用的锚点（统一根坐标系）；新一步锚点未到前保留上一步，避免洞缩回左上角
    @State private var holeRect: CGRect? = nil
    @State private var bubbleSize: CGSize = .zero
    @State private var stepReady = false
    @State private var closing = false

    init(uid: Int64, selection: Binding<Int>, paused: Bool) {
        self.uid = uid
        self._selection = selection
        self.paused = paused
        let stored = GuideStore.step(uid: uid)
        self._step = State(initialValue: min(max(stored, 0), GuideSteps.lastIndex))
    }

    private var currentStep: GuideStep {
        let idx = min(max(step, 0), GuideSteps.lastIndex)
        return GuideSteps.steps[idx]
    }

    private var isLastStep: Bool {
        step >= GuideSteps.lastIndex
    }

    var body: some View {
        GeometryReader { geo in
            let rootFrame = geo.frame(in: .named(GuideCoordinateSpace.root))
            let globalFrame = geo.frame(in: .global)
            let windowBounds = GuideScreenMetrics.windowBounds
            let insets = GuideScreenMetrics.safeAreaInsets
            let safeTop = max(0, insets.top - globalFrame.minY)
            let safeBottom = max(0, insets.bottom - (windowBounds.height - globalFrame.maxY))
            let layout = GuideLayout(
                size: geo.size,
                rootOrigin: rootFrame.origin,
                safeTop: safeTop,
                safeBottom: safeBottom
            )

            overlayContent(layout: layout)
                .task(id: GuideStepTaskKey(
                    uid: uid,
                    step: step,
                    paused: paused,
                    closing: closing,
                    layout: layout
                )) {
                    guard !paused, !closing, runtime.active else { return }
                    await runStep(layout: layout)
                }
                .onChange(of: runtime.anchorRects) { _, rects in
                    handleAnchorRectsChange(rects)
                }
                .onPreferenceChange(GuideBubbleSizePreferenceKey.self) { size in
                    if bubbleSize != size {
                        bubbleSize = size
                    }
                }
        }
        .ignoresSafeArea()
        .opacity(closing ? 0 : (paused ? 0 : 1))
        .allowsHitTesting(!paused && !closing)
        .accessibilityHidden(paused || closing)
        .animation(
            reduceMotion ? nil : Animation.easeOut(duration: GuideTiming.closeFadeDuration),
            value: closing
        )
        .onChange(of: paused) { _, isPaused in
            guard isPaused else { return }
            // 暂停/隐藏时清当前步就绪态（保留 step 与上一步洞位置），恢复后重新测量
            rect = nil
            stepReady = false
            bubbleSize = .zero
        }
        .onDisappear {
            DispatchQueue.main.async {
                GuideRuntime.shared.endSession()
            }
        }
    }

    // MARK: - 覆盖层内容

    @ViewBuilder
    private func overlayContent(layout: GuideLayout) -> some View {
        let targetLocal = rect.map { layout.localRect($0) }
        let holeLocal = holeLocalRect(layout: layout)

        ZStack(alignment: .topLeading) {
            // 1) 输入拦截（child#1，位于遮罩/气泡之下）：空白区域触摸被吃掉，不穿透下层
            Color.clear
                .frame(width: layout.size.width, height: layout.size.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { _ in })
                .accessibilityHidden(true)

            // 2) 遮罩 + 高亮洞（even-odd）
            GuideMaskShape(hole: holeLocal, holeRadius: currentStep.holeRadius)
                .fill(Color.black.opacity(0.7), style: FillStyle(eoFill: true))
                .frame(width: layout.size.width, height: layout.size.height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            // 3) 呼吸描边：1.5pt 白 92%，透明度 0.45↔1.0 半程 1.05s
            //    id(reduceMotion) 在减少动态效果切换时重建子视图，保证呼吸动画可停止/重新启动
            GuideBreathingRing(
                hole: holeLocal,
                holeRadius: currentStep.holeRadius,
                size: layout.size,
                reduceMotion: reduceMotion
            )
            .id(reduceMotion)

            // 4) 气泡 + 箭头（锚点就绪后才出现）
            if let target = targetLocal {
                GuideBubbleLayer(
                    step: step,
                    current: currentStep,
                    target: target,
                    bubbleSize: bubbleSize,
                    layout: layout,
                    reduceMotion: reduceMotion,
                    onNext: { advanceStep() }
                )
                .id(step)
            }

            // 5) 跳过（最上层常驻右上角）
            skipButton(layout: layout)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }

    private func holeLocalRect(layout: GuideLayout) -> CGRect {
        guard let holeRoot = holeRect else { return .zero }
        let local = layout.localRect(holeRoot)
        guard local.width > 1, local.height > 1 else { return .zero }
        return local.insetBy(dx: -7, dy: -7)
    }

    private func skipButton(layout: GuideLayout) -> some View {
        Button {
            finish(completed: false)
        } label: {
            Text("跳过")
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(Color.black.opacity(0.28))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.32), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .disabled(paused || closing)
        .padding(.top, layout.safeTop + 20)
        .padding(.trailing, 20)
        .frame(width: layout.size.width, alignment: .trailing)
    }

    // MARK: - 步骤驱动

    @MainActor
    private func runStep(layout: GuideLayout) async {
        guard runtime.active, !closing else { return }
        let currentIndex = min(max(step, 0), GuideSteps.lastIndex)
        let config = GuideSteps.steps[currentIndex]

        // 进入某步：先持久化断点
        GuideStore.setStep(uid: uid, step: currentIndex)
        GuideAnchorRefreshCenter.shared.bump()

        // 清当前步就绪态（保留 holeRect 上一步位置）
        rect = nil
        stepReady = false
        bubbleSize = .zero

        // 瞬时切 Tab（无动画，避免闪过中间页 / 广场页）
        if selection != config.tabIndex {
            var transaction = Transaction()
            transaction.animation = nil
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                selection = config.tabIndex
            }
            GuideAnchorRefreshCenter.shared.bump()
        }
        guard !Task.isCancelled, !closing else { return }

        // 消息页 / 我的页：先请求回卡片页并滚顶 / 滚到目标
        if config.anchorKey == GuideSteps.anchorMessagesCards {
            let request = runtime.requestScroll(target: config.anchorKey)
            _ = await waitForScrollAck(token: request.token, maxLoops: GuideTiming.listReadyTimeoutLoops)
            guard !Task.isCancelled, !closing else { return }
        } else if config.anchorKey == GuideSteps.anchorMeWallet || config.anchorKey == GuideSteps.anchorMeMall {
            let request = runtime.requestScroll(target: config.anchorKey)
            _ = await waitForScrollAck(token: request.token, maxLoops: GuideTiming.listReadyTimeoutLoops)
            guard !Task.isCancelled, !closing else { return }
            guard await GuideTiming.sleep(GuideTiming.scrollSettleNanoseconds) else { return }
        }

        guard !Task.isCancelled, !closing else { return }

        // 等锚点出现并稳定（最长 2.5s）
        let result = await waitForStableAnchor(
            key: config.anchorKey,
            rootOrigin: layout.rootOrigin,
            screenSize: layout.size
        )
        guard !Task.isCancelled, !closing else { return }

        switch result {
        case .found(let found):
            rect = found
            stepReady = true
            updateHole(found, animated: true)
        case .timedOut:
            // 超时按 Android 语义：执行与「下一步」相同的推进；末步视为完成（不记 skipped）
            guard UIApplication.shared.applicationState == .active else { return }
            advanceStep()
        case .cancelled:
            return
        }
    }

    @MainActor
    private func waitForScrollAck(token: Int, maxLoops: Int) async -> Bool {
        var loops = 0
        while loops < maxLoops {
            if Task.isCancelled || closing { return false }
            if runtime.scrollAck == token { return true }
            if UIApplication.shared.applicationState != .active {
                guard await GuideTiming.sleep(GuideTiming.pollNanoseconds) else { return false }
                continue
            }
            guard await GuideTiming.sleep(GuideTiming.pollNanoseconds) else { return false }
            loops += 1
        }
        return runtime.scrollAck == token && !Task.isCancelled && !closing
    }

    @MainActor
    private func waitForStableAnchor(
        key: String,
        rootOrigin: CGPoint,
        screenSize: CGSize
    ) async -> GuideAnchorWaitResult {
        let screenRect = CGRect(origin: .zero, size: screenSize)
        var previousLocal: CGRect?
        var loops = 0

        while loops < GuideTiming.anchorTimeoutLoops {
            if Task.isCancelled || closing { return .cancelled }
            if UIApplication.shared.applicationState != .active {
                guard await GuideTiming.sleep(GuideTiming.pollNanoseconds) else { return .cancelled }
                continue
            }
            if let raw = runtime.anchorRects[key], raw.guideIsUsableRect {
                let local = raw.offsetBy(dx: -rootOrigin.x, dy: -rootOrigin.y)
                if local.width > 1, local.height > 1, local.intersects(screenRect) {
                    if let previousLocal, previousLocal.guideApproximatelyEquals(local) {
                        return .found(raw)
                    }
                    previousLocal = local
                } else {
                    previousLocal = nil
                }
            } else {
                previousLocal = nil
            }
            guard await GuideTiming.sleep(GuideTiming.pollNanoseconds) else { return .cancelled }
            loops += 1
        }
        if Task.isCancelled || closing { return .cancelled }
        return .timedOut
    }

    private func handleAnchorRectsChange(_ rects: [String: CGRect]) {
        guard runtime.active, !paused, !closing, stepReady else { return }
        let key = currentStep.anchorKey
        guard let target = rects[key], target.guideIsUsableRect else { return }
        if rect != target {
            rect = target
        }
        if holeRect != target {
            updateHole(target, animated: false)
        }
    }

    private func updateHole(_ rootRect: CGRect, animated: Bool) {
        if animated && !reduceMotion {
            withAnimation(.timingCurve(0.22, 0.8, 0.22, 1, duration: GuideTiming.holeDuration)) {
                holeRect = rootRect
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                holeRect = rootRect
            }
        }
    }

    private func advanceStep() {
        guard !closing else { return }
        if isLastStep {
            finish(completed: true)
        } else {
            let next = min(step + 1, GuideSteps.lastIndex)
            GuideStore.setStep(uid: uid, step: next)
            rect = nil
            stepReady = false
            bubbleSize = .zero
            step = next
        }
    }

    private func finish(completed: Bool) {
        guard !closing else { return }
        closing = true
        if completed {
            GuideStore.markCompleted(uid: uid)
        } else {
            GuideStore.markSkipped(uid: uid)
        }
        let fadeNanoseconds: UInt64 = reduceMotion ? 0 : GuideTiming.closeFadeNanoseconds
        Task { @MainActor in
            if fadeNanoseconds > 0 {
                _ = await GuideTiming.sleep(fadeNanoseconds)
            }
            GuideRuntime.shared.endSession()
        }
    }
}

// MARK: - 任务 Key / 等待结果 / 几何

private struct GuideStepTaskKey: Equatable {
    let uid: Int64
    let step: Int
    let paused: Bool
    let closing: Bool
    let layout: GuideLayout
}

private enum GuideAnchorWaitResult {
    case found(CGRect)
    case timedOut
    case cancelled
}

private struct GuideLayout: Equatable {
    let size: CGSize
    let rootOrigin: CGPoint
    let safeTop: CGFloat
    let safeBottom: CGFloat

    var bubbleWidth: CGFloat {
        max(min(304, size.width - 32), 0)
    }

    func localRect(_ rootRect: CGRect) -> CGRect {
        rootRect.offsetBy(dx: -rootOrigin.x, dy: -rootOrigin.y)
    }
}

private struct GuideBubbleGeometry {
    let above: Bool
    let bubbleWidth: CGFloat
    let bubbleX: CGFloat
    let bubbleY: CGFloat
    let arrowX: CGFloat
    let arrowY: CGFloat

    init(target: CGRect, bubbleSize: CGSize, layout: GuideLayout) {
        let width = layout.bubbleWidth
        let measured = bubbleSize.height > 0
        let height = measured ? bubbleSize.height : 0
        let gap: CGFloat = 17
        let margin: CGFloat = 16
        let topMin = layout.safeTop + 64
        let bottomMax = layout.size.height - layout.safeBottom - margin
        let spaceAbove = target.minY - topMin
        let spaceBelow = bottomMax - target.maxY

        let isAbove: Bool
        if measured {
            isAbove = spaceAbove >= height + gap || spaceAbove >= spaceBelow
        } else {
            isAbove = spaceAbove >= spaceBelow
        }
        let rawY = isAbove ? target.minY - gap - height : target.maxY + gap
        let maxY = max(bottomMax - height, topMin)
        let bubbleY = min(max(rawY, topMin), maxY)
        let maxX = max(layout.size.width - width - margin, margin)
        let bubbleX = min(max(target.midX - width / 2, margin), maxX)
        let arrowCenter = min(max(target.midX - bubbleX, 23), max(width - 23, 23))
        let arrowX = bubbleX + arrowCenter - 8
        let arrowY = isAbove ? bubbleY + height - 1 : bubbleY - 8 + 1

        self.above = isAbove
        self.bubbleWidth = width
        self.bubbleX = bubbleX
        self.bubbleY = bubbleY
        self.arrowX = arrowX
        self.arrowY = arrowY
    }
}

private extension CGRect {
    var guideIsUsableRect: Bool {
        !isNull && !isInfinite && width > 1 && height > 1
            && origin.x.isFinite && origin.y.isFinite
    }

    func guideApproximatelyEquals(_ other: CGRect, tolerance: CGFloat = 0.5) -> Bool {
        abs(minX - other.minX) <= tolerance
            && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance
            && abs(height - other.height) <= tolerance
    }
}

// MARK: - 遮罩 / 描边 Shape（洞位置可动画）

private struct GuideMaskShape: Shape {
    var hole: CGRect
    var holeRadius: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            AnimatablePair(
                AnimatablePair(hole.origin.x, hole.origin.y),
                AnimatablePair(hole.size.width, hole.size.height)
            )
        }
        set {
            hole = CGRect(
                x: newValue.first.first,
                y: newValue.first.second,
                width: newValue.second.first,
                height: newValue.second.second
            )
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        if hole.width > 1, hole.height > 1 {
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: holeRadius, height: holeRadius))
        }
        return path
    }
}

private struct GuideHoleRingShape: Shape {
    var hole: CGRect
    var holeRadius: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            AnimatablePair(
                AnimatablePair(hole.origin.x, hole.origin.y),
                AnimatablePair(hole.size.width, hole.size.height)
            )
        }
        set {
            hole = CGRect(
                x: newValue.first.first,
                y: newValue.first.second,
                width: newValue.second.first,
                height: newValue.second.second
            )
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if hole.width > 1, hole.height > 1 {
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: holeRadius, height: holeRadius))
        }
        return path
    }
}

/// 高亮洞呼吸描边；减少动态效果切换时由父视图 `.id(reduceMotion)` 重建，
/// 启动/停止呼吸循环，避免从减少动态效果切回时 opacity 未变化导致动画不重启。
private struct GuideBreathingRing: View {
    let hole: CGRect
    let holeRadius: CGFloat
    let size: CGSize
    let reduceMotion: Bool

    @State private var breathing = false

    var body: some View {
        GuideHoleRingShape(hole: hole, holeRadius: holeRadius)
            .stroke(Color.white.opacity(0.92), lineWidth: 1.5)
            .frame(width: size.width, height: size.height)
            .opacity(reduceMotion ? 1.0 : (breathing ? 1.0 : 0.45))
            .animation(
                reduceMotion
                    ? nil
                    : Animation.easeInOut(duration: GuideTiming.breathHalfDuration)
                        .repeatForever(autoreverses: true),
                value: breathing
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                if !reduceMotion {
                    breathing = true
                }
            }
    }
}

// MARK: - 气泡尺寸偏好

private struct GuideBubbleSizePreferenceKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

// MARK: - 气泡层（气泡 + 箭头 + 入场 pop）

private struct GuideBubbleLayer: View {
    let step: Int
    let current: GuideStep
    let target: CGRect
    let bubbleSize: CGSize
    let layout: GuideLayout
    let reduceMotion: Bool
    let onNext: () -> Void

    @State private var appeared = false

    private var measured: Bool { bubbleSize.height > 0 }

    var body: some View {
        let geo = GuideBubbleGeometry(target: target, bubbleSize: bubbleSize, layout: layout)
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: layout.size.width, height: layout.size.height)
                .allowsHitTesting(false)
            bubbleView(geo)
            if measured {
                arrowView(geo)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .onAppear {
            if measured { startPop() }
        }
        .onChange(of: measured) { _, isMeasured in
            if isMeasured { startPop() }
        }
    }

    private func startPop() {
        guard !appeared else { return }
        if reduceMotion {
            appeared = true
        } else {
            withAnimation(.timingCurve(0.2, 0.9, 0.25, 1.18, duration: GuideTiming.bubblePopDuration)) {
                appeared = true
            }
        }
    }

    private func bubbleView(_ geo: GuideBubbleGeometry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Text("功能指引")
                    .font(.system(size: 10))
                    .tracking(0.8)
                    .foregroundStyle(Color(red: 0x8B / 255, green: 0x85 / 255, blue: 0x8C / 255))
                Spacer(minLength: 0)
                Text("\(step + 1)/\(GuideSteps.steps.count)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color(red: 0x8F / 255, green: 0x17 / 255, blue: 0x31 / 255))
            }
            Spacer().frame(height: 8)
            Text(current.title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color(red: 0x18 / 255, green: 0x17 / 255, blue: 0x1A / 255))
            Spacer().frame(height: 6)
            Text(current.body)
                .font(.system(size: 12))
                .lineSpacing(7.8)
                .foregroundStyle(Color(red: 0x67 / 255, green: 0x61 / 255, blue: 0x68 / 255))
                .lineLimit(4)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer().frame(height: 13)
            Button(action: onNext) {
                HStack(spacing: 6) {
                    Text(current.buttonTitle)
                        .font(.system(size: 12, weight: .bold))
                    Image(systemName: current.isLast ? "checkmark" : "arrow.right")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(Color(red: 0x17 / 255, green: 0x15 / 255, blue: 0x19 / 255))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
        .padding(17)
        .frame(width: geo.bubbleWidth, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: GuideBubbleSizePreferenceKey.self, value: proxy.size)
            }
        )
        .scaleEffect(appeared ? 1 : 0.82)
        .opacity(measured ? (appeared ? 1 : 0) : 0)
        .offset(x: geo.bubbleX, y: geo.bubbleY)
        .allowsHitTesting(measured)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("功能指引，\(current.title)，\(current.body)，\(current.buttonTitle)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onNext() }
    }

    private func arrowView(_ geo: GuideBubbleGeometry) -> some View {
        Canvas { context, size in
            var path = Path()
            if geo.above {
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: size.width, y: 0))
                path.addLine(to: CGPoint(x: size.width / 2, y: size.height))
            } else {
                path.move(to: CGPoint(x: 0, y: size.height))
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.addLine(to: CGPoint(x: size.width / 2, y: 0))
            }
            path.closeSubpath()
            context.fill(path, with: .color(Color.white))
        }
        .frame(width: 16, height: 9)
        .opacity(measured ? (appeared ? 1 : 0) : 0)
        .offset(x: geo.arrowX, y: geo.arrowY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
