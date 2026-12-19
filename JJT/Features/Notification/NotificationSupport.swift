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
/// 统一走共享 `MemberVipBadge` 与 `MemberTierTheme` 段位名映射（线上配置名 / 历史别名 / v248 新名），
/// 含 v248 段位 PNG 纹章与 3 秒流光；保持旧调用签名不变。
struct NotificationVipChip: View {

    let name: String?
    let levelInTier: Int?
    let colorHex: String?
    var tier: Int? = nil

    var body: some View {
        if let name, !name.trimmingCharacters(in: .whitespaces).isEmpty {
            MemberVipBadge(
                tier: tier,
                name: name,
                levelInTier: levelInTier,
                colorHex: colorHex,
                small: true
            )
            .fixedSize()
        }
    }
}
