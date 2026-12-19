import SwiftUI
import UIKit

// MARK: - 选美数量器（对齐安卓 PageantQtyPicker.kt）

/// 数量器纯逻辑：上限、输入收敛、长按步进
enum PageantQtyRules {
    /// 单次投票上限（每次最多投 100 票，不分票来源）
    static let singleLimit = 100
    /// 兔币购票不限每日与单次张数（2026-12-16 产品调整）：输入框允许的上限，仅防 UI 溢出
    static let purchaseUnlimitedCap = 999_999
    /// 长按触发延迟（秒）
    static let repeatTriggerInterval: TimeInterval = 0.5
    /// 长按重复步进间隔（秒）
    static let repeatStepInterval: TimeInterval = 0.1

    /// 投票上限 = min(100, 可用数量)，至少为 1
    static func cap(available: Int) -> Int {
        min(max(available, 1), singleLimit)
    }

    /// 收敛输入：只认数字、最多 maxDigits 位、去掉前导零；空或非法回到 fallback；最后夹到 1..cap
    static func sanitize(_ raw: String?, fallback: Int, cap: Int, maxDigits: Int = 3) -> Int {
        let maxValue = max(cap, 1)
        let fallbackClamped = min(max(fallback, 1), maxValue)
        guard let raw, !raw.isEmpty, raw.count <= maxDigits,
              raw.allSatisfy({ isDigit($0) }) else {
            return fallbackClamped
        }
        let digits = raw.drop(while: { $0 == "0" })
        let value = digits.isEmpty ? 0 : (Int(String(digits)) ?? 0)
        return min(max(value, 1), maxValue)
    }

    /// 输入态实时值（用于价格等实时联动）：空/非法/全 0 → 0；否则夹到 0..cap。
    /// 与提交收敛 sanitize 的区别：不回落 fallback、不把 0 抬成 1。
    static func liveValue(_ raw: String?, cap: Int) -> Int {
        guard let raw, !raw.isEmpty, raw.allSatisfy({ isDigit($0) }) else { return 0 }
        let digits = raw.drop(while: { $0 == "0" })
        let value = digits.isEmpty ? 0 : (Int(String(digits)) ?? 0)
        return min(max(value, 0), max(cap, 1))
    }

    /// 长按第 tick 步的步长（tick 从 1 起）：1..10 → 1，11..20 → 5，其余 → 10
    static func repeatStep(_ tick: Int) -> Int {
        if tick <= 10 { return 1 }
        if tick <= 20 { return 5 }
        return 10
    }

    /// 加减一步并夹到 1..cap
    static func step(_ value: Int, delta: Int, cap: Int) -> Int {
        min(max(value + delta, 1), max(cap, 1))
    }

    /// 输入态过滤：只收 ASCII 数字并截断到 maxDigits 位
    static func filterDigits(_ raw: String, maxDigits: Int) -> String {
        String(raw.filter { isDigit($0) }.prefix(maxDigits))
    }

    private static func isDigit(_ ch: Character) -> Bool {
        ch >= "0" && ch <= "9"
    }
}

/// 投票区与购票下单页共用的数量器控制器：保存输入态并支持页面在「投票 / 确认购买」时先提交
final class PageantQtyPickerController: ObservableObject {
    @Published private(set) var editing = false
    @Published private(set) var input = ""
    private var baseValue = 1

    /// 进入输入态：回填当前值（对齐安卓 baseValue = value，输入框展示旧值）
    func beginEditing(value: Int, cap: Int) {
        let safeCap = max(cap, 1)
        let clamped = min(max(value, 1), safeCap)
        baseValue = clamped
        input = "\(clamped)"
        editing = true
    }

    /// 输入态文本变化：过滤非数字与超长，并按实时值回调（0=空/非法）
    func setInput(_ raw: String, cap: Int, maxDigits: Int, onLiveChange: ((Int) -> Void)?) {
        let filtered = PageantQtyRules.filterDigits(raw, maxDigits: maxDigits)
        // 即使过滤后与旧值相同也回写，触发视图刷新把非法/超长输入挡回
        input = filtered
        onLiveChange?(PageantQtyRules.liveValue(filtered, cap: max(cap, 1)))
    }

