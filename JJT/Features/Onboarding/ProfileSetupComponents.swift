import SwiftUI
import UIKit
import PhotosUI
import Foundation

// MARK: - Setup 专用主题（独立于全局 Noir；数值对齐文档 §6.4 / 安卓 ProfileSetupComponents.kt）

enum RegPalette {
    static let background = Color(red: 0x08/255, green: 0x08/255, blue: 0x0C/255)       // #08080C
    static let ivory = Color(red: 0xEF/255, green: 0xE9/255, blue: 0xDD/255)            // #EFE9DD
    static let panelDeep = Color(red: 0x05/255, green: 0x06/255, blue: 0x0A/255)        // #05060A
    static let wheelFade = Color(red: 0x0C/255, green: 0x0B/255, blue: 0x10/255)        // #0C0B10
    static let avatarBadgeBorder = Color(red: 0x0B/255, green: 0x0A/255, blue: 0x0E/255) // #0B0A0E
    static let error = Color(red: 0xFF/255, green: 0x7A/255, blue: 0x8A/255)            // #FF7A8A
    static let good = Color(red: 0x10/255, green: 0xB9/255, blue: 0x81/255)             // #10B981
    static let bad = Color(red: 0xC4/255, green: 0x12/255, blue: 0x30/255)              // #C41230
}

struct RegTone {
    let rgb: Color
    let accent: Color
}

let RegRed = RegTone(
    rgb: Color(red: 0xAE/255, green: 0x23/255, blue: 0x43/255),
    accent: Color(red: 0xDF/255, green: 0x62/255, blue: 0x7D/255)
)
let RegGold = RegTone(
    rgb: Color(red: 0xAE/255, green: 0x7E/255, blue: 0x3E/255),
    accent: Color(red: 0xD8/255, green: 0xB6/255, blue: 0x78/255)
)
let RegViolet = RegTone(
    rgb: Color(red: 0x73/255, green: 0x49/255, blue: 0x97/255),
    accent: Color(red: 0xB8/255, green: 0x99/255, blue: 0xD3/255)
)
let RegBlue = RegTone(
    rgb: Color(red: 0x2E/255, green: 0x5E/255, blue: 0x8F/255),
    accent: Color(red: 0x81/255, green: 0xB7/255, blue: 0xDF/255)
)
let RegRose = RegTone(
    rgb: Color(red: 0x9F/255, green: 0x30/255, blue: 0x5E/255),
    accent: Color(red: 0xE4/255, green: 0x86/255, blue: 0xAD/255)
)
let RegTones: [RegTone] = [RegRed, RegGold, RegViolet, RegRose, RegBlue]

// MARK: - 背景 / 氛围光 / 光环

/// 全屏氛围光背景 + 右上角光环（对齐 .reg-page / .reg-ambient / .reg-aura）
struct RegBackground: View {
    let tone: RegTone
    var aura: Bool = true

    var body: some View {
        ZStack {
            RegPalette.background
            GeometryReader { geo in
                ZStack {
                    RadialGradient(
                        colors: [tone.rgb.opacity(0.48), Color.clear],
                        center: UnitPoint(x: 0.5, y: 0.27),
                        startRadius: 0,
                        endRadius: max(geo.size.width * 0.95, 1)
                    )
                    RadialGradient(
                        colors: [tone.rgb.opacity(0.30), Color.clear],
                        center: UnitPoint(x: 0.5, y: 1.0),
                        startRadius: 0,
                        endRadius: max(geo.size.width * 0.9, 1)
                    )
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            if aura {
                RegAuraBadge(tone: tone)
                    .padding(.top, 22)
                    .padding(.trailing, 22)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// 右上 42pt 光环 + 星图标（Android Material Rounded AutoAwesome → SF Sparkles 近似）
private struct RegAuraBadge: View {
    let tone: RegTone

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [tone.rgb.opacity(0.28), RegPalette.background.opacity(0.2)],
                        center: .center,
                        startRadius: 0,
                        endRadius: 21
                    )
                )
            Circle()
                .stroke(tone.rgb.opacity(0.45), lineWidth: 1)
            Circle()
                .stroke(tone.rgb.opacity(0.22), lineWidth: 1)
                .padding(5)
            Image(systemName: "sparkles")
                .font(.system(size: 19))
                .foregroundStyle(tone.accent)
        }
        .frame(width: 42, height: 42)
    }
}

// MARK: - 通用小组件

/// 返回按钮（iOS 无系统返回键；step 0 触发出流程二次确认，step >0 回上一页）
struct RegBackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.7))
                .frame(width: 34, height: 34)
                .background(Color.white.opacity(0.05))
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回")
    }
}

struct RegError: View {
    let message: String?

    var body: some View {
        if let text = message, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(RegPalette.error)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
        }
    }
}

