import SwiftUI

/// 组局 V2 创建页视觉组件库（对齐 Android `PartyCreateComponents.kt` / v239 `PartyCreate.tsx`）
///
/// 核心特征：
/// - 每个分区独立 RGB 主色（玫红/蓝/金/紫/青），四段式卡头（编号 / 图标 / 标题 / 副标题）
/// - 分区卡 25pt 大圆角 + 顶部渐隐彩线
/// - 输入框 51pt 高、16pt 圆角、内嵌分区色渐变底
/// - 模式卡 134pt 高，选中时径向发光 + 右上角对勾圆

extension Color {
    /// 十六进制 RGB 快捷构造（组件内联色值统一收口；alpha 默认 1）
    init(noirHex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((noirHex >> 16) & 0xFF) / 255,
            green: Double((noirHex >> 8) & 0xFF) / 255,
            blue: Double(noirHex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

struct PartyTone {
    let rgb: Color
    let accent: Color
}

enum PartyCreateTokens {
    static let rose = PartyTone(rgb: Color(noirHex: 0xAE2343), accent: Color(noirHex: 0xED92AA))
    static let blue = PartyTone(rgb: Color(noirHex: 0x417EAA), accent: Color(noirHex: 0x96CCEC))
    static let gold = PartyTone(rgb: Color(noirHex: 0xB88942), accent: Color(noirHex: 0xE6C588))
    static let violet = PartyTone(rgb: Color(noirHex: 0x7C56A7), accent: Color(noirHex: 0xC9ABE8))
    static let teal = PartyTone(rgb: Color(noirHex: 0x3B9787), accent: Color(noirHex: 0x92D8C8))
    /// 页面主色：金主局玫红 / AA 众筹紫
    static let pageRose = PartyTone(rgb: Color(noirHex: 0xAE2343), accent: Color(noirHex: 0xE7839E))
    static let pageViolet = PartyTone(rgb: Color(noirHex: 0x6F4B9E), accent: Color(noirHex: 0xC4A5E4))
}

/// 分区卡（对应 `.party-create-section`）：25pt 圆角 + 分区色渐变底 + 顶部渐隐彩线
struct PartySection<Content: View>: View {

    let tone: PartyTone
    private let content: Content

    init(tone: PartyTone, @ViewBuilder content: () -> Content) {
        self.tone = tone
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [tone.rgb.opacity(0.07), Color.white.opacity(0.015)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .stroke(tone.rgb.opacity(0.22), lineWidth: 1)
        )
        .overlay(alignment: .top) {
            LinearGradient(
                colors: [Color.clear, tone.rgb.opacity(0.65), Color.clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 1)
            .padding(.horizontal, 25)
        }
    }
}

/// 分区卡头（对应 `.party-create-section-title`）：42pt 图标框 + 编号小字 + 标题 + 副标题
struct PartySectionTitle: View {

    let index: String
    let iconName: String
    let title: String
    let sub: String
    let tone: PartyTone

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(tone.rgb.opacity(0.09))
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(tone.rgb.opacity(0.3), lineWidth: 1)
                LucideIcon(name: iconName, size: 19, color: tone.accent)
            }
            .frame(width: 42, height: 42)

            Spacer().frame(width: 12)

            VStack(alignment: .leading, spacing: 0) {
                Text("\(index) / GATHER")
                    .font(.system(size: 8))
                    .tracking(1.6)
                    .foregroundStyle(tone.rgb.opacity(0.85))
                Text(title)
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                    .foregroundStyle(Color(noirHex: 0xF5EEE7))
                    .padding(.top, 2)
                Text(sub)
                    .font(.system(size: 10))
                    .lineSpacing(2)
                    .foregroundStyle(Color.white.opacity(0.42))
                    .padding(.top, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, 16)
    }
}

/// 字段标签（对应 `.party-create-label`）：左侧标题 + 右侧浅色提示
struct PartyLabel: View {

    let title: String
    let hint: String?
    let tone: PartyTone

    init(_ title: String, _ hint: String? = nil, _ tone: PartyTone) {
        self.title = title
        self.hint = hint
        self.tone = tone
    }

    var body: some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.88))
            if let hint {
                Spacer(minLength: 8)
                Text(hint)
                    .font(.system(size: 9))
                    .foregroundStyle(tone.accent)
            }
        }
        .padding(.leading, 2)
        .padding(.trailing, 2)
        .padding(.bottom, 8)
    }
}