    /// 提交输入态：返回收敛后的值；`didCommit` 表示从输入态提交，父级需回写
    @discardableResult
    func commit(currentValue: Int, cap: Int, maxDigits: Int) -> (value: Int, didCommit: Bool) {
        let safeCap = max(cap, 1)
        if editing {
            let committed = PageantQtyRules.sanitize(input, fallback: baseValue, cap: safeCap, maxDigits: maxDigits)
            input = ""
            editing = false
            return (value: committed, didCommit: true)
        }
        return (value: min(max(currentValue, 1), safeCap), didCommit: false)
    }

    /// 退出输入态但不提交（票池清空/不可用时对齐安卓 LaunchedEffect(enabled)）
    func cancelEditing() {
        guard editing else { return }
        input = ""
        editing = false
    }
}

/// 选美数量器（投票区 + 购票下单页共用）。
/// 外观对齐 UI-SPEC 5.2；交互对齐 UI-SPEC 第 6 节：
/// 点数字输入、长按 −/+ 快速加减、单击到上限回调 onOverflow（长按到上限不回调）。
struct PageantQtyPicker: View {

    let value: Int
    let cap: Int
    var enabled: Bool = true
    let onChange: (Int) -> Void
    /// 单击 + 时已经在上限；nil 表示到上限后不提示
    var onOverflow: (() -> Void)? = nil
    @ObservedObject var controller: PageantQtyPickerController
    /// 输入态最多可输入的数字位数（投票/萝贝购票 3 位；兔币购票不限张数用 6 位）
    var maxDigits: Int = 3
    /// 输入态每次文本变化时的实时值回调（0=空/非法），用于价格等实时计算；提交仍走 onChange
    var onLiveChange: ((Int) -> Void)? = nil

    @FocusState private var fieldFocused: Bool

    init(
        value: Int,
        cap: Int,
        enabled: Bool = true,
        onChange: @escaping (Int) -> Void,
        onOverflow: (() -> Void)? = nil,
        controller: PageantQtyPickerController,
        maxDigits: Int = 3,
        onLiveChange: ((Int) -> Void)? = nil
    ) {
        self.value = value
        self.cap = cap
        self.enabled = enabled
        self.onChange = onChange
        self.onOverflow = onOverflow
        _controller = ObservedObject(wrappedValue: controller)
        self.maxDigits = maxDigits
        self.onLiveChange = onLiveChange
        _fieldFocused = FocusState<Bool>()
    }

    var body: some View {
        HStack(spacing: 12) {
            stepButton(icon: "ic_lucide_minus", label: "减少票数", direction: -1)
            if controller.editing {
                inputField
            } else {
                valueLabel
            }
            stepButton(icon: "ic_lucide_plus", label: "增加票数", direction: 1)
        }
        .opacity(enabled ? 1 : 0.3)
        // 票池清空（enabled=false）时退出输入态，不响应任何手势
        .onChange(of: enabled) { _, newValue in
            if !newValue, controller.editing {
                controller.cancelEditing()
                if fieldFocused { fieldFocused = false }
            }
        }
        // 页面在「投票 / 确认购买」直接提交输入态时（父级调用 commit），同步收键盘
        .onChange(of: controller.editing) { _, isEditing in
            if !isEditing, fieldFocused {
                fieldFocused = false
            }
        }
        // 键盘收起也提交（部分场景返回键/下拉只收键盘不丢焦点）
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            if controller.editing {
                commitEditing()
            }
        }
    }

    // MARK: - 展示态 / 输入态

    private var valueLabel: some View {
        Text("\(value)")
            .font(.system(size: 16))
            .tracking(0.6)
            .foregroundStyle(Noir.ivory)
            .lineLimit(1)
            .fixedSize()
            .frame(width: 24, height: 28)
            .contentShape(Rectangle())
            .onTapGesture {
                guard enabled else { return }
                controller.beginEditing(value: value, cap: cap)
            }
            .accessibilityLabel("票数 \(value)")
            .accessibilityHint("点击输入票数")
    }

    private var inputField: some View {
        TextField("", text: inputBinding)
            .keyboardType(.numberPad)
            .textFieldStyle(.plain)
            .multilineTextAlignment(.center)
            .font(.system(size: 16))
            .foregroundStyle(Noir.ivory)
            .tint(Noir.goldLight)
            .frame(width: editingWidth, height: 28)
            .focused($fieldFocused)
            .submitLabel(.done)
            .onSubmit {
                _ = commitEditing()
            }
            .onChange(of: fieldFocused) { _, focused in
                if !focused, controller.editing {
                    _ = commitEditing()
                }
            }
            .onAppear {
                DispatchQueue.main.async {
                    if controller.editing { fieldFocused = true }
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") {
                        _ = commitEditing()
                    }
                }
            }
            .disabled(!enabled)
    }

    /// 输入框宽度随内容（最小 24，最大 32，对齐安卓 widthIn(min=24, max=32)）
    private var editingWidth: CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 16),
            .kern: 0.6,
        ]
        let textWidth = (controller.input as NSString).size(withAttributes: attributes).width
        return min(max(textWidth.rounded(.up) + 4, 24), 32)
    }

    private var inputBinding: Binding<String> {
        Binding(
            get: { controller.input },
            set: { newValue in
                controller.setInput(newValue, cap: cap, maxDigits: maxDigits, onLiveChange: onLiveChange)
            }
        )
    }

    // MARK: - 提交

    /// 提交输入态（若有）并返回当前生效值；输入态提交时同步回写父级
    @discardableResult
    private func commitEditing() -> Int {
        let result = controller.commit(currentValue: value, cap: cap, maxDigits: maxDigits)
        if result.didCommit {
            if fieldFocused { fieldFocused = false }
            onChange(result.value)
        }
        return result.value
    }

    // MARK: - −/+ 按钮

    private func stepButton(icon: String, label: String, direction: Int) -> some View {
        PageantQtyStepButton(
            icon: icon,
            label: label,
            direction: direction,
            enabled: enabled,
            cap: { max(cap, 1) },
            commit: { commitEditing() },
            onChange: { onChange($0) },
            onOverflow: onOverflow
        )
    }
}