/// 玻璃面板（.reg-frame）：渐变底 + 1dp 描边 + 4dp 内细线 + 顶部内高光 6.5%
struct RegPanel<Content: View>: View {
    let tone: RegTone
    let radius: CGFloat
    private let content: Content

    init(tone: RegTone, radius: CGFloat = 19, @ViewBuilder content: () -> Content) {
        self.tone = tone
        self.radius = radius
        self.content = content()
    }

    var body: some View {
        content
            .background {
                ZStack {
                    LinearGradient(
                        colors: [
                            tone.rgb.opacity(0.14),
                            Color.white.opacity(0.035),
                            RegPalette.panelDeep.opacity(0.5)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.065), location: 0),
                            .init(color: Color.clear, location: 0.5)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(tone.rgb.opacity(0.32), lineWidth: 1)
            }
            .overlay {
                RoundedRectangle(cornerRadius: max(radius - 5, 0), style: .continuous)
                    .stroke(tone.rgb.opacity(0.10), lineWidth: 1)
                    .padding(4)
            }
    }
}

/// 主按钮：135° 渐变圆角 17 高 54；禁用白 8%–4%；loading 20 spinner
struct RegPrimaryButton: View {
    let text: String
    let tone: RegTone
    var enabled: Bool = true
    var loading: Bool = false
    let onClick: () -> Void

    private var backgroundColors: [Color] {
        if enabled {
            return [tone.rgb.opacity(0.95), tone.rgb.opacity(0.55)]
        }
        return [Color.white.opacity(0.08), Color.white.opacity(0.04)]
    }

    var body: some View {
        Button(action: onClick) {
            Group {
                if loading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                } else {
                    Text(text)
                        .font(.system(size: 15, weight: .semibold))
                        .tracking(2)
                        .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.3))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                LinearGradient(
                    colors: backgroundColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(enabled ? tone.rgb.opacity(0.8) : Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(RegPressButtonStyle())
        .disabled(!enabled || loading)
        .accessibilityLabel(text)
    }
}

private struct RegPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 01 页标题卡（eyebrow + 标题 + 副标题，包在玻璃面板里）
struct RegHeading: View {
    let tone: RegTone
    let eyebrow: String
    let title: String
    let subtitle: String

    var body: some View {
        RegPanel(tone: tone) {
            VStack(alignment: .leading, spacing: 0) {
                Text(eyebrow)
                    .font(.system(size: 10, design: .monospaced))
                    .tracking(3)
                    .foregroundStyle(tone.accent)
                Text(title)
                    .font(.system(size: 28, weight: .bold, design: .serif))
                    .tracking(2)
                    .foregroundStyle(RegPalette.ivory)
                    .padding(.top, 8)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
    }
}

/// 页面骨架（对齐 .reg-auth-page / RegScaffold）：返回 + eyebrow + 进度 + 标题 + 副标题 +
/// 可滚动内容 + 安全说明 + 底部按钮
struct RegScaffold<Footer: View, Content: View>: View {
    let tone: RegTone
    let eyebrow: String
    let title: String
    let subtitle: String?
    let progress: (Int, Int)?
    let scrollable: Bool
    let onBack: () -> Void
    private let footer: Footer
    private let content: Content

    init(
        tone: RegTone,
        eyebrow: String,
        title: String,
        subtitle: String? = nil,
        progress: (Int, Int)? = nil,
        scrollable: Bool = true,
        onBack: @escaping () -> Void,
        @ViewBuilder footer: () -> Footer,
        @ViewBuilder content: () -> Content
    ) {
        self.tone = tone
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.progress = progress
        self.scrollable = scrollable
        self.onBack = onBack
        self.footer = footer()
        self.content = content()
    }

    var body: some View {
        ZStack {
            RegBackground(tone: tone)
            VStack(spacing: 0) {
                topHeader
                contentArea
                privacyRow
                VStack(spacing: 0) {
                    footer
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 24)
        }
    }

    private var topHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                RegBackButton(action: onBack)
                Text(eyebrow)
                    .font(.system(size: 10, design: .monospaced))
                    .tracking(3)
                    .foregroundStyle(tone.accent)
                Spacer(minLength: 8)
                if let progressValue = progress {
                    Text("\(progressValue.0) / \(progressValue.1)")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.35))
                        .padding(.trailing, 52)
                }
            }
            .padding(.top, 12)
            if let progressValue = progress {
                RegProgressBar(current: progressValue.0, total: progressValue.1, tone: tone)
                    .padding(.top, 10)
                    .padding(.trailing, 52)
            }
            Text(title)
                .font(.system(size: 28, weight: .bold, design: .serif))
                .tracking(2)
                .foregroundStyle(RegPalette.ivory)
                .padding(.top, progress == nil ? 18 : 14)
            if let sub = subtitle, !sub.isEmpty {
                Text(sub)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineSpacing(4)
                    .padding(.top, 6)
            }
        }
    }

