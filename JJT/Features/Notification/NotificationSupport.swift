import SwiftUI

/// 通知模块颜色工具：0xRRGGBB → Color（对齐安卓 Compose Color(0xFF...) 写法）
func jjtColor(_ hex: UInt32, opacity: Double = 1) -> Color {
    Color(
        red: Double((hex >> 16) & 0xFF) / 255,
        green: Double((hex >> 8) & 0xFF) / 255,
        blue: Double(hex & 0xFF) / 255,
        opacity: opacity
    )
}

/// 通知模块错误提示中心：已读/删除失败等错误在通知页与跳转目标页都可见，
/// 不受 fullScreenCover 覆盖下层页面（MainTabView 全局 toast）影响。
@MainActor
final class NotificationToastCenter: ObservableObject {

    static let shared = NotificationToastCenter()
    @Published private(set) var message: String?

    private var generation = 0
    private init() {}

    func show(_ text: String) {
        generation += 1
        let current = generation
        withAnimation(.easeInOut(duration: 0.2)) { message = text }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard self.generation == current else { return }
            withAnimation(.easeInOut(duration: 0.2)) { self.message = nil }
        }
    }
}

/// 通知模块统一 toast 浮层（挂在通知三类页面与路由目标容器上）
struct NotificationToastOverlay: View {

    @ObservedObject private var center = NotificationToastCenter.shared

    var body: some View {
        if let text = center.message {
            VStack {
                Spacer()
                Text(text)
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Noir.noir3.opacity(0.95))
                    .clipShape(Capsule())
                    .padding(.bottom, 96)
                    .transition(.opacity)
            }
            .allowsHitTesting(false)
        }
    }
}

extension View {
    func notificationToastOverlay() -> some View {
        overlay(alignment: .bottom) { NotificationToastOverlay() }
    }
}

/// 互动消息操作人段位小牌（对齐安卓 MessageVipChip / MemberVipBadge small）。
/// 会员徽章素材（tier_*.png）随票 17 统一接入，本票先还原 V 等级 + 层名 + Lv 与配色/形状。
struct NotificationVipChip: View {

    let name: String?
    let levelInTier: Int?
    let colorHex: String?
    var tier: Int? = nil

    /// 段位名 → 1..8 的别名分组（与安卓 MemberVipBadge 一致：线上配置名 / 历史名 / v248 新名）
    private static let tierNameGroups: [[String]] = [
        ["刺芽", "铁"],
        ["荆棘", "铜"],
        ["绯瞳", "白银"],
        ["夜爵", "夜刃", "金"],
        ["赤冕", "钻石"],
        ["鎏冕", "日轮", "翡翠"],
        ["月冕", "月冠", "黑曜"],
        ["荆棘王座", "王座", "星陨"],
    ]

    /// 八级默认主题色（与安卓 TierColors 一致）
    private static let tierColors: [Color] = [
        jjtColor(0x9AA5B1),
        jjtColor(0xC98055),
        jjtColor(0xD8E3EE),
        jjtColor(0xE8B64C),
        jjtColor(0xB9C8FF),
        jjtColor(0x55C78A),
        jjtColor(0xAD83E6),
        jjtColor(0xD8A4FF),
    ]

    private var resolvedLevel: Int {
        if let tier, (1...8).contains(tier) { return tier }
        if let name {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if let idx = Self.tierNameGroups.firstIndex(where: { $0.contains(trimmed) }) {
                return idx + 1
            }
        }
        return 1
    }

    private var resolvedColor: Color {
        let level = resolvedLevel
        let fallback = Self.tierColors[max(0, min(level - 1, Self.tierColors.count - 1))]
        guard let colorHex, !colorHex.trimmingCharacters(in: .whitespaces).isEmpty else { return fallback }
        let s = colorHex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        var v: UInt64 = 0
        guard Scanner(string: s).scanHexInt64(&v) else { return fallback }
        switch s.count {
        case 3:
            return Color(
                red: Double((v >> 8) & 0xF) / 15,
                green: Double((v >> 4) & 0xF) / 15,
                blue: Double(v & 0xF) / 15
            )
        case 6:
            return Color(
                red: Double((v >> 16) & 0xFF) / 255,
                green: Double((v >> 8) & 0xFF) / 255,
                blue: Double(v & 0xFF) / 255
            )
        case 8:
            return Color(
                red: Double((v >> 16) & 0xFF) / 255,
                green: Double((v >> 8) & 0xFF) / 255,
                blue: Double(v & 0xFF) / 255,
                opacity: Double((v >> 24) & 0xFF) / 255
            )
        default:
            return fallback
        }
    }

    var body: some View {
        if let name = name, !name.trimmingCharacters(in: .whitespaces).isEmpty {
            chipView(name: name, level: resolvedLevel, color: resolvedColor)
        }
    }

    private func chipView(name: String, level: Int, color: Color) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 7,
            bottomLeadingRadius: 7,
            bottomTrailingRadius: 11,
            topTrailingRadius: 11
        )
        return HStack(spacing: 0) {
            Text("V\(level)")
                .font(.system(size: 10, weight: .heavy, design: .serif))
                .foregroundStyle(color)
                .lineLimit(1)
            Spacer().frame(width: 4)
            Text(name)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
            Spacer().frame(width: 4)
            Rectangle()
                .fill(color.opacity(0.26))
                .frame(width: 1, height: 8)
            Spacer().frame(width: 4)
            Text("Lv\(levelInTier ?? 1)")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(lerpColor(color, .white, 0.30))
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .frame(minHeight: 25)
        .background(
            LinearGradient(
                stops: [
                    .init(color: lerpColor(jjtColor(0x161117), color, 0.13), location: 0),
                    .init(color: jjtColor(0x0C0C10), location: 0.72),
                    .init(color: jjtColor(0x0C0C10), location: 1),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(shape)
        .overlay(shape.stroke(color.opacity(0.48), lineWidth: 1))
        .fixedSize()
    }
}