// MARK: - −/+ 按钮（外观 + 指针手势）

private func pageantQtyColor(_ argb: UInt32) -> Color {
    Color(
        red: Double((argb >> 16) & 0xFF) / 255,
        green: Double((argb >> 8) & 0xFF) / 255,
        blue: Double(argb & 0xFF) / 255,
        opacity: Double((argb >> 24) & 0xFF) / 255
    )
}

private struct PageantQtyStepButton: View {

    let icon: String
    let label: String
    let direction: Int
    let enabled: Bool
    let cap: () -> Int
    let commit: () -> Int
    let onChange: (Int) -> Void
    let onOverflow: (() -> Void)?

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(pageantQtyColor(0x47E8CF9A), lineWidth: 1)
                .accessibilityHidden(true)
            LucideIcon(name: icon, size: 12, color: Color.white.opacity(0.60))
                .accessibilityHidden(true)
        }
        .frame(width: 28, height: 28)
        .overlay {
            PageantQtyStepTouchOverlay(
                enabled: enabled,
                label: label,
                direction: direction,
                cap: cap,
                commit: commit,
                onChange: onChange,
                onOverflow: onOverflow
            )
            .frame(width: 28, height: 28)
        }
    }
}

private struct PageantQtyStepTouchOverlay: UIViewRepresentable {

    let enabled: Bool
    let label: String
    let direction: Int
    let cap: () -> Int
    let commit: () -> Int
    let onChange: (Int) -> Void
    let onOverflow: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PageantQtyStepControl {
        let control = PageantQtyStepControl(frame: .zero)
        control.backgroundColor = .clear
        control.isOpaque = false
        control.isAccessibilityElement = true
        control.accessibilityTraits = .button
        let coordinator = context.coordinator
        control.onTapHandler = { [weak coordinator] in coordinator?.performTap() }
        control.onLongPressStartHandler = { [weak coordinator] in coordinator?.performLongPressStart() ?? false }
        control.onRepeatTickHandler = { [weak coordinator] tick in coordinator?.performRepeatTick(tick) ?? false }
        return control
    }

    func updateUIView(_ uiView: PageantQtyStepControl, context: Context) {
        let coordinator = context.coordinator
        coordinator.enabled = enabled
        coordinator.direction = direction
        coordinator.cap = cap
        coordinator.commit = commit
        coordinator.onChange = onChange
        coordinator.onOverflow = onOverflow
        uiView.isEnabled = enabled
        uiView.isUserInteractionEnabled = enabled
        uiView.accessibilityLabel = label
        if !enabled {
            uiView.cancelActivePress()
        }
    }