    @ViewBuilder private var contentArea: some View {
        if scrollable {
            ScrollView(.vertical, showsIndicators: false) {
                contentColumn
            }
            .scrollDismissesKeyboard(.interactively)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            contentColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var contentColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private var privacyRow: some View {
        HStack(spacing: 4) {
            // Android Material Rounded Shield → SF Shield 近似（轮廓盾牌）
            Image(systemName: "shield")
                .font(.system(size: 11))
                .foregroundStyle(tone.rgb.opacity(0.75))
            Text("所有认证信息仅用于匹配逻辑，严禁滥用或泄漏")
                .font(.system(size: 9))
                .foregroundStyle(Color.white.opacity(0.25))
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 10)
    }
}

/// 进度条（3pt，accent 横向渐变；对齐安卓 RegProgress）
private struct RegProgressBar: View {
    let current: Int
    let total: Int
    let tone: RegTone

    private var fraction: CGFloat {
        guard total > 0 else { return 0 }
        return min(max(CGFloat(current) / CGFloat(total), 0), 1)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.07))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tone.rgb.opacity(0.55), tone.accent],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(geo.size.width * fraction, 0))
            }
        }
        .frame(height: 3)
        .animation(.easeOut(duration: 0.25), value: current)
    }
}

/// 01 页滚轮底盒（圆角 17 / 深底 38%）
struct RegWheelBox<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .background(RegPalette.panelDeep.opacity(0.38))
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
    }
}

// MARK: - 吸附滚轮（对齐安卓 RegWheel）

/// 行高 46、露 3 行（高 168）、居中 1dp accent 65% 描边框、上下 64 渐隐、
/// 松手吸附 + 落点触感。
struct RegWheel: View {
    let values: [String]
    let selectedIndex: Int
    let onSelected: (Int) -> Void
    var unit: String? = nil
    var tone: RegTone = RegRed
    var height: CGFloat = 168
    var rowHeight: CGFloat = 46

    @State private var position: CGFloat
    @State private var dragStartPosition: CGFloat?

    init(
        values: [String],
        selectedIndex: Int,
        onSelected: @escaping (Int) -> Void,
        unit: String? = nil,
        tone: RegTone = RegRed,
        height: CGFloat = 168,
        rowHeight: CGFloat = 46
    ) {
        self.values = values
        self.selectedIndex = selectedIndex
        self.onSelected = onSelected
        self.unit = unit
        self.tone = tone
        self.height = height
        self.rowHeight = rowHeight
        let clamped = values.isEmpty ? 0 : min(max(selectedIndex, 0), values.count - 1)
        _position = State(initialValue: CGFloat(clamped))
    }

    private var safeIndex: Int {
        guard !values.isEmpty else { return 0 }
        return min(max(selectedIndex, 0), values.count - 1)
    }

    var body: some View {
        ZStack {
            centerFrame
            rowsLayer
            fadeLayer
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .clipped()
        .highPriorityGesture(wheelDragGesture)
        .onChange(of: safeIndex) { _, newIndex in
            guard values.indices.contains(newIndex) else { return }
            if dragStartPosition == nil && position != CGFloat(newIndex) {
                withAnimation(.easeOut(duration: 0.2)) {
                    position = CGFloat(newIndex)
                }
            }
        }
    }

    private var centerFrame: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [tone.rgb.opacity(0.12), tone.rgb.opacity(0.04), tone.rgb.opacity(0.12)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(tone.rgb.opacity(0.65), lineWidth: 1)
            )
            .frame(height: rowHeight)
            .padding(.horizontal, 2)
    }

    private var rowsLayer: some View {
        ZStack {
            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                let delta = CGFloat(index) - position
                if abs(delta) <= 3.2 {
                    wheelRow(index: index, value: value)
                        .offset(y: delta * rowHeight)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func wheelRow(index: Int, value: String) -> some View {
        let selected = index == safeIndex
        return HStack(spacing: 0) {
            Text(value)
                .font(.system(size: selected ? 16 : 14, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? RegPalette.ivory : Color.white.opacity(0.25))
            if selected, let suffix = unit, !suffix.isEmpty {
                Text(suffix)
                    .font(.system(size: 10))
                    .foregroundStyle(tone.accent)
                    .padding(.leading, 3)
            }
        }
        .frame(height: rowHeight)
    }

    private var fadeLayer: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [RegPalette.wheelFade, Color.clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 64)
            Spacer(minLength: 0)
            LinearGradient(colors: [Color.clear, RegPalette.wheelFade], startPoint: .top, endPoint: .bottom)
                .frame(height: 64)
        }
        .allowsHitTesting(false)
    }

    private var wheelDragGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if dragStartPosition == nil { dragStartPosition = position }
                let start = dragStartPosition ?? position
                let raw = start - value.translation.height / rowHeight
                let maxIndex = CGFloat(max(values.count - 1, 0))
                position = min(max(raw, 0), maxIndex)
            }
            .onEnded { value in
                let start = dragStartPosition ?? position
                dragStartPosition = nil
                let maxIndex = max(values.count - 1, 0)
                let raw = start - value.translation.height / rowHeight
                let index = min(max(Int(raw.rounded()), 0), maxIndex)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                    position = CGFloat(index)
                }
                if !values.isEmpty && index != safeIndex {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onSelected(index)
                }
            }
    }
}