/// 输入框（对应 `.party-create-input`）：51pt 高 + 16pt 圆角 + 分区色渐变底 + 左侧图标
struct PartyField: View {

    let value: String
    let onChange: (String) -> Void
    let placeholder: String
    let tone: PartyTone
    var iconName: String? = nil
    var trailing: String? = nil
    var singleLine: Bool = true
    var minHeight: CGFloat = 51

    var body: some View {
        HStack(alignment: singleLine ? .center : .top, spacing: 0) {
            if let iconName {
                LucideIcon(name: iconName, size: 17, color: tone.accent)
                Spacer().frame(width: 10)
            }

            ZStack(alignment: singleLine ? Alignment.leading : Alignment.topLeading) {
                if value.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.25))
                        .padding(.top, singleLine ? 0 : 1)
                        .lineLimit(singleLine ? 1 : 4)
                }
                TextField(
                    "",
                    text: Binding(get: { value }, set: { onChange($0) }),
                    axis: singleLine ? .horizontal : .vertical
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Color(noirHex: 0xF4EEE8))
                .tint(tone.accent)
                .lineLimit(singleLine ? 1 : 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: singleLine ? 20 : 80, alignment: singleLine ? .leading : .topLeading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let trailing {
                Spacer().frame(width: 8)
                Text(trailing)
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.28))
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, singleLine ? 0 : 13)
        .frame(minHeight: minHeight, alignment: singleLine ? Alignment.leading : Alignment.topLeading)
        .background(
            LinearGradient(
                colors: [tone.rgb.opacity(0.10), Color(noirHex: 0x02050A).opacity(0.35)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(tone.rgb.opacity(0.26), lineWidth: 1)
        )
    }
}

/// 选择器（对应 `.party-create-input` 点击态）：不弹键盘，点击后由调用方打开选择器
struct PartyPicker: View {

