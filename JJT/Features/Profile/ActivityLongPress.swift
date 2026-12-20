import SwiftUI
import UIKit

/// 活动卡片手势（票 33；对齐 Android ActivityLongPress.kt 的 550ms 自定义阈值）：
/// - 点击触发 onTap；
/// - 传入 onLongPress（仅本人）时按住 550ms 触发系统长按触感并回调，长按后抬手不再触发点击；
/// - 未到点抬手触发点击；移出卡片范围或拖动取消；在 ScrollView 内不阻塞页面滚动。
/// 使用透明 UIView + UIGestureRecognizer 跟踪触摸（保持 possible 直到 550ms/抬手），
/// 不抢占 UIScrollView 的滚动手势。
struct ActivityPressableCard<Content: View>: View {

    private let onTap: () -> Void
    private let onLongPress: (() -> Void)?
    private let accessibilityLabel: String?
    private let content: Content

    init(
        accessibilityLabel: String? = nil,
        onTap: @escaping () -> Void,
        onLongPress: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.accessibilityLabel = accessibilityLabel
        self.onTap = onTap
        self.onLongPress = onLongPress
        self.content = content()
    }

    var body: some View {
        content.overlay {
            ActivityLongPressOverlay(
                onTap: onTap,
                onLongPress: onLongPress,
                accessibilityLabel: accessibilityLabel
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct ActivityLongPressOverlay: UIViewRepresentable {

    let onTap: () -> Void
    let onLongPress: (() -> Void)?
    let accessibilityLabel: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap, onLongPress: onLongPress)
    }

    func makeUIView(context: Context) -> ActivityLongPressContainerView {
        let uiView = ActivityLongPressContainerView()
        uiView.backgroundColor = .clear
        uiView.isOpaque = false
        uiView.isAccessibilityElement = accessibilityLabel != nil
        uiView.accessibilityTraits = .button
        uiView.accessibilityLabel = accessibilityLabel

        let recognizer = ActivityLongPressRecognizer()
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        recognizer.longPressEnabled = onLongPress != nil

        let coordinator = context.coordinator
        recognizer.onTap = { [weak coordinator] in coordinator?.performTap() }
        recognizer.onLongPress = { [weak coordinator] in coordinator?.performLongPress() }
        uiView.addGestureRecognizer(recognizer)
        uiView.onAccessibilityTap = { [weak coordinator] in coordinator?.performTap() }
        coordinator.recognizer = recognizer
        return uiView
    }

    func updateUIView(_ uiView: ActivityLongPressContainerView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onTap = onTap
        coordinator.onLongPress = onLongPress
        let longPressEnabled = onLongPress != nil
        if let recognizer = coordinator.recognizer, recognizer.longPressEnabled != longPressEnabled {
            recognizer.longPressEnabled = longPressEnabled
            if !longPressEnabled {
                recognizer.cancelPendingLongPress()
            }
        }
        uiView.accessibilityLabel = accessibilityLabel
        uiView.isAccessibilityElement = accessibilityLabel != nil
    }

    final class Coordinator {
        var onTap: () -> Void
        var onLongPress: (() -> Void)?
        weak var recognizer: ActivityLongPressRecognizer?

        init(onTap: @escaping () -> Void, onLongPress: (() -> Void)?) {
            self.onTap = onTap
            self.onLongPress = onLongPress
        }

        func performTap() {
            onTap()
        }

        func performLongPress() {
            onLongPress?()
        }
    }
}

private final class ActivityLongPressContainerView: UIView {
    var onAccessibilityTap: (() -> Void)?

    override func accessibilityActivate() -> Bool {
        guard let onAccessibilityTap else { return false }
        onAccessibilityTap()
        return true
    }
}

/// 自定义 550ms 长按/点击手势（对齐安卓 awaitFirstDown + 550ms timer + waitForUpOrCancellation）。
/// 保持 possible 状态直到 550ms 到点（识别长按）或抬手（识别点击）；拖动超过阈值/移出范围即 failed，
/// 让 UIScrollView 正常滚动。
private final class ActivityLongPressRecognizer: UIGestureRecognizer {

    var onTap: (() -> Void)?
    var onLongPress: (() -> Void)?
    var longPressEnabled = true

    private static let longPressInterval: TimeInterval = 0.55
    private static let allowableMovement: CGFloat = 10

    private var triggerTimer: Timer?
    private var activeTouch: UITouch?
    private var initialLocation: CGPoint?
    private var longPressTriggered = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard state == .possible, activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        initialLocation = touch.location(in: self.view)
        longPressTriggered = false
        invalidateTriggerTimer()
        if longPressEnabled {
            let timer = Timer(timeInterval: Self.longPressInterval, repeats: false) { [weak self] _ in
                self?.triggerLongPress()
            }
            triggerTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard state == .possible, !longPressTriggered else { return }
        guard let active = activeTouch, touches.contains(where: { $0 === active }) else { return }
        evaluateMove(active)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        guard state == .possible, !longPressTriggered else {
            invalidateTriggerTimer()
            return
        }
        guard let active = activeTouch,
              touches.contains(where: { $0 === active }),
              let gestureView = view,
              gestureView.bounds.contains(active.location(in: gestureView)) else {
            invalidateTriggerTimer()
            state = .failed
            return
        }
        invalidateTriggerTimer()
        state = .recognized
        onTap?()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        invalidateTriggerTimer()
        if state == .possible {
            state = .failed
        }
    }

    override func reset() {
        super.reset()
        invalidateTriggerTimer()
        activeTouch = nil
        initialLocation = nil
        longPressTriggered = false
    }

    func cancelPendingLongPress() {
        invalidateTriggerTimer()
    }

    private func evaluateMove(_ touch: UITouch) {
        guard let gestureView = view else {
            invalidateTriggerTimer()
            state = .failed
            return
        }
        let location = touch.location(in: gestureView)
        let inside = gestureView.bounds.contains(location)
        let start = initialLocation ?? location
        let dx = location.x - start.x
        let dy = location.y - start.y
        let movedTooFar = dx * dx + dy * dy > Self.allowableMovement * Self.allowableMovement
        if !inside || movedTooFar {
            invalidateTriggerTimer()
            state = .failed
        }
    }

    private func triggerLongPress() {
        triggerTimer = nil
        guard state == .possible, longPressEnabled, !longPressTriggered else { return }
        longPressTriggered = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        state = .recognized
        onLongPress?()
    }

    private func invalidateTriggerTimer() {
        triggerTimer?.invalidate()
        triggerTimer = nil
    }

    deinit {
        triggerTimer?.invalidate()
    }
}