// MARK: - 01 性别双卡 / 昵称输入

/// 性别双卡（选中后页面换主题色；locked 时不可更换并显示已锁定）
struct RegGenderCard: View {
    let isMale: Bool
    let selected: Bool
    let locked: Bool
    let onClick: () -> Void

    private var tone: RegTone { isMale ? RegBlue : RegRose }

    private var statusText: String {
        if selected { return "已选择" }
        return locked ? "已锁定" : "轻触选择"
    }

    var body: some View {
        Button {
            if !locked { onClick() }
        } label: {
            ZStack {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Color.black.opacity(0.16))
                        Circle().stroke(
                            selected ? tone.rgb.opacity(0.65) : Color.white.opacity(0.12),
                            lineWidth: 1
                        )
                        Text(isMale ? "♂" : "♀")
                            .font(.system(size: 22))
                            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.42))
                    }
                    .frame(width: 42, height: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(isMale ? "男生" : "女生")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.42))
                        Text(statusText)
                            .font(.system(size: 9))
                            .foregroundStyle(Color.white.opacity(0.4))
                    }

                    Spacer(minLength: 0)

                    if selected {
                        ZStack {
                            Circle().fill(tone.accent)
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Color.white)
                        }
                        .frame(width: 23, height: 23)
                    }
                }
                .padding(.leading, 14)
                .padding(.trailing, 12)
            }
            .frame(height: 88)
            .frame(maxWidth: .infinity)
            .background { cardBackground }
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .stroke(selected ? tone.rgb : Color.white.opacity(0.10), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isMale ? "男生" : "女生")
    }

    @ViewBuilder private var cardBackground: some View {
        if selected {
            RadialGradient(
                colors: [
                    tone.rgb.opacity(0.42),
                    tone.rgb.opacity(0.12),
                    RegPalette.background.opacity(0.25)
                ],
                center: .center,
                startRadius: 0,
                endRadius: 110
            )
        } else {
            LinearGradient(
                colors: [Color.white.opacity(0.045), Color.white.opacity(0.012)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

/// 昵称输入 + 随机（面板容器 + 实时过滤在 ViewModel）
struct RegNicknameField: View {
    let value: String
    let tone: RegTone
    let onValueChange: (String) -> Void
    let onRandom: () -> Void

    private var textBinding: Binding<String> {
        Binding(
            get: { value },
            set: { onValueChange($0) }
        )
    }

    var body: some View {
        RegPanel(tone: tone) {
            HStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    if value.isEmpty {
                        Text("输入昵称")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.white.opacity(0.25))
                            .allowsHitTesting(false)
                    }
                    TextField("", text: textBinding)
                        .font(.system(size: 14))
                        .foregroundStyle(RegPalette.ivory)
                        .tint(tone.accent)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel("昵称")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)

                Button(action: onRandom) {
                    HStack(spacing: 4) {
                        // Android Material Rounded Refresh → SF Arrow Clockwise 近似
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(tone.accent)
                        Text("随机")
                            .font(.system(size: 11))
                            .foregroundStyle(tone.accent)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(tone.rgb.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(tone.rgb.opacity(0.24), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("随机昵称")
            }
            .padding(6)
        }
        .padding(.top, 18)
    }
}

// MARK: - 02 隐藏属性网格

/// 双列单选网格；仅在当前选中卡片所在行下方展开一条说明（跨两列整行，同一时间只展开一个）
struct RegAttributeGrid: View {
    let attrs: [OptionHiddenAttr]
    let selected: String?
    let sex: Int?
    let tone: RegTone
    let onSelect: (String) -> Void
    /// 编辑资料模式：传 onShowTip 后不再行内铺开说明，改为选中后显示「查看说明」胶囊并回调
    var onShowTip: ((OptionHiddenAttr) -> Void)? = nil

    private var visibleAttrs: [OptionHiddenAttr] {
        attrs.filter { $0.allowedFor(sex: sex) }
    }

    private var rows: [[OptionHiddenAttr]] {
        let visible = visibleAttrs
        var result: [[OptionHiddenAttr]] = []
        var index = 0
        while index < visible.count {
            let end = min(index + 2, visible.count)
            result.append(Array(visible[index..<end]))
            index += 2
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let showTip = onShowTip {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    rowView(row)
                }
                if let selectedAttr = visibleAttrs.first(where: { $0.code == selected }) {
                    Button {
                        showTip(selectedAttr)
                    } label: {
                        Text("查看「\(selectedAttr.label)」属性说明")
                            .font(.system(size: 11))
                            .foregroundStyle(tone.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(tone.rgb.opacity(0.08))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(tone.rgb.opacity(0.22), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看\(selectedAttr.label)属性说明")
                }
            } else {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 10) {
                        rowView(row)
                        if let selectedAttr = row.first(where: { $0.code == selected }),
                           let tip = selectedAttr.tip,
                           !tip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            tipView(selectedAttr, tip: tip)
                                .transition(.regInlineTip)
                        }
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.24), value: selected)
    }

    private func rowView(_ row: [OptionHiddenAttr]) -> some View {
        HStack(spacing: 10) {
            ForEach(row, id: \.code) { attr in
                RegAttributeCard(
                    label: attr.label,
                    selected: attr.code == selected,
                    tone: tone,
                    onTap: { onSelect(attr.code) }
                )
                .frame(maxWidth: .infinity)
            }
            if row.count == 1 {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func tipView(_ attr: OptionHiddenAttr, tip: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(attr.label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tone.accent)
            Text(tip)
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(tone.rgb.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(tone.rgb.opacity(0.22), lineWidth: 1)
        )
    }
}

private struct RegAttributeCard: View {
    let label: String
    let selected: Bool
    let tone: RegTone
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .topTrailing) {
                Text(label)
                    .font(.system(size: 15, weight: .medium))
                    .tracking(1)
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.45))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if selected {
                    ZStack {
                        Circle().fill(tone.accent)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.white)
                    }
                    .frame(width: 23, height: 23)
                    .padding(8)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background { cardBackground }
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .stroke(selected ? tone.rgb.opacity(0.85) : Color.white.opacity(0.1), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var cardBackground: some View {
        if selected {
            RadialGradient(
                colors: [
                    tone.rgb.opacity(0.42),
                    tone.rgb.opacity(0.12),
                    RegPalette.background.opacity(0.25)
                ],
                center: .center,
                startRadius: 0,
                endRadius: 110
            )
        } else {
            LinearGradient(
                colors: [Color.white.opacity(0.045), Color.white.opacity(0.012)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

private struct RegInlineTipModifier: ViewModifier {
    let opacity: Double
    let offsetY: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .offset(y: offsetY)
    }
}

extension AnyTransition {
    static var regInlineTip: AnyTransition {
        .modifier(
            active: RegInlineTipModifier(opacity: 0, offsetY: -8),
            identity: RegInlineTipModifier(opacity: 1, offsetY: 0)
        )
    }
}

// MARK: - 03 头像选择与示例

/// 圆形头像预览 + 上传入口（点击预览或「上传新头像」均走系统相册；上传中显示 loading 并禁用）
struct RegAvatarPicker: View {
    let avatar: String?
    let tone: RegTone
    let uploading: Bool
    @Binding var pickerItem: PhotosPickerItem?
    /// 编辑资料紧凑态：预览 104（默认 148，保留 03 页原尺寸）
    var compact: Bool = false

    private var size: CGFloat { compact ? 104 : 148 }

    private var hasAvatar: Bool {
        guard let value = avatar else { return false }
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    preview
                }
                .buttonStyle(.plain)
                .disabled(uploading)

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    badge
                }
                .buttonStyle(.plain)
                .disabled(uploading)
                .padding(.trailing, 2)
                .padding(.bottom, 6)
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity)

            PhotosPicker(selection: $pickerItem, matching: .images) {
                uploadCapsule
            }
            .buttonStyle(.plain)
            .disabled(uploading)
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
    }

    private var preview: some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.2))
            if hasAvatar, let avatarURL = webImageURL(avatar) {
                WebImage(url: avatarURL, contentMode: .fill) { Color.clear }
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                // Android Material Rounded Add → SF Plus
                Image(systemName: "plus")
                    .font(.system(size: 34))
                    .foregroundStyle(Color.white.opacity(0.35))
            }
            if uploading {
                Color.black.opacity(0.45)
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(tone.rgb.opacity(0.55), lineWidth: 1))
    }

    private var badge: some View {
        ZStack {
            Circle().fill(tone.rgb)
            Circle().stroke(RegPalette.avatarBadgeBorder, lineWidth: 3)
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color.white)
        }
        .frame(width: 38, height: 38)
    }

    private var uploadCapsule: some View {
        HStack(spacing: 5) {
            Image(systemName: "plus")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.6))
            Text(uploading ? "上传中…" : "上传新头像")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.6))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.04))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
    }
}