    let text: String
    let placeholder: String
    let tone: PartyTone
    var iconName: String? = nil
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                if let iconName {
                    LucideIcon(name: iconName, size: 17, color: tone.accent)
                    Spacer().frame(width: 10)
                }
                Text(text.isEmpty ? placeholder : text)
                    .font(.system(size: 13))
                    .foregroundStyle(text.isEmpty ? Color.white.opacity(0.25) : Color(noirHex: 0xF4EEE8))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                LucideIcon(name: "ic_lucide_chevron_right", size: 16, color: tone.accent.opacity(0.6))
            }
            .padding(.horizontal, 13)
            .frame(maxWidth: .infinity, minHeight: 51)
            .background(
                LinearGradient(
                    colors: [tone.rgb.opacity(0.10), Color(noirHex: 0x02050A).opacity(0.35)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(tone.rgb.opacity(0.26), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// 人数步进器（对应 `.party-people-stepper`）：48pt 减号 + 居中数字 + 48pt 加号
struct PartyStepper: View {

    let value: Int
    let onChange: (Int) -> Void
    let tone: PartyTone
    var minValue: Int = 2
    var maxValue: Int = 99

    var body: some View {
        HStack(spacing: 0) {
            stepperButton(iconName: "ic_lucide_minus", enabled: value > minValue) {
                onChange(max(value - 1, minValue))
            }

            HStack(spacing: 0) {
                LucideIcon(name: "ic_lucide_users", size: 17, color: tone.accent)
                Spacer().frame(width: 8)
                Text("\(value)")
                    .font(.system(size: 25, weight: .bold, design: .serif))
                    .foregroundStyle(Color(noirHex: 0xF4E9F8))
                Spacer().frame(width: 4)
                Text("人")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.42))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(tone.rgb.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(tone.rgb.opacity(0.35), lineWidth: 1)
            )
            .padding(.horizontal, 12)

            stepperButton(iconName: "ic_lucide_plus", enabled: value < maxValue) {
                onChange(min(value + 1, maxValue))
            }
        }
    }

    private func stepperButton(iconName: String, enabled: Bool, onClick: @escaping () -> Void) -> some View {
        Button(action: onClick) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(tone.rgb.opacity(enabled ? 0.08 : 0.03))
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(tone.rgb.opacity(enabled ? 0.28 : 0.10), lineWidth: 1)
                LucideIcon(name: iconName, size: 18, color: tone.accent.opacity(enabled ? 1 : 0.25))
            }
            .frame(width: 48, height: 48)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 保证金比例选择（对应 `.party-deposit-rates`）：三格等宽，选中态分区色发光
struct PartyDepositRates: View {

    let selected: Int
    let onSelect: (Int) -> Void
    let tone: PartyTone

    var body: some View {
        HStack(spacing: 8) {
            ForEach([10, 15, 20], id: \.self) { rate in
                let active = selected == rate
                let label: String = rate == 10 ? "轻履约" : (rate == 15 ? "标准履约" : "高约束")
                Button {
                    onSelect(rate)
                } label: {
                    VStack(spacing: 0) {
                        Text("\(rate)%")
                            .font(.system(size: 19, weight: .bold, design: .serif))
                            .foregroundStyle(active ? Color(noirHex: 0xE4FFF8) : Color.white.opacity(0.42))
                        Text(label)
                            .font(.system(size: 8))
                            .foregroundStyle(Color.white.opacity(active ? 0.5 : 0.3))
                            .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(tone.rgb.opacity(active ? 0.14 : 0.02))
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(active ? tone.rgb.opacity(0.65) : Color.white.opacity(0.075), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// 模式选择卡（对应 `.party-mode-card`）：134pt 高，选中时径向发光 + 右上角对勾
struct PartyModeCard: View {

    let title: String
    let sub: String
    let iconName: String
    let selected: Bool
    let accentRgb: Color
    let accent: Color
    let onClick: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(accentRgb.opacity(0.09))
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(accentRgb.opacity(0.3), lineWidth: 1)
                    LucideIcon(name: iconName, size: 23, color: accent)
                }
                .frame(width: 43, height: 43)

                Spacer().frame(height: 11)

                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .serif))
                    .foregroundStyle(Color(noirHex: 0xF4EEE8))
                Text(sub)
                    .font(.system(size: 9))
                    .foregroundStyle(Color.white.opacity(0.4))
                    .padding(.top, 5)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 134, alignment: .topLeading)
            .background {
                if selected {
                    RadialGradient(
                        colors: [
                            accentRgb.opacity(0.28),
                            accentRgb.opacity(0.08),
                            Color(noirHex: 0x0A0A0F).opacity(0.2)
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 160
                    )
                } else {
                    LinearGradient(
                        colors: [Color.white.opacity(0.045), Color.white.opacity(0.012)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .stroke(selected ? accentRgb.opacity(0.7) : Color.white.opacity(0.085), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
            .onTapGesture(perform: onClick)

            ZStack {
                Circle().fill(selected ? accentRgb.opacity(0.55) : Color.clear)
                Circle().stroke(selected ? accentRgb.opacity(0.6) : Color.white.opacity(0.1), lineWidth: 1)
                LucideIcon(
                    name: selected ? "ic_lucide_check" : "ic_lucide_plus",
                    size: 12,
                    color: selected ? Color.white : Color.white.opacity(0.35)
                )
            }
            .frame(width: 22, height: 22)
            .padding(14)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 试算公式面板（对应 `.party-prepay-formula`）：总额 ÷ 人数 = 建议单价
struct PartyFormulaPanel: View {

    let total: Int
    let people: Int
    let perPerson: Int
    let tone: PartyTone

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("已选券实付总额")
                    .font(.system(size: 8))
                    .foregroundStyle(Color.white.opacity(0.4))
                Text("\(total)")
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .foregroundStyle(Color(noirHex: 0xE1CDEF))
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("÷")
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.2))

            VStack(alignment: .leading, spacing: 0) {
                Text("目标人数")
                    .font(.system(size: 8))
                    .foregroundStyle(Color.white.opacity(0.4))
                Text("\(people)")
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .foregroundStyle(Color(noirHex: 0xE1CDEF))
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 6)

            Text("=")
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.2))

            VStack(alignment: .trailing, spacing: 0) {
                Text(perPerson > 0 ? "\(perPerson)" : "—")
                    .font(.system(size: 23, weight: .bold, design: .serif))
                    .foregroundStyle(tone.accent)
                Text("兔币/人")
                    .font(.system(size: 8))
                    .foregroundStyle(tone.accent.opacity(0.8))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.2))
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(tone.rgb.opacity(0.18), lineWidth: 1)
        )
    }
}

/// 主按钮（对应 `.party-create-primary`）：页面主色渐变 + 内侧高光
struct PartyPrimaryButton: View {

    let text: String
    let tone: PartyTone
    var enabled: Bool = true
    var showArrow: Bool = false
    let onClick: () -> Void

    var body: some View {
        Button {
            if enabled { onClick() }
        } label: {
            HStack(spacing: 0) {
                Text(text)
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.4))
                if showArrow {
                    Spacer().frame(width: 8)
                    LucideIcon(
                        name: "ic_lucide_chevron_right",
                        size: 18,
                        color: enabled ? Color.white : Color.white.opacity(0.4)
                    )
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                LinearGradient(
                    colors: [tone.rgb.opacity(0.95), tone.rgb.opacity(0.58)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(tone.rgb.opacity(enabled ? 0.7 : 0.3), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 次级按钮（对应 `.party-create` 描边按钮）：透明底 + 金色描边
struct PartyOutlineButton: View {

    let text: String
    var enabled: Bool = true
    let onClick: () -> Void

    var body: some View {
        Button {
            if enabled { onClick() }
        } label: {
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .tracking(1.1)
                .foregroundStyle(enabled ? Noir.goldLight : Noir.goldLight.opacity(0.35))
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color.white.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Noir.gold.opacity(enabled ? 0.4 : 0.15), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 页头（对应 `.party-create-header`）：返回 + 标题/英文副题 + 右侧圆形图标
struct PartyCreateHeader: View {

    let title: String
    let subtitle: String
    let tone: PartyTone
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    LucideIcon(name: "ic_lucide_chevron_left", size: 19, color: Color.white.opacity(0.7))
                }
                .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")

            Spacer().frame(width: 13)

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                    .tracking(2.1)
                    .foregroundStyle(Color(noirHex: 0xF4EEE8))
                Text(subtitle)
                    .font(.system(size: 8))
                    .tracking(2.4)
                    .foregroundStyle(tone.accent)
                    .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                Circle().fill(tone.rgb.opacity(0.08))
                Circle().stroke(tone.rgb.opacity(0.25), lineWidth: 1)
                LucideIcon(name: "ic_lucide_sparkles", size: 18, color: tone.accent)
            }
            .frame(width: 38, height: 38)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(Color(noirHex: 0x0A090E).opacity(0.8))
    }
}

/// 开场语（对应 `.party-create-intro`）：小字英文 + 大标题 + 说明
struct PartyCreateIntro: View {

    let tone: PartyTone
    let title: String
    let sub: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("MEET YOUR KINDRED SPIRITS")
                .font(.system(size: 9))
                .tracking(2.3)
                .foregroundStyle(tone.accent)
            Text(title)
                .font(.system(size: 25, weight: .bold, design: .serif))
                .tracking(1)
                .foregroundStyle(Color(noirHex: 0xF4EEE8))
                .padding(.top, 8)
            Text(sub)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.47))
                .padding(.top, 7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 5)
        .padding(.top, 5)
        .padding(.bottom, 20)
    }
}

/// 底部提示行（对应 `.party-create-bottom-note`）
struct PartyBottomNote: View {

    let text: String

    var body: some View {
        HStack(spacing: 6) {
            LucideIcon(name: "ic_lucide_sparkles", size: 13, color: Color.white.opacity(0.3))
            Text(text)
                .font(.system(size: 9))
                .foregroundStyle(Color.white.opacity(0.3))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
    }
}

/// 深色开关（对齐 Android Switch 在保证金分区的配色：轨道青半透明、滑块青亮色）
struct PartySwitch: View {

    let isOn: Bool
    let tone: PartyTone
    let onChange: (Bool) -> Void

    var body: some View {
        Button {
            onChange(!isOn)
        } label: {
            ZStack(alignment: isOn ? Alignment.trailing : Alignment.leading) {
                Capsule()
                    .fill(isOn ? tone.rgb.opacity(0.5) : Color.white.opacity(0.1))
                    .frame(width: 52, height: 31)
                Circle()
                    .fill(isOn ? tone.accent : Color.white.opacity(0.65))
                    .frame(width: 27, height: 27)
                    .padding(2)
            }
            .frame(width: 52, height: 31)
        }
        .buttonStyle(.plain)
    }
}