    final class Coordinator {
        var enabled = true
        var direction = 1
        var cap: () -> Int = { 1 }
        var commit: () -> Int = { 1 }
        var onChange: (Int) -> Void = { _ in }
        var onOverflow: (() -> Void)?
        private var activeCurrent = 1

        /// 单击一步；到上限时回调 onOverflow（不用于长按）
        func performTap() {
            guard enabled else { return }
            let capNow = Swift.max(cap(), 1)
            let committed = commit()
            let current = Swift.min(Swift.max(committed, 1), capNow)
            if direction > 0, current >= capNow {
                onOverflow?()
                return
            }
            let next = PageantQtyRules.step(current, delta: direction, cap: capNow)
            if next != current {
                onChange(next)
            }
        }

        /// 长按触发：先提交输入态（若有），再一次长按触感反馈；到边界返回 false
        func performLongPressStart() -> Bool {
            guard enabled else { return false }
            let capBefore = Swift.max(cap(), 1)
            let committed = commit()
            let current = Swift.min(Swift.max(committed, 1), capBefore)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            let capNow = Swift.max(cap(), 1)
            if (direction > 0 && current >= capNow) || (direction < 0 && current <= 1) {
                return false
            }
            activeCurrent = current
            return true
        }

        /// 长按第 tick 步：按 repeatStep 步进并夹到 1..cap；到边界/无变化返回 false 停表
        func performRepeatTick(_ tick: Int) -> Bool {
            guard enabled else { return false }
            let capNow = Swift.max(cap(), 1)
            let stepSize = PageantQtyRules.repeatStep(tick)
            let next = PageantQtyRules.step(activeCurrent, delta: direction * stepSize, cap: capNow)
            if next == activeCurrent { return false }
            activeCurrent = next
            onChange(next)
            if activeCurrent <= 1 || activeCurrent >= capNow { return false }
            return true
        }
    }
}

/// 指针手势（对齐安卓 stepButtonPointerInput）：
/// 按住 500ms 触发长按（一次触感），之后每 100ms 一步；松手、移出按钮、禁用或离开视图即停。
private final class PageantQtyStepControl: UIControl {

    var onTapHandler: (() -> Void)?
    var onLongPressStartHandler: (() -> Bool)?
    var onRepeatTickHandler: ((Int) -> Bool)?

    private var triggerTimer: Timer?
    private var repeatTimer: Timer?
    private var longPressTriggered = false
    private var canceled = false
    private var tickCount = 0

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard isEnabled, isUserInteractionEnabled else { return false }
        invalidateTimers()
        longPressTriggered = false
        canceled = false
        tickCount = 0
        let timer = Timer(timeInterval: PageantQtyRules.repeatTriggerInterval, repeats: false) { [weak self] _ in
            self?.triggerLongPress()
        }
        triggerTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        if canceled { return false }
        if !contains(touch) {
            canceled = true
            invalidateTimers()
            return false
        }
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        let inside = touch.map { contains($0) } ?? false
        let wasTriggered = longPressTriggered
        let wasCanceled = canceled
        invalidateTimers()
        longPressTriggered = false
        canceled = false
        tickCount = 0
        if wasTriggered || wasCanceled || !inside { return }
        onTapHandler?()
    }

    override func cancelTracking(with event: UIEvent?) {
        canceled = true
        invalidateTimers()
    }

    func cancelActivePress() {
        canceled = true
        invalidateTimers()
    }

    override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        onTapHandler?()
        return true
    }

    private func contains(_ touch: UITouch) -> Bool {
        let point = touch.location(in: self)
        return point.x >= 0 && point.x <= bounds.width && point.y >= 0 && point.y <= bounds.height
    }

    private func triggerLongPress() {
        triggerTimer = nil
        guard isEnabled, isUserInteractionEnabled, !canceled, !longPressTriggered else { return }
        longPressTriggered = true
        guard onLongPressStartHandler?() == true else { return }
        tickCount = 0
        let timer = Timer(timeInterval: PageantQtyRules.repeatStepInterval, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.tickCount += 1
            if self.onRepeatTickHandler?(self.tickCount) != true {
                self.invalidateTimers()
            }
        }
        repeatTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func invalidateTimers() {
        triggerTimer?.invalidate()
        triggerTimer = nil
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            cancelActivePress()
        }
    }

    deinit {
        invalidateTimers()
    }
}