/// 头像规范示例三卡（不可点选）：半身照 ✓ / 怼脸照 ✗ / 非人物 ✗
struct RegAvatarExamples: View {
    let tone: RegTone

    private struct Example {
        let imageName: String
        let ok: Bool
        let label: String
    }

    private static let examples: [Example] = [
        Example(imageName: "reg_avatar_example_ok", ok: true, label: "半身照"),
        Example(imageName: "reg_avatar_example_face", ok: false, label: "怼脸照"),
        Example(imageName: "reg_avatar_example_nonperson", ok: false, label: "非人物"),
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(Array(Self.examples.enumerated()), id: \.offset) { _, example in
                exampleCard(example)
            }
        }
        .padding(.top, 22)
    }

    private func exampleCard(_ example: Example) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Image(example.imageName)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 96)
                    .clipped()
                ZStack {
                    Circle().fill(example.ok ? RegPalette.good : RegPalette.bad)
                    Text(example.ok ? "✓" : "✕")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white)
                }
                .frame(width: 20, height: 20)
                .padding(6)
            }
            Text(example.label)
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.6))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.35))
        }
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(tone.rgb.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - 04–08 通用按钮 / 卡片 / 网格 / 胶囊 / 弹窗（对齐安卓 ProfileSetupComponents.kt）

/// 次按钮（对齐安卓 RegSecondaryButton）：高 54 / 圆角 17 / 白 3.5% 底 + 白 10% 描边
struct RegSecondaryButton: View {
    let text: String
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(Color.white.opacity(0.48))
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Color.white.opacity(0.035))
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        }
        .buttonStyle(RegPressButtonStyle())
        .accessibilityLabel(text)
    }
}

/// 04–08 底部：错误提示 +「以后再说」次按钮 + 主按钮（宽度权重 1 : 1.4，对齐安卓 footer）
struct RegSkipNextFooter: View {
    let tone: RegTone
    let error: String?
    let primaryText: String
    let primaryEnabled: Bool
    let loading: Bool
    let onSkip: () -> Void
    let onNext: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            RegError(message: error)
            GeometryReader { geo in
                let spacing: CGFloat = 12
                let available = max(geo.size.width - spacing, 0)
                HStack(spacing: spacing) {
                    RegSecondaryButton(text: "以后再说", onClick: onSkip)
                        .frame(width: available / 2.4)
                    RegPrimaryButton(
                        text: primaryText,
                        tone: tone,
                        enabled: primaryEnabled,
                        loading: loading,
                        onClick: onNext
                    )
                    .frame(width: available * 1.4 / 2.4)
                }
            }
            .frame(height: 54)
        }
    }
}

/// 04 角色 / 07 目的：纵向选择卡（选中描边/对勾/可选内联说明或「说明」弹窗）
struct RegSelectCard: View {
    let label: String
    let selected: Bool
    let tone: RegTone
    var desc: String? = nil
    var trailingDot: Bool = false
    var muted: Bool = false
    var info: (() -> Void)? = nil
    let onClick: () -> Void

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 19, style: .continuous)
    }

    var body: some View {
        ZStack {
            Button(action: onClick) {
                cardContent
            }
            .buttonStyle(.plain)

            if let infoAction = info, !trailingDot {
                infoOverlay(infoAction)
            }
        }
        .frame(maxWidth: .infinity)
        .background { cardBackground }
        .clipShape(shape)
        .overlay {
            shape.stroke(selected ? tone.rgb.opacity(0.72) : Color.white.opacity(0.09), lineWidth: 1)
        }
        .opacity(muted ? 0.45 : 1)
        .animation(.easeOut(duration: 0.24), value: selected)
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(label)
                    .font(.system(size: 14, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.53))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if info != nil && !trailingDot {
                    infoCapsule
                        .opacity(0)
                        .accessibilityHidden(true)
                    Spacer().frame(width: 8)
                }
                trailingIndicator
            }
            if info == nil && selected,
               let descText = desc,
               !descText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(descText)
                    .font(.system(size: 11))
                    .lineSpacing(4)
                    .foregroundStyle(Color.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var infoCapsule: some View {
        Text("说明")
            .font(.system(size: 10))
            .foregroundStyle(tone.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tone.rgb.opacity(0.12))
            .clipShape(Capsule())
    }

    private func infoOverlay(_ action: @escaping () -> Void) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Button(action: action) {
                infoCapsule
            }
            .buttonStyle(.plain)
            .accessibilityLabel("说明")
            Spacer().frame(width: 25 + 8)
        }
        .padding(.horizontal, 15)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var trailingIndicator: some View {
        if trailingDot {
            Circle()
                .fill(selected ? tone.accent : Color.white.opacity(0.14))
                .frame(width: 5, height: 5)
        } else {
            ZStack {
                Circle()
                    .fill(selected ? tone.rgb.opacity(0.38) : Color.clear)
                Circle()
                    .stroke(
                        selected ? tone.rgb.opacity(0.75) : Color.white.opacity(0.12),
                        lineWidth: 1
                    )
                Image(systemName: selected ? "checkmark" : "plus")
                    .font(.system(size: selected ? 10 : 11, weight: .semibold))
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.35))
            }
            .frame(width: 25, height: 25)
        }
    }

    @ViewBuilder private var cardBackground: some View {
        if selected {
            LinearGradient(
                colors: [tone.rgb.opacity(0.25), tone.rgb.opacity(0.07)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            LinearGradient(
                colors: [Color.white.opacity(0.04), Color.white.opacity(0.014)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

// MARK: - 06 兴趣标签网格

private struct RegInterestCell: Identifiable {
    let id: Int
    let index: Int
    let item: OptionItem
}

/// 06 兴趣标签：6 类 Tab + 双列多选（2-6，含自定义）
struct RegInterestGrid: View {
    let tabs: [OptionInterestTab]
    let tabIndex: Int
    let selected: Set<String>
    let totalSelected: Int
    var maxSelected: Int = 6
    let tone: RegTone
    let onTab: (Int) -> Void
    let onToggle: (String) -> Void

    private var items: [OptionItem] {
        guard tabs.indices.contains(tabIndex) else { return [] }
        return tabs[tabIndex].items
    }

    private var rows: [[RegInterestCell]] {
        var result: [[RegInterestCell]] = []
        var current: [RegInterestCell] = []
        for (index, item) in items.enumerated() {
            current.append(RegInterestCell(id: index, index: index, item: item))
            if current.count == 2 {
                result.append(current)
                current = []
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(tabs.enumerated()), id: \.offset) { index, tab in
                        tabChip(index: index, label: tab.label)
                    }
                }
            }
            VStack(spacing: 9) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 9) {
                        ForEach(row) { cell in
                            interestCard(cell: cell)
                                .frame(maxWidth: .infinity)
                        }
                        if row.count == 1 {
                            Spacer(minLength: 0)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .padding(.top, 14)
        }
    }

    private func tabChip(index: Int, label: String) -> some View {
        let on = index == tabIndex
        return Button {
            onTab(index)
        } label: {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(on ? Color.white : Color.white.opacity(0.38))
                .padding(.horizontal, 15)
                .padding(.vertical, 8)
                .background(on ? tone.rgb.opacity(0.2) : Color.clear)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(on ? tone.rgb.opacity(0.5) : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func interestCard(cell: RegInterestCell) -> some View {
        let on = selected.contains(cell.item.code)
        let atMax = !on && totalSelected >= maxSelected
        return Button {
            onToggle(cell.item.code)
        } label: {
            HStack(spacing: 0) {
                Text(String(format: "%02d", cell.index + 1))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(on ? tone.accent : Color.white.opacity(0.2))
                Text(cell.item.label)
                    .font(.system(size: 11))
                    .foregroundStyle(on ? Color.white : Color.white.opacity(0.5))
                    .lineLimit(1)
                    .padding(.leading, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if on {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.white)
                }
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background { cardBackground(on: on) }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(on ? tone.rgb.opacity(0.65) : Color.white.opacity(0.085), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(atMax)
        .opacity(atMax ? 0.4 : 1)
    }

    private func cardBackground(on: Bool) -> some View {
        LinearGradient(
            colors: on
                ? [tone.rgb.opacity(0.25), tone.rgb.opacity(0.08)]
                : [Color.white.opacity(0.04), Color.white.opacity(0.012)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - 07 活动 / 自定义标签胶囊流式布局

private struct RegFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let proposedWidth = proposal.width ?? 0
        let hasFiniteWidth = proposedWidth.isFinite && proposedWidth > 0
        let maxWidth: CGFloat = hasFiniteWidth ? proposedWidth : .greatestFiniteMagnitude
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxRowWidth = max(maxRowWidth, x - spacing)
        }
        let width: CGFloat = hasFiniteWidth ? proposedWidth : maxRowWidth
        return CGSize(width: width, height: subviews.count == 0 ? 0 : y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + x, y: bounds.minY + y),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// 07 活动 / 自定义标签胶囊（多选上限 6；singleSelect 为单选：未选项不置灰且可切换）
struct RegChipFlow: View {
    let items: [OptionItem]
    let selected: Set<String>
    let tone: RegTone
    let totalSelected: Int
    var maxSelected: Int = 6
    var custom: [String] = []
    var onAddCustom: (() -> Void)? = nil
    var onRemoveCustom: ((String) -> Void)? = nil
    var singleSelect: Bool = false
    let onToggle: (String) -> Void

    var body: some View {
        RegFlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                chipView(item)
            }
            ForEach(Array(custom.enumerated()), id: \.offset) { _, tag in
                customChipView(tag)
            }
            if let addAction = onAddCustom, totalSelected < maxSelected {
                addChip(addAction)
            }
        }
    }

    private func chipView(_ item: OptionItem) -> some View {
        let on = selected.contains(item.code)
        let atMax = !singleSelect && !on && totalSelected >= maxSelected
        return Button {
            onToggle(item.code)
        } label: {
            HStack(spacing: 0) {
                Circle()
                    .fill(on ? tone.accent : Color.white.opacity(0.2))
                    .frame(width: 4, height: 4)
                Text(item.label)
                    .font(.system(size: 11))
                    .foregroundStyle(on ? Color.white : Color.white.opacity(0.48))
                    .padding(.leading, 6)
                if on {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.white)
                        .padding(.leading, 4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(on ? tone.rgb.opacity(0.22) : Color.white.opacity(0.035))
            .clipShape(Capsule())
            .overlay(
                Capsule().stroke(on ? tone.rgb.opacity(0.68) : Color.white.opacity(0.09), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(atMax)
        .opacity(atMax ? 0.4 : 1)
    }

    private func customChipView(_ tag: String) -> some View {
        HStack(spacing: 0) {
            Text(tag)
                .font(.system(size: 11))
                .foregroundStyle(Color.white)
            if let removeAction = onRemoveCustom {
                Button {
                    removeAction(tag)
                } label: {
                    Text("×")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .padding(.leading, 6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除\(tag)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(tone.rgb.opacity(0.22))
        .clipShape(Capsule())
        .overlay(
            Capsule().stroke(tone.rgb.opacity(0.68), lineWidth: 1)
        )
    }

    private func addChip(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("+ 自定义")
                .font(.system(size: 11))
                .foregroundStyle(tone.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.035))
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("自定义标签")
    }
}

// MARK: - 弹窗：自定义标签 / 说明

/// 自定义标签输入弹窗（对齐安卓 RegCustomTagDialog）：确认时交给调用方校验，错误留在弹窗内提示
struct RegCustomTagDialog: View {
    let title: String
    let onDismiss: () -> Void
    let onConfirm: (String) -> String?

    @State private var text = ""
    @State private var errorMessage: String? = nil

    private var textBinding: Binding<String> {
        Binding(
            get: { text },
            set: { newValue in
                text = String(newValue.prefix(10))
                errorMessage = nil
            }
        )
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(RegPalette.ivory)

                ZStack(alignment: .leading) {
                    if text.isEmpty {
                        Text("2-10 个字，中文/字母/数字/间隔点")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.white.opacity(0.35))
                            .allowsHitTesting(false)
                    }
                    TextField("", text: textBinding)
                        .font(.system(size: 14))
                        .foregroundStyle(RegPalette.ivory)
                        .tint(RegRed.accent)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel("自定义标签")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(
                            errorMessage == nil ? Color.white.opacity(0.18) : RegPalette.error,
                            lineWidth: 1
                        )
                )
                .padding(.top, 14)

                if let errorText = errorMessage {
                    Text(errorText)
                        .font(.system(size: 11))
                        .foregroundStyle(RegPalette.error)
                        .padding(.top, 6)
                }

                HStack(spacing: 4) {
                    Spacer(minLength: 0)
                    Button(action: onDismiss) {
                        Text("取消")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.55))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)

                    Button {
                        if let message = onConfirm(text) {
                            errorMessage = message
                        } else {
                            onDismiss()
                        }
                    } label: {
                        Text("添加")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(RegRed.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 10)
            }
            .padding(20)
            .background(Color(red: 0x1C/255, green: 0x1B/255, blue: 0x20/255))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
            .padding(.horizontal, 28)
        }
    }
}

private struct RegInfoTextHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// 属性/角色说明弹窗（对齐安卓 RegInfoDialog）：全文 + 最大高 420 可滚动 + 关闭
struct RegInfoDialog: View {
    let title: String
    let label: String
    let text: String
    let onDismiss: () -> Void

    @State private var textHeight: CGFloat = 0

    private var hasLabel: Bool {
        !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(RegPalette.ivory)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        if hasLabel {
                            Text(label)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(RegRed.accent)
                                .padding(.bottom, 6)
                        }
                        Text(text)
                            .font(.system(size: 12))
                            .lineSpacing(6)
                            .foregroundStyle(Color.white.opacity(0.78))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(key: RegInfoTextHeightKey.self, value: geo.size.height)
                        }
                    )
                }
                .frame(height: min(max(textHeight, 1), 420))
                .onPreferenceChange(RegInfoTextHeightKey.self) { height in
                    textHeight = height
                }
                .padding(.top, 14)

                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Button(action: onDismiss) {
                        Text("关闭")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(RegRed.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 10)
            }
            .padding(20)
            .background(Color(red: 0x1C/255, green: 0x1B/255, blue: 0x20/255))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
            .padding(.horizontal, 28)
        }
    }
}
